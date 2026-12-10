import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../data/models/font_file.dart';
import '../data/models/font_format.dart';

class FontFileService {
  Future<List<FontFile>> pickFonts() async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.any,
      withData: true,
    );
    if (result == null) return const [];

    final files = <FontFile>[];
    for (final picked in result.files) {
      String? path = picked.path;
      if (path == null && picked.bytes != null) {
        path = await _materialize(picked.name, picked.bytes!);
      }
      if (path == null) continue;

      final inspected = await inspect(path, fallbackName: picked.name);
      final ext = picked.extension?.toLowerCase();
      if (inspected.format == null &&
          !FontFormat.supportedExtensions.contains(ext)) {
        continue;
      }
      files.add(inspected);
    }
    return files;
  }

  Future<String> _materialize(String name, List<int> bytes) async {
    final directory = Directory(
      p.join((await getTemporaryDirectory()).path, 'fontlab_picked'),
    );
    await directory.create(recursive: true);
    final file = File(p.join(directory.path, name));
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  Future<FontFile> inspect(String path, {String? fallbackName}) async {
    final file = File(path);
    final name = fallbackName ?? path.split(Platform.pathSeparator).last;

    var size = 0;
    try {
      size = await file.length();
    } catch (_) {}

    FontFormat? format;
    bool? valid;
    String? message;

    try {
      final handle = await file.open();
      try {
        final header = await handle.read(4);
        format = FontFormat.detect(header);
        if (format == null) {
          valid = false;
          message = 'Assinatura de fonte não reconhecida.';
        } else {
          valid = true;
          final declared = FontFormat.fromExtension(
            name.contains('.') ? name.split('.').last : '',
          );
          if (declared != null && declared != format) {
            message =
                'A extensão sugere ${declared.label}, mas o conteúdo é ${format.label}.';
          }
        }
      } finally {
        await handle.close();
      }
    } catch (_) {
      valid = false;
      message = 'Não foi possível ler o arquivo.';
    }

    return FontFile(
      path: path,
      name: name,
      sizeBytes: size,
      format: format,
      isValid: valid,
      message: message,
    );
  }
}
