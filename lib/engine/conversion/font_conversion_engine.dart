import 'dart:typed_data';

import '../../data/models/font_format.dart';
import '../binary/engine_binary_exception.dart';
import '../sfnt/sfnt_font.dart';
import '../woff/woff_codec.dart';
import 'conversion_result.dart';

class FontConversionEngine {
  const FontConversionEngine();

  static const WoffCodec _woff = WoffCodec();

  ConversionResult convert(
    Uint8List input, {
    required FontFormat from,
    required FontFormat to,
  }) {
    final warnings = <String>[];

    if (input.isEmpty) {
      return ConversionResult.invalid('Arquivo vazio.');
    }
    if (from == FontFormat.woff2 || to == FontFormat.woff2) {
      return ConversionResult.unsupported(
        'WOFF2 exige descompressão Brotli e as transformações do formato. '
        'Ainda não implementado em Dart; nenhuma conversão foi simulada.',
      );
    }

    SfntFont font;
    try {
      if (from == FontFormat.woff) {
        font = _woff.decode(input);
      } else {
        font = SfntFont.parse(input);
      }
    } on FontBinaryException catch (error) {
      return ConversionResult.invalid('Falha ao ler a fonte: ${error.message}');
    } catch (error) {
      return ConversionResult.invalid('Falha ao ler a fonte: $error');
    }

    final validation = font.validate();
    warnings.addAll(validation.warnings);
    if (!validation.isValid) {
      return ConversionResult.invalid(
        'Fonte inválida: ${validation.errors.join(' ')}',
        warnings: warnings,
      );
    }

    if (from == FontFormat.ttf && font.isCff) {
      warnings.add(
        'O arquivo declarado como TTF contém contornos CFF (OpenType).',
      );
    }
    if (from == FontFormat.otf && font.isTrueType) {
      warnings.add(
        'O arquivo declarado como OTF contém contornos TrueType (glyf).',
      );
    }

    final sourceSummary = FontSummary.fromFont(font);

    try {
      switch (to) {
        case FontFormat.woff:
          final bytes = _woff.encode(font);
          return ConversionResult.success(
            bytes: bytes,
            target: to,
            source: sourceSummary,
            output: sourceSummary,
            warnings: warnings,
          );
        case FontFormat.ttf:
          if (!font.isTrueType) {
            return ConversionResult.unsupported(
              'Conversão CFF→TrueType exige reinterpretar os contornos. '
              'Ainda não implementado; nada foi simulado.',
              warnings: warnings,
            );
          }
          final bytes = font.withFlavor(sfntFlavorTrueType).serialize();
          return ConversionResult.success(
            bytes: bytes,
            target: to,
            source: sourceSummary,
            output: sourceSummary,
            warnings: warnings,
          );
        case FontFormat.otf:
          if (!font.isCff) {
            return ConversionResult.unsupported(
              'Conversão TrueType→CFF exige reinterpretar os contornos. '
              'Ainda não implementado; nada foi simulado.',
              warnings: warnings,
            );
          }
          final bytes = font.withFlavor(sfntFlavorCff).serialize();
          return ConversionResult.success(
            bytes: bytes,
            target: to,
            source: sourceSummary,
            output: sourceSummary,
            warnings: warnings,
          );
        case FontFormat.woff2:
          return ConversionResult.unsupported(
            'WOFF2 ainda não implementado em Dart.',
            warnings: warnings,
          );
      }
    } on FontBinaryException catch (error) {
      return ConversionResult.invalid(
        'Falha na conversão: ${error.message}',
        warnings: warnings,
      );
    } catch (error) {
      return ConversionResult.invalid(
        'Falha na conversão: $error',
        warnings: warnings,
      );
    }
  }
}
