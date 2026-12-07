import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'alarm_screen.dart';
import 'form.dart';
import 'models.dart';
import 'notifications.dart';
import 'permissions.dart';
import 'state.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.state});

  final AppState state;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late final TabController tabs = TabController(length: 2, vsync: this);
  PermState perm = PermState.unknown;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _firstRun());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    tabs.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final p = await Perms.check();
    if (mounted) setState(() => perm = p);
  }

  /// أول تشغيل: نشرح ونطلب الأذونات (توفير الطاقة، العرض فوق التطبيقات...).
  Future<void> _firstRun() async {
    await _refresh();
    final sp = await SharedPreferences.getInstance();
    if (sp.getBool('wizard_done') ?? false) return;
    if (!mounted) return;
    final go = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        title: const Text('خلّي المنبه يرن بوقته'),
        content: const Text(
          'حتى ما ينسى النظام منبهاتك، راح نطلب منك بالترتيب:\n\n'
          '• إظهار الإشعارات\n'
          '• استثناء التطبيق من توفير الطاقة\n'
          '• العرض فوق التطبيقات الأخرى\n'
          '• المنبهات الدقيقة والشاشة الكاملة\n\n'
          'اضغط «السماح» بكل نافذة تطلع.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('لاحقاً')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('ابدأ')),
        ],
      ),
    );
    await sp.setBool('wizard_done', true);
    if (go == true) {
      await Perms.requestAll();
      await widget.state.reschedule();
      await _refresh();
    }
  }

  Future<void> _test() async {
    await NotificationService.testIn(10);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('راح يرن بعد 10 ثواني. قفّل الشاشة أو افتح تطبيق ثاني وجرّب.'),
    ));
  }

  Future<void> _openSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const PermSheet(),
    );
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.state,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        return Scaffold(
          appBar: AppBar(
            title: const Text('منبّه الدواء'),
            actions: [
              IconButton(
                tooltip: 'تجربة المنبه بعد 10 ثواني',
                icon: const Icon(Icons.alarm_add_outlined),
                onPressed: _test,
              ),
              IconButton(
                tooltip: 'الأذونات',
                icon: Icon(perm.ok ? Icons.verified_user_outlined : Icons.warning_amber_rounded,
                    color: perm.ok ? null : cs.error),
                onPressed: _openSheet,
              ),
            ],
            bottom: TabBar(
              controller: tabs,
              tabs: [
                const Tab(text: 'إضافة منبه'),
                Tab(text: 'منبهاتي (${widget.state.items.length})'),
              ],
            ),
          ),
          body: Column(
            children: [
              if (!perm.ok)
                MaterialBanner(
                  backgroundColor: cs.errorContainer,
                  content: Text('بعض الأذونات ناقصة، وممكن المنبه ما يرن بوقته.',
                      style: TextStyle(color: cs.onErrorContainer)),
                  actions: [TextButton(onPressed: _openSheet, child: const Text('تفعيل'))],
                ),
              Expanded(
                child: TabBarView(
                  controller: tabs,
                  children: [
                    AddTab(state: widget.state, onAdded: () => tabs.animateTo(1)),
                    ListTab(state: widget.state),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class AddTab extends StatefulWidget {
  const AddTab({super.key, required this.state, required this.onAdded});

  final AppState state;
  final VoidCallback onAdded;

  @override
  State<AddTab> createState() => _AddTabState();
}

class _AddTabState extends State<AddTab> {
  int gen = 0;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ReminderForm(
            key: ValueKey(gen),
            initial: widget.state.blank(),
            saveLabel: 'إضافة المنبه',
            onSave: (r) async {
              await widget.state.add(r);
              if (!mounted) return;
              setState(() => gen++);
              widget.onAdded();
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('انضاف المنبه')));
            },
          ),
        ),
      ),
    );
  }
}

class _Next {
  _Next(this.r, this.time, this.when);
  final Reminder r;
  final String time;
  final DateTime when;
}

_Next? _nextDose(List<Reminder> items) {
  final now = DateTime.now();
  _Next? best;
  for (final r in items.where((e) => e.enabled)) {
    for (final t in r.times) {
      final p = t.split(':');
      var c = DateTime(now.year, now.month, now.day, int.parse(p[0]), int.parse(p[1]));
      if (!c.isAfter(now)) c = c.add(const Duration(days: 1));
      if (best == null || c.isBefore(best.when)) best = _Next(r, t, c);
    }
  }
  return best;
}

String _untilText(DateTime when) {
  final mins = when.difference(DateTime.now()).inMinutes;
  final h = mins ~/ 60;
  final m = mins % 60;
  if (h == 0 && m == 0) return 'هسه';
  return 'بعد ${h > 0 ? '$h ساعة' : ''}${h > 0 && m > 0 ? ' و' : ''}${m > 0 ? '$m دقيقة' : ''}';
}

class ListTab extends StatefulWidget {
  const ListTab({super.key, required this.state});

  final AppState state;

  @override
  State<ListTab> createState() => _ListTabState();
}

