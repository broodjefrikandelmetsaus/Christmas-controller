import 'dart:async';
import 'dart:convert';
import 'dart:io';

class HueException implements Exception {
  const HueException(this.message);
  final String message;

  @override
  String toString() => message;
}

class HueClient {
  HueClient(this.host) {
    if (!_isPrivateIpv4(host)) {
      throw const HueException('Vul het lokale IPv4-adres van je Hue Bridge in.');
    }
    _httpClient = HttpClient()
      ..connectionTimeout = const Duration(seconds: 5)
      ..badCertificateCallback = (certificate, certificateHost, port) {
        return certificateHost == host && _isPrivateIpv4(certificateHost);
      };
  }

  final String host;
  late final HttpClient _httpClient;

  static const Map<String, String> requiredLights = {
    '2': 'Hue color lamp 2',
    '7': 'Hue color lamp 3',
    '16': 'Hue color candle 2',
    '18': 'Hue color candle 3',
    '21': 'Hue Play Gradient Lightstrip 1',
    '27': 'Hue color spot keuken 1',
    '28': 'Hue color spot keuken 2',
    '29': 'Hue color spot keuken 3',
  };

  static bool _isPrivateIpv4(String value) {
    final parts = value.split('.');
    if (parts.length != 4) return false;
    final octets = <int>[];
    for (final part in parts) {
      final number = int.tryParse(part);
      if (number == null || number < 0 || number > 255) return false;
      octets.add(number);
    }
    return octets[0] == 10 ||
        (octets[0] == 172 && octets[1] >= 16 && octets[1] <= 31) ||
        (octets[0] == 192 && octets[1] == 168);
  }

  Uri _uri(String path) => Uri(
        scheme: 'https',
        host: host,
        port: 443,
        path: path,
      );

  Future<dynamic> _request(
    String method,
    String path, {
    String? username,
    Map<String, dynamic>? body,
  }) async {
    final apiPath = username == null ? path : '/api/$username$path';
    try {
      final request = await _httpClient.openUrl(method, _uri(apiPath));
      request.headers.contentType = ContentType.json;
      if (body != null) request.write(jsonEncode(body));
      final response = await request.close().timeout(const Duration(seconds: 8));
      final text = await utf8.decoder.bind(response).join();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HueException(
          'De Hue Bridge gaf HTTP ' + response.statusCode.toString() + ' terug.',
        );
      }
      final decoded = text.isEmpty ? null : jsonDecode(text);
      _throwHueApiError(decoded);
      return decoded;
    } on HueException {
      rethrow;
    } on SocketException {
      throw const HueException(
        'Geen verbinding met de Hue Bridge. Controleer het IP-adres en je wifi.',
      );
    } on TimeoutException {
      throw const HueException(
        'De Hue Bridge reageert niet op tijd. Probeer het opnieuw.',
      );
    } on HandshakeException {
      throw const HueException(
        'De beveiligde verbinding met de Hue Bridge is mislukt.',
      );
    } on FormatException {
      throw const HueException(
        'De Hue Bridge stuurde een ongeldig antwoord terug.',
      );
    } catch (error) {
      throw HueException('Hue-verbinding mislukt: $error');
    }
  }

  void _throwHueApiError(dynamic decoded) {
    if (decoded is! List) return;
    for (final item in decoded) {
      if (item is Map && item['error'] is Map) {
        final error = item['error'] as Map;
        final description = error['description']?.toString() ?? 'Onbekende fout';
        final type = error['type']?.toString();
        if (type == '101') {
          throw const HueException(
            'Druk eerst op de fysieke linkknop van je Hue Bridge en probeer opnieuw.',
          );
        }
        throw HueException('Hue Bridge: $description');
      }
    }
  }

  Future<String> pair() async {
    final result = await _request(
      'POST',
      '/api',
      body: {'devicetype': 'christmas_premium#android'},
    );
    if (result is List) {
      for (final entry in result) {
        if (entry is Map && entry['success'] is Map) {
          final username = (entry['success'] as Map)['username']?.toString();
          if (username != null && username.isNotEmpty) return username;
        }
      }
    }
    throw const HueException(
      'Koppelen is niet gelukt. Druk op de linkknop van de Bridge en probeer opnieuw.',
    );
  }

  Future<Map<String, dynamic>> getLights(String username) async {
    final result = await _request('GET', '/lights', username: username);
    if (result is! Map) {
      throw const HueException('De Bridge gaf geen geldige lampenlijst terug.');
    }
    return result.map((key, value) => MapEntry(key.toString(), value));
  }

  Future<List<String>> checkRequiredLights(String username) async {
    final lights = await getLights(username);
    return requiredLights.keys.where((id) => !lights.containsKey(id)).toList();
  }

  Future<void> recallOntspannen(String username) async {
    final result = await _request('GET', '/scenes', username: username);
    if (result is! Map) {
      throw const HueException('De scenes van de Bridge konden niet worden gelezen.');
    }

    String? sceneId;
    String sceneGroup = '0';
    for (final entry in result.entries) {
      final scene = entry.value;
      if (scene is Map &&
          scene['name']?.toString().trim().toLowerCase() == 'ontspannen') {
        sceneId = entry.key;
        sceneGroup = scene['group']?.toString() ?? '0';
        break;
      }
    }

    if (sceneId == null) {
      throw const HueException(
        'De scene Ontspannen staat niet lokaal op deze Hue Bridge. Sla of importeer de scene eerst in de Hue-app.',
      );
    }

    await _request(
      'PUT',
      '/groups/$sceneGroup/action',
      username: username,
      body: {'scene': sceneId},
    );
  }

  void close() {
    _httpClient.close(force: true);
  }
}
