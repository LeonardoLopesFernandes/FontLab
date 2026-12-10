import 'dart:typed_data';

int align4(int value) => (value + 3) & ~3;

int readUint16(Uint8List bytes, int offset) =>
    (bytes[offset] << 8) | bytes[offset + 1];

int readUint32(Uint8List bytes, int offset) =>
    (bytes[offset] << 24) |
    (bytes[offset + 1] << 16) |
    (bytes[offset + 2] << 8) |
    bytes[offset + 3];

void writeUint16(Uint8List bytes, int offset, int value) {
  bytes[offset] = (value >> 8) & 0xFF;
  bytes[offset + 1] = value & 0xFF;
}

void writeUint32(Uint8List bytes, int offset, int value) {
  bytes[offset] = (value >> 24) & 0xFF;
  bytes[offset + 1] = (value >> 16) & 0xFF;
  bytes[offset + 2] = (value >> 8) & 0xFF;
  bytes[offset + 3] = value & 0xFF;
}

void writeTag(Uint8List bytes, int offset, String tag) {
  for (var i = 0; i < 4; i++) {
    bytes[offset + i] = i < tag.length ? tag.codeUnitAt(i) : 0x20;
  }
}

String readTagAt(Uint8List bytes, int offset) =>
    String.fromCharCodes(bytes.sublist(offset, offset + 4));

int checksum(Uint8List data) {
  var sum = 0;
  final length = data.length;
  for (var i = 0; i < length; i += 4) {
    var word = 0;
    for (var j = 0; j < 4; j++) {
      final index = i + j;
      word = (word << 8) | (index < length ? data[index] : 0);
    }
    sum = (sum + word) & 0xFFFFFFFF;
  }
  return sum;
}
