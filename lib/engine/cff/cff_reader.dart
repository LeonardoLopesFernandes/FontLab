import 'dart:typed_data';

import '../binary/byte_ops.dart';
import '../binary/engine_binary_exception.dart';
import '../outline/outline_path.dart';

class CffGlyph {
  final OutlineGlyph outline;
  final double width;

  const CffGlyph(this.outline, this.width);
}

class CffFont {
  CffFont._(this._programs, this._globalSubrs);

  final List<_GlyphProgram> _programs;
  final List<Uint8List> _globalSubrs;

  int get glyphCount => _programs.length;

  static CffFont parse(Uint8List data) {
    if (data.length < 4) {
      throw const FontBinaryException('Tabela CFF pequena demais.');
    }
    if (data[0] == 2) {
      throw const FontBinaryException(
        'CFF2 (fonte variável) ainda não é suportado.',
      );
    }
    if (data[0] != 1) {
      throw FontBinaryException('Versão CFF não suportada (${data[0]}).');
    }
    final headerSize = data[2];
    if (headerSize < 4 || headerSize > data.length) {
      throw const FontBinaryException('Cabeçalho CFF inválido.');
    }
    final nameIndex = _readIndex(data, headerSize);
    final topIndex = _readIndex(data, nameIndex.end);
    if (topIndex.items.isEmpty) {
      throw const FontBinaryException('CFF sem Top DICT.');
    }
    final stringIndex = _readIndex(data, topIndex.end);
    final globalSubrs = _readIndex(data, stringIndex.end);
    final top = _parseDict(topIndex.items.first);

    final charStringsOffset = _firstInt(top, 17);
    if (charStringsOffset == null) {
      throw const FontBinaryException('CFF sem CharStrings.');
    }
    final charStrings = _readIndex(data, charStringsOffset);
    if (charStrings.items.isEmpty) {
      throw const FontBinaryException('CFF sem glifos.');
    }

    final isCid = top.containsKey(1230) || top.containsKey(1236);
    if (!isCid) {
      final private = _readPrivate(data, top[18]);
      final localSubrs = private?.localSubrs ?? const <Uint8List>[];
      final programs = [
        for (final charString in charStrings.items)
          _GlyphProgram(charString, localSubrs),
      ];
      return CffFont._(programs, globalSubrs.items);
    }

    final fdArrayOffset = _firstInt(top, 1236);
    final fdSelectOffset = _firstInt(top, 1237);
    if (fdArrayOffset == null || fdSelectOffset == null) {
      throw const FontBinaryException('CFF CID sem FDArray ou FDSelect.');
    }
    final fdArray = _readIndex(data, fdArrayOffset);
    if (fdArray.items.isEmpty) {
      throw const FontBinaryException('CFF CID com FDArray vazio.');
    }
    final fdPrivates = <List<Uint8List>>[];
    for (final fontDictBytes in fdArray.items) {
      final fontDict = _parseDict(fontDictBytes);
      final private = _readPrivate(data, fontDict[18]);
      fdPrivates.add(private?.localSubrs ?? const <Uint8List>[]);
    }
    final fdSelect = _readFdSelect(
      data,
      fdSelectOffset,
      charStrings.items.length,
    );
    final programs = <_GlyphProgram>[];
    for (var glyph = 0; glyph < charStrings.items.length; glyph++) {
      final fd = fdSelect[glyph];
      if (fd < 0 || fd >= fdPrivates.length) {
        throw FontBinaryException(
          'FDSelect CFF aponta para FD inválido ($fd).',
        );
      }
      programs.add(_GlyphProgram(charStrings.items[glyph], fdPrivates[fd]));
    }
    return CffFont._(programs, globalSubrs.items);
  }

  CffGlyph glyph(int glyphIndex) {
    if (glyphIndex < 0 || glyphIndex >= _programs.length) {
      throw FontBinaryException('Glifo CFF fora do intervalo ($glyphIndex).');
    }
    final program = _programs[glyphIndex];
    return _Type2Interpreter(
      charString: program.charString,
      localSubrs: program.localSubrs,
      globalSubrs: _globalSubrs,
    ).run();
  }

