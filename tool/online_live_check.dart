import 'dart:io';
import 'dart:typed_data';

import 'package:fontlab/data/models/font_format.dart';
import 'package:fontlab/services/fontconverter_online_service.dart';

Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    stderr.writeln(
      'Uso: dart tool/online_live_check.dart <fonte> [ttf|otf|woff|woff2]',
    );
    exitCode = 2;
    return;
  }

  final path = args[0];
  final target = FontFormat.fromExtension(args.length > 1 ? args[1] : 'ttf');
  if (target == null) {
    stderr.writeln('Formato de saída inválido.');
    exitCode = 2;
    return;
  }

  final file = File(path);
  if (!await file.exists()) {
    stderr.writeln('Arquivo não encontrado: $path');
    exitCode = 2;
    return;
  }

  final bytes = await file.readAsBytes();
  final service = FontConverterOnlineService();
  final stopwatch = Stopwatch()..start();
  try {
    final result = await service.convert(
      bytes: bytes,
      fileName: file.uri.pathSegments.last,
      target: target,
    );
    final output = File('/tmp/fontlab_online.${target.ext}');
    await output.writeAsBytes(result.bytes, flush: true);
    stdout.writeln(
      'OK ${result.bytes.length} bytes em ${stopwatch.elapsed.inMilliseconds} ms',
    );
    stdout.writeln('arquivo=${result.fileName}');
    stdout.writeln('saida=${output.path}');
    _printSummary(result.bytes);
  } on OnlineConversionException catch (error) {
    stderr.writeln('FALHA: ${error.message}');
    exitCode = 1;
  } finally {
    service.close();
  }
}

void _printSummary(Uint8List bytes) {
  final signature = bytes.length >= 4
      ? (bytes[0] << 24) | (bytes[1] << 16) | (bytes[2] << 8) | bytes[3]
      : 0;
  stdout.writeln('assinatura=0x${signature.toRadixString(16)}');
}
