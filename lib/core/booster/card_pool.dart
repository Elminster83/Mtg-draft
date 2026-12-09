import '../models/mtg_card.dart';
import '../sets/set_definition.dart';

/// Trattamenti grafici che rendono una stampa "alternativa" anche se ha il
/// bordo nero.
const _altFrameEffects = {'showcase', 'extendedart', 'inverted', 'etched'};

/// Organizza le carte scaricate in gruppi ("pool") secondo i filtri del set.
///
/// E' puro Dart (niente Flutter, niente rete) cosi' si testa facilmente.
class CardPool {
  CardPool(this.definition, Map<String, List<MtgCard>> cardsBySource) {
    _build(cardsBySource);
  }

  final SetDefinition definition;
  final Map<String, List<MtgCard>> _pools = {};

  /// Pesi delle carte nei pool con elenco esplicito (stesso ordine di
  /// [raw]); assente per i pool con estrazione uniforme.
  final Map<String, List<double>> _weights = {};

  List<double>? weights(String pool) => _weights[pool];
  final Map<Rarity, List<List<MtgCard>>> _pairs = {};
  final List<String> diagnostics = [];

  /// Carte di un pool (gia' risolte, senza seguire i fallback).
  List<MtgCard> raw(String pool) => _pools[pool] ?? const [];

  /// Carte di un pool seguendo la catena di fallback se e' vuoto.
  /// Restituisce anche il nome del pool effettivamente usato.
  (String, List<MtgCard>) resolve(String pool) {
    var current = pool;
    final visited = <String>{};
    while (visited.add(current)) {
      final cards = _pools[current] ?? const <MtgCard>[];
      if (cards.isNotEmpty) return (current, cards);
      final next = definition.pools[current]?.fallback;
      if (next == null) break;
      current = next;
    }
    return (pool, const []);
  }

  /// Coppie Echoed Pair (stampa principale) per rarita'.
  List<List<MtgCard>> pairs(Rarity rarity) => _pairs[rarity] ?? const [];

  /// Tutte le carte Echoed Pair (stampe principali) di ogni rarita'.
  List<MtgCard> get allPairCards =>
      [for (final list in _pairs.values) for (final p in list) ...p];

  static String _baseName(String name) => name.split(' // ').first.trim();

  void _build(Map<String, List<MtgCard>> cardsBySource) {
    final pairNames = definition.echoedPairNames;
    final kinds = <String, Map<String, PrintKind>>{};
    final filtered = <String, List<MtgCard>>{};

    for (final entry in cardsBySource.entries) {
      var cards = entry.value;
      if (entry.key == 'main' && cards.any((c) => c.booster)) {
        // Le stampe solo-Collector (booster == false) non vanno nelle Play Booster.
        cards = cards.where((c) => c.booster).toList();
      }
      kinds[entry.key] = _classifyPrints(cards);
      filtered[entry.key] = cards;
    }

    // Tutte le carte scaricate per id (per i pool con elenco esplicito).
    final byId = <String, MtgCard>{
      for (final list in cardsBySource.values)
        for (final c in list) c.id: c,
    };

    for (final filter in definition.pools.values) {
      final ids = filter.ids;
      if (ids != null) {
        final cards = <MtgCard>[];
        final w = <double>[];
        ids.forEach((id, weight) {
          final card = byId[id];
          if (card != null && weight > 0) {
            cards.add(card);
            w.add(weight);
          }
        });
        _pools[filter.name] = cards;
        _weights[filter.name] = w;
        continue;
      }
      final source = filtered[filter.source] ?? const <MtgCard>[];
      final kindById = kinds[filter.source] ?? const {};
      _pools[filter.name] = source.where((card) {
        if (filter.rarities != null && !filter.rarities!.contains(card.rarity)) {
          return false;
        }
        final kind = kindById[card.id] ?? PrintKind.main;
        if (filter.print == PrintKind.special) {
          if (kind == PrintKind.main) return false;
        } else if (filter.print != PrintKind.any && filter.print != kind) {
          return false;
        }
        final isPair = pairNames.contains(_baseName(card.name));
        if (filter.echoedPair != null && filter.echoedPair != isPair) return false;
        if (filter.land != null && filter.land != card.isLand) return false;
        if (filter.basic != null && filter.basic != card.isBasicLand) return false;
        if (filter.fullArt != null &&
            filter.fullArt != (card.fullArt || card.isBorderless)) {
          return false;
        }
        return true;
      }).toList(growable: false);
    }

    // Coppie Echoed Pair: cerchiamo la stampa principale di entrambi i nomi.
    final main = filtered['main'] ?? const <MtgCard>[];
    final mainKinds = kinds['main'] ?? const {};
    final mainByName = <String, MtgCard>{
      for (final c in main)
        if (mainKinds[c.id] == PrintKind.main) _baseName(c.name): c,
    };
    definition.echoedPairs.forEach((rarity, pairs) {
      final found = <List<MtgCard>>[];
      for (final pair in pairs) {
        final cards = pair.map((n) => mainByName[n]).toList();
        if (cards.every((c) => c != null)) {
          found.add(cards.cast<MtgCard>());
        } else {
          diagnostics.add('Coppia non trovata nei dati Scryfall: ${pair.join(' / ')}');
        }
      }
      _pairs[rarity] = found;
    });

    for (final name in definition.pools.keys) {
      final size = _pools[name]!.length;
      if (size == 0) {
        final (used, cards) = resolve(name);
        diagnostics.add(cards.isEmpty
            ? 'Pool "$name" vuoto e senza alternative'
            : 'Pool "$name" vuoto: uso "$used" (${cards.length} carte)');
      }
    }
  }

  /// Per ogni nome sceglie la stampa principale; le altre sono borderless o alt.
  Map<String, PrintKind> _classifyPrints(List<MtgCard> cards) {
    final byName = <String, List<MtgCard>>{};
    for (final c in cards) {
      byName.putIfAbsent(c.name, () => []).add(c);
    }
    final result = <String, PrintKind>{};
    for (final prints in byName.values) {
      if (prints.first.isBasicLand) {
        // Le terre base hanno piu' stampe "normali": le distingue fullArt.
        for (final p in prints) {
          result[p.id] = PrintKind.main;
        }
        continue;
      }
      prints.sort((a, b) => a.collectorNumberValue.compareTo(b.collectorNumberValue));
      bool isPlain(MtgCard c) =>
          !c.isBorderless &&
          !c.fullArt &&
          !c.frameEffects.any(_altFrameEffects.contains);
      final mainPrint = prints.firstWhere(isPlain, orElse: () => prints.first);
      for (final p in prints) {
        result[p.id] = identical(p, mainPrint)
            ? PrintKind.main
            : (p.isBorderless ? PrintKind.borderless : PrintKind.alt);
      }
    }
    return result;
  }

  /// Riepilogo leggibile delle dimensioni dei pool.
  Map<String, int> get poolSizes =>
      {for (final e in _pools.entries) e.key: e.value.length};
}
