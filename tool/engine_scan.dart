import 'dart:io';

import 'package:fontlab/data/models/font_format.dart';
import 'package:fontlab/engine/conversion/font_conversion_engine.dart';

void main(List<String> args) {
  final roots = args.isEmpty
      ? ['/opencode-home', '/storage/internal_new/project/.opt/flutter']
      : args;
  const engine = FontConversionEngine();

  var total = 0;
  var ok = 0;
  var fail = 0;

  for (final root in roots) {
    final dir = Directory(root);
    if (!dir.existsSync()) continue;
    for (final entity in dir.listSync(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final lower = entity.path.toLowerCase();
      final isTtf = lower.endsWith('.ttf');
      final isOtf = lower.endsWith('.otf');
      if (!isTtf && !isOtf) continue;
      total++;
      final bytes = entity.readAsBytesSync();
      final from = isOtf ? FontFormat.otf : FontFormat.ttf;
      try {
        final result =
            engine.convert(bytes, from: from, to: FontFormat.woff);
        if (result.isSuccess) {
          ok++;
        } else {
          fail++;
          stdout.writeln(
            'FALHA ${entity.path}\n   ${result.status.name}: ${result.message}',
          );
        }
      } catch (error) {
        fail++;
        stdout.writeln('ERRO ${entity.path}\n   $error');
      }
    }
  }

  stdout.writeln('\nTotal=$total ok=$ok falha=$fail');
}
