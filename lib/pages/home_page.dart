import 'dart:async';

import 'package:flutter/material.dart';

import '../services/anti_addiction_controller.dart';
import '../services/guard_channel.dart';
import '../services/settings_store.dart';
import 'settings_page.dart';

/// 守护状态面板（可选前端）。
///
/// 防沉迷功能由原生前台服务在后台独立运行，本页面只用于查看状态、
/// 授予悬浮窗权限与修改设置；关闭此页面或重启电视都不影响守护服务。
class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.controller,
    required this.settingsStore,
    required this.initialBankUrl,
  });

  final AntiAddictionController controller;
  final SettingsStore settingsStore;
  final String? initialBankUrl;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  bool _serviceRunning = false;
  bool _bootAccess = false;
  bool _canDrawOverlays = false;
  int _watchedSeconds = 0;
  String? _bankUrl;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _bankUrl = widget.initialBankUrl;
    _refresh();
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) => _refresh());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final bool running = await GuardChannel.isServiceRunning;
    final bool overlay = await GuardChannel.canDrawOverlays;
    final bool bootAccess = await GuardChannel.hasBootAccess;
    final int seconds = await GuardChannel.watchedSeconds;
    if (!mounted) {
      return;
    }
    setState(() {
      _serviceRunning = running;
      _bootAccess = bootAccess;
      _canDrawOverlays = overlay;
      _watchedSeconds = seconds;
    });
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => SettingsPage(
          controller: widget.controller,
          settingsStore: widget.settingsStore,
          bankUrl: _bankUrl,
          onBankUrlChanged: (String? url) => _bankUrl = url,
        ),
      ),
    );
    if (mounted) {
      setState(() {});
      await _refresh();
    }
  }

  String _format(int seconds) {
    final int m = seconds ~/ 60;
    final int s = seconds % 60;
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final int thresholdSeconds = widget.controller.thresholdMinutes * 60;
    final double progress = thresholdSeconds == 0
        ? 0
        : (_watchedSeconds / thresholdSeconds).clamp(0.0, 1.0);
    return Scaffold(
      appBar: AppBar(
        title: const Text('小米电视防沉迷'),
        actions: <Widget>[
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: '设置',
            onPressed: _openSettings,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          FilledButton.icon(
            onPressed: _openSettings,
            icon: const Icon(Icons.timer_outlined),
            label: Text('设置观看时间（当前 ${widget.controller.thresholdMinutes} 分钟）'),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(
                        _serviceRunning ? Icons.shield : Icons.shield_outlined,
                        color: _serviceRunning ? Colors.green : Colors.grey,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _serviceRunning ? '后台守护服务运行中' : '守护服务未运行',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    widget.controller.enabled
                        ? '防沉迷已开启：每观看 ${widget.controller.thresholdMinutes} 分钟自动弹题'
                        : '防沉迷已关闭：不会弹题（可在设置页重新开启）',
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(value: progress),
                  const SizedBox(height: 8),
                  Text(
                    '本轮播放累计 ${_format(_watchedSeconds)} / '
                    '${widget.controller.thresholdMinutes}:00',
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: <Widget>[
                      Icon(
                        _canDrawOverlays
                            ? Icons.check_circle
                            : Icons.warning_amber,
                        size: 18,
                        color: _canDrawOverlays ? Colors.green : Colors.orange,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _canDrawOverlays
                              ? '悬浮窗权限已授予：可在任意视频 App 上方弹题'
                              : '悬浮窗权限未授予：弹题前需先在电视设置中允许',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    '运行方式',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  const Text('· 检测到媒体播放时累计，暂停后保留进度，继续播放时接着计时。'),
                  const Text('· 到时弹题并请求暂停媒体；答对后请求恢复，需播放器支持媒体键。'),
                  const Text('· 第 n 次弹 n+2 道题，必须全部答对才关闭，之后重新计时。'),
                  Text(_bootAccess
                      ? '· 已允许系统在开机后连接防沉迷服务。'
                      : '· 在“自启动设置”中为“防沉迷服务连接”开启通知使用权，电视即可在开机时连接服务。应用不读取通知内容。'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: <Widget>[
              if (!_canDrawOverlays)
                FilledButton.icon(
                  onPressed: () async {
                    await GuardChannel.openOverlaySettings();
                  },
                  icon: const Icon(Icons.layers),
                  label: const Text('授予悬浮窗权限'),
                ),
              FilledButton.tonalIcon(
                onPressed: () async {
                  await GuardChannel.openAutostartSettings();
                },
                icon: const Icon(Icons.restart_alt),
                label: const Text('自启动设置'),
              ),
              FilledButton.tonalIcon(
                onPressed: () async {
                  await GuardChannel.showTestQuiz();
                },
                icon: const Icon(Icons.quiz),
                label: const Text('立即测试弹题'),
              ),
              if (!_serviceRunning)
                FilledButton.tonalIcon(
                  onPressed: () async {
                    await GuardChannel.startService();
                    await _refresh();
                  },
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('启动守护服务'),
                )
              else
                OutlinedButton.icon(
                  onPressed: () async {
                    await GuardChannel.stopService();
                    await _refresh();
                  },
                  icon: const Icon(Icons.stop),
                  label: const Text('停止守护服务'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
