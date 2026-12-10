import 'dart:convert';
import 'dart:typed_data';

import '../binary/byte_ops.dart';
import '../outline/outline_path.dart';
import '../sfnt/sfnt_font.dart';
import '../truetype/truetype_outlines.dart';

class CffConverter {
  const CffConverter();

  SfntFont convert(SfntFont source) {
    if (!source.isTrueType) {
      throw StateError('A fonte de origem não tem contornos TrueType.');
    }
    final outlines = TrueTypeOutlines(source);
    final widths = _advanceWidths(source);
    final numGlyphs = source.numGlyphs;

    final charStrings = <Uint8List>[];
    for (var glyph = 0; glyph < numGlyphs; glyph++) {
      final outline = buildOutlineGlyph(outlines.glyph(glyph));
      charStrings.add(
        _encodeCharString(outline, glyph < widths.length ? widths[glyph] : 0),
      );
    }

    final cff = _buildCff(
      charStrings: charStrings,
      numGlyphs: numGlyphs,
      upem: source.unitsPerEm,
      bbox: _fontBBox(source),
      fontName: _postScriptName(source),
    );

    final tables = <String, Uint8List>{
      for (final entry in source.tables.entries)
        entry.key: Uint8List.fromList(entry.value),
    };
    for (final tag in const [
      'glyf',
      'loca',
      'cvt ',
      'fpgm',
      'prep',
      'hdmx',
      'VDMX',
      'LTSH',
      'gasp',
      'DSIG',
      'fvar',
      'avar',
      'gvar',
      'cvar',
      'HVAR',
      'VVAR',
      'MVAR',
      'STAT',
    ]) {
      tables.remove(tag);
    }
    tables['CFF '] = cff;
    tables['maxp'] = _maxp05(numGlyphs);
    tables['post'] = _post3(tables['post']);
    final head = tables['head'];
    if (head != null && head.length >= 52) {
      writeUint16(head, 50, 0);
    }

    return SfntFont(flavor: sfntFlavorCff, tables: tables);
  }

  Uint8List _buildCff({
    required List<Uint8List> charStrings,
    required int numGlyphs,
    required int upem,
    required List<int> bbox,
    required String fontName,
  }) {
    final nameIndex = _index([Uint8List.fromList(utf8.encode(fontName))]);
    final stringItems = <Uint8List>[
      for (var glyph = 1; glyph < numGlyphs; glyph++)
        Uint8List.fromList(utf8.encode('gid$glyph')),
    ];
    final stringIndex = _index(stringItems);
    final globalSubrIndex = Uint8List.fromList(const [0, 0]);

    final charset = Uint8List(1 + (numGlyphs - 1) * 2);
    charset[0] = 0;
    for (var glyph = 1; glyph < numGlyphs; glyph++) {
      writeUint16(charset, 1 + (glyph - 1) * 2, 391 + glyph - 1);
    }

    final charStringsIndex = _index(charStrings);
    final privateDict = Uint8List.fromList(const [139, 20, 139, 21]);

    List<int> buildTopDict(
      int charsetOffset,
      int charStringsOffset,
      int privateOffset,
    ) {
      final dict = <int>[];
      final matrix = [
        upem > 0 ? 1.0 / upem : 0.001,
        0.0,
        0.0,
        upem > 0 ? 1.0 / upem : 0.001,
        0.0,
        0.0,
      ];
      for (final value in matrix) {
        _dictNumber(dict, value);
      }
      dict.addAll(const [12, 7]);
      for (final value in bbox) {
        _dictInt(dict, value);
      }
      dict.add(5);
      _dictInt32(dict, charsetOffset);
      dict.add(15);
      _dictInt32(dict, charStringsOffset);
      dict.add(17);
      _dictInt32(dict, privateDict.length);
      _dictInt32(dict, privateOffset);
      dict.add(18);
      return dict;
    }

    final topIndexLength = _index([
      Uint8List.fromList(buildTopDict(0, 0, 0)),
    ]).length;
    final charsetOffset =
        4 +
        nameIndex.length +
        topIndexLength +
        stringIndex.length +
        globalSubrIndex.length;
    final charStringsOffset = charsetOffset + charset.length;
    final privateOffset = charStringsOffset + charStringsIndex.length;
    final topIndex = _index([
      Uint8List.fromList(
        buildTopDict(charsetOffset, charStringsOffset, privateOffset),
      ),
    ]);
    if (topIndex.length != topIndexLength) {
      throw StateError('Top DICT CFF com tamanho instável.');
    }

    final header = Uint8List.fromList(const [1, 0, 4, 4]);
    final output = BytesBuilder();
    output.add(header);
    output.add(nameIndex);
    output.add(topIndex);
    output.add(stringIndex);
    output.add(globalSubrIndex);
    output.add(charset);
    output.add(charStringsIndex);
    output.add(privateDict);
    return output.takeBytes();
  }

