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
  CffFont._(this._charStrings);

  final List<Uint8List> _charStrings;

  static CffFont parse(Uint8List data) {
    if (data.length < 4) {
      throw const FontBinaryException('Tabela CFF pequena demais.');
    }
    if (data[0] != 1) {
      throw FontBinaryException('Versão CFF não suportada (${data[0]}).');
    }
    final headerSize = data[2];
    final nameIndex = _readIndex(data, headerSize);
    final topIndex = _readIndex(data, nameIndex.end);
    if (topIndex.items.isEmpty) {
      throw const FontBinaryException('CFF sem Top DICT.');
    }
    final top = _parseDict(topIndex.items.first);

    final charStringsOffset = _firstInt(top, 17);
    if (charStringsOffset == null) {
      throw const FontBinaryException('CFF sem CharStrings.');
    }
    final charStrings = _readIndex(data, charStringsOffset);

    return CffFont._(charStrings.items);
  }

  int get glyphCount => _charStrings.length;

  CffGlyph glyph(int glyphIndex) {
    if (glyphIndex < 0 || glyphIndex >= _charStrings.length) {
      throw FontBinaryException('Glifo CFF fora do intervalo ($glyphIndex).');
    }
    return _Type2Interpreter(_charStrings[glyphIndex]).run();
  }

  static int? _firstInt(Map<int, List<double>> dict, int operator) {
    final values = dict[operator];
    if (values == null || values.isEmpty) return null;
    return values.last.toInt();
  }

  static _CffIndex _readIndex(Uint8List data, int offset) {
    if (offset + 2 > data.length) {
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
    for (var i = 0; i <= count; i++) {
      if (cursor + offSize > data.length) {
        throw const FontBinaryException('Offsets CFF truncados.');
      }
      var value = 0;
      for (var j = 0; j < offSize; j++) {
        value = (value << 8) | data[cursor + j];
      }
      offsets.add(value);
      cursor += offSize;
    }
    final dataStart = cursor;
    final items = <Uint8List>[];
    for (var i = 0; i < count; i++) {
      final start = dataStart - 1 + offsets[i];
      final end = dataStart - 1 + offsets[i + 1];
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
}

class _CffIndex {
  final List<Uint8List> items;
  final int end;

  const _CffIndex(this.items, this.end);
}

class _Type2Interpreter {
  _Type2Interpreter(this._data);

  final Uint8List _data;
  int _position = 0;
  final _stack = <double>[];
  bool _widthHandled = false;
  double _width = 0;
  int _stems = 0;
  double _x = 0;
  double _y = 0;
  double _startX = 0;
  double _startY = 0;
  bool _open = false;
  List<OutlineCommand> _commands = [];
  final _contours = <OutlineContour>[];

  CffGlyph run() {
    while (_position < _data.length) {
      final byte = _data[_position];
      if (byte < 32 && byte != 28) {
        _position++;
        switch (byte) {
          case 1:
          case 3:
          case 18:
          case 23:
            _stem();
          case 19:
          case 20:
            _hintMask();
          case 4:
            _move(false, true);
          case 5:
            _line();
          case 6:
            _lineAlternating(false);
          case 7:
            _lineAlternating(true);
          case 8:
            _curve();
          case 9:
            _close();
          case 10:
          case 29:
            throw const FontBinaryException(
              'Subrotinas CFF ainda não são suportadas.',
            );
          case 12:
            _escape();
          case 14:
            _endChar();
            return CffGlyph(_finish(), _width);
          case 21:
            _move(true, true);
          case 22:
            _move(true, false);
          default:
            throw FontBinaryException('Operador Type2 não suportado ($byte).');
        }
      } else {
        _number();
      }
    }
    throw const FontBinaryException('Charstring sem endchar.');
  }

  OutlineGlyph _finish() {
    if (_open) {
      _finishContour();
    }
    return OutlineGlyph(List.unmodifiable(_contours));
  }

  void _finishContour() {
    _contours.add(
      OutlineContour(_startX, _startY, List.unmodifiable(_commands)),
    );
    _commands = [];
    _open = false;
  }

  void _ensureWidth({required bool even}) {
    if (_widthHandled) return;
    _widthHandled = true;
    if (_stack.length.isOdd != even && _stack.isNotEmpty) {
      _width = _stack.removeAt(0);
    }
  }

  void _stem() {
    _ensureWidth(even: true);
    _stems += _stack.length ~/ 2;
    _stack.clear();
  }

  void _hintMask() {
    _ensureWidth(even: true);
    _stems += _stack.length ~/ 2;
    _stack.clear();
    final bytes = (_stems + 7) ~/ 8;
    _position += bytes;
    if (_position > _data.length) {
      throw const FontBinaryException('Máscara de hints CFF truncada.');
    }
  }

  void _move(bool horizontal, bool vertical) {
    _ensureWidth(even: false);
    if (_open) _finishContour();
    final expected = horizontal && vertical ? 2 : 1;
    if (_stack.length != expected) {
      throw const FontBinaryException('Operador de movimento inválido.');
    }
    var dx = 0.0;
    var dy = 0.0;
    if (horizontal) dx = _stack[0];
    if (vertical) dy = _stack[horizontal ? 1 : 0];
    _x += dx;
    _y += dy;
    _startX = _x;
    _startY = _y;
    _commands = [];
    _open = true;
    _stack.clear();
  }

  void _line() {
    if (_stack.length.isOdd) {
      throw const FontBinaryException('rlineto com argumentos ímpares.');
    }
    for (var i = 0; i + 1 < _stack.length; i += 2) {
      _x += _stack[i];
      _y += _stack[i + 1];
      _commands.add(OutlineLine(_x, _y));
    }
    _stack.clear();
  }

  void _lineAlternating(bool verticalFirst) {
    var vertical = verticalFirst;
    for (final value in _stack) {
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

  void _curve() {
    if (_stack.length % 6 != 0) {
      throw const FontBinaryException('rrcurveto com argumentos inválidos.');
    }
    for (var i = 0; i + 5 < _stack.length; i += 6) {
      final x1 = _x + _stack[i];
      final y1 = _y + _stack[i + 1];
      final x2 = x1 + _stack[i + 2];
      final y2 = y1 + _stack[i + 3];
      final x = x2 + _stack[i + 4];
      final y = y2 + _stack[i + 5];
      _commands.add(OutlineCubic(x1, y1, x2, y2, x, y));
      _x = x;
      _y = y;
    }
    _stack.clear();
  }

  void _close() {
    if (_open) {
      _commands.add(const OutlineClose());
      _x = _startX;
      _y = _startY;
    }
    _stack.clear();
  }

  void _endChar() {
    _ensureWidth(even: true);
    _stack.clear();
  }

  void _escape() {
    if (_position >= _data.length) {
      throw const FontBinaryException('Operador escapado truncado.');
    }
    final operator = _data[_position++];
    if (operator == 34 || operator == 35 || operator == 36 || operator == 37) {
      _flex(operator);
      return;
    }
    throw FontBinaryException(
      'Operador Type2 escapado não suportado (12 $operator).',
    );
  }

  void _flex(int operator) {
    if (operator == 35) {
      if (_stack.length != 13) {
        throw const FontBinaryException('flex com argumentos inválidos.');
      }
      _flexCurve(0, 6);
      _flexCurve(6, 12);
      _x += _stack[12];
      _y += _stack[12];
      _stack.clear();
      return;
    }
    if (operator == 34) {
      if (_stack.length != 7) {
        throw const FontBinaryException('hflex com argumentos inválidos.');
      }
      final y0 = _y;
      final y1 = _y + _stack[2];
      final x1 = _x + _stack[0];
      final x2 = x1 + _stack[1];
      final x3 = x2 + _stack[3];
      final x4 = x3 + _stack[4];
      final x5 = x4 + _stack[5];
      final x6 = x5 + _stack[6];
      _commands.add(OutlineCubic(x1, y0, x2, y1, x3, y1));
      _commands.add(OutlineCubic(x4, y1, x5, y0, x6, y0));
      _x = x6;
      _y = y0;
      _stack.clear();
      return;
    }
    if (operator == 36) {
      if (_stack.length != 9) {
        throw const FontBinaryException('hflex1 com argumentos inválidos.');
      }
      final y0 = _y;
      final x1 = _x + _stack[0];
      final y1 = y0 + _stack[1];
      final x2 = x1 + _stack[2];
      final y2 = y1 + _stack[3];
      final x3 = x2 + _stack[4];
      final y3 = y2;
      final x4 = x3 + _stack[5];
      final x5 = x4 + _stack[6];
      final y5 = y3 + _stack[7];
      final x6 = x5 + _stack[8];
      _commands.add(OutlineCubic(x1, y1, x2, y2, x3, y3));
      _commands.add(OutlineCubic(x4, y3, x5, y5, x6, y0));
      _x = x6;
      _y = y0;
      _stack.clear();
      return;
    }
    if (_stack.length != 11) {
      throw const FontBinaryException('flex1 com argumentos inválidos.');
    }
    var dx = 0.0;
    var dy = 0.0;
    for (var i = 0; i < 10; i += 2) {
      dx += _stack[i];
      dy += _stack[i + 1];
    }
    final lastX = dx + _stack[10];
    final lastY = dy;
    final startX = _x;
    final startY = _y;
    final x1 = startX + _stack[0];
    final y1 = startY + _stack[1];
    final x2 = x1 + _stack[2];
    final y2 = y1 + _stack[3];
    final x3 = x2 + _stack[4];
    final y3 = y2 + _stack[5];
    final x4 = x3 + _stack[6];
    final y4 = y3 + _stack[7];
    final x5 = x4 + _stack[8];
    final y5 = y4 + _stack[9];
    _commands.add(OutlineCubic(x1, y1, x2, y2, x3, y3));
    _commands.add(OutlineCubic(x4, y4, x5, y5, startX + lastX, startY + lastY));
    _x = startX + lastX;
    _y = startY + lastY;
    _stack.clear();
  }

  void _flexCurve(int start, int end) {
    final x1 = _x + _stack[start];
    final y1 = _y + _stack[start + 1];
    final x2 = x1 + _stack[start + 2];
    final y2 = y1 + _stack[start + 3];
    final x = x2 + _stack[start + 4];
    final y = y2 + _stack[start + 5];
    _commands.add(OutlineCubic(x1, y1, x2, y2, x, y));
    _x = x;
    _y = y;
    if (end < 12) _flexCurve(end, 12);
  }

  void _number() {
    final byte = _data[_position];
    if (byte == 28) {
      if (_position + 2 >= _data.length) {
        throw const FontBinaryException('Número Type2 truncado.');
      }
      final value = (_data[_position + 1] << 8) | _data[_position + 2];
      _stack.add((value >= 0x8000 ? value - 0x10000 : value).toDouble());
      _position += 3;
    } else if (byte == 255) {
      if (_position + 4 >= _data.length) {
        throw const FontBinaryException('Número Type2 truncado.');
      }
      final raw = readUint32(_data, _position + 1);
      final signed = raw >= 0x80000000 ? raw - 0x100000000 : raw;
      _stack.add(signed / 65536.0);
      _position += 5;
    } else if (byte >= 32 && byte <= 246) {
      _stack.add((byte - 139).toDouble());
      _position++;
    } else if (byte >= 247 && byte <= 250) {
      if (_position + 1 >= _data.length) {
        throw const FontBinaryException('Número Type2 truncado.');
      }
      _stack.add(((byte - 247) * 256 + _data[_position + 1] + 108).toDouble());
      _position += 2;
    } else if (byte >= 251 && byte <= 254) {
      if (_position + 1 >= _data.length) {
        throw const FontBinaryException('Número Type2 truncado.');
      }
      _stack.add((-(byte - 251) * 256 - _data[_position + 1] - 108).toDouble());
      _position += 2;
    } else {
      throw FontBinaryException('Número Type2 inválido ($byte).');
    }
  }
}
