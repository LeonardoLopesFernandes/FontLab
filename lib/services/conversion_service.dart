import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../data/models/font_file.dart';
import '../data/models/font_format.dart';
import '../engine/conversion/conversion_result.dart';
import '../engine/conversion/font_conversion_engine.dart';
import 'fontconverter_online_service.dart';

class FileConversionOutcome {
  final FontFile file;
  final ConversionStatus status;
  final String message;
  final FontFormat? target;
  final String? outputPath;
  final bool usedOnline;

  const FileConversionOutcome({
    required this.file,
    required this.status,
    required this.message,
    this.target,
    this.outputPath,
    this.usedOnline = false,
  });

  bool get isSuccess => status == ConversionStatus.success;
}

class ConversionService {
  ConversionService({FontConverterOnlineService? online})
    : _online = online ?? FontConverterOnlineService();

  static const FontConversionEngine _engine = FontConversionEngine();
  final FontConverterOnlineService _online;

  Future<FileConversionOutcome> convert({
    required FontFile file,
    required FontFormat target,
    required String destinationDir,
    bool allowOnline = false,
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
      final local = _engine.convert(input, from: source, to: target);

      if (local.isSuccess && local.bytes != null) {
        return await _write(
          file: file,
          target: target,
          destinationDir: destinationDir,
          bytes: local.bytes!,
          message: local.message,
        );
      }

      if (!allowOnline) {
        final hint = _onlineHint(local);
        return FileConversionOutcome(
          file: file,
          status: local.status,
          message: hint == null ? local.message : '${local.message} $hint',
          target: target,
        );
      }

      try {
        final online = await _online.convert(
          bytes: input,
          fileName: file.name,
          target: target,
        );
        return await _write(
          file: file,
          target: target,
          destinationDir: destinationDir,
          bytes: online.bytes,
          message:
              'Convertido online pelo fontconverter.org. A fonte foi enviada '
              'ao serviço online porque a conversão local não foi concluída.',
          usedOnline: true,
        );
      } on OnlineConversionException catch (error) {
        return FileConversionOutcome(
          file: file,
          status: local.status,
          message: '${local.message} Fallback online: ${error.message}',
          target: target,
        );
      }
    } catch (error) {
      return FileConversionOutcome(
        file: file,
        status: ConversionStatus.invalid,
        message: 'Falha ao converter: $error',
        target: target,
      );
    }
  }

  Future<FileConversionOutcome> _write({
    required FontFile file,
    required FontFormat target,
    required String destinationDir,
    required Uint8List bytes,
    required String message,
    bool usedOnline = false,
  }) async {
    final directory = Directory(destinationDir);
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }

    final outputPath = await _uniquePath(
      directory.path,
      _baseName(file.name),
      target.ext,
    );
    await File(outputPath).writeAsBytes(bytes, flush: true);

    return FileConversionOutcome(
      file: file,
      status: ConversionStatus.success,
      message: message,
      target: target,
      outputPath: outputPath,
      usedOnline: usedOnline,
    );
  }

  String? _onlineHint(ConversionResult local) {
    final message = local.message.toLowerCase();
    final couldHelp =
        local.status == ConversionStatus.unsupported ||
        message.contains('woff2') ||
        message.contains('cff2') ||
        message.contains('seac');
    if (!couldHelp) return null;
    return 'Ative "Fallback online" nos Ajustes para tentar pelo '
        'fontconverter.org.';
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