  Uint8List _index(List<Uint8List> items) {
    if (items.isEmpty) return Uint8List.fromList(const [0, 0]);
    var dataSize = 0;
    for (final item in items) {
      dataSize += item.length;
    }
    var offSize = 1;
    if (dataSize + 1 > 0xFF) offSize = 2;
    if (dataSize + 1 > 0xFFFF) offSize = 3;
    if (dataSize + 1 > 0xFFFFFF) offSize = 4;

    final total = 2 + 1 + (items.length + 1) * offSize + dataSize;
    final output = Uint8List(total);
    writeUint16(output, 0, items.length);
    output[2] = offSize;
    var offset = 1;
    var cursor = 3;
    void writeOffset(int value) {
      for (var i = offSize - 1; i >= 0; i--) {
        output[cursor + i] = value & 0xFF;
        value >>= 8;
      }
      cursor += offSize;
    }

    writeOffset(offset);
    for (final item in items) {
      offset += item.length;
      writeOffset(offset);
    }
    for (final item in items) {
      output.setRange(cursor, cursor + item.length, item);
      cursor += item.length;
    }
    return output;
  }

  Uint8List _encodeCharString(OutlineGlyph glyph, int width) {
    final out = <int>[];
    _csNumber(out, width.toDouble());
    if (glyph.contours.isEmpty) {
      out.add(14);
      return Uint8List.fromList(out);
    }

    var currentX = 0.0;
    var currentY = 0.0;
    for (final contour in glyph.contours) {
      _csNumber(out, contour.startX - currentX);
      _csNumber(out, contour.startY - currentY);
      out.add(21);
      currentX = contour.startX;
      currentY = contour.startY;

      for (final command in contour.commands) {
        switch (command) {
          case OutlineLine():
            _csNumber(out, command.x - currentX);
            _csNumber(out, command.y - currentY);
            out.add(5);
            currentX = command.x;
            currentY = command.y;
          case OutlineCubic():
            _csNumber(out, command.x1 - currentX);
            _csNumber(out, command.y1 - currentY);
            _csNumber(out, command.x2 - command.x1);
            _csNumber(out, command.y2 - command.y1);
            _csNumber(out, command.x - command.x2);
            _csNumber(out, command.y - command.y2);
            out.add(8);
            currentX = command.x;
            currentY = command.y;
          case OutlineMove():
            _csNumber(out, command.x - currentX);
            _csNumber(out, command.y - currentY);
            out.add(21);
            currentX = command.x;
            currentY = command.y;
          case OutlineClose():
            out.add(9);
            currentX = contour.startX;
            currentY = contour.startY;
        }
      }
    }
    out.add(14);
    return Uint8List.fromList(out);
  }

  void _csNumber(List<int> out, double value) {
    final rounded = value.roundToDouble();
    if ((value - rounded).abs() < 1e-9) {
      _csInt(out, rounded.toInt());
      return;
    }
    out.add(255);
    final fixed = (value * 65536).round() & 0xFFFFFFFF;
    out.add((fixed >> 24) & 0xFF);
    out.add((fixed >> 16) & 0xFF);
    out.add((fixed >> 8) & 0xFF);
    out.add(fixed & 0xFF);
  }

  void _csInt(List<int> out, int value) {
    if (value >= -107 && value <= 107) {
      out.add(value + 139);
    } else if (value >= 108 && value <= 1131) {
      final v = value - 108;
      out.add(247 + (v >> 8));
      out.add(v & 0xFF);
    } else if (value <= -108 && value >= -1131) {
      final v = -value - 108;
      out.add(251 + (v >> 8));
      out.add(v & 0xFF);
    } else if (value >= -32768 && value <= 32767) {
      out.add(28);
      out.add((value >> 8) & 0xFF);
      out.add(value & 0xFF);
    } else {
      _csNumber(out, value.toDouble());
    }
  }

  void _dictNumber(List<int> out, double value) {
    final rounded = value.roundToDouble();
    if ((value - rounded).abs() < 1e-12) {
      _dictInt(out, rounded.toInt());
      return;
    }
    out.add(30);
    final text = value.toString();
    final nibbles = <int>[];
    for (var i = 0; i < text.length; i++) {
      final char = text[i];
      if (char == 'e' || char == 'E') {
        if (i + 1 < text.length && text[i + 1] == '-') {
          nibbles.add(0x0C);
          i++;
        } else {
          nibbles.add(0x0B);
        }
      } else if (char == '-') {
        nibbles.add(0x0E);
      } else if (char == '.') {
        nibbles.add(0x0A);
      } else if (char.codeUnitAt(0) >= 48 && char.codeUnitAt(0) <= 57) {
        nibbles.add(char.codeUnitAt(0) - 48);
      }
    }
    nibbles.add(0x0F);
    if (nibbles.length.isOdd) nibbles.add(0x0F);
    for (var i = 0; i < nibbles.length; i += 2) {
      out.add((nibbles[i] << 4) | nibbles[i + 1]);
    }
  }