  static _PrivateInfo? _readPrivate(Uint8List data, List<double>? operands) {
    if (operands == null || operands.length < 2) return null;
    final size = operands[operands.length - 2].toInt();
    final offset = operands[operands.length - 1].toInt();
    if (size < 0 || offset < 0 || offset + size > data.length) {
      throw const FontBinaryException('Private DICT CFF fora dos limites.');
    }
    if (size == 0) {
      return const _PrivateInfo(<Uint8List>[], 0, 0);
    }
    final dict = _parseDict(Uint8List.sublistView(data, offset, offset + size));
    final subrsOffset = _firstInt(dict, 19);
    var localSubrs = const <Uint8List>[];
    if (subrsOffset != null) {
      if (subrsOffset < 0 || offset + subrsOffset > data.length) {
        throw const FontBinaryException('Subrs CFF fora dos limites.');
      }
      localSubrs = _readIndex(data, offset + subrsOffset).items;
    }
    return _PrivateInfo(
      localSubrs,
      _firstDouble(dict, 20) ?? 0,
      _firstDouble(dict, 21) ?? 0,
    );
  }

  static List<int> _readFdSelect(Uint8List data, int offset, int numGlyphs) {
    if (offset < 0 || offset >= data.length) {
      throw const FontBinaryException('FDSelect CFF fora dos limites.');
    }
    final format = data[offset];
    if (format == 0) {
      if (offset + 1 + numGlyphs > data.length) {
        throw const FontBinaryException('FDSelect CFF truncado.');
      }
      return List<int>.generate(numGlyphs, (glyph) => data[offset + 1 + glyph]);
    }
    if (format != 3) {
      throw FontBinaryException(
        'FDSelect CFF não suportado (formato $format).',
      );
    }
    if (offset + 3 > data.length) {
      throw const FontBinaryException('FDSelect CFF truncado.');
    }
    final rangeCount = readUint16(data, offset + 1);
    var cursor = offset + 3;
    final ranges = <_FdRange>[];
    for (var index = 0; index < rangeCount; index++) {
      if (cursor + 3 > data.length) {
        throw const FontBinaryException('FDSelect CFF truncado.');
      }
      ranges.add(_FdRange(readUint16(data, cursor), data[cursor + 2]));
      cursor += 3;
    }
    if (cursor + 2 > data.length) {
      throw const FontBinaryException('FDSelect CFF truncado.');
    }
    final sentinel = readUint16(data, cursor);
    if (ranges.isEmpty || ranges.first.first != 0) {
      throw const FontBinaryException('FDSelect CFF sem intervalo inicial.');
    }
    final result = List<int>.filled(numGlyphs, 0);
    for (var index = 0; index < ranges.length; index++) {
      final start = ranges[index].first;
      final end = index + 1 < ranges.length
          ? ranges[index + 1].first
          : sentinel;
      if (start > end || end > numGlyphs) {
        throw const FontBinaryException('FDSelect CFF inconsistente.');
      }
      for (var glyph = start; glyph < end; glyph++) {
        result[glyph] = ranges[index].fd;
      }
    }
    return result;
  }

  static _CffIndex _readIndex(Uint8List data, int offset) {
    if (offset < 0 || offset + 2 > data.length) {
      throw const FontBinaryException('CFF INDEX fora dos limites.');
    }
    final count = readUint16(data, offset);
    if (count == 0) return _CffIndex(const [], offset + 2);
    if (offset + 3 > data.length) {
      throw const FontBinaryException('CFF INDEX truncado.');
    }
    final offSize = data[offset + 2];
    if (offSize < 1 || offSize > 4) {
      throw FontBinaryException('OffSize CFF inválido ($offSize).');
    }
    final offsets = <int>[];
    var cursor = offset + 3;
    for (var index = 0; index <= count; index++) {
      if (cursor + offSize > data.length) {
        throw const FontBinaryException('Offsets CFF truncados.');
      }
      var value = 0;
      for (var byte = 0; byte < offSize; byte++) {
        value = (value << 8) | data[cursor + byte];
      }
      offsets.add(value);
      cursor += offSize;
    }
    final dataStart = cursor;
    final items = <Uint8List>[];
    for (var index = 0; index < count; index++) {
      final start = dataStart - 1 + offsets[index];
      final end = dataStart - 1 + offsets[index + 1];
      if (start < dataStart || end < start || end > data.length) {
        throw const FontBinaryException('CFF INDEX com offsets inválidos.');
      }
      items.add(Uint8List.sublistView(data, start, end));
    }
    return _CffIndex(items, dataStart - 1 + offsets.last);
  }

