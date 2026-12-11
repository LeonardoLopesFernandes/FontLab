import 'dart:typed_data';

import '../../data/models/font_format.dart';
import '../binary/engine_binary_exception.dart';
import '../cff/cff_builder.dart';
import '../sfnt/sfnt_font.dart';
import '../truetype/ttf_builder.dart';
import '../woff/woff_codec.dart';
import '../woff2/woff2_codec.dart';
import 'conversion_result.dart';

class FontConversionEngine {
  const FontConversionEngine();

  static const WoffCodec _woff = WoffCodec();
  static const Woff2Codec _woff2 = Woff2Codec();
  static const CffConverter _cff = CffConverter();
  static const TtfConverter _ttf = TtfConverter();

  ConversionResult convert(
    Uint8List input, {
    required FontFormat from,
    required FontFormat to,
  }) {
    final warnings = <String>[];

    if (input.isEmpty) {
      return ConversionResult.invalid('Arquivo vazio.');
    }
    if (from == FontFormat.woff2) {
      return ConversionResult.unsupported(
        'A leitura de WOFF2 exige descompressão Brotli e as transformações '
        'do formato. Ainda não implementado em Dart; nenhuma conversão foi '
        'simulada.',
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
          if (font.isTrueType) {
            final bytes = font.withFlavor(sfntFlavorTrueType).serialize();
            return ConversionResult.success(
              bytes: bytes,
              target: to,
              source: sourceSummary,
              output: sourceSummary,
              warnings: warnings,
            );
          }
          if (!font.isCff) {
            return ConversionResult.unsupported(
              'A fonte não contém contornos CFF nem TrueType reconhecíveis.',
              warnings: warnings,
            );
          }
          if (font.tables.containsKey('CFF2')) {
            return ConversionResult.unsupported(
              'CFF2 (fonte variável) ainda não é suportado na conversão '
              'para TTF.',
              warnings: warnings,
            );
          }
          warnings.add(
            'As instruções de hinting CFF e a tabela VORG foram descartadas '
            'na conversão para TrueType.',
          );
          final converted = _ttf.convert(font);
          final convertedValidation = converted.validate();
          if (!convertedValidation.isValid) {
            return ConversionResult.invalid(
              'A fonte TrueType gerada é inválida: '
              '${convertedValidation.errors.join(' ')}',
              warnings: warnings,
            );
          }
          final ttfBytes = converted.serialize();
          final reparsed = SfntFont.parse(ttfBytes);
          return ConversionResult.success(
            bytes: ttfBytes,
            target: to,
            source: sourceSummary,
            output: FontSummary.fromFont(reparsed),
            warnings: warnings,
          );
        case FontFormat.otf:
          if (font.isCff) {
            final bytes = font.withFlavor(sfntFlavorCff).serialize();
            return ConversionResult.success(
              bytes: bytes,
              target: to,
              source: sourceSummary,
              output: sourceSummary,
              warnings: warnings,
            );
          }
          if (!font.isTrueType) {
            return ConversionResult.unsupported(
              'A fonte não contém contornos TrueType nem CFF reconhecíveis.',
              warnings: warnings,
            );
          }
          warnings.add(
            'As instruções de hinting TrueType foram descartadas na '
            'conversão para CFF.',
          );
          if (const [
            'fvar',
            'avar',
            'gvar',
            'cvar',
            'HVAR',
            'VVAR',
            'MVAR',
            'STAT',
          ].any(font.tables.containsKey)) {
            warnings.add(
              'As tabelas de variação foram removidas; a fonte CFF '
              'representa a instância padrão.',
            );
          }
          final converted = _cff.convert(font);
          final convertedValidation = converted.validate();
          if (!convertedValidation.isValid) {
            return ConversionResult.invalid(
              'A fonte CFF gerada é inválida: '
              '${convertedValidation.errors.join(' ')}',
              warnings: warnings,
            );
          }
          final otfBytes = converted.serialize();
          final reparsed = SfntFont.parse(otfBytes);
          return ConversionResult.success(
            bytes: otfBytes,
            target: to,
            source: sourceSummary,
            output: FontSummary.fromFont(reparsed),
            warnings: warnings,
          );
        case FontFormat.woff2:
          if (font.tables.containsKey('DSIG')) {
            warnings.add(
              'A tabela DSIG foi removida porque fica inválida após a '
              'recompactação.',
            );
          }
          final bytes = _woff2.encode(font);
          return ConversionResult.success(
            bytes: bytes,
            target: to,
            source: sourceSummary,
            output: sourceSummary,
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
