import 'package:flutter/services.dart';

/// 与原生后台守护服务（AntiAddictionService）通信的通道。
///
/// Flutter 页面只是可选的设置/状态面板；服务本身开机自启、无需打开 App。
class GuardChannel {
  const GuardChannel._();

  static const MethodChannel _channel =
      MethodChannel('com.example.xiaomi_tv/guard');

  static Future<bool> get isServiceRunning async =>
      await _invoke<bool>('isRunning') ?? false;

  static Future<bool> get hasBootAccess async =>
      await _invoke<bool>('hasBootAccess') ?? false;

  static Future<int> get watchedSeconds async =>
      await _invoke<int>('watchedSeconds') ?? 0;

  static Future<bool> get canDrawOverlays async =>
      await _invoke<bool>('canDrawOverlays') ?? false;

  static Future<void> startService() async {
    await _invoke<bool>('startService');
  }

  static Future<bool> get isGuardHome async =>
      await _invoke<bool>('isGuardHome') ?? false;

  static Future<bool?> setGuardHome(bool value) =>
      _channel.invokeMethod<bool>('setGuardHome', value);

  static Future<void> stopService() async {
    await _invoke<bool>('stopService');
  }

  static Future<void> openOverlaySettings() async {
    await _invoke<bool>('openOverlaySettings');
  }

  static Future<void> openAutostartSettings() async {
    await _invoke<bool>('openAutostartSettings');
  }

  static Future<void> showTestQuiz() async {
    await _invoke<bool>('showTestQuiz');
  }

  /// 把设置同步到原生自有 preferences，保证开机后 Flutter 引擎未启动时
  /// 守护服务也能读到最新配置。
  static Future<void> syncSettings({
    bool? enabled,
    int? minutes,
    String? bankUrl,
    bool includeBankUrl = false,
  }) async {
    await _invoke<bool>('syncSettings', <String, dynamic>{
      if (enabled != null) 'enabled': enabled,
      if (minutes != null) 'minutes': minutes,
      // 只有保存题库地址时才传该键，避免其他设置项误清空地址。
      if (includeBankUrl) 'bankUrl': bankUrl,
    });
  }

  static Future<T?> _invoke<T>(String method, [Map<String, dynamic>? args]) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on MissingPluginException {
      // 单元测试/非 Android 平台没有原生实现，忽略即可。
      return null;
    } on PlatformException {
      return null;
    }
  }
}