  static Map<int, List<double>> _parseDict(Uint8List data) {
    final result = <int, List<double>>{};
    final operands = <double>[];
    var index = 0;
    while (index < data.length) {
      final byte = data[index];
      if (byte <= 21) {
        index++;
        var operator = byte;
        if (byte == 12) {
          if (index >= data.length) {
            throw const FontBinaryException('DICT CFF truncado.');
          }
          operator = 1200 + data[index];
          index++;
        }
        result[operator] = List<double>.from(operands);
        operands.clear();
        continue;
      }
      if (byte == 28) {
        if (index + 2 >= data.length) {
          throw const FontBinaryException('Número DICT truncado.');
        }
        final value = (data[index + 1] << 8) | data[index + 2];
        operands.add((value >= 0x8000 ? value - 0x10000 : value).toDouble());
        index += 3;
      } else if (byte == 29) {
        if (index + 4 >= data.length) {
          throw const FontBinaryException('Número DICT truncado.');
        }
        final value = readUint32(data, index + 1);
        operands.add(
          (value >= 0x80000000 ? value - 0x100000000 : value).toDouble(),
        );
        index += 5;
      } else if (byte == 30) {
        index++;
        final nibbles = <int>[];
        var done = false;
        while (index < data.length && !done) {
          final packed = data[index++];
          for (final nibble in [packed >> 4, packed & 0x0F]) {
            if (nibble == 0x0F) {
              done = true;
              break;
            }
            if (nibble == 0x0C) {
              nibbles.add(0x45);
              nibbles.add(0x2D);
            } else if (nibble == 0x0B) {
              nibbles.add(0x45);
            } else if (nibble == 0x0A) {
              nibbles.add(0x2E);
            } else if (nibble == 0x0E) {
              nibbles.add(0x2D);
            } else if (nibble <= 9) {
              nibbles.add(0x30 + nibble);
            }
          }
        }
        final text = String.fromCharCodes(nibbles);
        operands.add(double.tryParse(text) ?? 0);
      } else if (byte >= 32 && byte <= 246) {
        operands.add((byte - 139).toDouble());
        index++;
      } else if (byte >= 247 && byte <= 250) {
        if (index + 1 >= data.length) {
          throw const FontBinaryException('Número DICT truncado.');
        }
        operands.add(((byte - 247) * 256 + data[index + 1] + 108).toDouble());
        index += 2;
      } else if (byte >= 251 && byte <= 254) {
        if (index + 1 >= data.length) {
          throw const FontBinaryException('Número DICT truncado.');
        }
        operands.add((-(byte - 251) * 256 - data[index + 1] - 108).toDouble());
        index += 2;
      } else {
        throw FontBinaryException('Número DICT inválido ($byte).');
      }
    }
    return result;
  }

  static int? _firstInt(Map<int, List<double>> dict, int operator) {
    final values = dict[operator];
    if (values == null || values.isEmpty) return null;
    return values.last.toInt();
  }

  static double? _firstDouble(Map<int, List<double>> dict, int operator) {
    final values = dict[operator];
    if (values == null || values.isEmpty) return null;
    return values.last;
  }
}

class _GlyphProgram {
  final Uint8List charString;
  final List<Uint8List> localSubrs;

  const _GlyphProgram(this.charString, this.localSubrs);
}

class _PrivateInfo {
  final List<Uint8List> localSubrs;
  final double defaultWidthX;
  final double nominalWidthX;

  const _PrivateInfo(this.localSubrs, this.defaultWidthX, this.nominalWidthX);
}

class _FdRange {
  final int first;
  final int fd;

  const _FdRange(this.first, this.fd);
}

class _CffIndex {
  final List<Uint8List> items;
  final int end;

  const _CffIndex(this.items, this.end);
}

class _Type2Frame {
  final Uint8List data;
  int position;

  _Type2Frame(this.data, this.position);
}

class _Type2Interpreter {
  _Type2Interpreter({
    required Uint8List charString,
    required List<Uint8List> localSubrs,
    required List<Uint8List> globalSubrs,
  }) : _localSubrs = localSubrs,
       _globalSubrs = globalSubrs {
    _frames.add(_Type2Frame(charString, 0));
  }

