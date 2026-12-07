import 'dart:convert';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';

import 'notifications.dart';

final GlobalKey<NavigatorState> navKey = GlobalKey<NavigatorState>();

/// يفتح شاشة المنبه من حمولة (payload) الإشعار.
void openAlarm(String? payload) {
  if (payload == null || AlarmScreen.isOpen) return;
  try {
    final j = jsonDecode(payload) as Map<String, dynamic>;
    if (j['pre'] == true) return; // التنبيه المسبق ما يفتح شاشة
    navKey.currentState?.push(MaterialPageRoute<void>(builder: (_) => AlarmScreen(data: j)));
  } catch (_) {}
}

class AlarmScreen extends StatefulWidget {
  const AlarmScreen({super.key, required this.data});

  final Map<String, dynamic> data;
  static bool isOpen = false;

  @override
  State<AlarmScreen> createState() => _AlarmScreenState();
}

class _AlarmScreenState extends State<AlarmScreen> {
  final AudioPlayer player = AudioPlayer();

  @override
  void initState() {
    super.initState();
    AlarmScreen.isOpen = true;
    _start();
  }

  Future<void> _start() async {
    final nid = (widget.data['nid'] as num?)?.toInt() ?? -1;
    try {
      if (nid >= 0) {
        // نوقف صوت الإشعار نفسه حتى ما يتكرر مع صوت الشاشة، ونرجّع جدولة باقي الأيام.
        await plugin.cancel(nid);
        await NotificationService.restoreAfterAlarm();
      }
      await player.setAudioContext(AudioContext(
        android: AudioContextAndroid(
          usageType: AndroidUsageType.alarm,
          contentType: AndroidContentType.sonification,
          audioFocus: AndroidAudioFocus.gain,
        ),
      ));
      await player.setReleaseMode(ReleaseMode.loop);
      final sound = (widget.data['sound'] as String?) ?? 'soft';
      final path = widget.data['path'] as String?;
      if (sound == 'custom' && path != null && File(path).existsSync()) {
        await player.play(DeviceFileSource(path));
      } else {
        await player.play(AssetSource('sounds/med_${sound == 'custom' ? 'soft' : sound}.wav'));
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    AlarmScreen.isOpen = false;
    player.dispose();
    super.dispose();
  }

  Future<void> _done() async {
    await player.stop();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _snooze() async {
    await player.stop();
    await NotificationService.snooze(jsonEncode(widget.data));
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final d = widget.data;
    return Scaffold(
      backgroundColor: cs.primary,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              Icon(Icons.medication_rounded, size: 96, color: cs.onPrimary),
              const SizedBox(height: 16),
              Text('وقت الدواء',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 22, color: cs.onPrimary.withValues(alpha: 0.85))),
              const SizedBox(height: 8),
              Text('${d['name'] ?? ''}',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: cs.onPrimary)),
              const SizedBox(height: 8),
              Text('${d['dose'] ?? ''}',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 20, color: cs.onPrimary)),
              const Spacer(),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: cs.onPrimary,
                  foregroundColor: cs.primary,
                  minimumSize: const Size.fromHeight(60),
                ),
                onPressed: _done,
                child: const Text('أخذتها', style: TextStyle(fontSize: 20)),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: cs.onPrimary,
                  side: BorderSide(color: cs.onPrimary),
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: _snooze,
                child: const Text('ذكّرني بعد 5 دقايق'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
