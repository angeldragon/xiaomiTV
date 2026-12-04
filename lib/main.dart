import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'pages/home_page.dart';
import 'services/anti_addiction_controller.dart';
import 'services/guard_channel.dart';
import 'services/settings_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  final SettingsStore settingsStore = PrefsSettingsStore(prefs);
  final bool enabled = await settingsStore.loadEnabled();
  final int thresholdMinutes = await settingsStore.loadThresholdMinutes();
  final String? bankUrl = await settingsStore.loadBankUrl();

  // 同步到原生守护服务（开机后服务独立运行，不依赖 Flutter 引擎）。
  await GuardChannel.syncSettings(
    enabled: enabled,
    minutes: thresholdMinutes,
    bankUrl: bankUrl,
    includeBankUrl: true,
  );

  runApp(AntiAddictionApp(
    controller: AntiAddictionController(
      enabled: enabled,
      thresholdMinutes: thresholdMinutes,
    ),
    settingsStore: settingsStore,
    bankUrl: bankUrl,
  ));
}

class AntiAddictionApp extends StatelessWidget {
  const AntiAddictionApp({
    super.key,
    required this.controller,
    required this.settingsStore,
    this.bankUrl,
  });

  final AntiAddictionController controller;
  final SettingsStore settingsStore;
  final String? bankUrl;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '小米电视防沉迷',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.orange),
        useMaterial3: true,
      ),
      home: HomePage(
        controller: controller,
        settingsStore: settingsStore,
        initialBankUrl: bankUrl,
      ),
    );
  }
}