  static const int _maxSubrDepth = 32;

  final List<Uint8List> _localSubrs;
  final List<Uint8List> _globalSubrs;
  final List<_Type2Frame> _frames = [];
  final List<double> _stack = [];
  final List<double> _transient = List<double>.filled(32, 0.0);
  final List<OutlineContour> _contours = [];

  List<OutlineCommand> _commands = [];
  bool _open = false;
  bool _ended = false;
  bool _widthHandled = false;
  double _width = 0;
  int _stems = 0;
  double _x = 0;
  double _y = 0;
  double _startX = 0;
  double _startY = 0;

  CffGlyph run() {
    while (_frames.isNotEmpty) {
      final frame = _frames.last;
      if (frame.position >= frame.data.length) {
        throw FontBinaryException(
          _frames.length == 1
              ? 'Charstring CFF sem endchar.'
              : 'Subrotina CFF sem return.',
        );
      }
      final byte = frame.data[frame.position];
      if (byte < 32 && byte != 28) {
        frame.position++;
        _execute(byte);
        if (_ended) break;
      } else {
        _number(frame);
      }
    }
    if (!_ended) {
      throw const FontBinaryException('Charstring CFF sem endchar.');
    }
    return CffGlyph(OutlineGlyph(List.unmodifiable(_contours)), _width);
  }

  void _execute(int operator) {
    switch (operator) {
      case 1:
      case 3:
      case 18:
      case 23:
        _stem();
      case 4:
        _move(false, true);
      case 5:
        _rlineTo();
      case 6:
        _lineAlternating(false);
      case 7:
        _lineAlternating(true);
      case 8:
        _rrcurveto();
      case 9:
        _close();
      case 10:
        _callSubr(false);
      case 11:
        _return();
      case 12:
        _escape();
      case 14:
        _endChar();
      case 19:
      case 20:
        _hintMask();
      case 21:
        _move(true, true);
      case 22:
        _move(true, false);
      case 24:
        _rcurveline();
      case 25:
        _rlinecurve();
      case 26:
        _vvcurveto();
      case 27:
        _hhcurveto();
      case 29:
        _callSubr(true);
      case 30:
        _vhcurveto();
      case 31:
        _hvcurveto();
      default:
        throw FontBinaryException('Operador Type2 não suportado ($operator).');
    }
  }

  void _number(_Type2Frame frame) {
    final data = frame.data;
    final position = frame.position;
    final byte = data[position];
    if (byte == 28) {
      if (position + 2 >= data.length) {
        throw const FontBinaryException('Número Type2 truncado.');
      }
      final value = (data[position + 1] << 8) | data[position + 2];
      _push((value >= 0x8000 ? value - 0x10000 : value).toDouble());
      frame.position += 3;
    } else if (byte == 255) {
      if (position + 4 >= data.length) {
        throw const FontBinaryException('Número Type2 truncado.');
      }
      final raw = readUint32(data, position + 1);
      final signed = raw >= 0x80000000 ? raw - 0x100000000 : raw;
      _push(signed / 65536.0);
      frame.position += 5;
    } else if (byte >= 32 && byte <= 246) {
      _push((byte - 139).toDouble());
      frame.position++;
    } else if (byte >= 247 && byte <= 250) {
      if (position + 1 >= data.length) {
        throw const FontBinaryException('Número Type2 truncado.');
      }
      _push(((byte - 247) * 256 + data[position + 1] + 108).toDouble());
      frame.position += 2;
    } else if (byte >= 251 && byte <= 254) {
      if (position + 1 >= data.length) {
        throw const FontBinaryException('Número Type2 truncado.');
      }
      _push((-(byte - 251) * 256 - data[position + 1] - 108).toDouble());
      frame.position += 2;
    } else {
      throw FontBinaryException('Número Type2 inválido ($byte).');
    }
  }

  void _push(double value) {
    if (_stack.length >= 513) {
      throw const FontBinaryException('Pilha Type2 excedeu o limite.');
    }
    _stack.add(value);
  }

  void _ensureWidth(bool evenOdd) {
    if (_widthHandled) return;
    _widthHandled = true;
    final parity = _stack.length & 1;
    if (parity != (evenOdd ? 1 : 0) && _stack.isNotEmpty) {
      _width = _stack.removeAt(0);
    } else {
      _width = 0;
    }
  }

