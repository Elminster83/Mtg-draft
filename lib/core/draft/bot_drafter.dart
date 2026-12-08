import 'dart:math';

import '../models/booster_pack.dart';
import '../models/mtg_card.dart';

/// Giocatore simulato: sceglie per rarita' e, dopo le prime scelte, resta
/// sui suoi due colori principali. Logica volutamente semplice.
class BotDrafter {
  BotDrafter({Random? random}) : _random = random ?? Random();

  final Random _random;

  /// Dopo quante carte il bot inizia a preferire i suoi colori.
  static const commitAfter = 4;

  /// Indice della carta scelta tra [options], sapendo cosa ha gia' preso ([pool]).
  int choose(List<PackCard> options, List<PackCard> pool) {
    if (options.isEmpty) throw ArgumentError('Bustina vuota');
    final favourite = favouriteColors(pool);
    var best = 0;
    var bestScore = double.negativeInfinity;
    for (var i = 0; i < options.length; i++) {
      // Un pizzico di casualita' cosi' i bot non sono tutti uguali.
      final s = score(options[i].card, favourite, pool.length) + _random.nextDouble() * 0.8;
      if (s > bestScore) {
        bestScore = s;
        best = i;
      }
    }
    return best;
  }

  /// Punteggio di una carta per un bot con colori preferiti [favourite].
  static double score(MtgCard card, List<String> favourite, int picksSoFar) {
    if (card.isBasicLand) return -10;
    var s = switch (card.rarity) {
      Rarity.mythic => 5.0,
      Rarity.rare => 4.0,
      Rarity.uncommon => 2.5,
      Rarity.common => 1.0,
      Rarity.special || Rarity.bonus => 2.0,
    };
    if (card.isCreature) s += 0.5;
    if (card.isLand) s -= 0.5;

    final colors = card.colors;
    if (picksSoFar >= commitAfter && favourite.isNotEmpty) {
      if (colors.isEmpty) {
        s += 0.5; // incolore: va bene in ogni mazzo
      } else if (colors.every(favourite.contains)) {
        s += 2.5;
      } else if (colors.any(favourite.contains)) {
        s += 0.5;
      } else {
        s -= 2.5;
      }
    }
    // Le carte con troppi colori sono difficili da giocare.
    if (colors.length > 2) s -= 1;
    return s;
  }

  /// I due colori piu' presenti nelle carte scelte, pesati per rarita'.
  static List<String> favouriteColors(List<PackCard> pool) {
    final weight = <String, double>{};
    for (final pc in pool) {
      final w = pc.card.rarity.index >= Rarity.rare.index ? 2.0 : 1.0;
      for (final c in pc.card.colors) {
        weight[c] = (weight[c] ?? 0) + w;
      }
    }
    final sorted = weight.keys.toList()..sort((a, b) => weight[b]!.compareTo(weight[a]!));
    return sorted.take(2).toList();
  }
}
