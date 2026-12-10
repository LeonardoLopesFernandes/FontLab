import 'dart:typed_data';

import 'engine_binary_exception.dart';

class ByteReader {
  final Uint8List bytes;
  int offset;

  ByteReader(this.bytes, {this.offset = 0});

  int get length => bytes.length;
  int get remaining => bytes.length - offset;
  bool get atEnd => offset >= bytes.length;

  void _ensure(int count) {
    if (offset + count > bytes.length) {
      throw FontBinaryException(
        'Leitura fora dos limites: $offset + $count > ${bytes.length}',
      );
    }
  }

  int readUint8() {
    _ensure(1);
    return bytes[offset++];
  }

  int readUint16() {
    _ensure(2);
    final value = (bytes[offset] << 8) | bytes[offset + 1];
    offset += 2;
    return value;
  }

  int readInt16() {
    final value = readUint16();
    return value >= 0x8000 ? value - 0x10000 : value;
  }

  int readUint32() {
    _ensure(4);
    final value =
        (bytes[offset] << 24) |
        (bytes[offset + 1] << 16) |
        (bytes[offset + 2] << 8) |
        bytes[offset + 3];
    offset += 4;
    return value;
  }

  String readTag() {
    _ensure(4);
    final value = String.fromCharCodes(bytes.sublist(offset, offset + 4));
    offset += 4;
    return value;
  }

  Uint8List readBytes(int count) {
    _ensure(count);
    final value = Uint8List.fromList(
      Uint8List.sublistView(bytes, offset, offset + count),
    );
    offset += count;
    return value;
  }

  void skip(int count) {
    _ensure(count);
    offset += count;
  }
}
