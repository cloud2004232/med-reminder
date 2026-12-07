import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'alarm_screen.dart';
import 'home.dart';
import 'notifications.dart';
import 'state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await NotificationService.init(onResponse: (r) {
    if (r.actionId == 'snooze') {
      NotificationService.snooze(r.payload);
    } else if (r.actionId == null || r.actionId!.isEmpty) {
      openAlarm(r.payload); // ضغطة على الإشعار نفسه
    }
  });

  final state = AppState();
  await state.load();

  // لو التطبيق انفتح من إشعار (مثلاً الشاشة الكاملة فوق القفل)
  final launch = await plugin.getNotificationAppLaunchDetails();
  final launchPayload =
      (launch?.didNotificationLaunchApp ?? false) ? launch!.notificationResponse?.payload : null;

  runApp(App(state: state, launchPayload: launchPayload));
}

class App extends StatefulWidget {
  const App({super.key, required this.state, this.launchPayload});

  final AppState state;
  final String? launchPayload;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  @override
  void initState() {
    super.initState();
    if (widget.launchPayload != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => openAlarm(widget.launchPayload));
    }
  }

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF0E6B5B);
    return MaterialApp(
      navigatorKey: navKey,
      title: 'منبّه الدواء',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: seed),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark),
      ),
      home: HomePage(state: widget.state),
    );
  }
}
