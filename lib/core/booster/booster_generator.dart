import 'dart:math';

import '../models/booster_pack.dart';
import '../models/mtg_card.dart';
import '../sets/set_definition.dart';
import 'card_pool.dart';

/// Genera bustine casuali seguendo la composizione descritta nel set.
///
/// Passa un [Random] con seed fisso per avere risultati ripetibili (test,
/// oppure in futuro per sincronizzare le bustine tra i giocatori).
class BoosterGenerator {
  BoosterGenerator(this.pool, {Random? random}) : _random = random ?? Random();

  final CardPool pool;
  final Random _random;

  SetDefinition get definition => pool.definition;

  BoosterPack generate() {
    final cards = <PackCard>[];
    // Evita doppioni della stessa carta nelle posizioni non foil.
    final used = <String>{};

    final variants = definition.variants;
    final slots = variants.isEmpty
        ? definition.slots
        : _pickVariant(variants).slots;

    for (final slot in slots) {
      if (slot.type == SlotType.echoedPairs) {
        cards.addAll(_echoedPairs(slot, used));
        continue;
      }
      for (var i = 0; i < slot.count; i++) {
        final outcome = _pickOutcome(slot.outcomes);
        final foil = outcome.foil ?? slot.foil;
        final (poolName, candidates) = pool.resolve(outcome.pool);
        if (candidates.isEmpty) {
          if (slot.optional) continue;
          throw StateError(
              'Nessuna carta disponibile per "${outcome.pool}" (${slot.label})');
        }
        final card = _pickCard(candidates, foil ? const {} : used,
            weights: pool.weights(poolName));
        if (!foil) used.add(card.name);
        cards.add(PackCard(
            card: card, slotLabel: slot.label, foil: foil, pool: poolName));
      }
    }
    return BoosterPack(setCode: definition.code, cards: cards);
  }

  /// Genera [count] bustine (es. 3 per il booster draft, 6 per il sealed).
  List<BoosterPack> generateMany(int count) =>
      List.generate(count, (_) => generate());

  /// Slot Echoed Pairs: due carte formano una coppia della stessa rarita',
  /// la terza e' una carta Echoed Pair non collegata.
  List<PackCard> _echoedPairs(SlotDefinition slot, Set<String> used) {
    final result = <PackCard>[];

    // 1) La coppia.
    final pairOutcome = _pickOutcome(slot.outcomes);
    final rarity = _rarityOf(pairOutcome.pool);
    final borderless = !pairOutcome.pool.startsWith('pair:');
    final pairs = pool.pairs(rarity);
    if (pairs.isNotEmpty) {
      final pair = pairs[_random.nextInt(pairs.length)];
      for (final card in pair) {
        final shown = borderless ? _borderlessVersion(card, pairOutcome.pool) : card;
        used.add(card.name);
        result.add(PackCard(
            card: shown,
            slotLabel: slot.label,
            foil: pairOutcome.foil ?? slot.foil,
            pool: borderless ? pairOutcome.pool : 'pair:${rarity.name}'));
      }
    } else {
      // Dati incompleti: due carte qualsiasi della rarita'.
      for (var i = 0; i < 2; i++) {
        result.add(_single(slot, pairOutcome, rarity, used));
      }
    }

    // 2) Le carte rimanenti, scollegate.
    for (var i = 2; i < slot.count; i++) {
      final outcome = _pickOutcome(slot.outcomes);
      result.add(_single(slot, outcome, _rarityOf(outcome.pool), used));
    }
    return result;
  }

  PackCard _single(SlotDefinition slot, SlotOutcome outcome, Rarity rarity,
      Set<String> used) {
    List<MtgCard> candidates;
    String poolName;
    if (outcome.pool.startsWith('pair:')) {
      candidates = [for (final p in pool.pairs(rarity)) ...p];
      poolName = outcome.pool;
      if (candidates.isEmpty) {
        (poolName, candidates) = pool.resolve(rarity.name);
      }
    } else {
      (poolName, candidates) = pool.resolve(outcome.pool);
      // Variante senza bordo mancante o gia' usata dalla coppia: prendi
      // un'altra carta Echoed Pair normale della stessa rarita'.
      final borderless = pool.raw(outcome.pool);
      if (borderless.every((c) => used.contains(c.name)) &&
          pool.pairs(rarity).isNotEmpty) {
        poolName = 'pair:${rarity.name}';
        candidates = [for (final p in pool.pairs(rarity)) ...p];
      }
    }
    if (candidates.isEmpty) {
      throw StateError('Nessuna carta per ${outcome.pool} (${slot.label})');
    }
    final card = _pickCard(candidates, used);
    used.add(card.name);
    return PackCard(
        card: card,
        slotLabel: slot.label,
        foil: outcome.foil ?? slot.foil,
        pool: poolName);
  }

  /// Cerca la stampa borderless della carta; se manca usa quella normale.
  MtgCard _borderlessVersion(MtgCard card, String poolName) {
    final (_, borderless) = pool.resolve(poolName);
    return borderless.firstWhere((c) => c.name == card.name, orElse: () => card);
  }

  Rarity _rarityOf(String poolName) {
    if (poolName.startsWith('pair:')) return Rarity.parse(poolName.substring(5));
    final rarities = definition.pools[poolName]?.rarities;
    return (rarities == null || rarities.isEmpty) ? Rarity.uncommon : rarities.first;
  }

  SlotOutcome _pickOutcome(List<SlotOutcome> outcomes) {
    if (outcomes.length == 1) return outcomes.first;
    final total = outcomes.fold<double>(0, (sum, o) => sum + o.weight);
    var roll = _random.nextDouble() * total;
    for (final o in outcomes) {
      roll -= o.weight;
      if (roll < 0) return o;
    }
    return outcomes.last;
  }

  PackVariant _pickVariant(List<PackVariant> variants) {
    final total = variants.fold<double>(0, (sum, v) => sum + v.weight);
    var roll = _random.nextDouble() * total;
    for (final v in variants) {
      roll -= v.weight;
      if (roll < 0) return v;
    }
    return variants.last;
  }

  MtgCard _pickCard(List<MtgCard> candidates, Set<String> exclude, {List<double>? weights}) {
    if (weights != null && weights.length == candidates.length) {
      var total = 0.0;
      for (var i = 0; i < candidates.length; i++) {
        if (!exclude.contains(candidates[i].name)) total += weights[i];
      }
      final skip = total > 0;
      if (!skip) total = weights.fold(0, (a, b) => a + b);
      var roll = _random.nextDouble() * total;
      for (var i = 0; i < candidates.length; i++) {
        if (skip && exclude.contains(candidates[i].name)) continue;
        roll -= weights[i];
        if (roll < 0) return candidates[i];
      }
      return candidates.last;
    }
    final available = exclude.isEmpty
        ? candidates
        : candidates.where((c) => !exclude.contains(c.name)).toList();
    final list = available.isEmpty ? candidates : available;
    return list[_random.nextInt(list.length)];
  }
}
