import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class OnlineSettingsController extends ChangeNotifier {
  static const String _key = 'fontlab.onlineFallback';

  bool _enabled = false;

  bool get enabled => _enabled;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _enabled = prefs.getBool(_key) ?? false;
    notifyListeners();
  }

  Future<void> setEnabled(bool value) async {
    if (value == _enabled) return;
    _enabled = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, value);
  }
}
