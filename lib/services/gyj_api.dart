import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/api_exception.dart';
import '../models/app_configuration.dart';

class GyjApi {
  GyjApi(String baseUrl)
      : _baseUrl = baseUrl.trim().replaceAll(RegExp(r'/+$'), '');

  final String _baseUrl;
  final http.Client _client = http.Client();
  String? token;

  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    bool authenticated = true,
  }) async {
    final base = Uri.tryParse(_baseUrl);
    if (base == null ||
        base.host.isEmpty ||
        base.userInfo.isNotEmpty ||
        base.hasQuery ||
        base.hasFragment ||
        (base.scheme != 'https' &&
            !(base.scheme == 'http' && base.host == '127.0.0.1'))) {
      throw const GyjApiException(
          'Configura la URL HTTPS de la API o una URL local en 127.0.0.1.');
    }

    final session = authenticated ? token : null;
    final request = http.Request(method, base.replace(path: base.path + path))
      ..followRedirects = false
      ..headers['Accept'] = 'application/json';
    request.headers['apikey'] = configuredApiKey;
    if (session != null) request.headers['Authorization'] = 'Bearer $session';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.bodyBytes = utf8.encode(jsonEncode(body));
    }

    try {
      final response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 12));
      if (authenticated && token != session) {
        throw const GyjApiException('La sesión cambió durante la operación.');
      }

      Map<String, dynamic> payload = {};
      if (response.bodyBytes.isNotEmpty) {
        final decoded = jsonDecode(utf8.decode(response.bodyBytes));
        if (decoded is Map<String, dynamic>) payload = decoded;
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw GyjApiException(
          payload['error']?.toString() ??
              'El servidor respondió con código ${response.statusCode}.',
          statusCode: response.statusCode,
        );
      }
      return payload;
    } on TimeoutException {
      throw const GyjApiException('La API tardó demasiado en responder.');
    } on http.ClientException {
      throw const GyjApiException(
          'No se pudo conectar a la API. Comprueba la red y la dirección del servidor.');
    } on FormatException {
      throw const GyjApiException('La API devolvió una respuesta no válida.');
    }
  }

  void dispose() => _client.close();
}