  void _stem() {
    _ensureWidth(false);
    if (_stack.length.isOdd) {
      throw const FontBinaryException('Hints CFF com argumentos ímpares.');
    }
    _stems += _stack.length ~/ 2;
    _stack.clear();
  }

  void _hintMask() {
    _ensureWidth(false);
    if (_stack.length.isOdd) {
      throw const FontBinaryException('Hintmask CFF com argumentos ímpares.');
    }
    _stems += _stack.length ~/ 2;
    _stack.clear();
    final frame = _frames.last;
    frame.position += (_stems + 7) ~/ 8;
    if (frame.position > frame.data.length) {
      throw const FontBinaryException('Máscara de hints CFF truncada.');
    }
  }

  void _move(bool horizontal, bool vertical) {
    _ensureWidth(!(horizontal && vertical));
    final expected = horizontal && vertical ? 2 : 1;
    if (_stack.length != expected) {
      throw const FontBinaryException('Operador de movimento CFF inválido.');
    }
    final dx = horizontal ? _stack[0] : 0.0;
    final dy = vertical ? (horizontal ? _stack[1] : _stack[0]) : 0.0;
    _stack.clear();
    if (_open) _finishContour();
    _x += dx;
    _y += dy;
    _startX = _x;
    _startY = _y;
    _commands = [];
    _open = true;
  }

  void _rlineTo() {
    _ensureWidth(false);
    if (_stack.length.isOdd) {
      throw const FontBinaryException('rlineto CFF com argumentos ímpares.');
    }
    for (var index = 0; index < _stack.length; index += 2) {
      _ensureOpen();
      _x += _stack[index];
      _y += _stack[index + 1];
      _commands.add(OutlineLine(_x, _y));
    }
    _stack.clear();
  }

  void _lineAlternating(bool verticalFirst) {
    if (!_widthHandled) _widthHandled = true;
    var vertical = verticalFirst;
    for (final value in _stack) {
      _ensureOpen();
      if (vertical) {
        _y += value;
      } else {
        _x += value;
      }
      _commands.add(OutlineLine(_x, _y));
      vertical = !vertical;
    }
    _stack.clear();
  }

  void _rrcurveto() {
    _ensureWidth(false);
    if (_stack.isEmpty || _stack.length % 6 != 0) {
      throw const FontBinaryException(
        'rrcurveto CFF com argumentos inválidos.',
      );
    }
    for (var index = 0; index < _stack.length; index += 6) {
      _curveRel(
        _stack[index],
        _stack[index + 1],
        _stack[index + 2],
        _stack[index + 3],
        _stack[index + 4],
        _stack[index + 5],
      );
    }
    _stack.clear();
  }

  void _rcurveline() {
    _ensureWidth(false);
    if (_stack.length < 8 || (_stack.length - 2) % 6 != 0) {
      throw const FontBinaryException(
        'rcurveline CFF com argumentos inválidos.',
      );
    }
    final curveArgs = _stack.length - 2;
    for (var index = 0; index < curveArgs; index += 6) {
      _curveRel(
        _stack[index],
        _stack[index + 1],
        _stack[index + 2],
        _stack[index + 3],
        _stack[index + 4],
        _stack[index + 5],
      );
    }
    _ensureOpen();
    _x += _stack[curveArgs];
    _y += _stack[curveArgs + 1];
    _commands.add(OutlineLine(_x, _y));
    _stack.clear();
  }

  void _rlinecurve() {
    _ensureWidth(false);
    if (_stack.length < 8 || (_stack.length - 6) % 2 != 0) {
      throw const FontBinaryException(
        'rlinecurve CFF com argumentos inválidos.',
      );
    }
    final lineArgs = _stack.length - 6;
    for (var index = 0; index < lineArgs; index += 2) {
      _ensureOpen();
      _x += _stack[index];
      _y += _stack[index + 1];
      _commands.add(OutlineLine(_x, _y));
    }
    _curveRel(
      _stack[lineArgs],
      _stack[lineArgs + 1],
      _stack[lineArgs + 2],
      _stack[lineArgs + 3],
      _stack[lineArgs + 4],
      _stack[lineArgs + 5],
    );
    _stack.clear();
  }

