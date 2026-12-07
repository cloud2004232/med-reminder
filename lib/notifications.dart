import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'models.dart';
import 'store.dart';

final FlutterLocalNotificationsPlugin plugin = FlutterLocalNotificationsPlugin();

const int _snoozeMinutes = 5;

/// يُنفَّذ بالخلفية لما تضغط زر «بعد 5 دقايق» من الإشعار.
@pragma('vm:entry-point')
void notificationTapBackground(NotificationResponse r) async {
  if (r.actionId == 'snooze') {
    await NotificationService.snooze(r.payload, reinit: true);
  }
}

class NotificationService {
  static const _initSettings =
      InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher'));

  static Future<void> _initTz() async {
    tzdata.initializeTimeZones();
    try {
      final name = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(name));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Asia/Baghdad'));
    }
  }

  static Future<void> init({required void Function(NotificationResponse) onResponse}) async {
    await _initTz();
    await plugin.initialize(
      _initSettings,
      onDidReceiveNotificationResponse: onResponse,
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );
    await _createChannels();
  }

  static String _chId(String sound, bool pre) => pre ? 'dose_pre_v1' : 'dose_${sound}_v1';

  static AndroidNotificationSound? _soundFor(String s) {
    switch (s) {
      case 'soft':
        return RawResourceAndroidNotificationSound('med_soft');
      case 'bell':
        return RawResourceAndroidNotificationSound('med_bell');
      case 'beep':
        return RawResourceAndroidNotificationSound('med_beep');
      default:
        // الملف المخصص يشتغل من شاشة المنبه؛ الإشعار نفسه يستعمل نغمة المنبه الافتراضية للجهاز.
        return UriAndroidNotificationSound('content://settings/system/alarm_alert');
    }
  }

  static Future<void> _createChannels() async {
    final a = plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    if (a == null) return;
    for (final s in ['soft', 'bell', 'beep', 'custom']) {
      await a.createNotificationChannel(AndroidNotificationChannel(
        _chId(s, false),
        'تنبيه الجرعة (${soundLabels[s]})',
        description: 'ينبّهك وقت أخذ الدواء',
        importance: Importance.max,
        playSound: true,
        sound: _soundFor(s),
        enableVibration: true,
        audioAttributesUsage: AudioAttributesUsage.alarm,
      ));
    }
    await a.createNotificationChannel(AndroidNotificationChannel(
      'dose_pre_v1',
      'تذكير قبل الجرعة',
      description: 'تنبيه قبل موعد الدواء بدقائق',
      importance: Importance.high,
      playSound: true,
      enableVibration: true,
    ));
  }

  static NotificationDetails _details(String sound, bool pre, String body) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        _chId(sound, pre),
        pre ? 'تذكير قبل الجرعة' : 'تنبيه الجرعة',
        channelDescription: 'منبّه الدواء',
        importance: pre ? Importance.high : Importance.max,
        priority: pre ? Priority.high : Priority.max,
        category: pre ? AndroidNotificationCategory.reminder : AndroidNotificationCategory.alarm,
        fullScreenIntent: !pre,
        visibility: NotificationVisibility.public,
        audioAttributesUsage: pre ? AudioAttributesUsage.notification : AudioAttributesUsage.alarm,
        // 4 = FLAG_INSISTENT: الصوت يتكرر لين تتفاعل مع الإشعار
        additionalFlags: pre ? null : Int32List.fromList(<int>[4]),
        styleInformation: BigTextStyleInformation(body),
        actions: pre
            ? null
            : <AndroidNotificationAction>[
                AndroidNotificationAction('taken', 'أخذتها', cancelNotification: true),
                AndroidNotificationAction('snooze', 'بعد 5 دقايق', cancelNotification: true),
              ],
      ),
    );
  }

  static String _payload(Reminder r, int nid, {bool pre = false}) => jsonEncode({
        'nid': nid,
        'name': r.name,
        'dose': doseText(r),
        'sound': r.sound,
        'path': r.customPath,
        'pre': pre,
      });

  static tz.TZDateTime _next(int h, int m) {
    final now = tz.TZDateTime.now(tz.local);
    var t = tz.TZDateTime(tz.local, now.year, now.month, now.day, h, m);
    if (!t.isAfter(now)) t = t.add(const Duration(days: 1));
    return t;
  }

  static Future<void> _zs(
    int id,
    String title,
    String body,
    tz.TZDateTime when,
    NotificationDetails d,
    String payload,
    AndroidScheduleMode mode,
    DateTimeComponents? match,
  ) async {
    try {
      await plugin.zonedSchedule(id, title, body, when, d,
          androidScheduleMode: mode, payload: payload, matchDateTimeComponents: match);
    } on PlatformException {
      // لو إذن المنبهات الدقيقة مرفوض: نرجع لجدولة أقل دقة بدل ما نفشل.
      await plugin.zonedSchedule(id, title, body, when, d,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: payload,
          matchDateTimeComponents: match);
    }
  }

  /// يلغي كل شي ويعيد جدولة كل المنبهات المفعّلة (كل يوم بنفس الوقت).
  static Future<void> rescheduleAll(List<Reminder> items) async {
    await plugin.cancelAll();
    for (final r in items.where((e) => e.enabled)) {
      for (var i = 0; i < r.times.length; i++) {
        final hm = r.times[i].split(':');
        final h = int.parse(hm[0]);
        final m = int.parse(hm[1]);

        final nid = r.base * 100 + i;
        await _zs(
          nid,
          'وقت الدواء: ${r.name}',
          doseText(r),
          _next(h, m),
          _details(r.sound, false, doseText(r)),
          _payload(r, nid),
          AndroidScheduleMode.alarmClock,
          DateTimeComponents.time,
        );

        if (r.preMinutes > 0) {
          var total = h * 60 + m - r.preMinutes;
          if (total < 0) total += 1440;
          final pid = r.base * 100 + 50 + i;
          final preBody = 'بعد ${r.preMinutes} دقيقة · ${doseText(r)}';
          await _zs(
            pid,
            'قرب موعد الدواء: ${r.name}',
            preBody,
            _next(total ~/ 60, total % 60),
            _details(r.sound, true, preBody),
            _payload(r, pid, pre: true),
            AndroidScheduleMode.exactAllowWhileIdle,
            DateTimeComponents.time,
          );
        }
      }
    }
  }

  /// بعد ما تفتح شاشة المنبه: نشيل الإشعار (يوقف صوته) ونرجّع جدولة باقي الأيام.
  static Future<void> restoreAfterAlarm() async {
    await rescheduleAll(await Store.load());
  }

  /// تأجيل 5 دقايق. من الخلفية نحتاج نهيّئ المكتبة من جديد (reinit).
  static Future<void> snooze(String? payload, {bool reinit = false}) async {
    if (payload == null) return;
    final j = jsonDecode(payload) as Map<String, dynamic>;
    if (reinit) {
      await _initTz();
      await plugin.initialize(_initSettings);
    }
    final nid = (j['nid'] as num).toInt();
    final sid = 1900000000 + (nid % 100000);
    final dose = j['dose'] as String;
    final p2 = Map<String, dynamic>.from(j)..['nid'] = sid;
    final when = tz.TZDateTime.now(tz.local).add(const Duration(minutes: _snoozeMinutes));
    await _zs(
      sid,
      'وقت الدواء: ${j['name']}',
      dose,
      when,
      _details(j['sound'] as String, false, dose),
      jsonEncode(p2),
      AndroidScheduleMode.alarmClock,
      null,
    );
  }

  /// زر التجربة: منبه كامل بعد [seconds] ثانية.
  static Future<void> testIn(int seconds) async {
    const id = 1950000000;
    const dose = '1 حبة · بعد الأكل';
    final when = tz.TZDateTime.now(tz.local).add(Duration(seconds: seconds));
    final payload = jsonEncode({
      'nid': id,
      'name': 'تجربة المنبه',
      'dose': dose,
      'sound': 'soft',
      'path': null,
      'pre': false,
    });
    await _zs(id, 'وقت الدواء: تجربة المنبه', dose, when, _details('soft', false, dose), payload,
        AndroidScheduleMode.alarmClock, null);
  }
}
