enum FontFormat {
  ttf(label: 'TTF', ext: 'ttf'),
  otf(label: 'OTF', ext: 'otf'),
  woff(label: 'WOFF', ext: 'woff'),
  woff2(label: 'WOFF2', ext: 'woff2');

  final String label;
  final String ext;

  const FontFormat({required this.label, required this.ext});

  static const List<String> supportedExtensions = [
    'ttf',
    'otf',
    'woff',
    'woff2',
  ];

  static FontFormat? fromExtension(String value) {
    final normalized = value.toLowerCase().replaceFirst('.', '');
    for (final format in FontFormat.values) {
      if (format.ext == normalized) return format;
    }
    return null;
  }

  static FontFormat? fromName(String value) {
    for (final format in FontFormat.values) {
      if (format.name == value) return format;
    }
    return null;
  }

  static FontFormat? detect(List<int> header) {
    if (header.length < 4) return null;
    final signature =
        (header[0] << 24) | (header[1] << 16) | (header[2] << 8) | header[3];
    switch (signature) {
      case 0x00010000:
      case 0x74727565:
      case 0x74797031:
        return FontFormat.ttf;
      case 0x4F54544F:
        return FontFormat.otf;
      case 0x774F4646:
        return FontFormat.woff;
      case 0x774F4632:
        return FontFormat.woff2;
      default:
        return null;
    }
  }
}
