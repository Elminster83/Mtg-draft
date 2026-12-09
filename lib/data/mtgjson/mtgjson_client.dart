import 'dart:convert';

import 'package:http/http.dart' as http;

/// Scarica i dati di un set da MTGJSON (https://mtgjson.com), che contiene
/// la composizione reale delle bustine e i codici dei prodotti.
class MtgjsonClient {
  MtgjsonClient({http.Client? httpClient}) : _http = httpClient ?? http.Client();

  final http.Client _http;

  /// Codici che su MTGJSON sono diversi da Scryfall (nomi riservati su
  /// Windows come CON).
  static String fileCode(String scryfallCode) {
    final up = scryfallCode.toUpperCase();
    return up == 'CON' ? 'CON_' : up;
  }

  /// Il campo `data` del file del set, o null se MTGJSON non lo ha.
  Future<Map<String, dynamic>?> set(String code) async {
    final response = await _http.get(
      Uri.https('mtgjson.com', '/api/v5/${fileCode(code)}.json'),
      headers: const {'User-Agent': 'MtgDraftFriends/0.1', 'Accept': 'application/json'},
    );
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) {
      throw http.ClientException('MTGJSON ha risposto ${response.statusCode} per $code');
    }
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    return body is Map && body['data'] is Map ? Map<String, dynamic>.from(body['data'] as Map) : null;
  }
}
