import 'package:flutter/material.dart';

import '../services/anti_addiction_controller.dart';
import '../services/guard_channel.dart';
import '../services/settings_store.dart';

/// 设置页：防沉迷开关（默认开启）、观看阈值时间、题库下载地址。
class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.controller,
    required this.settingsStore,
    required this.bankUrl,
    required this.onBankUrlChanged,
  });

  final AntiAddictionController controller;
  final SettingsStore settingsStore;
  final String? bankUrl;
  final ValueChanged<String?> onBankUrlChanged;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late bool _enabled;
  late int _selectedMinutes;
  bool _saving = false;
  bool _home = false;
  bool _homeBusy = true;
  bool _allowPop = false;
  final FocusNode _minutesFocus = FocusNode();
  final TextEditingController _bankUrlController = TextEditingController();

  @override
  void initState() {
    super.initState();
    GuardChannel.isGuardHome.then((value) {
      if (mounted) setState(() { _home = value; _homeBusy = false; });
    });
    _enabled = widget.controller.enabled;
    _selectedMinutes =
        (widget.controller.thresholdMinutes / 5).round().clamp(1, 12) * 5;
    _bankUrlController.text = widget.bankUrl ?? '';
  }

  @override
  void dispose() {
    _minutesFocus.dispose();
    _bankUrlController.dispose();
    super.dispose();
  }

  Future<void> _toggleEnabled(bool value) async {
    setState(() => _enabled = value);
    widget.controller.enabled = value;
    await widget.settingsStore.saveEnabled(value);
    await GuardChannel.syncSettings(enabled: value);
    if (!value) {
      widget.controller.reset();
    }
  }

  Future<void> _saveAndClose() async {
    if (_saving || _allowPop) return;
    setState(() => _saving = true);
    final int minutes = _selectedMinutes;
    try {
      await widget.settingsStore.saveThresholdMinutes(minutes);
      await GuardChannel.syncSettings(minutes: minutes);
      widget.controller.thresholdMinutes = minutes;
      if (!mounted) return;
      setState(() => _allowPop = true);
      // Rebuild PopScope before completing the original back request.
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('保存失败，请再次按返回重试')));
    }
  }

  Future<void> _saveBankUrl() async {
    final String value = _bankUrlController.text.trim();
    widget.onBankUrlChanged(value.isEmpty ? null : value);
    await widget.settingsStore.saveBankUrl(value.isEmpty ? null : value);
    await GuardChannel.syncSettings(
      bankUrl: value.isEmpty ? null : value,
      includeBankUrl: true,
    );
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('题库地址已保存，将重新加载题库')));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<void>(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _saveAndClose();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('设置'),
          leading: BackButton(onPressed: _saveAndClose),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            SwitchListTile(
              title: const Text('防沉迷开关'),
              subtitle: Text(_enabled ? '已开启：达到观看时长后弹题' : '已关闭：不弹题'),
              value: _enabled,
              onChanged: _toggleEnabled,
            ),
            const Divider(),
            ListTile(
              title: const Text('自定义观看时间'),
              subtitle: Text(
                '当前生效：${widget.controller.thresholdMinutes} 分钟。选择后按返回，自动保存最后选中的时间。',
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                children: <Widget>[
                  Text(
                    '已选择：$_selectedMinutes 分钟',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Slider(
                    focusNode: _minutesFocus,
                    value: _selectedMinutes.toDouble(),
                    min: 5,
                    max: 60,
                    divisions: 11,
                    label: '$_selectedMinutes 分钟',
                    semanticFormatterCallback: (value) => '${value.round()} 分钟',
                    onChanged: _saving
                        ? null
                        : (value) => setState(() {
                            _selectedMinutes =
                                (value / 5).round().clamp(1, 12) * 5;
                          }),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: List<Widget>.generate(
                      12,
                      (index) => Text('${(index + 1) * 5}'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text('单位：分钟，每档 5 分钟。媒体播放时累计，暂停、待机和答题时停表。'),
                ],
              ),
            ),
            const Divider(),
            SwitchListTile(
              title: const Text('防沉迷桌面入口'),
              subtitle: const Text('开启后可选择本应用为默认桌面。此型号实测开机仍直接进入小米桌面。'),
              value: _home,
              onChanged: _homeBusy ? null : (value) async {
                setState(() => _homeBusy = true);
                try {
                  final active = await GuardChannel.setGuardHome(value);
                  if (mounted) setState(() => _home = active == true);
                } catch (_) {
                  if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('系统未能切换默认桌面')),
                  );
                } finally {
                  if (mounted) setState(() => _homeBusy = false);
                }
              },
            ),
            ListTile(
              title: const Text('题库下载地址（可选）'),
              subtitle: const Text('填入网络题库 JSON 地址后会自动下载；留空则使用内置四年级题库'),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _bankUrlController,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: 'https://example.com/grade4.json',
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton.tonal(
                onPressed: _saveBankUrl,
                child: const Text('保存并下载题库'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
