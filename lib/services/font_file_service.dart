import 'dart:io';

import 'package:file_picker/file_picker.dart';

import '../data/models/font_file.dart';
import '../data/models/font_format.dart';

class FontFileService {
  Future<List<FontFile>> pickFonts() async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.custom,
      allowedExtensions: FontFormat.supportedExtensions,
    );
    if (result == null) return const [];

    final files = <FontFile>[];
    for (final picked in result.files) {
      final path = picked.path;
      if (path == null) continue;
      files.add(await inspect(path, fallbackName: picked.name));
    }
    return files;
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
