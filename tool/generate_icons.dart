import 'dart:io';

import 'package:image/image.dart' as img;

const _legacySizes = <String, int>{
  'mdpi': 48,
  'hdpi': 72,
  'xhdpi': 96,
  'xxhdpi': 144,
  'xxxhdpi': 192,
};

const _adaptiveSizes = <String, int>{
  'mdpi': 108,
  'hdpi': 162,
  'xhdpi': 216,
  'xxhdpi': 324,
  'xxxhdpi': 432,
};

void main() {
  final sourceFile = File('assets/icon/fontlab.png');
  if (!sourceFile.existsSync()) {
    stderr.writeln('Ícone não encontrado em ${sourceFile.path}');
    exit(2);
  }
  final source = img.decodePng(sourceFile.readAsBytesSync());
  if (source == null) {
    stderr.writeln('Não foi possível decodificar o PNG.');
    exit(2);
  }

  final res = Directory('android/app/src/main/res');

  for (final entry in _legacySizes.entries) {
    final directory = Directory('${res.path}/mipmap-${entry.key}')
      ..createSync(recursive: true);
    final resized = img.copyResize(
      source,
      width: entry.value,
      height: entry.value,
      interpolation: img.Interpolation.cubic,
    );
    File(
      '${directory.path}/ic_launcher.png',
    ).writeAsBytesSync(img.encodePng(resized));
  }

  for (final entry in _adaptiveSizes.entries) {
    final directory = Directory('${res.path}/mipmap-${entry.key}')
      ..createSync(recursive: true);
    final size = entry.value;
    final canvas = img.Image(width: size, height: size, numChannels: 4);
    img.fill(canvas, color: img.ColorRgba8(0, 0, 0, 255));

    final inner = (size * 0.62).round();
    final scaled = img.copyResize(
      source,
      width: inner,
      height: inner,
      interpolation: img.Interpolation.cubic,
    );
    final offset = ((size - inner) / 2).round();
    img.compositeImage(canvas, scaled, dstX: offset, dstY: offset);
    File(
      '${directory.path}/ic_launcher_foreground.png',
    ).writeAsBytesSync(img.encodePng(canvas));
  }

  final anydpi = Directory('${res.path}/mipmap-anydpi-v26')
    ..createSync(recursive: true);
  File('${anydpi.path}/ic_launcher.xml').writeAsStringSync(
    '<?xml version="1.0" encoding="utf-8"?>\n'
    '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
    '    <background android:drawable="@color/ic_launcher_background" />\n'
    '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
    '</adaptive-icon>\n',
  );

  final values = Directory('${res.path}/values')..createSync(recursive: true);
  File('${values.path}/ic_launcher_background.xml').writeAsStringSync(
    '<?xml version="1.0" encoding="utf-8"?>\n'
    '<resources>\n'
    '    <color name="ic_launcher_background">#000000</color>\n'
    '</resources>\n',
  );

  stdout.writeln('Ícones gerados em ${res.path}');
}