  void _vvcurveto() {
    _ensureWidth(false);
    var index = 0;
    var dx1 = 0.0;
    if (_stack.length.isOdd) {
      dx1 = _stack[0];
      index = 1;
    }
    if ((_stack.length - index) % 4 != 0) {
      throw const FontBinaryException(
        'vvcurveto CFF com argumentos inválidos.',
      );
    }
    while (index < _stack.length) {
      _curveRel(
        dx1,
        _stack[index],
        _stack[index + 1],
        _stack[index + 2],
        0,
        _stack[index + 3],
      );
      dx1 = 0;
      index += 4;
    }
    _stack.clear();
  }

  void _hhcurveto() {
    _ensureWidth(false);
    var index = 0;
    var dy1 = 0.0;
    if (_stack.length.isOdd) {
      dy1 = _stack[0];
      index = 1;
    }
    if ((_stack.length - index) % 4 != 0) {
      throw const FontBinaryException(
        'hhcurveto CFF com argumentos inválidos.',
      );
    }
    while (index < _stack.length) {
      _curveRel(
        _stack[index],
        dy1,
        _stack[index + 1],
        _stack[index + 2],
        _stack[index + 3],
        0,
      );
      dy1 = 0;
      index += 4;
    }
    _stack.clear();
  }

  void _vhcurveto() {
    _ensureWidth(false);
    var rest = List<double>.from(_stack);
    _stack.clear();
    var vertical = true;
    while (rest.isNotEmpty) {
      rest = vertical ? _vcurvetoGroup(rest) : _hcurvetoGroup(rest);
      vertical = !vertical;
    }
  }

  void _hvcurveto() {
    _ensureWidth(false);
    var rest = List<double>.from(_stack);
    _stack.clear();
    var vertical = false;
    while (rest.isNotEmpty) {
      rest = vertical ? _vcurvetoGroup(rest) : _hcurvetoGroup(rest);
      vertical = !vertical;
    }
  }

  List<double> _vcurvetoGroup(List<double> args) {
    if (args.length < 4) {
      throw const FontBinaryException(
        'vhcurveto CFF com argumentos inválidos.',
      );
    }
    final dya = args[0];
    final dxb = args[1];
    final dyb = args[2];
    final dxc = args[3];
    var rest = args.sublist(4);
    var dyc = 0.0;
    if (rest.length == 1) {
      dyc = rest[0];
      rest = const [];
    } else if (rest.isNotEmpty && rest.length < 4) {
      throw const FontBinaryException(
        'vhcurveto CFF com argumentos inválidos.',
      );
    }
    _curveRel(0, dya, dxb, dyb, dxc, dyc);
    return rest;
  }

  List<double> _hcurvetoGroup(List<double> args) {
    if (args.length < 4) {
      throw const FontBinaryException(
        'hvcurveto CFF com argumentos inválidos.',
      );
    }
    final dxa = args[0];
    final dxb = args[1];
    final dyb = args[2];
    final dyc = args[3];
    var rest = args.sublist(4);
    var dxc = 0.0;
    if (rest.length == 1) {
      dxc = rest[0];
      rest = const [];
    } else if (rest.isNotEmpty && rest.length < 4) {
      throw const FontBinaryException(
        'hvcurveto CFF com argumentos inválidos.',
      );
    }
    _curveRel(dxa, 0, dxb, dyb, dxc, dyc);
    return rest;
  }

  void _curveRel(
    double dx1,
    double dy1,
    double dx2,
    double dy2,
    double dx3,
    double dy3,
  ) {
    _ensureOpen();
    final x1 = _x + dx1;
    final y1 = _y + dy1;
    final x2 = x1 + dx2;
    final y2 = y1 + dy2;
    final x = x2 + dx3;
    final y = y2 + dy3;
    _commands.add(OutlineCubic(x1, y1, x2, y2, x, y));
    _x = x;
    _y = y;
  }

  void _close() {
    if (_open) _finishContour();
    _stack.clear();
  }

