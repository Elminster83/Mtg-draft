import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/models/mtg_card.dart';
import '../../core/sets/generic_set.dart';

/// Client minimale per l'API pubblica di Scryfall (https://scryfall.com/docs/api).
///
/// Scryfall chiede un User-Agent esplicito e al massimo ~10 richieste al
/// secondo: tra una pagina e l'altra aspettiamo 120 ms.
class ScryfallClient {
  ScryfallClient({http.Client? httpClient}) : _http = httpClient ?? http.Client();

  final http.Client _http;
  static const _headers = {
    'User-Agent': 'MtgDraftFriends/0.1',
    'Accept': 'application/json',
  };

  /// Scarica tutte le stampe che corrispondono alla [query] (tutte le pagine).
  /// Una ricerca senza risultati restituisce una lista vuota.
  Future<List<MtgCard>> search(String query) async {
    final cards = <MtgCard>[];
    Uri? next = Uri.https('api.scryfall.com', '/cards/search', {
      'q': query,
      'unique': 'prints',
      'include_extras': 'true',
      'include_variations': 'true',
      'order': 'set',
    });
    while (next != null) {
      final response = await _http.get(next, headers: _headers);
      if (response.statusCode == 404) break; // nessuna carta trovata
      if (response.statusCode != 200) {
        throw ScryfallException(
            'Scryfall ha risposto ${response.statusCode} per "$query"');
      }
      final body = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      for (final raw in body['data'] as List) {
        cards.add(MtgCard.fromScryfall(raw as Map<String, dynamic>));
      }
      next = body['has_more'] == true ? Uri.parse(body['next_page'] as String) : null;
      if (next != null) await Future<void>.delayed(const Duration(milliseconds: 120));
    }
    return cards;
  }
}

extension ScryfallSets on ScryfallClient {
  /// Elenco di tutte le espansioni di Magic.
  Future<List<ScryfallSetInfo>> sets() async {
    final response = await _http.get(Uri.https('api.scryfall.com', '/sets'),
        headers: ScryfallClient._headers);
    if (response.statusCode != 200) {
      throw ScryfallException('Scryfall ha risposto ${response.statusCode} per l\'elenco dei set');
    }
    final body = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    return [
      for (final raw in body['data'] as List) ScryfallSetInfo.fromJson(raw as Map<String, dynamic>),
    ];
  }
}

class ScryfallException implements Exception {
  ScryfallException(this.message);
  final String message;
  @override
  String toString() => message;
}
