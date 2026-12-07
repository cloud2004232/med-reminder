import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'models.dart';

const _countLabels = ['مرة وحدة', 'مرتين', '3 مرات', '4 مرات', '5 مرات', '6 مرات'];

/// نموذج واحد يُستعمل للإضافة وللتعديل داخل بطاقة المنبه.
class ReminderForm extends StatefulWidget {
  const ReminderForm({
    super.key,
    required this.initial,
    required this.saveLabel,
    required this.onSave,
    this.onCancel,
  });

  final Reminder initial;
  final String saveLabel;
  final Future<void> Function(Reminder) onSave;
  final VoidCallback? onCancel;

  @override
  State<ReminderForm> createState() => _ReminderFormState();
}

class _ReminderFormState extends State<ReminderForm> {
  late Reminder r;
  late final TextEditingController name;
  late final TextEditingController amount;
  final AudioPlayer player = AudioPlayer();
  bool touched = false;
  bool busy = false;
  String? err;

  @override
  void initState() {
    super.initState();
    r = widget.initial.copy();
    touched = r.id.isNotEmpty;
    name = TextEditingController(text: r.name);
    amount = TextEditingController(text: r.amount);
  }

  @override
  void dispose() {
    name.dispose();
    amount.dispose();
    player.dispose();
    super.dispose();
  }

  void setCount(int n) {
    setState(() {
      if (!touched) {
        r.times = defaultTimes(n);
      } else {
        final d = defaultTimes(n);
        while (r.times.length < n) {
          r.times.add(d[r.times.length]);
        }
        if (r.times.length > n) r.times = r.times.sublist(0, n);
      }
    });
  }

  Future<void> pickTime(int i) async {
    final p = r.times[i].split(':');
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1])),
    );
    if (t != null) {
      setState(() {
        touched = true;
        r.times[i] = '${two(t.hour)}:${two(t.minute)}';
      });
    }
  }

  Future<void> pickFile() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.audio);
    final f = res?.files.single;
    if (f == null || f.path == null) return;
    // ننسخ الملف لمكان خاص بالتطبيق حتى ما يضيع لو انحذف من المكان الأصلي.
    final dir = await getApplicationSupportDirectory();
    final dest = File('${dir.path}/sound_${DateTime.now().millisecondsSinceEpoch}_${f.name}');
    await File(f.path!).copy(dest.path);
    setState(() {
      r.customPath = dest.path;
      r.customName = f.name;
      err = null;
    });
  }

  Future<void> preview() async {
    await player.stop();
    if (r.sound == 'custom') {
      if (r.customPath == null) {
        setState(() => err = 'اختر الملف الصوتي أول.');
        return;
      }
      await player.play(DeviceFileSource(r.customPath!));
    } else {
      await player.play(AssetSource('sounds/med_${r.sound}.wav'));
    }
  }

  Future<void> save() async {
    final n = name.text.trim();
    final a = double.tryParse(amount.text.trim().replaceAll(',', '.'));
    String? e;
    if (n.isEmpty) {
      e = 'اكتب اسم الدواء.';
    } else if (a == null || a <= 0) {
      e = 'اكتب كمية الجرعة، مثلاً 1 أو 5.';
    } else if (r.times.toSet().length != r.times.length) {
      e = 'صار عندك وقتين متشابهين. غيّر أحدهم.';
    } else if (r.sound == 'custom' && r.customPath == null) {
      e = 'اختر الملف الصوتي، أو اختر نغمة جاهزة.';
    }
    if (e != null) {
      setState(() => err = e);
      return;
    }
    await player.stop();
    r.name = n;
    r.amount = amount.text.trim().replaceAll(',', '.');
    r.times = [...r.times]..sort();
    setState(() {
      err = null;
      busy = true;
    });
    try {
      await widget.onSave(r);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const border = OutlineInputBorder();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.initial.id.isEmpty ? 'منبه جديد' : 'تعديل المنبه',
            style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 16),
        TextField(
          controller: name,
          maxLength: 60,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'اسم الدواء',
            hintText: 'مثال: مضاد حيوي، شراب سعال، فيتامين',
            border: border,
          ),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<int>(
          value: r.times.length,
          decoration: const InputDecoration(labelText: 'كم مرة باليوم؟', border: border),
          items: [
            for (var i = 1; i <= 6; i++) DropdownMenuItem(value: i, child: Text(_countLabels[i - 1])),
          ],
          onChanged: (v) {
            if (v != null) setCount(v);
          },
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < r.times.length; i++)
              OutlinedButton.icon(
                onPressed: () => pickTime(i),
                icon: const Icon(Icons.schedule),
                label: Text('الجرعة ${i + 1}: ${fmtTime(r.times[i])}'),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 2,
              child: TextField(
                controller: amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'الكمية', border: border),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 3,
              child: DropdownButtonFormField<String>(
                value: r.unit,
                decoration: const InputDecoration(labelText: 'الوحدة', border: border),
                items: [for (final u in units) DropdownMenuItem(value: u, child: Text(u))],
                onChanged: (v) {
                  if (v != null) setState(() => r.unit = v);
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text('وقت الجرعة بالنسبة للأكل', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final e in meals.entries)
              ChoiceChip(
                label: Text(e.value),
                selected: r.meal == e.key,
                onSelected: (_) => setState(() => r.meal = e.key),
              ),
          ],
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<int>(
          value: r.preMinutes,
          decoration: const InputDecoration(labelText: 'تنبيه قبل الموعد', border: border),
          items: [
            for (final m in preOptions)
              DropdownMenuItem(value: m, child: Text(m == 0 ? 'بدون' : 'قبل $m دقيقة')),
          ],
          onChanged: (v) {
            if (v != null) setState(() => r.preMinutes = v);
          },
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                value: r.sound,
                decoration: const InputDecoration(labelText: 'صوت المنبه', border: border),
                items: [
                  for (final e in soundLabels.entries)
                    DropdownMenuItem(value: e.key, child: Text(e.value)),
                ],
                onChanged: (v) {
                  if (v != null) {
                    player.stop();
                    setState(() => r.sound = v);
                  }
                },
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: 'جرّب الصوت',
              onPressed: preview,
              icon: const Icon(Icons.play_arrow_rounded),
            ),
          ],
        ),
        if (r.sound == 'custom') ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: pickFile,
            icon: const Icon(Icons.audio_file_outlined),
            label: Text(r.customName == null ? 'اختر ملف صوتي' : 'الملف: ${r.customName}'),
          ),
        ],
        if (err != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cs.errorContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(err!, style: TextStyle(color: cs.onErrorContainer)),
          ),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              flex: 2,
              child: FilledButton(
                onPressed: busy ? null : save,
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                child: Text(widget.saveLabel),
              ),
            ),
            if (widget.onCancel != null) ...[
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: busy ? null : widget.onCancel,
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                  child: const Text('إلغاء'),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
