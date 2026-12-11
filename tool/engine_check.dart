import 'dart:io';
import 'dart:typed_data';

import 'package:fontlab/data/models/font_format.dart';
import 'package:fontlab/engine/binary/byte_ops.dart';
import 'package:fontlab/engine/conversion/conversion_result.dart';
import 'package:fontlab/engine/conversion/font_conversion_engine.dart';
import 'package:fontlab/engine/sfnt/sfnt_font.dart';
import 'package:fontlab/engine/truetype/truetype_outlines.dart';
import 'package:fontlab/engine/woff/woff_codec.dart';

const _magicChecksum = 0xB1B0AFBA;

var _checks = 0;
var _failures = 0;

void _expect(bool condition, String description) {
  _checks++;
  if (condition) {
    stdout.writeln('  ok   $description');
  } else {
    _failures++;
    stdout.writeln('  FAIL $description');
  }
}

bool _sameTable(String tag, Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  if (tag == 'head' && a.length >= 12) {
    for (var i = 0; i < a.length; i++) {
      if (i >= 8 && i < 12) continue;
      if (a[i] != b[i]) return false;
    }
    return true;
  }
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _sameTables(Map<String, Uint8List> a, Map<String, Uint8List> b) {
  if (a.length != b.length) return false;
  for (final tag in a.keys) {
    final other = b[tag];
    if (other == null || !_sameTable(tag, a[tag]!, other)) return false;
  }
  return true;
}

void _checkFont(File file) {
  stdout.writeln('\n== ${file.path} (${file.lengthSync()} bytes) ==');
  final bytes = Uint8List.fromList(file.readAsBytesSync());
  final ext = file.path.split('.').last.toLowerCase();
  final from = FontFormat.fromExtension(ext) ?? FontFormat.ttf;

  final font = SfntFont.parse(bytes);
  final validation = font.validate();
  _expect(
    validation.isValid,
    'fonte válida (${font.numGlyphs} glifos, '
    '${font.unitsPerEm} upem, ${font.isCff ? "CFF" : "TrueType"})',
  );

  final serialized = font.serialize();
  _expect(
    checksum(serialized) == _magicChecksum,
    'checkSumAdjustment correto após serializar',
  );
  final reparsed = SfntFont.parse(serialized);
  _expect(
    _sameTables(font.tables, reparsed.tables),
    'round-trip SFNT preserva as tabelas',
  );

  const woff = WoffCodec();
  final woffBytes = woff.encode(font);
  _expect(
    readUint32(woffBytes, 0) == 0x774F4646,
    'WOFF gerado tem assinatura wOFF',
  );
  final decoded = woff.decode(woffBytes);
  _expect(woffBytes.length < serialized.length, 'WOFF é menor que o SFNT');
  _expect(
    _sameTables(serializedTables(reparsed), decoded.tables),
    'WOFF decode preserva as tabelas',
  );
  _expect(
    checksum(decoded.serialize()) == _magicChecksum,
    'SFNT reconstruído do WOFF tem checksum correto',
  );

  const engine = FontConversionEngine();
  final toWoff = engine.convert(bytes, from: from, to: FontFormat.woff);
  _expect(
    toWoff.status == ConversionStatus.success,
    'engine ${from.label}→WOFF',
  );

  final back = engine.convert(toWoff.bytes!, from: FontFormat.woff, to: from);
  _expect(back.status == ConversionStatus.success, 'engine WOFF→${from.label}');

  final cross = engine.convert(
    bytes,
    from: from,
    to: from == FontFormat.ttf ? FontFormat.otf : FontFormat.ttf,
  );
  if (from == FontFormat.ttf) {
    _expect(
      cross.status == ConversionStatus.success && cross.bytes != null,
      'cross-outline TTF→OTF conclui',
    );
    if (cross.bytes != null) {
      final cffFont = SfntFont.parse(cross.bytes!);
      _expect(
        cffFont.isCff && cffFont.validate().isValid,
        'cross-outline TTF→OTF gera CFF válido',
      );
      _expect(
        cffFont.numGlyphs == font.numGlyphs,
        'cross-outline TTF→OTF preserva a contagem de glifos',
      );
      final backToTtf = engine.convert(
        cross.bytes!,
        from: FontFormat.otf,
        to: FontFormat.ttf,
      );
      _expect(
        backToTtf.status == ConversionStatus.success && backToTtf.bytes != null,
        'cross-outline TTF→OTF→TTF conclui',
      );
      if (backToTtf.bytes != null) {
        final ttfFont = SfntFont.parse(backToTtf.bytes!);
        _expect(
          ttfFont.isTrueType && !ttfFont.isCff && ttfFont.validate().isValid,
          'cross-outline TTF→OTF→TTF gera TrueType válido',
        );
        _expect(
          ttfFont.numGlyphs == font.numGlyphs,
          'cross-outline TTF→OTF→TTF preserva a contagem de glifos',
        );
        try {
          final outlines = TrueTypeOutlines(ttfFont);
          var readable = 0;
          for (var glyph = 0; glyph < ttfFont.numGlyphs; glyph++) {
            outlines.glyph(glyph);
            readable++;
          }
          _expect(
            readable == ttfFont.numGlyphs,
            'cross-outline TTF→OTF→TTF gera glyf/loca legíveis',
          );
        } catch (error) {
          _expect(
            false,
            'cross-outline TTF→OTF→TTF gera glyf/loca legíveis: $error',
          );
        }
      }
    }
  } else {
    _expect(
      cross.status == ConversionStatus.success && cross.bytes != null,
      'cross-outline OTF→TTF conclui',
    );
    if (cross.bytes != null) {
      final ttfFont = SfntFont.parse(cross.bytes!);
      _expect(
        ttfFont.isTrueType && !ttfFont.isCff && ttfFont.validate().isValid,
        'cross-outline OTF→TTF gera TrueType válido',
      );
      _expect(
        ttfFont.numGlyphs == font.numGlyphs,
        'cross-outline OTF→TTF preserva a contagem de glifos',
      );
      _expect(
        readUint32(ttfFont.tables['maxp']!, 0) == 0x00010000,
        'cross-outline OTF→TTF gera maxp versão 1.0',
      );
      try {
        final outlines = TrueTypeOutlines(ttfFont);
        var readable = 0;
        var minX = 0x7FFFFFFF;
        var minY = 0x7FFFFFFF;
        var maxX = -0x80000000;
        var maxY = -0x80000000;
        for (var glyph = 0; glyph < ttfFont.numGlyphs; glyph++) {
          final contours = outlines.glyph(glyph);
          for (final contour in contours) {
            for (final point in contour.points) {
              final x = point.x.round();
              final y = point.y.round();
              if (x < minX) minX = x;
              if (y < minY) minY = y;
              if (x > maxX) maxX = x;
              if (y > maxY) maxY = y;
            }
          }
          readable++;
        }
        _expect(
          readable == ttfFont.numGlyphs,
          'cross-outline OTF→TTF gera glyf/loca legíveis',
        );
        final head = ttfFont.tables['head']!;
        _expect(
          readUint16(head, 36) == (minX & 0xFFFF) &&
              readUint16(head, 38) == (minY & 0xFFFF) &&
              readUint16(head, 40) == (maxX & 0xFFFF) &&
              readUint16(head, 42) == (maxY & 0xFFFF),
          'cross-outline OTF→TTF atualiza o bbox do head',
        );
      } catch (error) {
        _expect(false, 'cross-outline OTF→TTF gera glyf/loca legíveis: $error');
      }
      final roundTrip = engine.convert(
        cross.bytes!,
        from: FontFormat.ttf,
        to: FontFormat.otf,
      );
      _expect(
        roundTrip.status == ConversionStatus.success,
        'cross-outline OTF→TTF→OTF conclui',
      );
    }
  }
}

Map<String, Uint8List> serializedTables(SfntFont font) =>
    SfntFont.parse(font.serialize()).tables;

void main(List<String> args) {
  final paths = args.isNotEmpty
      ? args
      : [
          '/opencode-home/1.18.31/.pub-cache/hosted/pub.dev/cupertino_icons-1.0.9/assets/CupertinoIcons.ttf',
          '/opencode-home/1.18.31/.pub-cache/hosted/pub.dev/shared_preferences-2.5.6/extension/devtools/build/assets/packages/devtools_app_shared/fonts/Roboto/Roboto-Regular.ttf',
          '/opencode-home/1.18.31/.pub-cache/hosted/pub.dev/shared_preferences-2.5.6/extension/devtools/build/assets/fonts/MaterialIcons-Regular.otf',
        ];

  for (final path in paths) {
    final file = File(path);
    if (!file.existsSync()) {
      stdout.writeln('Ignorando (não existe): $path');
      continue;
    }
    try {
      _checkFont(file);
    } catch (error, stack) {
      _failures++;
      stdout.writeln('  ERRO: $error');
      stdout.writeln(stack);
    }
  }

  if (_checks == 0) {
    stderr.writeln('Nenhuma fonte de teste encontrada.');
    exit(1);
  }

  stdout.writeln('\n== Resultado: $_checks checagens, $_failures falha(s) ==');
  exit(_failures == 0 ? 0 : 1);
}
