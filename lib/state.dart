import 'package:flutter/foundation.dart';

import 'models.dart';
import 'notifications.dart';
import 'store.dart';

class AppState extends ChangeNotifier {
  List<Reminder> items = [];

  Reminder blank() => Reminder(
        id: '',
        base: 0,
        name: '',
        times: defaultTimes(1),
        amount: '1',
        unit: units.first,
        meal: 'after',
        sound: 'soft',
      );

  Future<void> load() async {
    items = await Store.load();
    notifyListeners();
  }

  Future<void> reschedule() => NotificationService.rescheduleAll(items);

  Future<void> _commit() async {
    await Store.save(items);
    await NotificationService.rescheduleAll(items);
    notifyListeners();
  }

  Future<void> add(Reminder r) async {
    r.id = DateTime.now().microsecondsSinceEpoch.toString();
    r.base = await Store.nextBase();
    items.add(r);
    await _commit();
  }

  Future<void> update(Reminder r) async {
    final i = items.indexWhere((e) => e.id == r.id);
    if (i >= 0) items[i] = r;
    await _commit();
  }

  Future<void> remove(String id) async {
    items.removeWhere((e) => e.id == id);
    await _commit();
  }

  Future<void> setEnabled(Reminder r, bool v) async {
    r.enabled = v;
    await _commit();
  }
}
