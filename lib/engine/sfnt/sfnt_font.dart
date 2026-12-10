import 'dart:typed_data';

import '../binary/byte_ops.dart';
import '../binary/byte_reader.dart';
import '../binary/engine_binary_exception.dart';

const int sfntFlavorTrueType = 0x00010000;
const int sfntFlavorAppleTrue = 0x74727565;
const int sfntFlavorType1 = 0x74797031;
const int sfntFlavorCff = 0x4F54544F;
const int sfntFlavorCollection = 0x74746366;

class SfntValidation {
  final List<String> errors;
  final List<String> warnings;

  const SfntValidation(this.errors, this.warnings);

  bool get isValid => errors.isEmpty;
}

class SfntFont {
  final int flavor;
  final Map<String, Uint8List> tables;

  SfntFont({required this.flavor, required Map<String, Uint8List> tables})
    : tables = {
        for (final entry in tables.entries)
          entry.key: Uint8List.fromList(entry.value),
      };

  static const Set<int> supportedFlavors = {
    sfntFlavorTrueType,
    sfntFlavorAppleTrue,
    sfntFlavorType1,
    sfntFlavorCff,
  };

  bool get isCff => tables.containsKey('CFF ') || tables.containsKey('CFF2');
  bool get isTrueType =>
      tables.containsKey('glyf') && tables.containsKey('loca');

  SfntFont withFlavor(int newFlavor) =>
      SfntFont(flavor: newFlavor, tables: tables);

  int get numGlyphs {
    final maxp = tables['maxp'];
    if (maxp == null || maxp.length < 6) return 0;
    return readUint16(maxp, 4);
  }

  int get unitsPerEm {
    final head = tables['head'];
    if (head == null || head.length < 20) return 0;
    return readUint16(head, 18);
  }

  static SfntFont parse(Uint8List bytes) {
    final reader = ByteReader(bytes);
    if (bytes.length < 12) {
      throw const FontBinaryException('Arquivo pequeno demais para ser SFNT.');
    }

    final flavor = reader.readUint32();
    if (flavor == sfntFlavorCollection) {
      throw const FontBinaryException(
        'Coleções TTC/OTC ainda não são suportadas.',
      );
    }
    if (!supportedFlavors.contains(flavor)) {
      throw FontBinaryException(
        'Assinatura SFNT não suportada: 0x${flavor.toRadixString(16)}.',
      );
    }

    final numTables = reader.readUint16();
    if (numTables == 0 || numTables > 4096) {
      throw FontBinaryException('Número de tabelas inválido: $numTables.');
    }
    reader.skip(6);

    final records = <_TableRecord>[];
    final seen = <String>{};
    for (var i = 0; i < numTables; i++) {
      final tag = reader.readTag();
      reader.skip(4);
      final offset = reader.readUint32();
      final length = reader.readUint32();
      if (!seen.add(tag)) {
        throw FontBinaryException('Tabela duplicada: "$tag".');
      }
      if (offset < 12 || offset + length > bytes.length) {
        throw FontBinaryException(
          'Tabela "$tag" fora dos limites (offset=$offset, length=$length).',
        );
      }
      records.add(_TableRecord(tag, offset, length));
    }

    final tables = <String, Uint8List>{};
    for (final record in records) {
      tables[record.tag] = Uint8List.fromList(
        Uint8List.sublistView(
          bytes,
          record.offset,
          record.offset + record.length,
        ),
      );
    }

    return SfntFont(flavor: flavor, tables: tables);
  }

  SfntValidation validate() {
    final errors = <String>[];
    final warnings = <String>[];

    if (!tables.containsKey('head')) errors.add('Tabela "head" ausente.');
    if (!tables.containsKey('maxp')) errors.add('Tabela "maxp" ausente.');
    if (!tables.containsKey('cmap')) errors.add('Tabela "cmap" ausente.');
    if (!tables.containsKey('hhea')) warnings.add('Tabela "hhea" ausente.');
    if (!tables.containsKey('hmtx')) warnings.add('Tabela "hmtx" ausente.');
    if (!tables.containsKey('name')) warnings.add('Tabela "name" ausente.');
    if (!tables.containsKey('OS/2')) warnings.add('Tabela "OS/2" ausente.');
    if (!tables.containsKey('post')) warnings.add('Tabela "post" ausente.');

    if (numGlyphs <= 0) {
      errors.add('Número de glifos inválido ($numGlyphs).');
    }
    if (unitsPerEm < 16 || unitsPerEm > 16384) {
      errors.add('unitsPerEm fora do intervalo esperado ($unitsPerEm).');
    }

    if (flavor == sfntFlavorCff && !isCff) {
      errors.add('Fonte OTTO sem tabela CFF/CFF2.');
    }
    if (!isCff && !isTrueType) {
      errors.add('Fonte sem contornos reconhecíveis (glyf/loca ou CFF).');
    }
    if (isCff && isTrueType) {
      warnings.add('Fonte contém tanto glyf quanto CFF; mistura incomum.');
    }

    return SfntValidation(errors, warnings);
  }

  Uint8List serialize() {
    final tags = tables.keys.toList()..sort();
    final count = tags.length;

    final data = <String, Uint8List>{
      for (final tag in tags) tag: Uint8List.fromList(tables[tag]!),
    };

    final head = data['head'];
    if (head != null && head.length >= 12) {
      writeUint32(head, 8, 0);
    }

    var offset = 12 + 16 * count;
    final offsets = <String, int>{};
    for (final tag in tags) {
      offsets[tag] = offset;
      offset += align4(data[tag]!.length);
    }

    final output = Uint8List(offset);
    writeUint32(output, 0, flavor);
    writeUint16(output, 4, count);

    var maxPower = 1;
    while (maxPower * 2 <= count) {
      maxPower *= 2;
    }
    var selector = 0;
    var rest = maxPower;
    while (rest > 1) {
      rest >>= 1;
      selector++;
    }
    final searchRange = maxPower * 16;
    writeUint16(output, 6, searchRange);
    writeUint16(output, 8, selector);
    writeUint16(output, 10, count * 16 - searchRange);

    var directoryOffset = 12;
    for (final tag in tags) {
      final table = data[tag]!;
      writeTag(output, directoryOffset, tag);
      writeUint32(output, directoryOffset + 4, checksum(table));
      writeUint32(output, directoryOffset + 8, offsets[tag]!);
      writeUint32(output, directoryOffset + 12, table.length);
      directoryOffset += 16;
      output.setRange(offsets[tag]!, offsets[tag]! + table.length, table);
    }

    if (head != null && head.length >= 12) {
      final fontChecksum = checksum(output);
      final adjustment = (0xB1B0AFBA - fontChecksum) & 0xFFFFFFFF;
      writeUint32(output, offsets['head']! + 8, adjustment);
    }

    return output;
  }
}

class _TableRecord {
  final String tag;
  final int offset;
  final int length;

  const _TableRecord(this.tag, this.offset, this.length);
}
