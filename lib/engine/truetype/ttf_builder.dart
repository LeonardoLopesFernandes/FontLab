import 'dart:typed_data';

import '../binary/byte_ops.dart';
import '../binary/engine_binary_exception.dart';
import '../cff/cff_reader.dart';
import '../outline/outline_path.dart';
import '../sfnt/sfnt_font.dart';

class TtfConverter {
  const TtfConverter();

  SfntFont convert(SfntFont source) {
    if (source.tables.containsKey('CFF2')) {
      throw const FontBinaryException(
        'CFF2 (fonte variável) ainda não é suportado na conversão para TTF.',
      );
    }
    final cffBytes = source.tables['CFF '];
    if (cffBytes == null) {
      throw const FontBinaryException(
        'A fonte não contém tabela CFF para converter em TTF.',
      );
    }
    if (!source.isCff) {
      throw const FontBinaryException(
        'A fonte de origem não tem contornos CFF.',
      );
    }

    final cff = CffFont.parse(cffBytes);
    final numGlyphs = source.numGlyphs;
    if (cff.glyphCount != numGlyphs) {
      throw FontBinaryException(
        'CFF tem ${cff.glyphCount} glifos, mas maxp declara $numGlyphs.',
      );
    }
    final unitsPerEm = source.unitsPerEm;
    if (unitsPerEm <= 0) {
      throw const FontBinaryException(
        'unitsPerEm inválido para conversão CFF→TTF.',
      );
    }
    final tolerance = unitsPerEm / 2048 * 0.5;

    final glyfParts = <Uint8List>[];
    final loca = <int>[0];
    var glyfLength = 0;
    var maxPoints = 0;
    var maxContours = 0;
    var minX = 0x7FFFFFFF;
    var minY = 0x7FFFFFFF;
    var maxX = -0x80000000;
    var maxY = -0x80000000;

    for (var glyph = 0; glyph < numGlyphs; glyph++) {
      final sourceGlyph = cff.glyph(glyph);
      final contours = _buildContours(sourceGlyph.outline, tolerance);
      final encoded = _encodeGlyph(contours);
      final paddedLength = (encoded.bytes.length + 3) & ~3;
      final padded = paddedLength == encoded.bytes.length
          ? encoded.bytes
          : (Uint8List(paddedLength)
              ..setRange(0, encoded.bytes.length, encoded.bytes));
      glyfParts.add(padded);
      glyfLength += padded.length;
      loca.add(glyfLength);

      var points = 0;
      for (final contour in contours) {
        points += contour.points.length;
      }
      if (points > maxPoints) maxPoints = points;
      if (contours.length > maxContours) maxContours = contours.length;
      if (encoded.hasOutline) {
        if (encoded.minX < minX) minX = encoded.minX;
        if (encoded.minY < minY) minY = encoded.minY;
        if (encoded.maxX > maxX) maxX = encoded.maxX;
        if (encoded.maxY > maxY) maxY = encoded.maxY;
      }
    }
    if (minX > maxX || minY > maxY) {
      minX = 0;
      minY = 0;
      maxX = 0;
      maxY = 0;
    }

    final glyf = Uint8List(glyfLength);
    var cursor = 0;
    for (final part in glyfParts) {
      glyf.setRange(cursor, cursor + part.length, part);
      cursor += part.length;
    }

    final shortLoca = glyfLength < 0x20000;
    final locaBytes = Uint8List((numGlyphs + 1) * (shortLoca ? 2 : 4));
    for (var index = 0; index <= numGlyphs; index++) {
      if (shortLoca) {
        writeUint16(locaBytes, index * 2, loca[index] ~/ 2);
      } else {
        writeUint32(locaBytes, index * 4, loca[index]);
      }
    }

    final tables = <String, Uint8List>{
      for (final entry in source.tables.entries)
        entry.key: Uint8List.fromList(entry.value),
    };
    for (final tag in const ['CFF ', 'CFF2', 'VORG', 'DSIG', 'glyf', 'loca']) {
      tables.remove(tag);
    }
    tables['glyf'] = glyf;
    tables['loca'] = locaBytes;
    tables['maxp'] = _maxp10(numGlyphs, maxPoints, maxContours);

    final head = tables['head'];
    if (head == null || head.length < 54) {
      throw const FontBinaryException('Tabela head ausente ou truncada.');
    }
    writeUint16(head, 36, minX & 0xFFFF);
    writeUint16(head, 38, minY & 0xFFFF);
    writeUint16(head, 40, maxX & 0xFFFF);
    writeUint16(head, 42, maxY & 0xFFFF);
    writeUint16(head, 50, shortLoca ? 0 : 1);
    writeUint16(head, 52, 0);

    return SfntFont(flavor: sfntFlavorTrueType, tables: tables);
  }

