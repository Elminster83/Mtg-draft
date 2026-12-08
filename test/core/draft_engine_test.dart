import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mtg_draft/core/booster/card_pool.dart';
import 'package:mtg_draft/core/draft/bot_drafter.dart';
import 'package:mtg_draft/core/draft/deck.dart';
import 'package:mtg_draft/core/draft/draft_engine.dart';
import 'package:mtg_draft/core/draft/draft_rules.dart';
import 'package:mtg_draft/core/draft/local_draft.dart';
import 'package:mtg_draft/core/models/booster_pack.dart';
import 'package:mtg_draft/core/models/mtg_card.dart';

import '../helpers/fake_set.dart';

/// Bustina finta con [size] carte chiamate `etichetta-n`.
BoosterPack _pack(String label, int size) => BoosterPack(setCode: 'tst', cards: [
      for (var i = 0; i < size; i++)
        PackCard(card: fakeCard('$label-$i', Rarity.common), slotLabel: 'x'),
    ]);

/// [players] posti x [rounds] giri; la bustina del posto s al giro r si chiama `r{giro}s{posto}`.
List<List<BoosterPack>> _table(int players, int rounds, int size) => [
      for (var s = 0; s < players; s++) [for (var r = 0; r < rounds; r++) _pack('r${r}s$s', size)],
    ];

