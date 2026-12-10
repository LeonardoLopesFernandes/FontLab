import 'dart:typed_data';

import '../../data/models/font_format.dart';
import '../sfnt/sfnt_font.dart';

enum ConversionStatus { success, unsupported, invalid }

class FontSummary {
  final String outline;
  final int numGlyphs;
  final int unitsPerEm;
  final List<String> tables;

  const FontSummary({
    required this.outline,
    required this.numGlyphs,
    required this.unitsPerEm,
    required this.tables,
  });

  factory FontSummary.fromFont(SfntFont font) {
    final outline = font.isCff
        ? 'CFF'
        : (font.isTrueType ? 'TrueType' : 'Desconhecido');
    return FontSummary(
      outline: outline,
      numGlyphs: font.numGlyphs,
      unitsPerEm: font.unitsPerEm,
      tables: font.tables.keys.toList()..sort(),
    );
  }
}

class ConversionResult {
  final ConversionStatus status;
  final Uint8List? bytes;
  final FontFormat? target;
  final String message;
  final List<String> warnings;
  final FontSummary? source;
  final FontSummary? output;

  const ConversionResult({
    required this.status,
    required this.message,
    this.bytes,
    this.target,
    this.warnings = const [],
    this.source,
    this.output,
  });

  bool get isSuccess => status == ConversionStatus.success;

  factory ConversionResult.success({
    required Uint8List bytes,
    required FontFormat target,
    required FontSummary source,
    required FontSummary output,
    List<String> warnings = const [],
  }) {
    return ConversionResult(
      status: ConversionStatus.success,
      message: 'Conversão concluída.',
      bytes: bytes,
      target: target,
      warnings: warnings,
      source: source,
      output: output,
    );
  }

  factory ConversionResult.unsupported(
    String message, {
    List<String> warnings = const [],
  }) {
    return ConversionResult(
      status: ConversionStatus.unsupported,
      message: message,
      warnings: warnings,
    );
  }

  factory ConversionResult.invalid(
    String message, {
    List<String> warnings = const [],
  }) {
    return ConversionResult(
      status: ConversionStatus.invalid,
      message: message,
      warnings: warnings,
    );
  }
}
