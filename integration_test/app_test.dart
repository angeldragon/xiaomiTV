import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xiaomi_tv/main.dart';
import 'package:xiaomi_tv/models/question.dart';
import 'package:xiaomi_tv/services/anti_addiction_controller.dart';
import 'package:xiaomi_tv/services/question_bank.dart';
import 'package:xiaomi_tv/services/settings_store.dart';
import 'package:xiaomi_tv/widgets/quiz_overlay.dart';

/// 电视端（真机）集成测试。
///
/// 覆盖验收标准：
/// 1. 设置页开关默认开启，可滑动选择并保存防沉迷时间（持久化生效）。
/// 2. 弹题流程：首次 3 道 → 未全对自动 4 道 → 全对才关闭（使用内置四年级题库）。
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('真实App启动：设置页开关默认开启，可滑动选择并保存观看时间', (WidgetTester tester) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    final SettingsStore store = PrefsSettingsStore(prefs);
    final AntiAddictionController controller = AntiAddictionController(
      enabled: await store.loadEnabled(),
      thresholdMinutes: await store.loadThresholdMinutes(),
    );

    await tester.pumpWidget(
      AntiAddictionApp(controller: controller, settingsStore: store),
    );
    await tester.pumpAndSettle();

    // 首页正常渲染（视频加载失败也不影响页面结构）。
    expect(find.text('小米电视防沉迷'), findsOneWidget);

    // 打开设置页。
    await tester.tap(find.byIcon(Icons.settings));
    await tester.pumpAndSettle();
    expect(find.text('设置'), findsOneWidget);

    // 防沉迷开关默认开启。
    final SwitchListTile switchTile = tester.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, '防沉迷开关'),
    );
    expect(switchTile.value, isTrue);

    // 选择观看时间 5 分钟并保存。
    tester.widget<Slider>(find.byType(Slider)).onChanged!(5);
    await tester.pump();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(controller.thresholdMinutes, 5);
    expect(find.textContaining('每观看 5 分钟自动弹题'), findsOneWidget);

    // 持久化验证：重新读取存储应为 5。
    expect(prefs.getInt('antiAddictionThresholdMinutes'), 5);

    await tester.tap(find.byIcon(Icons.settings));
    await tester.pumpAndSettle();

    // 关闭开关 → 控制器同步关闭。
    await tester.tap(find.widgetWithText(SwitchListTile, '防沉迷开关'));
    await tester.pumpAndSettle();
    expect(controller.enabled, isFalse);
    expect(prefs.getBool('antiAddictionEnabled'), isFalse);

    // 恢复默认，避免影响后续真实使用。
    await tester.tap(find.widgetWithText(SwitchListTile, '防沉迷开关'));
    await tester.pumpAndSettle();
    tester.widget<Slider>(find.byType(Slider)).onChanged!(30);
    await tester.pump();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(prefs.getInt('antiAddictionThresholdMinutes'), 30);
  });

  testWidgets('后台守护服务已运行：状态可查询、配置可同步', (WidgetTester tester) async {
    const MethodChannel channel = MethodChannel('com.example.xiaomi_tv/guard');

    await channel.invokeMethod<bool>('startService');
    await Future<void>.delayed(const Duration(milliseconds: 500));

    expect(await channel.invokeMethod<bool>('isRunning'), isTrue);
    final int seconds = await channel.invokeMethod<int>('watchedSeconds') ?? -1;
    expect(seconds, greaterThanOrEqualTo(0));

    // 设置同步到原生服务（开机后无需 Flutter 引擎也能读取）。
    await channel.invokeMethod<bool>('syncSettings', <String, dynamic>{
      'enabled': true,
      'minutes': 30,
      'bankUrl': '',
    });
    expect(await channel.invokeMethod<bool>('isRunning'), isTrue);
  });

  testWidgets('弹题流程（内置四年级题库）：3道→答错→4道→全对→关闭', (WidgetTester tester) async {
    final AntiAddictionController controller = AntiAddictionController();
    // 使用 App 内置的四年级题库（验证 assets 打包正常）。
    final QuestionBank bank = await QuestionBank.loadBundled();
    expect(bank.length, greaterThanOrEqualTo(10));

    await tester.pumpWidget(
      MaterialApp(
        home: _QuizHarness(controller: controller, bank: bank),
      ),
    );

    await tester.tap(find.text('showQuiz'));
    await tester.pumpAndSettle();

    // 第 1 次：随机 3 道四年级题。
    expect(find.textContaining('答对 3 道题'), findsOneWidget);
    expect(find.textContaining('第 1 次'), findsOneWidget);
    expect(_shownQuestions(tester).length, 3);

    // 第一题答错、其余答对 → 提交不通过。
    await _answerAll(tester, firstWrong: true);
    await _submit(tester);

    // 弹窗未关闭，自动重新生成 4 道题。
    expect(find.textContaining('答对 4 道题'), findsOneWidget);
    expect(find.textContaining('第 2 次'), findsOneWidget);
    expect(_shownQuestions(tester).length, 4);
    expect(find.textContaining('没有全部答对'), findsWidgets);

    // 全部答对 → 弹窗关闭、计时清零。
    await _answerAll(tester);
    await _submit(tester);
    expect(find.byType(QuizOverlay), findsNothing);
    expect(controller.quizActive, isFalse);
    expect(controller.accumulated, Duration.zero);
  });
}

/// 读取当前弹窗展示的完整题目列表。
List<Question> _shownQuestions(WidgetTester tester) {
  final dynamic state = tester.state(find.byType(QuizOverlay));
  return (state.currentQuestions as List<Question>);
}

/// 依次点击每道题的指定选项（通过 RadioListTile 顺序定位，不依赖选项文本）。
Future<void> _answerAll(WidgetTester tester, {bool firstWrong = false}) async {
  final List<Question> questions = _shownQuestions(tester);
  int radioIndex = 0;
  for (int i = 0; i < questions.length; i++) {
    final Question q = questions[i];
    final int chosen = (firstWrong && i == 0)
        ? (q.answerIndex + 1) % q.options.length
        : q.answerIndex;
    final Finder radio = find
        .byType(RadioListTile<int>)
        .at(radioIndex + chosen);
    await tester.ensureVisible(radio);
    await tester.tap(radio);
    await tester.pump();
    radioIndex += q.options.length;
  }
}

Future<void> _submit(WidgetTester tester) async {
  await tester.ensureVisible(find.text('提交答案'));
  await tester.tap(find.text('提交答案'));
  await tester.pumpAndSettle();
}

/// 包装页：点击按钮弹出答题窗口。
class _QuizHarness extends StatelessWidget {
  const _QuizHarness({required this.controller, required this.bank});

  final AntiAddictionController controller;
  final QuestionBank bank;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ElevatedButton(
          onPressed: () async {
            controller.startQuiz();
            await QuizOverlay.show(
              context,
              controller: controller,
              questionBank: bank,
            );
          },
          child: const Text('showQuiz'),
        ),
      ),
    );
  }
}
