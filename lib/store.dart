import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

class Store {
  static const _kItems = 'reminders_v1';
  static const _kBase = 'next_base';

  static Future<List<Reminder>> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_kItems);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => Reminder.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> save(List<Reminder> items) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kItems, jsonEncode(items.map((e) => e.toJson()).toList()));
  }

  static Future<int> nextBase() async {
    final p = await SharedPreferences.getInstance();
    final n = (p.getInt(_kBase) ?? 0) + 1;
    await p.setInt(_kBase, n);
    return n;
  }
}
