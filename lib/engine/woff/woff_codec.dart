import 'dart:io';
import 'dart:typed_data';

import '../binary/byte_ops.dart';
import '../binary/byte_reader.dart';
import '../binary/engine_binary_exception.dart';
import '../sfnt/sfnt_font.dart';

const int _woffSignature = 0x774F4646;
const int _woffHeaderSize = 44;
const int _woffDirectoryEntrySize = 20;

class WoffCodec {
  const WoffCodec();

  SfntFont decode(Uint8List woffBytes) {
    if (woffBytes.length < _woffHeaderSize) {
      throw const FontBinaryException('Arquivo WOFF pequeno demais.');
    }
    final reader = ByteReader(woffBytes);
    final signature = reader.readUint32();
    if (signature != _woffSignature) {
      throw const FontBinaryException('Assinatura WOFF inválida.');
    }

    final flavor = reader.readUint32();
    reader.readUint32();
    final numTables = reader.readUint16();
    reader.readUint16();
    reader.readUint32();
    reader.readUint16();
    reader.readUint16();
    reader.readUint32();
    reader.readUint32();
    reader.readUint32();
    reader.readUint32();
    reader.readUint32();

    if (numTables == 0 || numTables > 4096) {
      throw FontBinaryException('Número de tabelas WOFF inválido: $numTables.');
    }

    final records = <_WoffTableRecord>[];
    final seen = <String>{};
    for (var i = 0; i < numTables; i++) {
      final tag = reader.readTag();
      final offset = reader.readUint32();
      final compLength = reader.readUint32();
      final origLength = reader.readUint32();
      final origChecksum = reader.readUint32();
      if (!seen.add(tag)) {
        throw FontBinaryException('Tabela WOFF duplicada: "$tag".');
      }
      if (offset < _woffHeaderSize ||
          offset + compLength > woffBytes.length ||
          compLength > origLength) {
        throw FontBinaryException(
          'Tabela WOFF "$tag" inválida (offset=$offset, comp=$compLength, orig=$origLength).',
        );
      }
      records.add(
        _WoffTableRecord(tag, offset, compLength, origLength, origChecksum),
      );
    }

    final tables = <String, Uint8List>{};
    for (final record in records) {
      final stored = Uint8List.sublistView(
        woffBytes,
        record.offset,
        record.offset + record.compLength,
      );
      Uint8List data;
      if (record.compLength < record.origLength) {
        data = Uint8List.fromList(ZLibDecoder().convert(stored));
      } else {
        data = Uint8List.fromList(stored);
      }
      if (data.length != record.origLength) {
        throw FontBinaryException(
          'Tamanho descompactado incorreto em "${record.tag}" '
          '(${data.length} != ${record.origLength}).',
        );
      }
      if (checksum(data) != record.origChecksum) {
        throw FontBinaryException(
          'Checksum inválido na tabela "${record.tag}".',
        );
      }
      tables[record.tag] = data;
    }

    return SfntFont(flavor: flavor, tables: tables);
  }

  Uint8List encode(SfntFont font) {
    final sfntBytes = font.serialize();
    final canonical = SfntFont.parse(sfntBytes);
    final tags = canonical.tables.keys.toList()..sort();
    final count = tags.length;

    final entries = <_WoffEncodedTable>[];
    var totalLength = _woffHeaderSize + count * _woffDirectoryEntrySize;
    for (final tag in tags) {
      final data = canonical.tables[tag]!;
      final compressed = Uint8List.fromList(
        ZLibCodec(level: 9).encode(data),
      );
      final useCompressed = compressed.length < data.length;
      final stored = useCompressed ? compressed : data;
      final offset = totalLength;
      entries.add(
        _WoffEncodedTable(
          tag: tag,
          offset: offset,
          compLength: stored.length,
          origLength: data.length,
          origChecksum: checksum(data),
          data: stored,
        ),
      );
      totalLength += align4(stored.length);
    }

    final output = Uint8List(totalLength);
    writeUint32(output, 0, _woffSignature);
    writeUint32(output, 4, canonical.flavor);
    writeUint32(output, 8, totalLength);
    writeUint16(output, 12, count);
    writeUint16(output, 14, 0);
    writeUint32(output, 16, sfntBytes.length);

    final head = canonical.tables['head'];
    final revision = head != null && head.length >= 8 ? readUint32(head, 4) : 0;
    writeUint16(output, 20, (revision >> 16) & 0xFFFF);
    writeUint16(output, 22, revision & 0xFFFF);

    var directoryOffset = _woffHeaderSize;
    for (final entry in entries) {
      writeTag(output, directoryOffset, entry.tag);
      writeUint32(output, directoryOffset + 4, entry.offset);
      writeUint32(output, directoryOffset + 8, entry.compLength);
      writeUint32(output, directoryOffset + 12, entry.origLength);
      writeUint32(output, directoryOffset + 16, entry.origChecksum);
      directoryOffset += _woffDirectoryEntrySize;
      output.setRange(
        entry.offset,
        entry.offset + entry.data.length,
        entry.data,
      );
    }

    return output;
  }
}

class _WoffTableRecord {
  final String tag;
  final int offset;
  final int compLength;
  final int origLength;
  final int origChecksum;

  const _WoffTableRecord(
    this.tag,
    this.offset,
    this.compLength,
    this.origLength,
    this.origChecksum,
  );
}

class _WoffEncodedTable {
  final String tag;
  final int offset;
  final int compLength;
  final int origLength;
  final int origChecksum;
  final Uint8List data;

  const _WoffEncodedTable({
    required this.tag,
    required this.offset,
    required this.compLength,
    required this.origLength,
    required this.origChecksum,
    required this.data,
  });
}
