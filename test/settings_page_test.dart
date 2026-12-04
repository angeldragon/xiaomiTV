import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xiaomi_tv/pages/settings_page.dart';
import 'package:xiaomi_tv/services/anti_addiction_controller.dart';
import 'package:xiaomi_tv/services/settings_store.dart';

void main() {
  const channel = MethodChannel('com.example.xiaomi_tv/guard');
  late List<MethodCall> calls;
  setUp(() {
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'isGuardHome') return Future.value(false);
          calls.add(call);
          return true;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<void> open(
    WidgetTester tester,
    AntiAddictionController controller,
    MemorySettingsStore store,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SettingsPage(
                      controller: controller,
                      settingsStore: store,
                      bankUrl: 'https://example.com/questions.json',
                      onBankUrlChanged: (_) {},
                    ),
                  ),
                );
              },
              child: const Text('打开设置'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开设置'));
    await tester.pumpAndSettle();
  }

  testWidgets('开关保存并同步原生，不清空题库地址', (tester) async {
    final controller = AntiAddictionController();
    final store = MemorySettingsStore();
    await open(tester, controller, store);
    await tester.tap(find.widgetWithText(SwitchListTile, '防沉迷开关'));
    await tester.pumpAndSettle();
    expect(controller.enabled, isFalse);
    expect(await store.loadEnabled(), isFalse);
    expect(calls.last.arguments, {'enabled': false});
  });

  testWidgets('观看时间持久化并同步原生', (tester) async {
    final controller = AntiAddictionController();
    final store = MemorySettingsStore();
    await open(tester, controller, store);
    final slider = tester.widget<Slider>(find.byType(Slider));
    slider.focusNode!.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(find.text('已选择：35 分钟'), findsOneWidget);
    expect(find.text('保存观看时间'), findsNothing);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(controller.thresholdMinutes, 35);
    expect(await store.loadThresholdMinutes(), 35);
    expect(calls.last.arguments, {'minutes': 35});
    expect(find.byType(SettingsPage), findsNothing);
    await tester.tap(find.text('打开设置'));
    await tester.pumpAndSettle();
    expect(tester.widget<Slider>(find.byType(Slider)).value, 35);
  });

  testWidgets('滑动范围5到60且遥控器每次调整5分钟，不越界', (tester) async {
    final controller = AntiAddictionController();
    final store = MemorySettingsStore();
    await open(tester, controller, store);
    final slider = tester.widget<Slider>(find.byType(Slider));
    expect(slider.min, 5);
    expect(slider.max, 60);
    expect(slider.divisions, 11);
    // Only the optional question-bank URL remains a text field.
    expect(find.byType(TextField), findsOneWidget);
    slider.focusNode!.requestFocus();
    await tester.pump();
    for (int i = 0; i < 15; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
    }
    expect(tester.widget<Slider>(find.byType(Slider)).value, 5);
    for (int i = 0; i < 15; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
    }
    expect(tester.widget<Slider>(find.byType(Slider)).value, 60);
    expect(controller.thresholdMinutes, 30);
    expect(calls, isEmpty);
  });

  testWidgets('旧的自定义时间安全映射到滑块，保存前不改变生效时间', (tester) async {
    final controller = AntiAddictionController(thresholdMinutes: 7);
    await open(tester, controller, MemorySettingsStore());
    expect(tester.widget<Slider>(find.byType(Slider)).value, 5);
    expect(controller.thresholdMinutes, 7);
    expect(calls, isEmpty);
  });

  testWidgets('系统返回自动保存最后一次选择并同步后台', (tester) async {
    final controller = AntiAddictionController();
    final store = MemorySettingsStore();
    await open(tester, controller, store);
    tester.widget<Slider>(find.byType(Slider)).onChanged!(10);
    await tester.pump();
    tester.widget<Slider>(find.byType(Slider)).onChanged!(45);
    await tester.pump();
    expect(controller.thresholdMinutes, 30);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsNothing);
    expect(await store.loadThresholdMinutes(), 45);
    expect(controller.thresholdMinutes, 45);
    expect(calls.single.arguments, {'minutes': 45});
  });

  testWidgets('等待后台同步完成再返回，连续返回不会重复保存', (tester) async {
    final completion = Completer<bool>();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) {
          if (call.method == 'isGuardHome') return Future.value(false);
          calls.add(call);
          return completion.future;
        });
    final controller = AntiAddictionController();
    await open(tester, controller, MemorySettingsStore());
    tester.widget<Slider>(find.byType(Slider)).onChanged!(20);
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(tester.widget<Slider>(find.byType(Slider)).onChanged, isNull);
    completion.complete(true);
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsNothing);
    expect(calls.length, 1);
    expect(controller.thresholdMinutes, 20);
  });
}
