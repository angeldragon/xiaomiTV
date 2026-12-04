import 'package:shared_preferences/shared_preferences.dart';

/// 设置项存储抽象，便于测试时替换为内存实现。
abstract class SettingsStore {
  Future<bool> loadEnabled();
  Future<int> loadThresholdMinutes();
  Future<String?> loadBankUrl();
  Future<void> saveEnabled(bool value);
  Future<void> saveThresholdMinutes(int value);
  Future<void> saveBankUrl(String? value);
}

/// 基于 SharedPreferences 的持久化实现（实际运行使用）。
class PrefsSettingsStore implements SettingsStore {
  PrefsSettingsStore(this._prefs);

  final SharedPreferences _prefs;

  static const String _keyEnabled = 'antiAddictionEnabled';
  static const String _keyThresholdMinutes = 'antiAddictionThresholdMinutes';
  static const String _keyBankUrl = 'questionBankUrl';

  /// 防沉迷开关默认开启。
  @override
  Future<bool> loadEnabled() async => _prefs.getBool(_keyEnabled) ?? true;

  /// 观看阈值默认 30 分钟。
  @override
  Future<int> loadThresholdMinutes() async =>
      _prefs.getInt(_keyThresholdMinutes) ?? 30;

  @override
  Future<String?> loadBankUrl() async => _prefs.getString(_keyBankUrl);

  @override
  Future<void> saveEnabled(bool value) => _prefs.setBool(_keyEnabled, value);

  @override
  Future<void> saveThresholdMinutes(int value) =>
      _prefs.setInt(_keyThresholdMinutes, value);

  @override
  Future<void> saveBankUrl(String? value) async {
    if (value == null || value.isEmpty) {
      await _prefs.remove(_keyBankUrl);
    } else {
      await _prefs.setString(_keyBankUrl, value);
    }
  }
}

/// 内存实现（单元测试使用）。
class MemorySettingsStore implements SettingsStore {
  bool _enabled = true;
  int _thresholdMinutes = 30;
  String? _bankUrl;

  @override
  Future<bool> loadEnabled() async => _enabled;

  @override
  Future<int> loadThresholdMinutes() async => _thresholdMinutes;

  @override
  Future<String?> loadBankUrl() async => _bankUrl;

  @override
  Future<void> saveEnabled(bool value) async => _enabled = value;

  @override
  Future<void> saveThresholdMinutes(int value) async =>
      _thresholdMinutes = value;

  @override
  Future<void> saveBankUrl(String? value) async => _bankUrl = value;
}
