import 'dart:io';

import 'package:flutter/foundation.dart';

import '../data/models/conversion_record.dart';
import '../data/models/font_file.dart';
import '../data/models/font_format.dart';
import '../services/conversion_service.dart';
import 'library_controller.dart';

class ConversionController extends ChangeNotifier {
  ConversionController({ConversionService? service})
    : _service = service ?? ConversionService();

  final ConversionService _service;

  FontFormat _target = FontFormat.woff;
  bool _converting = false;
  double _progress = 0;
  List<FileConversionOutcome> _outcomes = [];
  String? _summary;
  String? _currentFile;
  int _completed = 0;
  int _total = 0;

  FontFormat get target => _target;
  bool get converting => _converting;
  double get progress => _progress;
  List<FileConversionOutcome> get outcomes => List.unmodifiable(_outcomes);
  String? get summary => _summary;
  String? get currentFile => _currentFile;
  int get completed => _completed;
  int get total => _total;

  void setTarget(FontFormat format) {
    if (format == _target) return;
    _target = format;
    notifyListeners();
  }

  Future<void> convertAll({
    required List<FontFile> files,
    required String destinationDir,
    required LibraryController library,
    bool allowOnline = false,
    Future<bool> Function()? requestOnlineConsent,
  }) async {
    if (_converting) return;

    final inputs = files
        .where((file) => file.format != null && !file.isInvalid)
        .toList();
    if (inputs.isEmpty) return;

    _converting = true;
    _progress = 0;
    _outcomes = [];
    _summary = null;
    _currentFile = null;
    _completed = 0;
    _total = inputs.length;
    notifyListeners();

    var onlineAllowed = allowOnline;
    var onlineAsked = allowOnline;

    for (var i = 0; i < inputs.length; i++) {
      final file = inputs[i];
      _currentFile = file.name;
      notifyListeners();
      var outcome = await _service.convert(
        file: file,
        target: _target,
        destinationDir: destinationDir,
        allowOnline: onlineAllowed,
      );

      if (!outcome.isSuccess &&
          !onlineAllowed &&
          !onlineAsked &&
          requestOnlineConsent != null) {
        onlineAsked = true;
        final accepted = await requestOnlineConsent();
        if (accepted) {
          onlineAllowed = true;
          outcome = await _service.convert(
            file: file,
            target: _target,
            destinationDir: destinationDir,
            allowOnline: true,
          );
        }
      }

      _outcomes = [..._outcomes, outcome];

      if (outcome.isSuccess && outcome.outputPath != null) {
        var size = file.sizeBytes;
        try {
          size = await File(outcome.outputPath!).length();
        } catch (_) {}
        await library.add(
          ConversionRecord(
            id: 'conv_${DateTime.now().microsecondsSinceEpoch}_$i',
            sourceName: file.name,
            sourceFormat: file.format!,
            targetFormat: _target,
            createdAt: DateTime.now(),
            sizeBytes: size,
            outputPath: outcome.outputPath!,
          ),
        );
      }

      _completed = i + 1;
      _progress = (i + 1) / inputs.length;
      notifyListeners();
    }

    final success = _outcomes.where((outcome) => outcome.isSuccess).length;
    final failed = _outcomes.length - success;
    _summary = failed == 0
        ? '$success arquivo(s) convertido(s).'
        : '$success convertido(s), $failed não convertido(s).';
    _currentFile = null;
    _converting = false;
    notifyListeners();
  }

  void clearOutcomes() {
    if (_outcomes.isEmpty) return;
    _outcomes = [];
    _summary = null;
    notifyListeners();
  }
}