class _ListTabState extends State<ListTab> {
  String? editing;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> _confirmDelete(Reminder r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('حذف المنبه؟'),
        content: Text('راح ينحذف منبه «${r.name}».'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حذف')),
        ],
      ),
    );
    if (ok == true) await widget.state.remove(r.id);
  }

  void _try(Reminder r) {
    openAlarm(jsonEncode({
      'nid': -1,
      'name': r.name,
      'dose': doseText(r),
      'sound': r.sound,
      'path': r.customPath,
      'pre': false,
    }));
  }

  @override
  Widget build(BuildContext context) {
    final items = [...widget.state.items]..sort((a, b) => a.times.first.compareTo(b.times.first));
    if (items.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text('ما عندك منبهات.\nروح لتبويب «إضافة منبه» وسجّل أول دواء.',
              textAlign: TextAlign.center),
        ),
      );
    }
    final cs = Theme.of(context).colorScheme;
    final nx = _nextDose(widget.state.items);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (nx != null)
          Container(
            padding: const EdgeInsets.all(16),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: cs.primaryContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('الجرعة الجاية', style: TextStyle(color: cs.onPrimaryContainer)),
                Text('${nx.r.name} · ${fmtTime(nx.time)}',
                    style: TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w700, color: cs.onPrimaryContainer)),
                Text(_untilText(nx.when), style: TextStyle(color: cs.onPrimaryContainer)),
              ],
            ),
          ),
        for (final r in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: editing == r.id ? _editCard(r) : _card(r),
          ),
      ],
    );
  }

  Widget _editCard(Reminder r) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ReminderForm(
            key: ValueKey('edit-${r.id}'),
            initial: r,
            saveLabel: 'حفظ التعديلات',
            onCancel: () => setState(() => editing = null),
            onSave: (nr) async {
              await widget.state.update(nr);
              if (mounted) setState(() => editing = null);
            },
          ),
        ),
      );

  Widget _card(Reminder r) {
    final t = Theme.of(context).textTheme;
    final soundName = r.sound == 'custom' ? (r.customName ?? 'ملف صوتي') : soundLabels[r.sound];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(r.name, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                ),
                Switch(value: r.enabled, onChanged: (v) => widget.state.setEnabled(r, v)),
              ],
            ),
            Opacity(
              opacity: r.enabled ? 1 : 0.5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [for (final x in r.times) Chip(label: Text(fmtTime(x)))],
                  ),
                  const SizedBox(height: 8),
                  Text('الجرعة: ${r.amount} ${r.unit}'),
                  Text('الأكل: ${meals[r.meal]}'),
                  Text('الصوت: $soundName'),
                  Text('تنبيه قبل الموعد: ${r.preMinutes == 0 ? 'بدون' : '${r.preMinutes} دقيقة'}'),
                ],
              ),
            ),
            const Divider(height: 24),
            Wrap(
              spacing: 4,
              children: [
                TextButton.icon(
                  onPressed: () => setState(() => editing = r.id),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('تعديل'),
                ),
                TextButton.icon(
                  onPressed: () => _try(r),
                  icon: const Icon(Icons.notifications_active_outlined),
                  label: const Text('جرّب التنبيه'),
                ),
                TextButton.icon(
                  onPressed: () => _confirmDelete(r),
                  style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('حذف'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// قائمة الأذونات مع زر تفعيل لكل واحد.
class PermSheet extends StatefulWidget {
  const PermSheet({super.key});

  @override
  State<PermSheet> createState() => _PermSheetState();
}

class _PermSheetState extends State<PermSheet> {
  PermState p = PermState.unknown;

  @override
  void initState() {
    super.initState();
    _r();
  }

  Future<void> _r() async {
    final s = await Perms.check();
    if (mounted) setState(() => p = s);
  }

  Widget _row(String title, String sub, bool ok, Future<void> Function() act) => ListTile(
        title: Text(title),
        subtitle: Text(sub),
        trailing: ok
            ? const Icon(Icons.check_circle, color: Colors.green)
            : FilledButton(
                onPressed: () async {
                  await act();
                  await _r();
                },
                child: const Text('تفعيل'),
              ),
      );

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text('أذونات المنبه', style: Theme.of(context).textTheme.titleLarge),
            ),
            _row('الإشعارات', 'حتى توصلك تنبيهات الدواء', p.notif, Perms.requestNotif),
            _row('استثناء توفير الطاقة', 'حتى ما يوقف النظام المنبه بالخلفية', p.battery,
                Perms.requestBattery),
            _row('العرض فوق التطبيقات', 'حتى تظهر شاشة المنبه فوق أي تطبيق', p.overlay,
                Perms.requestOverlay),
            _row('المنبهات الدقيقة', 'حتى يرن بالدقيقة بالضبط', p.exact, Perms.requestExact),
            ListTile(
              title: const Text('شاشة المنبه الكاملة'),
              subtitle: const Text('تظهر فوق شاشة القفل (أندرويد 14 وأعلى)'),
              trailing: OutlinedButton(
                onPressed: Perms.requestFullScreen,
                child: const Text('فتح'),
              ),
            ),
            const Divider(),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'بعض الأجهزة (شاومي، أوبو، فيفو، هواوي، سامسونج) تحتاج كمان تفعيل «التشغيل التلقائي» '
                'وتثبيت التطبيق بالمهام الأخيرة من إعدادات الجهاز. هذا ما يكدر التطبيق يسويه بدالك.',
              ),
            ),
            TextButton(onPressed: openAppSettings, child: const Text('فتح إعدادات التطبيق')),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
