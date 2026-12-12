import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/decks/deck_list.dart';
import '../../core/models/mtg_card.dart';

/// Trova su Scryfall le carte di una lista (immagine, tipo, testo) con
/// `/cards/collection`: 75 carte per richiesta, quindi un mazzo Commander
/// sono 2 richieste. Prima si cerca la stampa esatta, se non c'e' solo il nome.
class CardResolver {
  CardResolver({http.Client? httpClient}) : _http = httpClient ?? http.Client();

  final http.Client _http;

  static const _headers = {
    'User-Agent': 'MtgDraftFriends/0.1',
    'Accept': 'application/json',
    'Content-Type': 'application/json',
  };
  static const batchSize = 75;

  /// Cerca le carte di [entries] che non sono ancora state trovate e le
  /// riempie. Restituisce quante ne mancano ancora.
  Future<int> resolve(List<DeckEntry> entries) async {
    final todo = [
      for (final e in entries)
        if (!e.resolved) e,
    ];
    if (todo.isEmpty) return 0;

    // 1) La stampa precisa (id Scryfall, set + numero, o nome + set).
    await _lookup(todo, exact: true);
    // 2) Quelle che mancano: solo il nome (la stampa piu' recente).
    final left = [
      for (final e in todo)
        if (!e.resolved) e,
    ];
    if (left.isNotEmpty) await _lookup(left, exact: false);
    return todo.where((e) => !e.resolved).length;
  }

  static Map<String, String> identifierFor(DeckEntry e, {required bool exact}) {
    final name = e.name.contains(' // ') ? e.name.split(' // ').first : e.name;
    if (!exact) return {'name': name};
    if (e.scryfallId.isNotEmpty) return {'id': e.scryfallId};
    if (e.setCode.isNotEmpty && e.collectorNumber.isNotEmpty) {
      return {'set': e.setCode, 'collector_number': e.collectorNumber};
    }
    if (e.setCode.isNotEmpty) return {'name': name, 'set': e.setCode};
    return {'name': name};
  }

  Future<void> _lookup(List<DeckEntry> entries, {required bool exact}) async {
    for (var start = 0; start < entries.length; start += batchSize) {
      if (start > 0) await Future<void>.delayed(const Duration(milliseconds: 120));
      final batch = entries.sublist(start, (start + batchSize).clamp(0, entries.length));
      final ids = [for (final e in batch) identifierFor(e, exact: exact)];
      final http.Response response;
      try {
        response = await _http
            .post(
              Uri.https('api.scryfall.com', '/cards/collection'),
              headers: _headers,
              body: jsonEncode({'identifiers': ids}),
            )
            .timeout(const Duration(seconds: 30));
      } catch (_) {
        throw CardResolverException('Scryfall non risponde: controlla la connessione.');
      }
      if (response.statusCode != 200) {
        throw CardResolverException('Scryfall ha risposto ${response.statusCode} cercando le carte.');
      }
      final body = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final cards = [
        for (final c in body['data'] as List? ?? const []) MtgCard.fromScryfall(c as Map<String, dynamic>),
      ];
      match(batch, cards, exact: exact);
    }
  }

  /// Associa le carte trovate alle righe della lista.
  static void match(List<DeckEntry> entries, List<MtgCard> cards, {required bool exact}) {
    String norm(String s) => s.toLowerCase().trim();
    final byId = {for (final c in cards) c.id: c};
    final byPrint = {for (final c in cards) '${c.setCode}|${norm(c.collectorNumber)}': c};
    final byName = <String, MtgCard>{};
    for (final c in cards) {
      byName.putIfAbsent(norm(c.name), () => c);
      if (c.name.contains(' // ')) byName.putIfAbsent(norm(c.name.split(' // ').first), () => c);
    }
    for (final e in entries) {
      if (e.resolved) continue;
      final id = identifierFor(e, exact: exact);
      MtgCard? found;
      if (id.containsKey('id')) {
        found = byId[id['id']];
      } else if (id.containsKey('collector_number')) {
        found = byPrint['${id['set']}|${norm(id['collector_number']!)}'];
      }
      if (found == null && !id.containsKey('id') && !id.containsKey('collector_number')) {
        final c = byName[norm(e.name)] ?? byName[norm(id['name']!)];
        if (c != null && (!id.containsKey('set') || c.setCode == id['set'])) found = c;
      }
      if (found != null) e.card = found;
    }
  }
}

class CardResolverException implements Exception {
  CardResolverException(this.message);
  final String message;
  @override
  String toString() => message;
}