  void _dictInt(List<int> out, int value) {
    if (value >= -107 && value <= 107) {
      out.add(value + 139);
    } else if (value >= 108 && value <= 1131) {
      final v = value - 108;
      out.add(247 + (v >> 8));
      out.add(v & 0xFF);
    } else if (value <= -108 && value >= -1131) {
      final v = -value - 108;
      out.add(251 + (v >> 8));
      out.add(v & 0xFF);
    } else if (value >= -32768 && value <= 32767) {
      out.add(28);
      out.add((value >> 8) & 0xFF);
      out.add(value & 0xFF);
    } else {
      _dictInt32(out, value);
    }
  }

  void _dictInt32(List<int> out, int value) {
    out.add(29);
    out.add((value >> 24) & 0xFF);
    out.add((value >> 16) & 0xFF);
    out.add((value >> 8) & 0xFF);
    out.add(value & 0xFF);
  }

  List<int> _fontBBox(SfntFont font) {
    final head = font.tables['head'];
    if (head == null || head.length < 44) return const [0, 0, 0, 0];
    return [
      _int16(head, 36),
      _int16(head, 38),
      _int16(head, 40),
      _int16(head, 42),
    ];
  }

  int _int16(Uint8List bytes, int offset) {
    final value = readUint16(bytes, offset);
    return value >= 0x8000 ? value - 0x10000 : value;
  }

  List<int> _advanceWidths(SfntFont font) {
    final hhea = font.tables['hhea'];
    final hmtx = font.tables['hmtx'];
    final glyphCount = font.numGlyphs;
    if (hhea == null || hmtx == null || hhea.length < 36) {
      return List<int>.filled(glyphCount, 0);
    }
    final metricsCount = readUint16(hhea, 34);
    final widths = List<int>.filled(glyphCount, 0);
    final available = metricsCount * 4 <= hmtx.length
        ? metricsCount
        : hmtx.length ~/ 4;
    var last = 0;
    for (var i = 0; i < available && i < glyphCount; i++) {
      last = readUint16(hmtx, i * 4);
      widths[i] = last;
    }
    for (var i = available; i < glyphCount; i++) {
      widths[i] = last;
    }
    return widths;
  }

  String _postScriptName(SfntFont font) {
    final nameTable = font.tables['name'];
    if (nameTable == null || nameTable.length < 6) return 'FontLabConverted';
    final count = readUint16(nameTable, 2);
    final stringOffset = readUint16(nameTable, 4);
    String? selected;
    for (var i = 0; i < count; i++) {
      final record = 6 + i * 12;
      if (record + 12 > nameTable.length) break;
      final platform = readUint16(nameTable, record);
      final nameId = readUint16(nameTable, record + 6);
      if (nameId != 6) continue;
      final length = readUint16(nameTable, record + 8);
      final offset = readUint16(nameTable, record + 10);
      final start = stringOffset + offset;
      final end = start + length;
      if (start < 0 || end > nameTable.length) continue;
      final raw = Uint8List.sublistView(nameTable, start, end);
      final decoded = platform == 3 ? _utf16Be(raw) : String.fromCharCodes(raw);
      if (decoded.isNotEmpty) {
        selected = decoded;
        if (platform == 3) break;
      }
    }
    return _sanitizeName(selected ?? 'FontLabConverted');
  }

  String _utf16Be(Uint8List bytes) {
    final units = <int>[];
    for (var i = 0; i + 1 < bytes.length; i += 2) {
      units.add((bytes[i] << 8) | bytes[i + 1]);
    }
    return String.fromCharCodes(units);
  }

  String _sanitizeName(String value) {
    final buffer = StringBuffer();
    for (final rune in value.runes) {
      final valid =
          (rune >= 0x41 && rune <= 0x5A) ||
          (rune >= 0x61 && rune <= 0x7A) ||
          (rune >= 0x30 && rune <= 0x39) ||
          rune == 0x2D ||
          rune == 0x5F;
      if (valid) buffer.writeCharCode(rune);
    }
    var name = buffer.toString();
    if (name.isEmpty) name = 'FontLabConverted';
    final first = name.codeUnitAt(0);
    if (first >= 0x30 && first <= 0x39) name = 'F$name';
    if (name.length > 63) name = name.substring(0, 63);
    return name;
  }

  Uint8List _maxp05(int numGlyphs) {
    final table = Uint8List(6);
    writeUint32(table, 0, 0x00005000);
    writeUint16(table, 4, numGlyphs);
    return table;
  }

  Uint8List _post3(Uint8List? original) {
    final table = Uint8List(32);
    writeUint32(table, 0, 0x00030000);
    if (original != null && original.length >= 32) {
      table.setRange(4, 32, original, 4);
      writeUint32(table, 0, 0x00030000);
    }
    return table;
  }
}
