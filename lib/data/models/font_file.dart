import 'font_format.dart';

class FontFile {
  final String path;
  final String name;
  final int sizeBytes;
  final FontFormat? format;
  final bool? isValid;
  final String? message;

  const FontFile({
    required this.path,
    required this.name,
    required this.sizeBytes,
    this.format,
    this.isValid,
    this.message,
  });

  bool get isRecognized => format != null;
  bool get isInvalid => isValid == false;

  FontFile copyWith({
    String? path,
    String? name,
    int? sizeBytes,
    FontFormat? format,
    bool? isValid,
    String? message,
  }) {
    return FontFile(
      path: path ?? this.path,
      name: name ?? this.name,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      format: format ?? this.format,
      isValid: isValid ?? this.isValid,
      message: message ?? this.message,
    );
  }
}
