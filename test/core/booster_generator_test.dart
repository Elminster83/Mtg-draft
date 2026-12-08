import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mtg_draft/core/booster/booster_generator.dart';
import 'package:mtg_draft/core/booster/card_pool.dart';
import 'package:mtg_draft/core/models/booster_pack.dart';
import 'package:mtg_draft/core/models/mtg_card.dart';
import 'package:mtg_draft/core/sets/set_definition.dart';

import '../helpers/fake_set.dart';

void main() {
  late SetDefinition def;
  late CardPool pool;

  setUp(() {
    def = loadFra();
    pool = CardPool(def, fakeFraCards(def));
  });

  test('il file del set Reality Fracture e\' coerente', () {
    expect(def.code, 'fra');
    expect(def.echoedPairs[Rarity.uncommon]!.length * 2, 66);
    expect(def.echoedPairs[Rarity.rare]!.length * 2, 14);
    expect(def.echoedPairs[Rarity.mythic]!.length * 2, 6);
    for (final slot in def.slots) {
      for (final o in slot.outcomes) {
        if (o.pool.startsWith('pair:')) continue;
        expect(def.pools.containsKey(o.pool), isTrue, reason: o.pool);
      }
    }
  });

  test('i pool sono costruiti correttamente', () {
    expect(pool.raw('common').length, 71); // senza le terre doppie
    expect(pool.raw('uncommon').length, 43);
    expect(pool.raw('rare').length, 50 + 5); // + le portal land "normali"
    expect(pool.raw('mythic').length, 20);
    expect(pool.raw('commonDual').length, 10);
    expect(pool.raw('defaultBasic').length, 10);
    expect(pool.raw('towerBasic').length, 5);
    expect(pool.raw('altUncommon').length, 5);
    expect(pool.raw('altRare').length, 10);
    expect(pool.raw('portalViewLand').length, 5);
    expect(pool.raw('borderlessPairUncommon').length, 2);
    expect(pool.pairs(Rarity.uncommon).length, 33);
    expect(pool.pairs(Rarity.rare).length, 7);
    expect(pool.pairs(Rarity.mythic).length, 3);
    expect(pool.raw('specialGuest').length, 10);
    // La variante solo-Collector non c'e' da nessuna parte.
    final all = [for (final name in pool.poolSizes.keys) ...pool.raw(name)];
    expect(all.where((c) => !c.booster), isEmpty);
  });

  test('una bustina ha 14 carte Magic + 1 token, slot per slot', () {
    final gen = BoosterGenerator(pool, random: Random(1));
    for (var i = 0; i < 500; i++) {
      final pack = gen.generate();
      expect(pack.cards.length, 15);
      expect(pack.playableCards.length, 14);
      expect(pack.cards.last.card.isToken, isTrue);

      final bySlot = <String, List<PackCard>>{};
      for (final c in pack.cards) {
        bySlot.putIfAbsent(c.slotLabel, () => []).add(c);
      }
      expect(bySlot['Comune']!.length, 5);
      expect(bySlot['Comune']!.every((c) => c.card.rarity == Rarity.common && !c.card.isLand), isTrue);
      expect(bySlot['Non comune']!.single.card.rarity, Rarity.uncommon);
      expect(bySlot['Echoed Pairs']!.length, 3);
      final rare = bySlot['Rara / Mitica']!.single.card;
      expect([Rarity.rare, Rarity.mythic], contains(rare.rarity));
      expect(bySlot['Foil']!.single.foil, isTrue);
      expect(bySlot['Terra']!.single.card.isLand, isTrue);
    }
  });

  test('le carte Echoed Pairs contengono sempre una coppia vera', () {
    final gen = BoosterGenerator(pool, random: Random(2));
    String key(String a, String b) => ([a, b]..sort()).join('|');
    final pairNames = {
      for (final pairs in def.echoedPairs.values)
        for (final p in pairs) key(p[0], p[1])
    };
    for (var i = 0; i < 500; i++) {
      final echoed = gen.generate().cards.where((c) => c.slotLabel == 'Echoed Pairs').toList();
      final names = echoed.map((c) => c.card.name).toList();
      expect(names.toSet().length, 3, reason: 'nessun doppione');
      expect(echoed[0].card.rarity, echoed[1].card.rarity, reason: 'stessa rarita: $names');
      expect(pairNames.contains(key(names[0], names[1])), isTrue,
          reason: 'le prime due formano una coppia: $names');
      expect(def.echoedPairNames.contains(names[2]), isTrue);
    }
  });

  test('nessun doppione tra le carte non foil', () {
    final gen = BoosterGenerator(pool, random: Random(3));
    for (var i = 0; i < 500; i++) {
      final names = gen
          .generate()
          .cards
          .where((c) => !c.foil && !c.card.isLand && !c.card.isToken)
          .map((c) => c.card.name)
          .toList();
      expect(names.toSet().length, names.length, reason: '$names');
    }
  });

  test('le probabilita\' seguono quelle ufficiali (circa)', () {
    final gen = BoosterGenerator(pool, random: Random(42));
    const n = 20000;
    var mythic = 0, guest = 0, foilCommon = 0, pairUncommon = 0, dual = 0;
    for (var i = 0; i < n; i++) {
      final pack = gen.generate();
      final rare = pack.cards.firstWhere((c) => c.slotLabel == 'Rara / Mitica');
      if (rare.pool == 'mythic') mythic++;
      if (pack.cards.any((c) => c.pool == 'specialGuest')) guest++;
      if (pack.cards.firstWhere((c) => c.slotLabel == 'Foil').pool == 'common') foilCommon++;
      if (pack.cards.firstWhere((c) => c.slotLabel == 'Echoed Pairs').pool == 'pair:uncommon') {
        pairUncommon++;
      }
      if (pack.cards.firstWhere((c) => c.slotLabel == 'Terra').pool == 'commonDual') dual++;
    }
    expect(mythic / n, closeTo(0.148, 0.01));
    expect(guest / n, closeTo(1 / 55, 0.004));
    expect(foilCommon / n, closeTo(0.495, 0.015));
    expect(pairUncommon / n, closeTo(0.889 / 0.995, 0.015));
    expect(dual / n, closeTo(0.545, 0.015));
  });

  test('stesso seed, stesse bustine', () {
    final a = BoosterGenerator(pool, random: Random(7)).generateMany(3);
    final b = BoosterGenerator(pool, random: Random(7)).generateMany(3);
    for (var i = 0; i < 3; i++) {
      expect(a[i].cards.map((c) => c.card.id), b[i].cards.map((c) => c.card.id));
    }
  });

  test('se mancano varianti e Special Guests usa i pool di riserva', () {
    final poor = CardPool(def, fakeFraCards(def, withVariants: false, withSpecialGuests: false));
    expect(poor.diagnostics, isNotEmpty);
    final gen = BoosterGenerator(poor, random: Random(5));
    for (var i = 0; i < 2000; i++) {
      final pack = gen.generate();
      expect(pack.playableCards.length, 14);
      final rare = pack.cards.firstWhere((c) => c.slotLabel == 'Rara / Mitica');
      expect([Rarity.rare, Rarity.mythic], contains(rare.card.rarity));
    }
  });

  test('sealed: 6 bustine da 14 carte', () {
    final packs = BoosterGenerator(pool, random: Random(9)).generateMany(6);
    expect(packs.length, 6);
    expect(packs.expand((p) => p.playableCards).length, 84);
  });
}