  List<_TtContour> _buildContours(OutlineGlyph glyph, double tolerance) {
    final result = <_TtContour>[];
    for (final contour in glyph.contours) {
      final points = <_TtPoint>[_TtPoint(contour.startX, contour.startY, true)];
      var currentX = contour.startX;
      var currentY = contour.startY;
      var closed = false;
      for (final command in contour.commands) {
        switch (command) {
          case OutlineLine():
            if (closed) {
              throw const FontBinaryException(
                'Comando após o fechamento do contorno CFF.',
              );
            }
            _addPoint(points, command.x, command.y, true);
            currentX = command.x;
            currentY = command.y;
          case OutlineCubic():
            if (closed) {
              throw const FontBinaryException(
                'Comando após o fechamento do contorno CFF.',
              );
            }
            _addCubic(
              points,
              currentX,
              currentY,
              command.x1,
              command.y1,
              command.x2,
              command.y2,
              command.x,
              command.y,
              tolerance,
              0,
            );
            currentX = command.x;
            currentY = command.y;
          case OutlineClose():
            closed = true;
          case OutlineMove():
            throw const FontBinaryException(
              'Movimento inesperado dentro de um contorno CFF.',
            );
        }
      }
      final cleaned = _cleanup(points);
      if (cleaned.length >= 2) {
        result.add(_TtContour(cleaned));
      }
    }
    return result;
  }

  void _addCubic(
    List<_TtPoint> points,
    double x0,
    double y0,
    double x1,
    double y1,
    double x2,
    double y2,
    double x3,
    double y3,
    double tolerance,
    int depth,
  ) {
    final controlX = (3 * (x1 + x2) - x0 - x3) / 4;
    final controlY = (3 * (y1 + y2) - y0 - y3) / 4;
    if (depth >= 8 ||
        _cubicError(x0, y0, x1, y1, x2, y2, x3, y3, controlX, controlY) <=
            tolerance * tolerance) {
      _addPoint(points, controlX, controlY, false);
      _addPoint(points, x3, y3, true);
      return;
    }

    final x01 = (x0 + x1) / 2;
    final y01 = (y0 + y1) / 2;
    final x12 = (x1 + x2) / 2;
    final y12 = (y1 + y2) / 2;
    final x23 = (x2 + x3) / 2;
    final y23 = (y2 + y3) / 2;
    final x012 = (x01 + x12) / 2;
    final y012 = (y01 + y12) / 2;
    final x123 = (x12 + x23) / 2;
    final y123 = (y12 + y23) / 2;
    final xMid = (x012 + x123) / 2;
    final yMid = (y012 + y123) / 2;

    _addCubic(
      points,
      x0,
      y0,
      x01,
      y01,
      x012,
      y012,
      xMid,
      yMid,
      tolerance,
      depth + 1,
    );
    _addCubic(
      points,
      xMid,
      yMid,
      x123,
      y123,
      x23,
      y23,
      x3,
      y3,
      tolerance,
      depth + 1,
    );
  }

  double _cubicError(
    double x0,
    double y0,
    double x1,
    double y1,
    double x2,
    double y2,
    double x3,
    double y3,
    double qx,
    double qy,
  ) {
    var maxError = 0.0;
    for (final t in const [0.25, 0.5, 0.75]) {
      final mt = 1 - t;
      final cx =
          mt * mt * mt * x0 +
          3 * mt * mt * t * x1 +
          3 * mt * t * t * x2 +
          t * t * t * x3;
      final cy =
          mt * mt * mt * y0 +
          3 * mt * mt * t * y1 +
          3 * mt * t * t * y2 +
          t * t * t * y3;
      final px = mt * mt * x0 + 2 * mt * t * qx + t * t * x3;
      final py = mt * mt * y0 + 2 * mt * t * qy + t * t * y3;
      final dx = cx - px;
      final dy = cy - py;
      final error = dx * dx + dy * dy;
      if (error > maxError) maxError = error;
    }
    return maxError;
  }

  void _addPoint(List<_TtPoint> points, double x, double y, bool onCurve) {
    if (points.isNotEmpty) {
      final last = points.last;
      if (last.onCurve == onCurve &&
          (last.x - x).abs() < 1e-9 &&
          (last.y - y).abs() < 1e-9) {
        return;
      }
    }
    points.add(_TtPoint(x, y, onCurve));
  }

  List<_TtPoint> _cleanup(List<_TtPoint> points) {
    final result = <_TtPoint>[];
    for (final point in points) {
      if (result.isEmpty) {
        result.add(point);
        continue;
      }
      final last = result.last;
      if (last.onCurve == point.onCurve &&
          (last.x - point.x).abs() < 1e-9 &&
          (last.y - point.y).abs() < 1e-9) {
        continue;
      }
      result.add(point);
    }
    while (result.length >= 2) {
      final first = result.first;
      final last = result.last;
      if (last.onCurve &&
          (last.x - first.x).abs() < 1e-9 &&
          (last.y - first.y).abs() < 1e-9) {
        result.removeLast();
      } else {
        break;
      }
    }
    if (result.length < 2) return const [];
    return result;
  }

