import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models/conversion_record.dart';

class LibraryController extends ChangeNotifier {
  static const String _key = 'fontlab.history.v1';

  final List<ConversionRecord> _records = [];

  List<ConversionRecord> get records => List.unmodifiable(_records);
  int get count => _records.length;
  bool get isEmpty => _records.isEmpty;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return;
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      _records
        ..clear()
        ..addAll(
          list.map(
            (item) => ConversionRecord.fromJson(item as Map<String, dynamic>),
          ),
        );
      notifyListeners();
    } catch (_) {}
  }

  Future<void> add(ConversionRecord record) async {
    _records.insert(0, record);
    notifyListeners();
    await _save();
  }

  Future<void> remove(String id) async {
    _records.removeWhere((record) => record.id == id);
    notifyListeners();
    await _save();
  }

  Future<void> clear() async {
    if (_records.isEmpty) return;
    _records.clear();
    notifyListeners();
    await _save();
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode(_records.map((record) => record.toJson()).toList()),
    );
  }
}
