import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class StorageService {
  static const String _destinationKey = 'fontlab.destination';

  Future<String> defaultDestination() async {
    final documents = await getApplicationDocumentsDirectory();
    final directory = Directory(
      p.join(documents.path, 'FontLab', 'Converted Fonts'),
    );
    await _ensureDirectory(directory);
    return directory.path;
  }

  Future<String> getDestination() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_destinationKey);
    if (saved == null || saved.trim().isEmpty) {
      return defaultDestination();
    }
    final directory = Directory(saved);
    await _ensureDirectory(directory);
    return saved;
  }

  Future<void> setDestination(String path) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_destinationKey, path);
    await _ensureDirectory(Directory(path));
  }

  Future<String> resetDestination() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_destinationKey);
    return defaultDestination();
  }

  Future<void> _ensureDirectory(Directory directory) async {
    if (await directory.exists()) return;
    try {
      await directory.create(recursive: true);
    } catch (_) {}
  }
}