  void _callSubr(bool global) {
    final index = _popInt();
    final subrs = global ? _globalSubrs : _localSubrs;
    if (subrs.isEmpty) {
      throw FontBinaryException(
        'Charstring CFF chama ${global ? "gsubr" : "subr"} sem subrotinas.',
      );
    }
    final bias = subrs.length < 1240
        ? 107
        : (subrs.length < 33900 ? 1131 : 32768);
    final resolved = index + bias;
    if (resolved < 0 || resolved >= subrs.length) {
      throw FontBinaryException('Subrotina CFF fora do intervalo ($index).');
    }
    if (_frames.length >= _maxSubrDepth) {
      throw const FontBinaryException('Subrotinas CFF aninhadas demais.');
    }
    _frames.add(_Type2Frame(subrs[resolved], 0));
  }

  void _return() {
    if (_frames.length <= 1) {
      throw const FontBinaryException('return CFF fora de subrotina.');
    }
    _frames.removeLast();
  }

  void _endChar() {
    _ensureWidth(false);
    if (_stack.length == 4) {
      throw const FontBinaryException(
        'endchar com seac (glifo composto) ainda não é suportado.',
      );
    }
    if (_stack.isNotEmpty) {
      throw const FontBinaryException('endchar CFF com argumentos inválidos.');
    }
    if (_open) _finishContour();
    _ended = true;
    _frames.clear();
  }

  void _escape() {
    final frame = _frames.last;
    if (frame.position >= frame.data.length) {
      throw const FontBinaryException('Operador escapado CFF truncado.');
    }
    final operator = frame.data[frame.position++];
    switch (operator) {
      case 0:
        break;
      case 1:
      case 2:
        _ensureWidth(false);
        _stack.clear();
      case 3:
        _binaryLogic((a, b) => a != 0 && b != 0);
      case 4:
        _binaryLogic((a, b) => a != 0 || b != 0);
      case 5:
        _unaryLogic((value) => value == 0);
      case 9:
        _unaryMath((value) => value.abs());
      case 10:
        _binaryMath((a, b) => a + b);
      case 11:
        _binaryMath((a, b) => a - b);
      case 12:
        _binaryMath((a, b) => b == 0 ? 0 : a / b);
      case 14:
        _unaryMath((value) => -value);
      case 15:
        _binaryLogic((a, b) => a == b);
      case 18:
        _pop();
      case 20:
        final index = _popInt();
        final value = _pop();
        if (index < 0 || index >= _transient.length) {
          throw const FontBinaryException('Índice put CFF inválido.');
        }
        _transient[index] = value;
      case 21:
        final index = _popInt();
        if (index < 0 || index >= _transient.length) {
          throw const FontBinaryException('Índice get CFF inválido.');
        }
        _push(_transient[index]);
      case 22:
        _ifelse();
      case 23:
        _push(0.5);
      case 24:
        _binaryMath((a, b) => a * b);
      case 26:
        _unaryMath((value) => value < 0 ? 0 : _sqrt(value));
      case 27:
        final value = _pop();
        _push(value);
        _push(value);
      case 28:
        if (_stack.length < 2) {
          throw const FontBinaryException('exch CFF com pilha insuficiente.');
        }
        final last = _stack.removeLast();
        final previous = _stack.removeLast();
        _push(last);
        _push(previous);
      case 29:
        final index = _popInt();
        if (index < 0) {
          if (_stack.isEmpty) {
            throw const FontBinaryException('index CFF fora do intervalo.');
          }
          _push(_stack.last);
        } else {
          if (index >= _stack.length) {
            throw const FontBinaryException('index CFF fora do intervalo.');
          }
          _push(_stack[_stack.length - 1 - index]);
        }
      case 30:
        _roll();
      case 34:
        _flex(34);
      case 35:
        _flex(35);
      case 36:
        _flex(36);
      case 37:
        _flex(37);
      default:
        throw FontBinaryException(
          'Operador Type2 escapado não suportado (12 $operator).',
        );
    }
  }

