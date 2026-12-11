import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../core/constants/app_info.dart';
import '../data/models/font_format.dart';
import '../engine/sfnt/sfnt_font.dart';

class OnlineConversionResult {
  final Uint8List bytes;
  final String fileName;

  const OnlineConversionResult({required this.bytes, required this.fileName});
}

class OnlineConversionException implements Exception {
  final String message;

  const OnlineConversionException(this.message);

  @override
  String toString() => message;
}

class FontConverterOnlineService {
  FontConverterOnlineService({
    Uri? baseUri,
    HttpClient? client,
    Duration timeout = const Duration(minutes: 3),
    Duration pollInterval = const Duration(seconds: 2),
  }) : _baseUri = baseUri ?? Uri.parse('https://www.fontconverter.org'),
       _client = client ?? HttpClient(),
       _timeout = timeout,
       _pollInterval = pollInterval {
    _client.connectionTimeout ??= const Duration(seconds: 20);
  }

  static const int maxUploadBytes = 15 * 1024 * 1024;

  final Uri _baseUri;
  final HttpClient _client;
  final Duration _timeout;
  final Duration _pollInterval;
  final Map<String, String> _cookies = {};
  String? _csrfToken;

  Future<OnlineConversionResult> convert({
    required Uint8List bytes,
    required String fileName,
    required FontFormat target,
  }) async {
    if (bytes.isEmpty) {
      throw const OnlineConversionException('Arquivo vazio.');
    }
    if (bytes.length > maxUploadBytes) {
      throw const OnlineConversionException(
        'O arquivo tem mais de 15 MB; o serviço online não aceita fontes '
        'desse tamanho.',
      );
    }

    try {
      if (_csrfToken == null) {
        await _openSession();
      }
      final key = await _upload(
        bytes: bytes,
        fileName: fileName,
        target: target,
      );
      await _waitForResult(key);
      final link = await _findDownloadLink(key, target);
      return await _download(link, target);
    } on OnlineConversionException {
      rethrow;
    } on TimeoutException {
      throw const OnlineConversionException(
        'O serviço online demorou demais para responder. Tente novamente.',
      );
    } on SocketException {
      throw const OnlineConversionException(
        'Não foi possível conectar ao fontconverter.org. Verifique a conexão.',
      );
    } on HttpException {
      throw const OnlineConversionException(
        'Falha de rede ao falar com o fontconverter.org.',
      );
    } on FormatException {
      throw const OnlineConversionException(
        'O fontconverter.org devolveu uma resposta inválida.',
      );
    } catch (error) {
      throw OnlineConversionException('Falha na conversão online: $error');
    }
  }

  void close() => _client.close(force: true);

  Future<void> _openSession() async {
    final response = await _get('/');
    if (response.statusCode != 200) {
      throw OnlineConversionException(
        'Não foi possível abrir o fontconverter.org '
        '(HTTP ${response.statusCode}).',
      );
    }

    final token =
        RegExp(
          r'name="csrf-token"\s+content="([^"]+)"',
        ).firstMatch(response.body)?.group(1) ??
        RegExp(
          r'content="([^"]+)"\s+name="csrf-token"',
        ).firstMatch(response.body)?.group(1);

    if (token == null || token.isEmpty) {
      throw const OnlineConversionException(
        'O fontconverter.org não devolveu o token de segurança. '
        'O serviço pode ter mudado ou estar indisponível.',
      );
    }
    _csrfToken = token;
  }

  Future<String> _upload({
    required Uint8List bytes,
    required String fileName,
    required FontFormat target,
  }) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      final boundary =
          '----FontLab${DateTime.now().microsecondsSinceEpoch}$attempt';
      final body = _multipartBody(
        boundary: boundary,
        fields: {'_locale': 'en', 'out_format': target.ext},
        bytes: bytes,
        fileName: fileName,
      );
      final response = await _send(
        'POST',
        _baseUri.resolve('/process'),
        headers: {
          'X-CSRF-Token': _csrfToken ?? '',
          'Accept': 'application/json',
        },
        body: body,
        contentType: 'multipart/form-data; boundary=$boundary',
      );

