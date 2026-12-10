class FontBinaryException implements Exception {
  final String message;

  const FontBinaryException(this.message);

  @override
  String toString() => message;
}
