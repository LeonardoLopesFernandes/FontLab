import 'dart:io';

import 'package:path/path.dart' as p;

import '../data/models/font_file.dart';
import '../data/models/font_format.dart';
import '../engine/conversion/conversion_result.dart';
import '../engine/conversion/font_conversion_engine.dart';

class FileConversionOutcome {
  final FontFile file;
  final ConversionStatus status;
  final String message;
  final FontFormat? target;
  final String? outputPath;

  const FileConversionOutcome({
    required this.file,
    required this.status,
    required this.message,
    this.target,
    this.outputPath,
  });

  bool get isSuccess => status == ConversionStatus.success;
}

class ConversionService {
  const ConversionService();

  static const FontConversionEngine _engine = FontConversionEngine();

  Future<FileConversionOutcome> convert({
    required FontFile file,
    required FontFormat target,
    required String destinationDir,
  }) async {
    final source = file.format;
    if (source == null) {
      return FileConversionOutcome(
        file: file,
        status: ConversionStatus.invalid,
        message: 'Formato de origem não reconhecido.',
      );
    }

    try {
      final input = await File(file.path).readAsBytes();
      final result = _engine.convert(input, from: source, to: target);

      if (!result.isSuccess || result.bytes == null) {
        return FileConversionOutcome(
          file: file,
          status: result.status,
          message: result.message,
          target: target,
        );
      }

      final directory = Directory(destinationDir);
      if (!await directory.exists()) {
        await directory.create(recursive: true);
      }

      final outputPath = await _uniquePath(
        directory.path,
        _baseName(file.name),
        target.ext,
      );
      await File(outputPath).writeAsBytes(result.bytes!, flush: true);

      return FileConversionOutcome(
        file: file,
        status: ConversionStatus.success,
        message: result.message,
        target: target,
        outputPath: outputPath,
      );
    } catch (error) {
      return FileConversionOutcome(
        file: file,
        status: ConversionStatus.invalid,
        message: 'Falha ao converter: $error',
        target: target,
      );
    }
  }

  String _baseName(String name) {
    final dot = name.lastIndexOf('.');
    if (dot > 0) return name.substring(0, dot);
    return name.isEmpty ? 'fonte' : name;
  }

  Future<String> _uniquePath(String directory, String base, String ext) async {
    var candidate = p.join(directory, '$base.$ext');
    var counter = 1;
    while (await File(candidate).exists()) {
      candidate = p.join(directory, '$base ($counter).$ext');
      counter++;
    }
    return candidate;
  }
}
