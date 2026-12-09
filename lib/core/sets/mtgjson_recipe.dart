import 'generic_set.dart';

/// Converte i dati di un set di MTGJSON (https://mtgjson.com, file
/// `api/v5/<CODICE>.json`) nella descrizione del set usata dall'app.
///
/// MTGJSON descrive le bustine vere, anche dei set vecchi: piu' composizioni
/// possibili con il loro peso (`boosters`) e i "fogli" da cui si pescano le
/// carte (`sheets`, carta -> peso). Le carte sono indicate con l'uuid di
/// MTGJSON: qui diventano id Scryfall, cosi' le immagini restano quelle di
/// Scryfall.
class MtgjsonRecipe {
  /// Tipi di bustina in ordine di preferenza.
  static const boosterTypes = ['play', 'draft', 'default'];

  /// Indirizzo della foto della bustina dato il codice prodotto TCGplayer.
  static String packImageUrl(String productId) =>
      'https://tcgplayer-cdn.tcgplayer.com/product/${productId}_in_1000x1000.jpg';

  /// Restituisce il JSON per [SetDefinition.fromJson], oppure null se MTGJSON
  /// non ha una composizione utilizzabile per questo set.
  ///
  /// [data] e' il campo `data` del file MTGJSON. [base] e' la descrizione
  /// standard dello stesso set (nome, colori, simbolo), che si completa.
  static Map<String, dynamic>? toSetJson(Map<String, dynamic> data, ScryfallSetInfo info,
      {List<String> notes = const []}) {
    final boosters = data['booster'];
    if (boosters is! Map) return null;
    String? type;
    for (final t in boosterTypes) {
      if (boosters[t] is Map) {
        type = t;
        break;
      }
    }
    if (type == null) return null;
    final booster = boosters[type] as Map;

    // uuid MTGJSON -> id Scryfall.
    final scryfallId = <String, String>{};
    for (final key in ['cards', 'tokens']) {
      for (final c in data[key] as List? ?? const []) {
        if (c is! Map) continue;
        final uuid = c['uuid'];
        final id = (c['identifiers'] as Map?)?['scryfallId'];
        if (uuid is String && id is String) scryfallId[uuid] = id;
      }
    }

    // Fogli: solo le carte che conosciamo (le altre sono di altri set).
    final pools = <String, dynamic>{};
    final sheetFoil = <String, bool>{};
    var dropped = 0;
    final sheets = booster['sheets'] as Map? ?? const {};
    sheets.forEach((name, raw) {
      if (raw is! Map) return;
      final ids = <String, double>{};
      (raw['cards'] as Map? ?? const {}).forEach((uuid, weight) {
        final id = scryfallId[uuid];
        if (id == null) {
          dropped++;
          return;
        }
        ids[id] = (ids[id] ?? 0) + (weight as num).toDouble();
      });
      if (ids.isEmpty) return;
      pools['$name'] = {'ids': ids};
      sheetFoil['$name'] = raw['foil'] == true;
    });
    if (pools.isEmpty) return null;

    // Composizioni: un foglio senza carte note (per esempio Special Guests,
    // che stanno in un altro set) diventa una comune, cosi' la bustina resta
    // della misura giusta.
    final commonSheet = pools.keys.where((k) {
      final l = k.toLowerCase();
      return l.contains('common') && !l.contains('uncommon') && !(sheetFoil[k] ?? false);
    }).firstOrNull;
    final variants = <Map<String, dynamic>>[];
    for (final b in booster['boosters'] as List? ?? const []) {
      if (b is! Map) continue;
      final contents = b['contents'] as Map? ?? const {};
      final slots = <Map<String, dynamic>>[];
      final ordered = contents.keys.map((k) => '$k').toList()..sort(_bySheetOrder);
      for (final original in ordered) {
        final sheet = pools.containsKey(original) ? original : commonSheet;
        if (sheet == null) continue;
        slots.add({
          'label': sheetLabel(sheet),
          'count': (contents[original] as num).toInt(),
          'foil': sheetFoil[sheet] ?? false,
          'optional': true,
          'outcomes': [
            {'pool': sheet, 'weight': 100},
          ],
        });
      }
      final weight = (b['weight'] as num?)?.toDouble() ?? 1;
      if (slots.isNotEmpty && weight > 0) variants.add({'weight': weight, 'slots': slots});
    }
    if (variants.isEmpty) return null;

    String? productId;
    for (final p in data['sealedProduct'] as List? ?? const []) {
      if (p is! Map || p['category'] != 'booster_pack') continue;
      final id = (p['identifiers'] as Map?)?['tcgplayerProductId'];
      if (id is! String) continue;
      final subtype = p['subtype'];
      if (subtype == type) {
        productId = id;
        break;
      }
      if (subtype != 'collector' && subtype != 'jumpstart') productId ??= id;
    }

    final base = GenericSet.build(info);
    return {
      'code': info.code,
      'name': info.name,
      'releaseDate': info.releasedAt,
      'recipeSource': 'mtgjson',
      'boosterType': type,
      'packArt': {
        'primaryColor': _hex(base.primaryColor),
        'secondaryColor': _hex(base.secondaryColor),
        'accentColor': _hex(base.accentColor),
        'symbolUrl': ?base.symbolUrl,
        if (productId != null) 'imageUrl': packImageUrl(productId),
        if (productId != null) 'aspectRatio': 0.56,
        if (productId != null) 'fill': true,
      },
      'sources': {'main': 'e:${info.code}'},
      'notes': [
        'Composizione reale della bustina ($type) da MTGJSON.',
        if (dropped > 0)
          '$dropped carte di altri set (per esempio The List o Special Guests) non sono incluse.',
        ...notes,
      ],
      'pools': pools,
      'slots': const [],
      'variants': variants,
    };
  }

  static String _hex(int argb) => '#${(argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  /// Ordine delle carte nella bustina: comuni, non comuni, rare, poi foil e
  /// terre, come quando la si apre.
  static int _bySheetOrder(String a, String b) => _rank(a).compareTo(_rank(b));

  static int _rank(String sheet) {
    final s = sheet.toLowerCase();
    if (s.contains('foil')) return 5;
    if (s.contains('land') || s.contains('basic')) return 6;
    if (s.contains('token')) return 7;
    if (s.contains('rare') || s.contains('mythic')) return 3;
    if (s.contains('wildcard')) return 4;
    if (s.contains('uncommon')) return 2;
    if (s.contains('common')) return 1;
    return 4;
  }

  /// Nome dello slot in italiano a partire dal nome del foglio MTGJSON.
  static String sheetLabel(String sheet) {
    final s = sheet.toLowerCase();
    if (s.contains('foil')) return 'Foil';
    if (s.contains('basic') || s.contains('land')) return 'Terra';
    if (s.contains('token')) return 'Token';
    if (s.contains('wildcard')) return 'Jolly';
    if (s.contains('dfc')) return 'Carta bifronte';
    if (s.contains('rare') || s.contains('mythic')) return 'Rara / Mitica';
    if (s.contains('uncommon')) return 'Non comune';
    if (s.contains('common')) return 'Comune';
    return sheet;
  }
}
