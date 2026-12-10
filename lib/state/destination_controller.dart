import 'package:flutter/foundation.dart';

import '../services/storage_service.dart';

class DestinationController extends ChangeNotifier {
  DestinationController({StorageService? service})
    : _service = service ?? StorageService();

  final StorageService _service;
  String? _path;
  bool _loading = true;

  String? get path => _path;
  bool get loading => _loading;

  Future<void> load() async {
    try {
      _path = await _service.getDestination();
    } catch (_) {
      _path = null;
    }
    _loading = false;
    notifyListeners();
  }

  Future<void> set(String path) async {
    await _service.setDestination(path);
    _path = path;
    notifyListeners();
  }

  Future<void> reset() async {
    _path = await _service.resetDestination();
    notifyListeners();
  }
}
