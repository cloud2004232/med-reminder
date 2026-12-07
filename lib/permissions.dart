import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';

import 'notifications.dart';

class PermState {
  const PermState({
    required this.notif,
    required this.battery,
    required this.overlay,
    required this.exact,
  });

  final bool notif;
  final bool battery;
  final bool overlay;
  final bool exact;

  bool get ok => notif && battery && overlay && exact;

  static const PermState unknown =
      PermState(notif: true, battery: true, overlay: true, exact: true);
}

class Perms {
  static Future<PermState> check() async => PermState(
        notif: await Permission.notification.isGranted,
        battery: await Permission.ignoreBatteryOptimizations.isGranted,
        overlay: await Permission.systemAlertWindow.isGranted,
        exact: await Permission.scheduleExactAlarm.isGranted,
      );

  static Future<void> requestNotif() async {
    await Permission.notification.request();
  }

  /// يفتح نافذة النظام: «السماح للتطبيق بالعمل دائماً بالخلفية؟»
  static Future<void> requestBattery() async {
    await Permission.ignoreBatteryOptimizations.request();
  }

  /// يفتح صفحة «العرض فوق التطبيقات الأخرى» بإعدادات الجهاز.
  static Future<void> requestOverlay() async {
    await Permission.systemAlertWindow.request();
  }

  static Future<void> requestExact() async {
    await Permission.scheduleExactAlarm.request();
  }

  /// أندرويد 14+ يقدر يسحب إذن الشاشة الكاملة؛ نفتح صفحته لو تحتاج.
  static Future<void> requestFullScreen() async {
    final a = plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    try {
      await a?.requestFullScreenIntentPermission();
    } catch (_) {}
  }

  /// يطلب كل الأذونات بالترتيب، ويتخطى اللي ممنوحة.
  static Future<void> requestAll() async {
    if (!await Permission.notification.isGranted) await requestNotif();
    if (!await Permission.ignoreBatteryOptimizations.isGranted) await requestBattery();
    if (!await Permission.systemAlertWindow.isGranted) await requestOverlay();
    if (!await Permission.scheduleExactAlarm.isGranted) await requestExact();
    await requestFullScreen();
  }
}
