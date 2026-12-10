import 'package:flutter/foundation.dart';

import '../data/models/font_file.dart';
import '../services/font_file_service.dart';

class ConverterController extends ChangeNotifier {
  ConverterController({FontFileService? service})
    : _service = service ?? FontFileService();

  final FontFileService _service;
  final List<FontFile> _files = [];
  bool _picking = false;
  String? _error;

  List<FontFile> get files => List.unmodifiable(_files);
  bool get picking => _picking;
  String? get error => _error;
  int get count => _files.length;
  bool get isEmpty => _files.isEmpty;

  Future<void> pick() async {
    if (_picking) return;
    _picking = true;
    _error = null;
    notifyListeners();
    try {
      final picked = await _service.pickFonts();
      for (final file in picked) {
        if (!_files.any((existing) => existing.path == file.path)) {
          _files.add(file);
        }
      }
    } catch (_) {
      _error = 'Não foi possível selecionar os arquivos.';
    } finally {
      _picking = false;
      notifyListeners();
    }
  }

  void remove(String path) {
    _files.removeWhere((file) => file.path == path);
    notifyListeners();
  }

  void clear() {
    if (_files.isEmpty) return;
    _files.clear();
    notifyListeners();
  }
}
