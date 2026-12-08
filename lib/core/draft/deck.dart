import '../models/booster_pack.dart';
import '../models/mtg_card.dart';
import 'bot_drafter.dart';

/// Terre base disponibili senza limiti nel limited.
const basicLandNames = {
  'W': 'Plains',
  'U': 'Island',
  'B': 'Swamp',
  'R': 'Mountain',
  'G': 'Forest',
};

/// Una stampa per ogni terra base, presa dalle carte del set.
Map<String, MtgCard> basicPrintsFrom(Iterable<MtgCard> cards) {
  final result = <String, MtgCard>{};
  for (final c in cards) {
    if (!c.isBasicLand || c.fullArt) continue;
    for (final e in basicLandNames.entries) {
      if (c.name == e.value) result.putIfAbsent(e.key, () => c);
    }
  }
  return result;
}

/// Mazzo limited costruito con le carte del draft piu' terre base.
class LimitedDeck {
  LimitedDeck(this.pool, {Set<int>? main, Map<String, int>? basics})
      : main = main ?? <int>{},
        basics = {for (final c in basicLandNames.keys) c: basics?[c] ?? 0};

  static const targetSize = 40;

  /// Tutte le carte scelte nel draft.
  final List<PackCard> pool;

  /// Indici (in [pool]) delle carte nel mazzo; le altre sono in panchina.
  final Set<int> main;

  /// Terre base aggiunte, per colore ("W" -> 8 Plains).
  final Map<String, int> basics;

  List<PackCard> get mainCards => [for (final i in main) pool[i]];
  List<PackCard> get sideboard => [for (var i = 0; i < pool.length; i++) if (!main.contains(i)) pool[i]];

  int get basicCount => basics.values.fold(0, (a, b) => a + b);
  int get size => main.length + basicCount;
  int get landCount => mainCards.where((c) => c.card.isLand).length + basicCount;
  int get creatureCount => mainCards.where((c) => c.card.isCreature).length;

  void toggle(int index) => main.contains(index) ? main.remove(index) : main.add(index);

  /// Simboli di mana colorati nelle carte del mazzo, per colore.
  Map<String, int> get colorSymbols {
    final counts = {for (final c in basicLandNames.keys) c: 0};
    for (final pc in mainCards) {
      for (final c in basicLandNames.keys) {
        counts[c] = counts[c]! + RegExp('\\{[^}]*$c[^}]*\\}').allMatches(pc.card.manaCost).length;
      }
    }
    return counts;
  }

  /// Riempie il mazzo fino a 40 carte con terre base divise in proporzione ai
  /// simboli di mana delle carte nel mazzo.
  void suggestBasics() {
    for (final c in basics.keys) {
      basics[c] = 0;
    }
    final missing = targetSize - main.length;
    if (missing <= 0) return;
    final symbols = colorSymbols;
    final total = symbols.values.fold(0, (a, b) => a + b);
    if (total == 0) {
      // Nessun colore: terre divise a turno.
      final keys = basics.keys.toList();
      for (var i = 0; i < missing; i++) {
        basics[keys[i % keys.length]] = basics[keys[i % keys.length]]! + 1;
      }
      return;
    }
    // Metodo dei resti maggiori, cosi' la somma e' esatta.
    final shares = {for (final e in symbols.entries) e.key: e.value * missing / total};
    var assigned = 0;
    for (final e in shares.entries) {
      basics[e.key] = e.value.floor();
      assigned += e.value.floor();
    }
    final byRemainder = shares.keys.toList()
      ..sort((a, b) => (shares[b]! - shares[b]!.floor()).compareTo(shares[a]! - shares[a]!.floor()));
    for (var i = 0; assigned < missing; i++, assigned++) {
      final c = byRemainder[i % byRemainder.length];
      basics[c] = basics[c]! + 1;
    }
  }

  /// Costruzione automatica: i due colori principali, le 23 carte migliori e
  /// 17 terre (terre base calcolate con [suggestBasics]).
  factory LimitedDeck.auto(List<PackCard> pool, {int spells = 23}) {
    final deck = LimitedDeck(pool);
    final colors = BotDrafter.favouriteColors(pool);
    final candidates = <int>[
      for (var i = 0; i < pool.length; i++)
        if (!pool[i].card.isBasicLand &&
            (pool[i].card.colors.isEmpty || pool[i].card.colors.every(colors.contains)))
          i,
    ]..sort((a, b) => BotDrafter.score(pool[b].card, colors, pool.length)
        .compareTo(BotDrafter.score(pool[a].card, colors, pool.length)));
    // Le terre non base entrano solo se sono dei colori giusti (o incolori);
    // contano come carte del mazzo.
    deck.main.addAll(candidates.take(spells));
    deck.suggestBasics();
    return deck;
  }

  /// Tutte le carte del mazzo (terre base comprese), per la prova del mazzo.
  /// [basicPrints] da' la stampa da usare per ogni terra base; se manca si
  /// crea una carta solo testo.
  List<MtgCard> allCards([Map<String, MtgCard> basicPrints = const {}]) => [
        for (final pc in mainCards) pc.card,
        for (final e in basics.entries)
          for (var i = 0; i < e.value; i++)
            basicPrints[e.key] ??
                MtgCard(
                  id: 'basic-${e.key}',
                  name: basicLandNames[e.key]!,
                  setCode: '',
                  collectorNumber: '',
                  rarity: Rarity.common,
                  typeLine: 'Basic Land — ${basicLandNames[e.key]}',
                ),
      ];

  /// Elenco testuale del mazzo (formato "4 Plains"), da copiare o condividere.
  String toText() {
    final counts = <String, int>{};
    for (final pc in mainCards) {
      counts[pc.card.name] = (counts[pc.card.name] ?? 0) + 1;
    }
    for (final e in basics.entries) {
      if (e.value > 0) counts[basicLandNames[e.key]!] = (counts[basicLandNames[e.key]!] ?? 0) + e.value;
    }
    final side = <String, int>{};
    for (final pc in sideboard) {
      side[pc.card.name] = (side[pc.card.name] ?? 0) + 1;
    }
    final b = StringBuffer();
    for (final e in counts.entries) {
      b.writeln('${e.value} ${e.key}');
    }
    if (side.isNotEmpty) {
      b.writeln();
      b.writeln('Sideboard');
      for (final e in side.entries) {
        b.writeln('${e.value} ${e.key}');
      }
    }
    return b.toString();
  }
}
