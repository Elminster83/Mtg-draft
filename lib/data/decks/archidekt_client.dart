import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/decks/deck_list.dart';

/// Un mazzo nell'elenco di un utente di Archidekt (senza le carte).
class ArchidektDeckSummary {
  const ArchidektDeckSummary({
    required this.id,
    required this.name,
    required this.format,
    this.updatedAt,
    this.imageUrl,
  });

  final int id;
  final String name;
  final PlayFormat format;
  final DateTime? updatedAt;
  final String? imageUrl;

  factory ArchidektDeckSummary.fromJson(Map json) => ArchidektDeckSummary(
    id: (json['id'] as num).toInt(),
    name: json['name'] as String? ?? 'Mazzo',
    format: PlayFormat.fromArchidekt((json['deckFormat'] as num?)?.toInt() ?? 0),
    updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? ''),
    imageUrl: json['featured'] as String?,
  );
}

class ArchidektException implements Exception {
  ArchidektException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Legge i mazzi pubblici di Archidekt (https://archidekt.com).
///
/// Archidekt non chiede chiavi ne' accesso: i mazzi pubblici (e quelli "non
/// in elenco", con il link) si leggono con le stesse chiamate che usa il sito.
/// Lo staff chiede di non esagerare con le richieste e di citare Archidekt:
/// l'app scarica solo quando lo chiede l'utente e mostra sempre la fonte.
class ArchidektClient {
  ArchidektClient({http.Client? httpClient}) : _http = httpClient ?? http.Client();

  final http.Client _http;

  static const host = 'archidekt.com';
  static const _headers = {'User-Agent': 'MtgDraftFriends/0.1 (app Android tra amici)', 'Accept': 'application/json'};

  /// Indirizzo del mazzo sul sito.
  static String deckUrl(int id) => 'https://archidekt.com/decks/$id';

  /// L'id del mazzo da un link ("https://archidekt.com/decks/123456/nome")
  /// o dal numero da solo. Null se non c'e'.
  static int? deckIdFrom(String input) {
    final text = input.trim();
    final direct = int.tryParse(text);
    if (direct != null) return direct;
    final m = RegExp(r'archidekt\.com/(?:api/)?decks/(\d+)').firstMatch(text);
    return m == null ? null : int.parse(m.group(1)!);
  }

  Future<Map<String, dynamic>> _get(Uri uri) async {
    final http.Response response;
    try {
      response = await _http.get(uri, headers: _headers).timeout(const Duration(seconds: 20));
    } catch (e) {
      throw ArchidektException('Archidekt non risponde: controlla la connessione.');
    }
    if (response.statusCode == 404) throw ArchidektException('Non trovato su Archidekt (forse il mazzo e\' privato).');
    if (response.statusCode == 403 || response.statusCode == 401) {
      throw ArchidektException(
        'Archidekt non permette di leggere questo mazzo: deve essere pubblico o "non in elenco".',
      );
    }
    if (response.statusCode != 200) throw ArchidektException('Archidekt ha risposto ${response.statusCode}.');
    try {
      return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      throw ArchidektException('Risposta di Archidekt non leggibile.');
    }
  }

  /// I mazzi pubblici dell'utente [username], dal piu' recente.
  Future<List<ArchidektDeckSummary>> userDecks(String username, {int maxPages = 10}) async {
    final name = username.trim();
    if (name.isEmpty) throw ArchidektException('Scrivi il nome utente di Archidekt.');
    final result = <ArchidektDeckSummary>[];
    for (var page = 1; page <= maxPages; page++) {
      final body = await _get(
        Uri.https(host, '/api/decks/v3/', {
          'ownerUsername': name,
          'orderBy': '-updatedAt',
          'page': '$page',
          'pageSize': '50',
        }),
      );
      final list = body['results'] as List? ?? const [];
      for (final d in list) {
        final map = d as Map;
        // Il filtro per nome utente a volte e' parziale: si tengono solo i suoi.
        final owner = (map['owner'] as Map?)?['username'] as String?;
        if (owner != null && owner.toLowerCase() != name.toLowerCase()) continue;
        result.add(ArchidektDeckSummary.fromJson(map));
      }
      if (body['next'] == null || list.isEmpty) break;
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
    return result;
  }

  /// Scarica un mazzo con tutte le carte.
  Future<ImportedDeck> deck(int id, {String? localId}) async =>
      parseDeck(await _get(Uri.https(host, '/api/decks/$id/')), localId: localId);

  /// Converte la risposta di `/api/decks/{id}/` in un mazzo dell'app.
  static ImportedDeck parseDeck(Map<String, dynamic> json, {String? localId}) {
    final id = (json['id'] as num?)?.toInt() ?? 0;
    // Le categorie fuori dal mazzo (Maybeboard e quelle create dall'utente).
    final excluded = <String>{};
    final premier = <String>{};
    for (final c in (json['categories'] as List? ?? const [])) {
      final cat = c as Map;
      final name = cat['name'] as String? ?? '';
      if (cat['includedInDeck'] == false) excluded.add(name);
      if (cat['isPremier'] == true) premier.add(name);
    }
    final format = PlayFormat.fromArchidekt((json['deckFormat'] as num?)?.toInt() ?? 0);
    final entries = <DeckEntry>[];
    for (final raw in (json['cards'] as List? ?? const [])) {
      final c = raw as Map;
      if (c['deletedAt'] != null) continue;
      final qty = (c['quantity'] as num?)?.toInt() ?? 1;
      if (qty <= 0) continue;
      final card = c['card'] as Map? ?? const {};
      final oracle = card['oracleCard'] as Map? ?? const {};
      final name = (oracle['name'] as String?) ?? (card['name'] as String?) ?? '';
      if (name.isEmpty) continue;
      final cats = [for (final x in (c['categories'] as List? ?? const [])) '$x'];
      final DeckSection section;
      if (cats.contains('Commander') || cats.any(premier.contains)) {
        section = DeckSection.commander;
      } else if (cats.contains('Sideboard')) {
        section = DeckSection.sideboard;
      } else if (cats.contains('Maybeboard') || cats.any(excluded.contains)) {
        section = DeckSection.maybe;
      } else {
        section = DeckSection.main;
      }
      final edition = card['edition'] as Map? ?? const {};
      entries.add(
        DeckEntry(
          name: name,
          quantity: qty,
          section: section,
          setCode: ((edition['editioncode'] as String?) ?? '').toLowerCase(),
          collectorNumber: card['collectorNumber']?.toString() ?? '',
          scryfallId: card['uid'] as String? ?? '',
        ),
      );
    }
    return ImportedDeck(
      id: localId ?? 'archidekt-$id',
      name: json['name'] as String? ?? 'Mazzo Archidekt',
      format: format,
      entries: entries,
      source: DeckSource.archidekt,
      sourceId: '$id',
    );
  }
}
