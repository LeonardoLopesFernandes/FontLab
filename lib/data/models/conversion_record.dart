import 'font_format.dart';

class ConversionRecord {
  final String id;
  final String sourceName;
  final FontFormat sourceFormat;
  final FontFormat targetFormat;
  final DateTime createdAt;
  final int sizeBytes;
  final String outputPath;

  const ConversionRecord({
    required this.id,
    required this.sourceName,
    required this.sourceFormat,
    required this.targetFormat,
    required this.createdAt,
    required this.sizeBytes,
    required this.outputPath,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'sourceName': sourceName,
    'sourceFormat': sourceFormat.name,
    'targetFormat': targetFormat.name,
    'createdAt': createdAt.toIso8601String(),
    'sizeBytes': sizeBytes,
    'outputPath': outputPath,
  };

  factory ConversionRecord.fromJson(Map<String, dynamic> json) {
    return ConversionRecord(
      id: json['id'] as String,
      sourceName: json['sourceName'] as String,
      sourceFormat:
          FontFormat.fromName(json['sourceFormat'] as String) ?? FontFormat.ttf,
      targetFormat:
          FontFormat.fromName(json['targetFormat'] as String) ?? FontFormat.ttf,
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      outputPath: json['outputPath'] as String? ?? '',
    );
  }
}
