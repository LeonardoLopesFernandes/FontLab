import 'dart:typed_data';

import '../binary/byte_ops.dart';
import '../binary/byte_reader.dart';
import '../binary/engine_binary_exception.dart';
import '../sfnt/sfnt_font.dart';

class TtPoint {
  final double x;
  final double y;
  final bool onCurve;

  const TtPoint(this.x, this.y, this.onCurve);
}

class TtContour {
  final List<TtPoint> points;

  const TtContour(this.points);
}

class TrueTypeOutlines {
  TrueTypeOutlines._(this._glyf, this._loca, this.numGlyphs);

  final Uint8List _glyf;
  final List<int> _loca;
  final int numGlyphs;

  factory TrueTypeOutlines(SfntFont font) {
    final head = font.tables['head'];
    final maxp = font.tables['maxp'];
    final glyf = font.tables['glyf'];
    final loca = font.tables['loca'];
    if (head == null || maxp == null || glyf == null || loca == null) {
      throw const FontBinaryException(
        'Fonte sem tabelas glyf/loca/head/maxp para ler contornos.',
      );
    }
    final numGlyphs = readUint16(maxp, 4);
    final format = readUint16(head, 50);
    final locaReader = ByteReader(loca);
    final offsets = List<int>.filled(numGlyphs + 1, 0);
    for (var i = 0; i <= numGlyphs; i++) {
      if (format == 0) {
        offsets[i] = locaReader.readUint16() * 2;
      } else if (format == 1) {
        offsets[i] = locaReader.readUint32();
      } else {
        throw FontBinaryException('indexToLocFormat desconhecido ($format).');
      }
    }
    for (var i = 0; i < numGlyphs; i++) {
      if (offsets[i] > offsets[i + 1] || offsets[i + 1] > glyf.length) {
        throw const FontBinaryException('Tabela loca inconsistente.');
      }
    }
    return TrueTypeOutlines._(glyf, offsets, numGlyphs);
  }

  List<TtContour> glyph(int glyphIndex) {
    return _glyph(glyphIndex, 0, const <int>{});
  }

  List<TtContour> _glyph(int glyphIndex, int depth, Set<int> ancestors) {
    if (glyphIndex < 0 || glyphIndex >= numGlyphs) {
      throw FontBinaryException('Glifo fora do intervalo ($glyphIndex).');
    }
    if (depth > 16) {
      throw const FontBinaryException('Composição de glifos aninhada demais.');
    }
    final start = _loca[glyphIndex];
    final end = _loca[glyphIndex + 1];
    if (start == end) return const [];

    final reader = ByteReader(Uint8List.sublistView(_glyf, start, end));
    final numberOfContours = reader.readInt16();
    reader.skip(8);

    if (numberOfContours == 0) return const [];
    if (numberOfContours > 0) {
      return _simpleGlyph(reader, numberOfContours);
    }

    if (ancestors.contains(glyphIndex)) {
      throw FontBinaryException(
        'Referência circular de componente no glifo $glyphIndex.',
      );
    }
    final nextAncestors = {...ancestors, glyphIndex};
    return _compositeGlyph(reader, depth, nextAncestors);
  }

  List<TtContour> _simpleGlyph(ByteReader reader, int numberOfContours) {
    final endPoints = List<int>.generate(
      numberOfContours,
      (_) => reader.readUint16(),
    );
    for (var i = 1; i < endPoints.length; i++) {
      if (endPoints[i] <= endPoints[i - 1]) {
        throw const FontBinaryException('Endpoints de contorno inválidos.');
      }
    }
    final pointCount = endPoints.last + 1;
    final instructionLength = reader.readUint16();
    reader.skip(instructionLength);

    final flags = <int>[];
    while (flags.length < pointCount) {
      final flag = reader.readUint8();
      flags.add(flag);
      if (flag & 0x08 != 0) {
        final repeat = reader.readUint8();
        for (var i = 0; i < repeat; i++) {
          flags.add(flag);
        }
      }
    }
    if (flags.length != pointCount) {
      throw const FontBinaryException(
        'Quantidade de flags de contorno inconsistente.',
      );
    }

    final xs = List<double>.filled(pointCount, 0);
    var x = 0;
    for (var i = 0; i < pointCount; i++) {
      final flag = flags[i];
      if (flag & 0x02 != 0) {
        final value = reader.readUint8();
        x += flag & 0x10 != 0 ? value : -value;
      } else if (flag & 0x10 == 0) {
        x += reader.readInt16();
      }
      xs[i] = x.toDouble();
    }

    final ys = List<double>.filled(pointCount, 0);
    var y = 0;
    for (var i = 0; i < pointCount; i++) {
      final flag = flags[i];
      if (flag & 0x04 != 0) {
        final value = reader.readUint8();
        y += flag & 0x20 != 0 ? value : -value;
      } else if (flag & 0x20 == 0) {
        y += reader.readInt16();
      }
      ys[i] = y.toDouble();
    }

    final contours = <TtContour>[];
    var startPoint = 0;
    for (final endPoint in endPoints) {
      final points = <TtPoint>[];
      for (var i = startPoint; i <= endPoint; i++) {
        points.add(TtPoint(xs[i], ys[i], flags[i] & 0x01 != 0));
      }
      if (points.isNotEmpty) contours.add(TtContour(points));
      startPoint = endPoint + 1;
    }
    return contours;
  }

