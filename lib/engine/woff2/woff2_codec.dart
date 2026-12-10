import 'dart:typed_data';

import 'package:brotli_fast/brotli_fast.dart';

import '../binary/byte_ops.dart';
import '../binary/engine_binary_exception.dart';
import '../sfnt/sfnt_font.dart';

const int woff2Signature = 0x774F4632;
const int _woff2HeaderSize = 48;

const List<String> _knownTags = [
  'cmap',
  'head',
  'hhea',
  'hmtx',
  'maxp',
  'name',
  'OS/2',
  'post',
  'cvt ',
  'fpgm',
  'glyf',
  'loca',
  'prep',
  'CFF ',
  'VORG',
  'EBDT',
  'EBLC',
  'gasp',
  'hdmx',
  'kern',
  'LTSH',
  'PCLT',
  'VDMX',
  'vhea',
  'vmtx',
  'BASE',
  'GDEF',
  'GPOS',
  'GSUB',
  'EBSC',
  'JSTF',
  'MATH',
  'CBDT',
  'CBLC',
  'COLR',
  'CPAL',
  'SVG ',
  'sbix',
  'acnt',
  'avar',
  'bdat',
  'bloc',
  'bsln',
  'cvar',
  'fdsc',
  'feat',
  'fmtx',
  'fvar',
  'gvar',
  'hsty',
  'just',
  'lcar',
  'mort',
  'morx',
  'opbd',
  'prop',
  'trak',
  'Zapf',
  'Silf',
  'Glat',
  'Gloc',
  'Feat',
  'Sill',
];

class Woff2Codec {
  const Woff2Codec();

  Uint8List encode(SfntFont font, {int quality = 9}) {
    final tables = <String, Uint8List>{
      for (final entry in font.tables.entries)
        entry.key: Uint8List.fromList(entry.value),
    };
    tables.remove('DSIG');
    final head = tables['head'];
    if (head != null && head.length >= 18) {
      writeUint16(head, 16, readUint16(head, 16) | 0x0800);
    }

    final canonical = SfntFont(flavor: font.flavor, tables: tables);
    final sfntBytes = canonical.serialize();

    final tags = tables.keys.toList()..sort();
    if (tags.contains('glyf') && tags.contains('loca')) {
      tags.remove('loca');
      tags.insert(tags.indexOf('glyf') + 1, 'loca');
    }

    final stream = BytesBuilder(copy: false);
    final directory = BytesBuilder(copy: false);
    for (final tag in tags) {
      final data = tables[tag]!;
      final tagIndex = _knownTags.indexOf(tag);
      final transformed = tag == 'glyf' || tag == 'loca';
      final flags = (tagIndex < 0 ? 63 : tagIndex) | (transformed ? 0xC0 : 0);
      directory.addByte(flags);
      if (tagIndex < 0) {
        final encoded = Uint8List(4);
        writeTag(encoded, 0, tag);
        directory.add(encoded);
      }
      _writeBase128(directory, data.length);
      stream.add(data);
    }

    final compressed = Uint8List.fromList(
      brotliEncode(stream.takeBytes(), quality: quality),
    );
    final directoryBytes = directory.takeBytes();
    final totalLength =
        _woff2HeaderSize + directoryBytes.length + compressed.length;

    final output = Uint8List(totalLength);
    writeUint32(output, 0, woff2Signature);
    writeUint32(output, 4, canonical.flavor);
    writeUint32(output, 8, totalLength);
    writeUint16(output, 12, tags.length);
    writeUint16(output, 14, 0);
    writeUint32(output, 16, sfntBytes.length);
    writeUint32(output, 20, compressed.length);
    final revision = head != null && head.length >= 8 ? readUint32(head, 4) : 0;
    writeUint16(output, 24, (revision >> 16) & 0xFFFF);
    writeUint16(output, 26, revision & 0xFFFF);
    output.setRange(
      _woff2HeaderSize,
      _woff2HeaderSize + directoryBytes.length,
      directoryBytes,
    );
    output.setRange(
      _woff2HeaderSize + directoryBytes.length,
      totalLength,
      compressed,
    );
    return output;
  }

  SfntFont decode(Uint8List bytes) {
    throw const FontBinaryException(
      'A leitura de arquivos WOFF2 ainda não é suportada.',
    );
  }

  void _writeBase128(BytesBuilder output, int value) {
    if (value < 0) {
      throw const FontBinaryException('Valor UIntBase128 negativo.');
    }
    final bytes = <int>[value & 0x7F];
    var remaining = value >> 7;
    while (remaining > 0) {
      bytes.add((remaining & 0x7F) | 0x80);
      remaining >>= 7;
    }
    for (var i = bytes.length - 1; i >= 0; i--) {
      output.addByte(bytes[i]);
    }
  }
}
