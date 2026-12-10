import 'package:flutter_test/flutter_test.dart';
import 'package:fontlab/data/models/font_format.dart';

void main() {
  group('FontFormat.detect', () {
    test('detecta TrueType (TTF)', () {
      expect(FontFormat.detect([0x00, 0x01, 0x00, 0x00]), FontFormat.ttf);
      expect(FontFormat.detect([0x74, 0x72, 0x75, 0x65]), FontFormat.ttf);
      expect(FontFormat.detect([0x74, 0x79, 0x70, 0x31]), FontFormat.ttf);
    });

    test('detecta OpenType (OTF)', () {
      expect(FontFormat.detect([0x4F, 0x54, 0x54, 0x4F]), FontFormat.otf);
    });

    test('detecta WOFF', () {
      expect(FontFormat.detect([0x77, 0x4F, 0x46, 0x46]), FontFormat.woff);
    });

    test('detecta WOFF2', () {
      expect(FontFormat.detect([0x77, 0x4F, 0x46, 0x32]), FontFormat.woff2);
    });

    test('retorna null para assinatura desconhecida ou curta', () {
      expect(FontFormat.detect([0x89, 0x50, 0x4E, 0x47]), isNull);
      expect(FontFormat.detect([0x00]), isNull);
      expect(FontFormat.detect(const []), isNull);
    });
  });

  group('FontFormat.fromExtension', () {
    test('reconhece extensões com e sem ponto', () {
      expect(FontFormat.fromExtension('ttf'), FontFormat.ttf);
      expect(FontFormat.fromExtension('.OTF'), FontFormat.otf);
      expect(FontFormat.fromExtension('woff'), FontFormat.woff);
      expect(FontFormat.fromExtension('WOFF2'), FontFormat.woff2);
      expect(FontFormat.fromExtension('png'), isNull);
    });
  });
}
