import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mtg_draft/core/booster/booster_generator.dart';
import 'package:mtg_draft/core/booster/card_pool.dart';
import 'package:mtg_draft/core/draft/draft_rules.dart';
import 'package:mtg_draft/core/draft/local_draft.dart';
import 'package:mtg_draft/core/draft/saved_draft.dart';
import 'package:mtg_draft/core/models/mtg_card.dart';
import 'package:mtg_draft/core/online/online_models.dart';
import 'package:mtg_draft/core/sets/generic_set.dart';
import 'package:mtg_draft/core/sets/set_definition.dart';
import 'package:mtg_draft/features/sealed/sealed_flow.dart';

import '../helpers/fake_set.dart';

/// Un set finto con la struttura di Star Trek.
Map<String, List<MtgCard>> fakeTrkCards() {
  final main = <MtgCard>[];
  for (var i = 0; i < 81; i++) {
    main.add(fakeCard('C $i', Rarity.common, set: 'trk'));
  }
  for (var i = 0; i < 105; i++) {
    main.add(fakeCard('U $i', Rarity.uncommon, set: 'trk'));
  }
  for (var i = 0; i < 5; i++) {
    main.add(fakeCard('Anomaly $i', Rarity.uncommon, set: 'trk', type: 'Land'));
  }
  for (var i = 0; i < 65; i++) {
    main.add(fakeCard('R $i', Rarity.rare, set: 'trk'));
  }
  for (var i = 0; i < 10; i++) {
    main.add(fakeCard('Shock $i', Rarity.rare, set: 'trk', type: 'Land', number: 200 + i));
    main.add(fakeCard('Shock $i', Rarity.rare,
        set: 'trk', type: 'Land', fullArt: true, frameEffects: ['showcase'], number: 392 + i));
  }
  for (var i = 0; i < 25; i++) {
    main.add(fakeCard('M $i', Rarity.mythic, set: 'trk'));
  }
  for (var i = 0; i < 11; i++) {
    main.add(fakeCard('Planet $i', Rarity.common, set: 'trk', type: 'Land'));
  }
  for (final b in ['Plains', 'Island', 'Swamp', 'Mountain', 'Forest']) {
    main.add(fakeCard(b, Rarity.common, set: 'trk', type: 'Basic Land — $b'));
    main.add(fakeCard(b, Rarity.common, set: 'trk', type: 'Basic Land — $b', fullArt: true));
  }
  for (var i = 0; i < 8; i++) {
    main.add(fakeCard('U $i', Rarity.uncommon, set: 'trk', frameEffects: ['showcase'], number: 363 + i));
    main.add(fakeCard('R $i', Rarity.rare, set: 'trk', border: 'borderless', number: 332 + i));
    main.add(fakeCard('M $i', Rarity.mythic, set: 'trk', frameEffects: ['showcase'], number: 380 + i));
  }
  main.add(fakeCard('C 0', Rarity.common, set: 'trk', frameEffects: ['showcase'], number: 440));
  return {
    'main': main,
    'stardates': [for (var i = 0; i < 30; i++) fakeCard('Stardate $i', Rarity.mythic, set: 'sds')],
    'tokens': [
      for (var i = 0; i < 5; i++)
        fakeCard('Token $i', Rarity.common, set: 'ttrk', type: 'Token Creature', token: true),
    ],
  };
}

Map<String, List<MtgCard>> fakeOldSet(String code, {bool basics = true, bool mythics = false}) => {
      'main': [
        for (var i = 0; i < 80; i++) fakeCard('$code C $i', Rarity.common, set: code),
        for (var i = 0; i < 60; i++) fakeCard('$code U $i', Rarity.uncommon, set: code),
        for (var i = 0; i < 50; i++) fakeCard('$code R $i', Rarity.rare, set: code),
        if (mythics)
          for (var i = 0; i < 15; i++) fakeCard('$code M $i', Rarity.mythic, set: code),
        if (basics)
          for (final b in ['Plains', 'Island', 'Swamp', 'Mountain', 'Forest'])
            fakeCard(b, Rarity.common, set: code, type: 'Basic Land — $b'),
      ],
    };

ScryfallSetInfo info(String code, String date, {String type = 'expansion', int count = 250}) =>
    ScryfallSetInfo(code: code, name: 'Set $code', setType: type, releasedAt: date, cardCount: count);