      if (response.statusCode == 419 && attempt == 0) {
        await _openSession();
        continue;
      }
      if (response.statusCode == 413) {
        throw const OnlineConversionException(
          'O arquivo é grande demais para o serviço online.',
        );
      }
      if (response.statusCode != 200) {
        throw OnlineConversionException(
          'O fontconverter.org recusou o envio '
          '(HTTP ${response.statusCode}).',
        );
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map) {
        throw const OnlineConversionException(
          'Resposta inválida do fontconverter.org.',
        );
      }
      if (decoded['error'] == true) {
        final message = decoded['message']?.toString();
        throw OnlineConversionException(
          (message == null || message.isEmpty)
              ? 'O fontconverter.org não conseguiu converter esta fonte.'
              : message,
        );
      }
      final key = decoded['key']?.toString();
      if (key == null || key.isEmpty) {
        throw const OnlineConversionException(
          'O fontconverter.org não devolveu a chave do trabalho.',
        );
      }
      return key;
    }

    throw const OnlineConversionException(
      'A sessão com o fontconverter.org expirou. Tente novamente.',
    );
  }

  Future<void> _waitForResult(String key) async {
    final deadline = DateTime.now().add(_timeout);
    var first = true;

    while (DateTime.now().isBefore(deadline)) {
      if (!first) {
        await Future<void>.delayed(_pollInterval);
      }
      first = false;

      final response = await _get(
        '/status/${Uri.encodeComponent(key)}',
        headers: const {'Accept': 'application/json'},
      );
      if (response.statusCode != 200) {
        if (response.statusCode == 404) {
          throw const OnlineConversionException(
            'O trabalho online não foi encontrado. Tente novamente.',
          );
        }
        continue;
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map) {
        throw const OnlineConversionException(
          'Resposta inválida ao consultar o status online.',
        );
      }

      final state = decoded['state']?.toString();
      if (state == 'done') {
        if (decoded['error'] == true) {
          throw const OnlineConversionException(
            'O fontconverter.org não conseguiu converter esta fonte.',
          );
        }
        return;
      }
      if (state != 'pending') {
        throw OnlineConversionException(
          'O serviço online retornou um estado inesperado'
          '${state == null ? '' : ' ($state)'}.',
        );
      }
    }

    throw const OnlineConversionException(
      'O tempo limite da conversão online foi atingido.',
    );
  }

  Future<Uri> _findDownloadLink(String key, FontFormat target) async {
    final response = await _get(
      '/result/${Uri.encodeComponent(key)}',
      headers: const {'Accept': 'text/html'},
    );
    if (response.statusCode != 200) {
      throw OnlineConversionException(
        'Não foi possível abrir o resultado online '
        '(HTTP ${response.statusCode}).',
      );
    }

    final links = RegExp(
      r'''(?:href|src)="([^"]+)"''',
    ).allMatches(response.body).map((match) => _htmlDecode(match.group(1)!));

    final candidates = <Uri>[];
    for (final link in links) {
      if (!link.contains('/download/')) continue;
      final uri = _baseUri.resolve(link);
      final name = _decodeDownloadName(uri.pathSegments.last);
      if (name.toLowerCase().endsWith('.png')) continue;
      candidates.add(uri);
      if (name.toLowerCase().endsWith('.${target.ext}')) {
        return uri;
      }
    }

    if (candidates.isNotEmpty) {
      return candidates.first;
    }
    throw const OnlineConversionException(
      'O fontconverter.org não ofereceu um arquivo para download.',
    );
  }

  Future<OnlineConversionResult> _download(Uri uri, FontFormat target) async {
    final response = await _get(
      uri.toString(),
      headers: const {'Accept': '*/*'},
    );
    if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
      throw OnlineConversionException(
        'Falha ao baixar o arquivo convertido '
        '(HTTP ${response.statusCode}).',
      );
    }

    _validateOutput(response.bodyBytes, target);

    final disposition = response.headers['content-disposition'];
    final fileName =
        _fileNameFromDisposition(disposition) ??
        _decodeDownloadName(uri.pathSegments.last);

    return OnlineConversionResult(
      bytes: response.bodyBytes,
      fileName: fileName,
    );
  }

  Future<_SiteResponse> _get(
    String path, {
    Map<String, String> headers = const {},
  }) {
    return _send('GET', _baseUri.resolve(path), headers: headers);
  }

  Future<_SiteResponse> _send(
    String method,
    Uri uri, {
    Map<String, String> headers = const {},
    Uint8List? body,
    String? contentType,
  }) async {
    var currentUri = uri;
    var currentMethod = method;
    var currentBody = body;

    for (var redirects = 0; redirects <= 5; redirects++) {
      final request = await _client
          .openUrl(currentMethod, currentUri)
          .timeout(_timeout);
      request.followRedirects = false;
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'FontLab/${AppInfo.version} (Android)',
      );
      headers.forEach((name, value) {
        request.headers.set(name, value);
      });
      if (contentType != null) {
        request.headers.set(HttpHeaders.contentTypeHeader, contentType);
      }
      if (currentUri.host == _baseUri.host) {
        for (final entry in _cookies.entries) {
          try {
            request.cookies.add(Cookie(entry.key, entry.value));
          } catch (_) {}
        }
      }
      if (currentBody != null) {
        request.contentLength = currentBody.length;
        request.add(currentBody);
      }

      final response = await request.close().timeout(_timeout);
      if (currentUri.host == _baseUri.host) {
        for (final cookie in response.cookies) {
          if (cookie.name.isEmpty) continue;
          _cookies[cookie.name] = cookie.value;
        }
      }

      final bytes = await response
          .fold<BytesBuilder>(BytesBuilder(), (builder, chunk) {
            builder.add(chunk);
            return builder;
          })
          .then((builder) => builder.takeBytes())
          .timeout(_timeout);

      if (response.isRedirect) {
        final location = response.headers.value(HttpHeaders.locationHeader);
        if (location != null && location.isNotEmpty) {
          currentUri = currentUri.resolve(location);
          if (response.statusCode == 303 ||
              (response.statusCode == 302 && currentMethod == 'POST')) {
            currentMethod = 'GET';
            currentBody = null;
            contentType = null;
          }
          continue;
        }
      }

      final responseHeaders = <String, String>{};
      response.headers.forEach((name, values) {
        responseHeaders[name] = values.join(', ');
      });
      return _SiteResponse(
        statusCode: response.statusCode,
        bodyBytes: bytes,
        headers: responseHeaders,
      );
    }

    throw const OnlineConversionException(
      'O fontconverter.org redirecionou demais a requisição.',
    );
  }

  Uint8List _multipartBody({
    required String boundary,
    required Map<String, String> fields,
    required Uint8List bytes,
    required String fileName,
  }) {
    final builder = BytesBuilder(copy: false);
    void write(String value) => builder.add(utf8.encode(value));

    for (final entry in fields.entries) {
      write('--$boundary\r\n');
      write('Content-Disposition: form-data; name="${entry.key}"\r\n\r\n');
      write('${entry.value}\r\n');
    }

    write('--$boundary\r\n');
    write(
      'Content-Disposition: form-data; name="file"; '
      'filename="${_safeFileName(fileName)}"\r\n',
    );
    write('Content-Type: ${_mimeType(fileName)}\r\n\r\n');
    builder.add(bytes);
    write('\r\n--$boundary--\r\n');
    return builder.takeBytes();
  }

  String _safeFileName(String value) {
    final name = value.split(RegExp(r'[/\\]')).last;
    final cleaned = name.replaceAll(RegExp(r'["\r\n]'), '_').trim();
    return cleaned.isEmpty ? 'fonte' : cleaned;
  }

  String _mimeType(String fileName) {
    final dot = fileName.lastIndexOf('.');
    final extension = dot < 0 ? '' : fileName.substring(dot + 1).toLowerCase();
    return switch (extension) {
      'ttf' => 'font/ttf',
      'otf' => 'font/otf',
      'woff' => 'font/woff',
      'woff2' => 'font/woff2',
      _ => 'application/octet-stream',
    };
  }

  String? _fileNameFromDisposition(String? value) {
    if (value == null || value.isEmpty) return null;
    final match = RegExp(
      r"filename\*?\s*=\s*(?:UTF-8'')?([^;]+)",
      caseSensitive: false,
    ).firstMatch(value);
    if (match == null) return null;
    var name = match.group(1)!.trim();
    if (name.startsWith('"') && name.endsWith('"') && name.length >= 2) {
      name = name.substring(1, name.length - 1);
    }
    try {
      name = Uri.decodeComponent(name);
    } catch (_) {}
    return name.isEmpty ? null : name;
  }

  String _decodeDownloadName(String value) {
    try {
      var normalized = value;
      while (normalized.length % 4 != 0) {
        normalized += '=';
      }
      return utf8.decode(base64.decode(normalized));
    } catch (_) {
      return value;
    }
  }

  String _htmlDecode(String value) {
    return value
        .replaceAll('&amp;', '&')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'");
  }

  void _validateOutput(Uint8List bytes, FontFormat target) {
    if (bytes.length < 4) {
      throw const OnlineConversionException(
        'O fontconverter.org devolveu um arquivo vazio.',
      );
    }
    final signature =
        (bytes[0] << 24) | (bytes[1] << 16) | (bytes[2] << 8) | bytes[3];

    switch (target) {
      case FontFormat.ttf:
      case FontFormat.otf:
        const sfntSignatures = {0x00010000, 0x74727565, 0x74797031, 0x4F54544F};
        if (!sfntSignatures.contains(signature)) {
          throw const OnlineConversionException(
            'O arquivo devolvido não é uma fonte SFNT válida.',
          );
        }
        try {
          final font = SfntFont.parse(bytes);
          final validation = font.validate();
          if (!validation.isValid) {
            throw OnlineConversionException(
              'A fonte devolvida é inválida: '
              '${validation.errors.join(' ')}',
            );
          }
        } on OnlineConversionException {
          rethrow;
        } catch (error) {
          throw OnlineConversionException(
            'Não foi possível validar a fonte devolvida: $error',
          );
        }
      case FontFormat.woff:
        if (signature != 0x774F4646) {
          throw const OnlineConversionException(
            'O arquivo devolvido não é um WOFF válido.',
          );
        }
      case FontFormat.woff2:
        if (signature != 0x774F4632) {
          throw const OnlineConversionException(
            'O arquivo devolvido não é um WOFF2 válido.',
          );
        }
    }
  }
}

class _SiteResponse {
  final int statusCode;
  final Uint8List bodyBytes;
  final Map<String, String> headers;

  const _SiteResponse({
    required this.statusCode,
    required this.bodyBytes,
    required this.headers,
  });

  String get body => utf8.decode(bodyBytes, allowMalformed: true);
}