  _EncodedGlyph _encodeGlyph(List<_TtContour> contours) {
    if (contours.isEmpty) {
      return _EncodedGlyph(Uint8List(0), false, 0, 0, 0, 0);
    }

    final points = <_TtPoint>[];
    final endPoints = <int>[];
    var minX = 0x7FFFFFFF;
    var minY = 0x7FFFFFFF;
    var maxX = -0x80000000;
    var maxY = -0x80000000;

    for (final contour in contours) {
      for (final point in contour.points) {
        final x = point.x.round();
        final y = point.y.round();
        if (x < -32768 || x > 32767 || y < -32768 || y > 32767) {
          throw const FontBinaryException(
            'Coordenada CFF fora do intervalo TrueType.',
          );
        }
        if (x < minX) minX = x;
        if (y < minY) minY = y;
        if (x > maxX) maxX = x;
        if (y > maxY) maxY = y;
        points.add(_TtPoint(x.toDouble(), y.toDouble(), point.onCurve));
      }
      endPoints.add(points.length - 1);
    }
    if (points.isEmpty) {
      return _EncodedGlyph(Uint8List(0), false, 0, 0, 0, 0);
    }

    final output = BytesBuilder(copy: false);
    final header = Uint8List(10);
    _writeInt16List(header, 0, contours.length);
    _writeInt16List(header, 2, minX);
    _writeInt16List(header, 4, minY);
    _writeInt16List(header, 6, maxX);
    _writeInt16List(header, 8, maxY);
    output.add(header);

    final endPointBytes = Uint8List(endPoints.length * 2);
    for (var index = 0; index < endPoints.length; index++) {
      writeUint16(endPointBytes, index * 2, endPoints[index]);
    }
    output.add(endPointBytes);
    output.add(const [0, 0]);

    final flags = <int>[];
    final xBytes = BytesBuilder(copy: false);
    final yBytes = BytesBuilder(copy: false);
    var previousX = 0;
    var previousY = 0;
    for (final point in points) {
      final x = point.x.round();
      final y = point.y.round();
      final dx = x - previousX;
      final dy = y - previousY;
      var flag = point.onCurve ? 0x01 : 0;

      if (dx == 0) {
        flag |= 0x10;
      } else if (dx >= -255 && dx <= 255) {
        flag |= 0x02;
        if (dx > 0) flag |= 0x10;
        xBytes.addByte(dx.abs());
      } else {
        _addInt16(xBytes, dx);
      }

      if (dy == 0) {
        flag |= 0x20;
      } else if (dy >= -255 && dy <= 255) {
        flag |= 0x04;
        if (dy > 0) flag |= 0x20;
        yBytes.addByte(dy.abs());
      } else {
        _addInt16(yBytes, dy);
      }

      flags.add(flag);
      previousX = x;
      previousY = y;
    }

    var index = 0;
    while (index < flags.length) {
      var end = index + 1;
      while (end < flags.length &&
          flags[end] == flags[index] &&
          end - index <= 256) {
        end++;
      }
      final count = end - index;
      if (count > 1) {
        output.addByte(flags[index] | 0x08);
        output.addByte(count - 1);
      } else {
        output.addByte(flags[index]);
      }
      index = end;
    }
    output.add(xBytes.takeBytes());
    output.add(yBytes.takeBytes());
    return _EncodedGlyph(output.takeBytes(), true, minX, minY, maxX, maxY);
  }

  void _addInt16(BytesBuilder builder, int value) {
    builder.addByte((value >> 8) & 0xFF);
    builder.addByte(value & 0xFF);
  }

  void _writeInt16List(Uint8List bytes, int offset, int value) {
    writeUint16(bytes, offset, value & 0xFFFF);
  }

  Uint8List _maxp10(int numGlyphs, int maxPoints, int maxContours) {
    final table = Uint8List(32);
    writeUint32(table, 0, 0x00010000);
    writeUint16(table, 4, numGlyphs);
    writeUint16(table, 6, maxPoints);
    writeUint16(table, 8, maxContours);
    writeUint16(table, 10, 0);
    writeUint16(table, 12, 0);
    writeUint16(table, 14, 1);
    writeUint16(table, 16, 0);
    writeUint16(table, 18, 0);
    writeUint16(table, 20, 0);
    writeUint16(table, 22, 0);
    writeUint16(table, 24, 0);
    writeUint16(table, 26, 0);
    writeUint16(table, 28, 0);
    writeUint16(table, 30, 0);
    return table;
  }
}

class _EncodedGlyph {
  final Uint8List bytes;
  final bool hasOutline;
  final int minX;
  final int minY;
  final int maxX;
  final int maxY;

  const _EncodedGlyph(
    this.bytes,
    this.hasOutline,
    this.minX,
    this.minY,
    this.maxX,
    this.maxY,
  );
}

class _TtPoint {
  final double x;
  final double y;
  final bool onCurve;

  const _TtPoint(this.x, this.y, this.onCurve);
}

class _TtContour {
  final List<_TtPoint> points;

  const _TtContour(this.points);
}