  void _flex(int operator) {
    switch (operator) {
      case 34:
        _requireStack(7);
        final dx1 = _stack[0];
        final dx2 = _stack[1];
        final dy2 = _stack[2];
        final dx3 = _stack[3];
        final dx4 = _stack[4];
        final dx5 = _stack[5];
        final dx6 = _stack[6];
        _curveRel(dx1, 0, dx2, dy2, dx3, 0);
        _curveRel(dx4, 0, dx5, -dy2, dx6, 0);
      case 35:
        _requireStack(13);
        _curveRel(
          _stack[0],
          _stack[1],
          _stack[2],
          _stack[3],
          _stack[4],
          _stack[5],
        );
        _curveRel(
          _stack[6],
          _stack[7],
          _stack[8],
          _stack[9],
          _stack[10],
          _stack[11],
        );
      case 36:
        _requireStack(9);
        final dx1 = _stack[0];
        final dy1 = _stack[1];
        final dx2 = _stack[2];
        final dy2 = _stack[3];
        final dx3 = _stack[4];
        final dx4 = _stack[5];
        final dx5 = _stack[6];
        final dy5 = _stack[7];
        final dx6 = _stack[8];
        final dy6 = -(dy1 + dy2 + dy5);
        _curveRel(dx1, dy1, dx2, dy2, dx3, 0);
        _curveRel(dx4, 0, dx5, dy5, dx6, dy6);
      case 37:
        _requireStack(11);
        final dx1 = _stack[0];
        final dy1 = _stack[1];
        final dx2 = _stack[2];
        final dy2 = _stack[3];
        final dx3 = _stack[4];
        final dy3 = _stack[5];
        final dx4 = _stack[6];
        final dy4 = _stack[7];
        final dx5 = _stack[8];
        final dy5 = _stack[9];
        final d6 = _stack[10];
        final dx = dx1 + dx2 + dx3 + dx4 + dx5;
        final dy = dy1 + dy2 + dy3 + dy4 + dy5;
        final dx6 = dx.abs() > dy.abs() ? d6 : -dx;
        final dy6 = dx.abs() > dy.abs() ? -dy : d6;
        _curveRel(dx1, dy1, dx2, dy2, dx3, dy3);
        _curveRel(dx4, dy4, dx5, dy5, dx6, dy6);
    }
    _stack.clear();
  }

  void _requireStack(int count) {
    if (_stack.length != count) {
      throw FontBinaryException(
        'Operador flex CFF esperava $count argumentos '
        '(${_stack.length} recebidos).',
      );
    }
  }

  void _binaryMath(double Function(double, double) operation) {
    final b = _pop();
    final a = _pop();
    _push(operation(a, b));
  }

  void _unaryMath(double Function(double) operation) {
    _push(operation(_pop()));
  }

  void _binaryLogic(bool Function(double, double) operation) {
    final b = _pop();
    final a = _pop();
    _push(operation(a, b) ? 1 : 0);
  }

  void _unaryLogic(bool Function(double) operation) {
    _push(operation(_pop()) ? 1 : 0);
  }

  double _pop() {
    if (_stack.isEmpty) {
      throw const FontBinaryException('Pilha Type2 vazia.');
    }
    return _stack.removeLast();
  }

  int _popInt() {
    final value = _pop();
    final rounded = value.roundToDouble();
    if ((value - rounded).abs() > 1e-9) {
      throw const FontBinaryException('Índice Type2 não inteiro.');
    }
    return rounded.toInt();
  }

  void _ifelse() {
    final v2 = _pop();
    final v1 = _pop();
    final s2 = _pop();
    final s1 = _pop();
    _push(v1 <= v2 ? s1 : s2);
  }

  void _roll() {
    final amount = _popInt();
    final count = _popInt();
    if (count < 0 || count > _stack.length) {
      throw const FontBinaryException('roll CFF fora do intervalo.');
    }
    if (count == 0) return;
    final normalized = amount % count;
    if (normalized == 0) return;
    final start = _stack.length - count;
    final slice = _stack.sublist(start);
    final rotated = <double>[
      ...slice.sublist(count - normalized),
      ...slice.sublist(0, count - normalized),
    ];
    _stack.setRange(start, _stack.length, rotated);
  }

  double _sqrt(double value) {
    if (value == 0) return 0;
    var guess = value;
    for (var iteration = 0; iteration < 32; iteration++) {
      final next = (guess + value / guess) / 2;
      if ((next - guess).abs() < 1e-12) return next;
      guess = next;
    }
    return guess;
  }

  void _ensureOpen() {
    if (_open) return;
    _startX = _x;
    _startY = _y;
    _commands = [];
    _open = true;
  }

  void _finishContour() {
    _contours.add(
      OutlineContour(_startX, _startY, List.unmodifiable(_commands)),
    );
    _commands = [];
    _open = false;
  }
}
