import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fontlab/data/models/font_file.dart';
import 'package:fontlab/data/models/font_format.dart';
import 'package:fontlab/services/conversion_service.dart';
import 'package:fontlab/services/fontconverter_online_service.dart';

var _checks = 0;
var _failures = 0;

void _expect(bool condition, String description) {
  _checks++;
  if (condition) {
    stdout.writeln('  ok   $description');
  } else {
    _failures++;
    stdout.writeln('  FAIL $description');
  }
}

int _signature(Uint8List bytes) {
  if (bytes.length < 4) return 0;
  return (bytes[0] << 24) | (bytes[1] << 16) | (bytes[2] << 8) | bytes[3];
}

bool _contains(Uint8List haystack, List<int> needle) {
  outer:
  for (var i = 0; i + needle.length <= haystack.length; i++) {
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) continue outer;
    }
    return true;
  }
  return false;
}

Future<void> main() async {
  final outputFont = File('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf');
  if (!await outputFont.exists()) {
    stderr.writeln('Fonte de teste ausente: ${outputFont.path}');
    exitCode = 2;
    return;
  }
  final outputBytes = await outputFont.readAsBytes();

  final source = Uint8List.fromList(
    utf8.encode('wOF2-fonte-de-teste-do-fontlab-1234567890'),
  );
  const token = 'test-token';
  const key = 'test-key';

  var postCount = 0;
  var pendingPolls = 0;
  var sawValidUpload = false;
  var sawCookies = false;
  var sawCsrf = false;

  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  final base = Uri.parse('http://127.0.0.1:${server.port}/');

  server.listen((request) async {
    final response = request.response;
    final path = request.uri.path;

    if (path == '/') {
      response.headers.add('set-cookie', 'XSRF-TOKEN=test; Path=/');
      response.headers.add(
        'set-cookie',
        'laravel-session=test; Path=/; HttpOnly',
      );
      response.headers.contentType = ContentType.html;
      response.write(
        '<html><head><meta name="csrf-token" content="$token">'
        '</head></html>',
      );
      await response.close();
      return;
    }

    if (path == '/process' && request.method == 'POST') {
      postCount++;
      final bodyBytes = await request
          .fold<BytesBuilder>(BytesBuilder(), (builder, chunk) {
            builder.add(chunk);
            return builder;
          })
          .then((builder) => builder.takeBytes());
      final contentType = request.headers.contentType?.toString() ?? '';
      final body = utf8.decode(bodyBytes, allowMalformed: true);
      sawCsrf = request.headers.value('x-csrf-token') == token;
      sawCookies = (request.headers.value('cookie') ?? '').contains(
        'laravel-session=test',
      );
      sawValidUpload =
          contentType.startsWith('multipart/form-data') &&
          body.contains('name="out_format"') &&
          body.contains('ttf') &&
          body.contains('filename="entrada.woff2"') &&
          _contains(bodyBytes, source);

      if (postCount == 1) {
        response.statusCode = 419;
        response.headers.contentType = ContentType.json;
        response.write('{"message":"CSRF token mismatch."}');
      } else {
        response.headers.contentType = ContentType.json;
        response.write('{"error":false,"key":"$key"}');
      }
      await response.close();
      return;
    }

    if (path == '/status/$key') {
      pendingPolls++;
      response.headers.contentType = ContentType.json;
      if (pendingPolls == 1) {
        response.write('{"state":"pending","error":false}');
      } else {
        response.write('{"state":"done","error":false}');
      }
      await response.close();
      return;
    }

    if (path == '/result/$key') {
      final name = base64.encode(utf8.encode('saida.ttf'));
      response.headers.contentType = ContentType.html;
      response.write(
        '<html><body><a href="/download/$key/$name">download</a>'
        '<img src="/download/$key/${base64.encode(utf8.encode('preview.png'))}">'
        '</body></html>',
      );
      await response.close();
      return;
    }

    if (path == '/download/$key/${base64.encode(utf8.encode('saida.ttf'))}') {
      response.headers.contentType = ContentType('font', 'sfnt');
      response.headers.set(
        'content-disposition',
        'attachment; filename=saida.ttf',
      );
      response.add(outputBytes);
      await response.close();
      return;
    }

    response.statusCode = 404;
    await response.close();
  });

  stdout.writeln('online_check: cliente HTTP com servidor local');
  final service = FontConverterOnlineService(
    baseUri: base,
    pollInterval: const Duration(milliseconds: 10),
    timeout: const Duration(seconds: 5),
  );

  try {
    final result = await service.convert(
      bytes: source,
      fileName: 'entrada.woff2',
      target: FontFormat.ttf,
    );
    _expect(result.bytes.length == outputBytes.length, 'bytes de saída');
    _expect(
      _signature(result.bytes) == 0x00010000,
      'assinatura TrueType na saída',
    );
    _expect(
      result.fileName == 'saida.ttf',
      'nome vindo do Content-Disposition',
    );
    _expect(postCount == 2, 'repetiu o upload após HTTP 419');
    _expect(sawCsrf, 'enviou X-CSRF-Token');
    _expect(sawCookies, 'reutilizou os cookies da sessão');
    _expect(sawValidUpload, 'multipart com out_format e arquivo');
    _expect(pendingPolls >= 2, 'fez polling até o estado done');
    stdout.writeln('  arquivo online: ${result.fileName}');

    final tempDir = await Directory.systemTemp.createTemp(
      'fontlab_online_check_',
    );
    try {
      final input = File('${tempDir.path}/entrada.woff2');
      await input.writeAsBytes(source, flush: true);
      final file = FontFile(
        path: input.path,
        name: 'entrada.woff2',
        sizeBytes: source.length,
        format: FontFormat.woff2,
        isValid: true,
      );
      final conversion = ConversionService(online: service);

      final online = await conversion.convert(
        file: file,
        target: FontFormat.ttf,
        destinationDir: tempDir.path,
        allowOnline: true,
      );
      _expect(online.isSuccess, 'ConversionService usou o fallback online');
      _expect(online.usedOnline, 'resultado marcado como online');
      _expect(
        online.outputPath?.endsWith('entrada.ttf') ?? false,
        'nome do arquivo de saída',
      );
      if (online.outputPath != null) {
        final written = await File(online.outputPath!).readAsBytes();
        _expect(_signature(written) == 0x00010000, 'arquivo online gravado');
      }

      final offline = await conversion.convert(
        file: file,
        target: FontFormat.ttf,
        destinationDir: tempDir.path,
        allowOnline: false,
      );
      _expect(!offline.isSuccess, 'sem online continua não suportado');
      _expect(!offline.usedOnline, 'não marcou como online');
      _expect(
        offline.message.contains('Fallback online'),
        'sugere ativar o fallback',
      );
    } finally {
      await tempDir.delete(recursive: true);
    }
  } on Object catch (error) {
    _failures++;
    stdout.writeln('  FAIL conversão online: $error');
  } finally {
    service.close();
    await server.close(force: true);
  }

  try {
    await service.convert(
      bytes: Uint8List(FontConverterOnlineService.maxUploadBytes + 1),
      fileName: 'grande.ttf',
      target: FontFormat.ttf,
    );
    _expect(false, 'rejeitou arquivo acima de 15 MB');
  } on OnlineConversionException {
    _expect(true, 'rejeitou arquivo acima de 15 MB');
  }

  stdout.writeln('');
  stdout.writeln('$_checks checks, $_failures falha(s)');
  if (_failures > 0) {
    exitCode = 1;
  }
}
