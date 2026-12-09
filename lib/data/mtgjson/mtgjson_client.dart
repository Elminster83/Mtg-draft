import 'dart:convert';
import 'dart:isolate';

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

  /// Foto delle bustine di tutti i set: codice Scryfall -> codice prodotto
  /// TCGplayer della bustina (dall'elenco `SetList.json`, circa 2,5 MB).
  Future<Map<String, String>> packProducts() async {
    final response = await _http.get(
      Uri.https('mtgjson.com', '/api/v5/SetList.json'),
      headers: const {'User-Agent': 'MtgDraftFriends/0.1', 'Accept': 'application/json'},
    );
    if (response.statusCode != 200) {
      throw http.ClientException('MTGJSON ha risposto ${response.statusCode} per l\'elenco dei set');
    }
    final bytes = response.bodyBytes;
    // Il file e' grande: lo si legge in un isolate per non bloccare lo schermo.
    return Isolate.run(() => packProductsFromSetList(jsonDecode(utf8.decode(bytes))));
  }

  /// Tipi di bustina preferiti per la foto, in ordine.
  static const _subtypeOrder = ['play', 'draft', 'default', 'set'];

  static Map<String, String> packProductsFromSetList(Object? json) {
    final result = <String, String>{};
    final data = json is Map ? json['data'] : null;
    if (data is! List) return result;
    for (final set in data) {
      if (set is! Map) continue;
      final code = (set['code'] as String? ?? '').toLowerCase().replaceAll(RegExp(r'_$'), '');
      String? best;
      var bestRank = 1 << 30;
      for (final p in set['sealedProduct'] as List? ?? const []) {
        if (p is! Map || p['category'] != 'booster_pack') continue;
        final id = (p['identifiers'] as Map?)?['tcgplayerProductId'];
        final subtype = p['subtype'] as String? ?? '';
        if (id is! String || subtype == 'collector' || subtype == 'jumpstart') continue;
        var rank = _subtypeOrder.indexOf(subtype);
        if (rank < 0) rank = _subtypeOrder.length;
        if (rank < bestRank) {
          best = id;
          bestRank = rank;
        }
      }
      if (code.isNotEmpty && best != null) result[code] = best;
    }
    return result;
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