void main() {
  group('Star Trek', () {
    final def = SetDefinition.fromJsonString(File('assets/sets/trk.json').readAsStringSync());

    test('il file del set e\' coerente', () {
      expect(def.code, 'trk');
      expect(def.cardsPerPack, 14);
      expect(def.packImageCrop, hasLength(4));
      for (final slot in def.slots) {
        for (final o in slot.outcomes) {
          expect(def.pools.containsKey(o.pool), isTrue, reason: o.pool);
        }
      }
    });

    test('una bustina ha 14 carte + 1 token, con rara e terra', () {
      final pool = CardPool(def, fakeTrkCards());
      expect(pool.raw('common').length, 81);
      expect(pool.raw('commonDual').length, 11);
      expect(pool.raw('specialLand').length, 10);
      expect(pool.raw('altCommon').length, 1);
      expect(pool.raw('specialBasic').length, 5);
      final gen = BoosterGenerator(pool, random: Random(3));
      var stardates = 0;
      for (var i = 0; i < 400; i++) {
        final pack = gen.generate();
        expect(pack.playableCards.length, 14);
        expect(pack.cards.length, 15);
        expect(pack.cards.where((c) => c.slotLabel == 'Rara / Mitica').single.card.rarity.index,
            greaterThanOrEqualTo(Rarity.rare.index));
        stardates += pack.cards.where((c) => c.card.setCode == 'sds').length;
      }
      // Circa 1 bustina su 25.
      expect(stardates, inInclusiveRange(4, 35));
    });
  });

  group('Tutte le espansioni (bustina standard)', () {
    test('solo i set in bustine, gia\' usciti e non digitali', () {
      const today = '2026-12-09';
      expect(info('lea', '1993-08-05', type: 'core', count: 295).isDraftable(today), isTrue);
      expect(info('mh3', '2024-06-14', type: 'masters').isDraftable(today), isTrue);
      expect(info('trc', '2026-11-13', type: 'commander').isDraftable(today), isFalse);
      expect(info('sld', '2019-12-02', type: 'box').isDraftable(today), isFalse);
      expect(info('xyz', '2027-02-01').isDraftable(today), isFalse);
      expect(info('tiny', '2020-01-01', count: 20).isDraftable(today), isFalse);
      expect(
          const ScryfallSetInfo(
                  code: 'ylci', name: 'Alchemy', setType: 'expansion', releasedAt: '2023-12-01',
                  cardCount: 100, digital: true)
              .isDraftable(today),
          isFalse);
    });

    test('set vecchio: Draft Booster da 15 carte, senza mitiche', () {
      final def = GenericSet.build(info('mir', '1996-10-08'));
      expect(def.generic, isTrue);
      expect(def.cardsPerPack, 15);
      final gen = BoosterGenerator(CardPool(def, fakeOldSet('mir')), random: Random(1));
      for (var i = 0; i < 100; i++) {
        final pack = gen.generate();
        expect(pack.cards.length, 15);
        expect(pack.cards.where((c) => c.card.rarity == Rarity.common && !c.card.isLand).length, 10);
        expect(pack.cards.where((c) => c.card.rarity == Rarity.uncommon).length, 3);
        expect(pack.cards.where((c) => c.card.rarity == Rarity.rare).length, 1);
        expect(pack.cards.where((c) => c.card.isBasicLand).length, 1);
      }
    });

    test('set senza terre base (Masters): 14 carte, nessun errore', () {
      final def = GenericSet.build(info('2xm', '2020-08-07', type: 'masters'));
      final gen = BoosterGenerator(CardPool(def, fakeOldSet('2xm', basics: false, mythics: true)));
      for (var i = 0; i < 50; i++) {
        expect(gen.generate().cards.length, 14);
      }
    });

    test('set dal 2024: Play Booster da 14 carte con mitiche', () {
      final def = GenericSet.build(info('dsk', '2024-09-27'));
      expect(def.cardsPerPack, 14);
      expect(def.boosterName, 'Play Booster');
      final gen = BoosterGenerator(CardPool(def, fakeOldSet('dsk', mythics: true)), random: Random(2));
      var mythic = 0;
      for (var i = 0; i < 300; i++) {
        final pack = gen.generate();
        expect(pack.cards.length, 14);
        mythic += pack.cards.where((c) => c.card.rarity == Rarity.mythic && !c.foil).length;
      }
      expect(mythic, greaterThan(10));
    });

    test('si puo\' fare un draft con un set generico', () {
      final def = GenericSet.build(info('rav', '2005-10-07'));
      final draft = LocalDraft.fromPool(
          CardPool(def, fakeOldSet('rav')), const DraftConfig(players: 4, seed: 1));
      while (!draft.isFinished) {
        draft.pick(0);
      }
      expect(draft.humanPool.length, 45);
    });
  });

  group('Sealed', () {
    test('6 bustine diventano le carte del mazzo, senza token', () {
      final def = loadFra();
      final packs = BoosterGenerator(CardPool(def, fakeFraCards(def)), random: Random(4))
          .generateMany(DraftFormat.sealed.packsPerPlayer);
      final saved = Sealed.newSaved(id: 's1', set: def, packs: packs, seed: 1);
      expect(saved.pool.length, 6 * 14);
      expect(saved.pool.where((c) => c.card.isToken), isEmpty);
      expect(saved.finished, isTrue);
      expect(saved.isSealed, isTrue);
      final back = SavedDraft.fromJson(saved.toJson());
      expect(back.isSealed, isTrue);
      expect(back.pool.length, saved.pool.length);
      expect(back.packsPerPlayer, 6);
    });

    test('i vecchi salvataggi sono booster draft', () {
      final json = Sealed.newSaved(id: 'x', set: loadFra(), packs: const [], seed: 1).toJson()
        ..remove('format');
      expect(SavedDraft.fromJson(json).isSealed, isFalse);
    });

    test('la stanza ricorda il formato', () {
      final room = Room.fromJson('ABCDE', {'hostUid': 'h', 'format': 'sealed', 'setCode': 'trk'});
      expect(room.isSealed, isTrue);
      expect(room.draftFormat.packsPerPlayer, 6);
      expect(Room.fromJson('ABCDE', {'hostUid': 'h'}).isSealed, isFalse);
    });
  });
}
