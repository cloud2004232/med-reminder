import 'dart:convert';

const Map<String, String> meals = {
  'before': 'قبل الأكل',
  'after': 'بعد الأكل',
  'with': 'مع الأكل أو بدون شرط',
};

const List<String> units = ['حبة', 'كبسولة', 'مل', 'قطرة', 'ملعقة صغيرة', 'ملعقة كبيرة'];

const Map<String, String> soundLabels = {
  'soft': 'نغمة هادئة',
  'bell': 'جرس',
  'beep': 'منبّه قوي',
  'custom': 'ملف صوتي من جهازي',
};

const List<int> preOptions = [0, 5, 10, 15, 30];

class Reminder {
  Reminder({
    required this.id,
    required this.base,
    required this.name,
    required this.times,
    required this.amount,
    required this.unit,
    required this.meal,
    required this.sound,
    this.customPath,
    this.customName,
    this.enabled = true,
    this.preMinutes = 10,
  });

  String id;
  int base; // رقم فريد يُبنى منه رقم كل إشعار
  String name;
  List<String> times; // 'HH:mm'
  String amount;
  String unit;
  String meal; // before | after | with
  String sound; // soft | bell | beep | custom
  String? customPath;
  String? customName;
  bool enabled;
  int preMinutes; // 0 = بدون تنبيه مسبق

  Map<String, dynamic> toJson() => {
        'id': id,
        'base': base,
        'name': name,
        'times': times,
        'amount': amount,
        'unit': unit,
        'meal': meal,
        'sound': sound,
        'customPath': customPath,
        'customName': customName,
        'enabled': enabled,
        'preMinutes': preMinutes,
      };

  factory Reminder.fromJson(Map<String, dynamic> j) => Reminder(
        id: j['id'] as String,
        base: j['base'] as int,
        name: j['name'] as String,
        times: List<String>.from(j['times'] as List),
        amount: j['amount'] as String,
        unit: j['unit'] as String,
        meal: j['meal'] as String,
        sound: j['sound'] as String,
        customPath: j['customPath'] as String?,
        customName: j['customName'] as String?,
        enabled: (j['enabled'] as bool?) ?? true,
        preMinutes: (j['preMinutes'] as int?) ?? 10,
      );

  Reminder copy() =>
      Reminder.fromJson(jsonDecode(jsonEncode(toJson())) as Map<String, dynamic>);
}

String two(int n) => n.toString().padLeft(2, '0');

String fmtTime(String t) {
  final p = t.split(':');
  final h = int.parse(p[0]);
  final m = int.parse(p[1]);
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:${two(m)} ${h >= 12 ? 'م' : 'ص'}';
}

List<String> defaultTimes(int n) {
  if (n <= 1) return ['08:00'];
  final step = 720 / (n - 1);
  return List<String>.generate(n, (i) {
    final m = ((480 + step * i) / 15).round() * 15;
    return '${two(m ~/ 60)}:${two(m % 60)}';
  });
}

String doseText(Reminder r) => '${r.amount} ${r.unit} · ${meals[r.meal]}';