  List<TtContour> _compositeGlyph(
    ByteReader reader,
    int depth,
    Set<int> ancestors,
  ) {
    final result = <TtContour>[];
    final assembled = <TtPoint>[];
    var flags = 0;

    do {
      flags = reader.readUint16();
      final componentIndex = reader.readUint16();

      var arg1 = 0;
      var arg2 = 0;
      final words = flags & 0x0001 != 0;
      final xyValues = flags & 0x0002 != 0;
      if (words) {
        if (xyValues) {
          arg1 = reader.readInt16();
          arg2 = reader.readInt16();
        } else {
          arg1 = reader.readUint16();
          arg2 = reader.readUint16();
        }
      } else {
        final first = reader.readUint8();
        final second = reader.readUint8();
        if (xyValues) {
          arg1 = first >= 0x80 ? first - 0x100 : first;
          arg2 = second >= 0x80 ? second - 0x100 : second;
        } else {
          arg1 = first;
          arg2 = second;
        }
      }

      var a = 1.0;
      var b = 0.0;
      var c = 0.0;
      var d = 1.0;
      if (flags & 0x0008 != 0) {
        final scale = reader.readInt16() / 16384.0;
        a = scale;
        d = scale;
      } else if (flags & 0x0040 != 0) {
        a = reader.readInt16() / 16384.0;
        d = reader.readInt16() / 16384.0;
      } else if (flags & 0x0080 != 0) {
        a = reader.readInt16() / 16384.0;
        b = reader.readInt16() / 16384.0;
        c = reader.readInt16() / 16384.0;
        d = reader.readInt16() / 16384.0;
      }

      final component = _glyph(componentIndex, depth + 1, ancestors);
      final transformed = <TtContour>[];
      final componentPoints = <TtPoint>[];
      for (final contour in component) {
        final points = <TtPoint>[];
        for (final point in contour.points) {
          final pointX = a * point.x + c * point.y;
          final pointY = b * point.x + d * point.y;
          final moved = TtPoint(pointX, pointY, point.onCurve);
          points.add(moved);
          componentPoints.add(moved);
        }
        transformed.add(TtContour(points));
      }

      double dx;
      double dy;
      if (xyValues) {
        dx = arg1.toDouble();
        dy = arg2.toDouble();
        if (flags & 0x0800 != 0) {
          final scaledX = a * dx + c * dy;
          final scaledY = b * dx + d * dy;
          dx = scaledX;
          dy = scaledY;
        }
      } else {
        if (arg1 < 0 || arg1 >= assembled.length) {
          throw FontBinaryException(
            'Ponto de alinhamento inválido no composto ($arg1).',
          );
        }
        if (arg2 < 0 || arg2 >= componentPoints.length) {
          throw FontBinaryException(
            'Ponto de componente inválido no composto ($arg2).',
          );
        }
        dx = assembled[arg1].x - componentPoints[arg2].x;
        dy = assembled[arg1].y - componentPoints[arg2].y;
      }

      for (final contour in transformed) {
        final points = <TtPoint>[];
        for (final point in contour.points) {
          final moved = TtPoint(point.x + dx, point.y + dy, point.onCurve);
          points.add(moved);
          assembled.add(moved);
        }
        result.add(TtContour(points));
      }
    } while (flags & 0x0020 != 0);

    if (flags & 0x0100 != 0) {
      final length = reader.readUint16();
      reader.skip(length);
    }

    return result;
  }
}