void main() {
  group('DraftEngine', () {
    test('giro 1 passa a sinistra: il posto 0 riceve la bustina dal posto 3', () {
      final engine = DraftEngine(packsBySeat: _table(4, 3, 5));
      expect(engine.direction, PassDirection.left);
      for (var s = 0; s < 4; s++) {
        engine.pick(s, 0);
      }
      // A sinistra: il posto s passa al posto s+1, quindi 0 riceve da 3.
      expect(engine.currentPack(0)!.id, 'r0-s3');
      expect(engine.currentPack(1)!.id, 'r0-s0');
      expect(engine.currentPack(3)!.id, 'r0-s2');
    });

    test('giro 2 passa a destra, giro 3 di nuovo a sinistra', () {
      final engine = DraftEngine(packsBySeat: _table(4, 3, 2));
      void pickAll() {
        for (var s = 0; s < 4; s++) {
          engine.pick(s, 0);
        }
      }

      pickAll();
      pickAll(); // fine giro 1 (2 carte per bustina)
      expect(engine.round, 1);
      expect(engine.direction, PassDirection.right);
      pickAll();
      // A destra: il posto 0 riceve dal posto 1.
      expect(engine.currentPack(0)!.id, 'r1-s1');
      expect(engine.currentPack(3)!.id, 'r1-s0');
      pickAll();
      expect(engine.round, 2);
      expect(engine.direction, PassDirection.left);
      pickAll();
      expect(engine.currentPack(0)!.id, 'r2-s3');
      pickAll();
      expect(engine.isFinished, isTrue);
    });

    test('ogni bustina passa da tutti i posti in ordine', () {
      const players = 5;
      final engine = DraftEngine(packsBySeat: _table(players, 1, players));
      for (var pick = 0; pick < players; pick++) {
        for (var s = 0; s < players; s++) {
          engine.pick(s, 0);
        }
      }
      expect(engine.isFinished, isTrue);
      // La bustina aperta dal posto 2 e' stata vista da 2, 3, 4, 0, 1.
      final seats = engine.history.where((p) => p.packId == 'r0-s2').map((p) => p.seat).toList();
      expect(seats, [2, 3, 4, 0, 1]);
      final picks = engine.history.where((p) => p.packId == 'r0-s2').map((p) => p.pickNumber).toList();
      expect(picks, [1, 2, 3, 4, 5]);
    });

    test('un giocatore lento accumula bustine in coda', () {
      final engine = DraftEngine(packsBySeat: _table(3, 1, 6));
      engine.pick(2, 0); // il posto 2 passa al posto 0
      expect(engine.queueOf(0).map((p) => p.id), ['r0-s0', 'r0-s2']);
      expect(() => engine.pick(2, 0), throwsStateError);
    });

    test('a fine draft ognuno ha tutte le carte del suo numero di scelte', () {
      final engine = DraftEngine(packsBySeat: _table(8, 3, 14));
      while (!engine.isFinished) {
        for (final s in engine.seatsToPick) {
          engine.pick(s, 0);
        }
      }
      for (var s = 0; s < 8; s++) {
        expect(engine.poolOf(s), hasLength(42));
      }
      final names = {for (var s = 0; s < 8; s++) ...engine.poolOf(s).map((c) => c.card.name)};
      expect(names, hasLength(8 * 3 * 14));
    });

    test('i token restano fuori dal draft', () {
      final pack = BoosterPack(setCode: 'tst', cards: [
        PackCard(card: fakeCard('A', Rarity.common), slotLabel: 'x'),
        PackCard(card: fakeCard('Token', Rarity.common, token: true), slotLabel: 't'),
      ]);
      final engine = DraftEngine(packsBySeat: [
        [pack],
        [_pack('b', 1)],
      ]);
      expect(engine.currentPack(0)!.cards.map((c) => c.card.name), ['A']);
    });
  });

  group('LocalDraft con i bot', () {
    test('draft completo a 8 giocatori con bustine Reality Fracture', () {
      final def = loadFra();
      final pool = CardPool(def, fakeFraCards(def));
      final draft = LocalDraft.fromPool(pool, const DraftConfig(players: 8, seed: 42));
      final size = draft.currentPack!.cards.length;
      expect(draft.pickNumber, 1);
      expect(draft.waitingPacks, greaterThan(0), reason: 'i bot sono piu\' veloci');

      var picks = 0;
      while (!draft.isFinished) {
        draft.pick(0);
        picks++;
      }
      expect(picks, size * 3);
      for (var s = 0; s < 8; s++) {
        expect(draft.engine.poolOf(s), hasLength(size * 3));
      }
    });

    test('stesso seed, stesse bustine', () {
      final def = loadFra();
      final pool = CardPool(def, fakeFraCards(def));
      List<String> names(int seed) => generateDraftPacks(pool, DraftConfig(players: 4, seed: seed))
          .expand((seat) => seat)
          .expand((p) => p.cards)
          .map((c) => c.card.id)
          .toList();
      expect(names(7), names(7));
      expect(names(7), isNot(names(8)));
    });
  });

  group('BotDrafter', () {
    MtgCard card(String name, Rarity r, String cost) => MtgCard(
        id: name, name: name, setCode: 'tst', collectorNumber: '1', rarity: r,
        typeLine: 'Creature', manaCost: cost);

    test('preferisce la rarita\' piu\' alta all\'inizio', () {
      final bot = BotDrafter(random: Random(1));
      final options = [
        PackCard(card: card('C', Rarity.common, '{1}{W}'), slotLabel: ''),
        PackCard(card: card('M', Rarity.mythic, '{2}{U}'), slotLabel: ''),
      ];
      expect(bot.choose(options, const []), 1);
    });

    test('resta sui suoi colori', () {
      final bot = BotDrafter(random: Random(1));
      final pool = [
        for (var i = 0; i < 6; i++) PackCard(card: card('R$i', Rarity.common, '{R}'), slotLabel: ''),
      ];
      final options = [
        PackCard(card: card('Blue', Rarity.uncommon, '{U}'), slotLabel: ''),
        PackCard(card: card('Red', Rarity.common, '{1}{R}'), slotLabel: ''),
      ];
      expect(BotDrafter.favouriteColors(pool), ['R']);
      expect(bot.choose(options, pool), 1);
    });
  });

  group('LimitedDeck', () {
    test('costruzione automatica: 40 carte con terre nei colori giusti', () {
      MtgCard c(int i, String cost) => MtgCard(
          id: 'c$i', name: 'Card $i', setCode: 'tst', collectorNumber: '$i',
          rarity: Rarity.common, typeLine: 'Creature', manaCost: cost);
      final pool = [
        for (var i = 0; i < 15; i++) PackCard(card: c(i, '{1}{G}'), slotLabel: ''),
        for (var i = 15; i < 25; i++) PackCard(card: c(i, '{W}{W}'), slotLabel: ''),
        for (var i = 25; i < 33; i++) PackCard(card: c(i, '{B}'), slotLabel: ''),
      ];
      final deck = LimitedDeck.auto(pool);
      expect(deck.size, 40);
      expect(deck.main, hasLength(23));
      expect(deck.basicCount, 17);
      expect(deck.basics['U'], 0);
      expect(deck.basics['R'], 0);
      // Solo i due colori principali (verde, bianco) e nessuna carta nera.
      expect(deck.mainCards.any((p) => p.card.colors.contains('B')), isFalse);
      expect(deck.toText(), contains('Forest'));
    });

    test('colori e valore di mana dal costo', () {
      final card = MtgCard(
          id: 'x', name: 'x', setCode: 't', collectorNumber: '1', rarity: Rarity.rare,
          typeLine: 'Creature', manaCost: '{2}{W/U}{B}');
      expect(card.colors, {'W', 'U', 'B'});
      expect(card.manaValue, 4);
    });
  });
}
