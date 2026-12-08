import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mtg_draft/core/booster/card_pool.dart';
import 'package:mtg_draft/core/draft/deck.dart';
import 'package:mtg_draft/core/draft/goldfish.dart';
import 'package:mtg_draft/core/draft/local_draft.dart';
import 'package:mtg_draft/core/draft/saved_draft.dart';
import 'package:mtg_draft/core/models/booster_pack.dart';
import 'package:mtg_draft/core/models/mtg_card.dart';
import 'package:mtg_draft/data/drafts/draft_store.dart';

import '../helpers/fake_set.dart';

void main() {
  group('Salvataggio draft', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('drafts'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('un draft interrotto si riprende uguale (stesse bustine, stessi bot)', () {
      final def = loadFra();
      final pool = CardPool(def, fakeFraCards(def));
      const config = DraftConfig(players: 6, seed: 99);
      final original = LocalDraft.fromPool(pool, config);
      final rng = Random(5);
      for (var i = 0; i < 20; i++) {
        original.pick(rng.nextInt(original.currentPack!.cards.length));
      }
      final resumed = LocalDraft.replay(pool, config, original.humanPicks);
      expect(resumed.round, original.round);
      expect(resumed.currentPack!.cards.map((c) => c.card.id),
          original.currentPack!.cards.map((c) => c.card.id));
      for (var s = 0; s < 6; s++) {
        expect(resumed.engine.poolOf(s).map((c) => c.card.id),
            original.engine.poolOf(s).map((c) => c.card.id));
      }
    });

    test('draft, carte e mazzo si salvano e si rileggono dal disco', () async {
      final def = loadFra();
      final pool = CardPool(def, fakeFraCards(def));
      final draft = LocalDraft.fromPool(pool, const DraftConfig(players: 4, seed: 1));
      while (!draft.isFinished) {
        draft.pick(0);
      }
      final deck = LimitedDeck.auto(draft.humanPool);
      final saved = SavedDraft(
        id: '123',
        setCode: 'fra',
        setName: 'Reality Fracture',
        createdAt: DateTime(2026, 12, 8, 20, 30),
        players: 4,
        seed: 1,
        picks: List.of(draft.humanPicks),
        pool: List.of(draft.humanPool),
        finished: true,
        deckMain: deck.main,
        deckBasics: deck.basics,
        deckBuilt: true,
      );
      final store = DraftStore(dir);
      await store.save(saved);
      await store.save(SavedDraft(
          id: '456', setCode: 'xyz', setName: 'Altro', createdAt: DateTime(2026), players: 8, seed: 2));

      final all = await store.list();
      expect(all.map((d) => d.id), ['123', '456']);
      final loaded = (await store.list(setCode: 'fra')).single;
      expect(loaded.finished, isTrue);
      expect(loaded.picks, saved.picks);
      expect(loaded.pool.map((c) => c.card.name), saved.pool.map((c) => c.card.name));
      expect(loaded.pool.map((c) => c.foil), saved.pool.map((c) => c.foil));
      expect(loaded.deckMain, deck.main);
      expect(loaded.deckBasics, deck.basics);

      await store.delete('123');
      expect((await store.list()).map((d) => d.id), ['456']);
    });
  });

  group('Prova del mazzo', () {
    List<MtgCard> deck() => [
          for (var i = 0; i < 23; i++)
            MtgCard(id: 's$i', name: 'Spell $i', setCode: 't', collectorNumber: '$i',
                rarity: Rarity.common, typeLine: i.isEven ? 'Creature' : 'Instant', manaCost: '{1}{G}'),
          for (var i = 0; i < 17; i++)
            MtgCard(id: 'l$i', name: 'Forest', setCode: 't', collectorNumber: '$i',
                rarity: Rarity.common, typeLine: 'Basic Land — Forest'),
        ];

    test('mano da 7, mulligan con carte in fondo, turni e pescate', () {
      final g = Goldfish(deck(), random: Random(3));
      expect(g.hand, hasLength(7));
      expect(g.library, hasLength(33));
      expect(g.choosingHand, isTrue);

      g.mulligan();
      g.mulligan();
      expect(g.hand, hasLength(7));
      expect(g.mulligans, 2);
      g.keep();
      expect(g.toBottom, 2);
      expect(g.turn, 0);
      final bottom = g.hand.first;
      g.putOnBottom(0);
      g.putOnBottom(0);
      expect(g.hand, hasLength(5));
      expect(g.library.last, isNot(same(bottom)));
      expect(g.library[g.library.length - 2], same(bottom));
      expect(g.turn, 1, reason: 'si parte giocando per primi, senza pescare');

      g.nextTurn();
      expect(g.turn, 2);
      expect(g.hand, hasLength(6));
      expect(g.library.length + g.hand.length, 40);
    });

    test('giocare, tappare, stappare a inizio turno', () {
      final g = Goldfish(deck(), random: Random(1))..keep();
      final landIndex = g.hand.indexWhere((c) => c.isLand);
      expect(landIndex, isNot(-1));
      g.play(landIndex);
      expect(g.lands, 1);
      expect(g.landsPlayedThisTurn, 1);
      g.toggleTap(0);
      expect(g.untappedLands, 0);
      g.nextTurn();
      expect(g.untappedLands, 1);
      expect(g.landsPlayedThisTurn, 0);

      final instant = g.hand.indexWhere((c) => c.typeLine == 'Instant');
      if (instant >= 0) {
        g.play(instant);
        expect(g.graveyard, hasLength(1));
      }
      g.newGame();
      expect(g.battlefield, isEmpty);
      expect(g.hand, hasLength(7));
      expect(g.turn, 0);
    });

    test('il mazzo per la prova contiene anche le terre base', () {
      final pool = [
        for (final c in deck().take(23)) PackCard(card: c, slotLabel: ''),
      ];
      final d = LimitedDeck.auto(pool);
      final cards = d.allCards();
      expect(cards, hasLength(40));
      expect(cards.where((c) => c.name == 'Forest'), hasLength(17));
    });
  });
}
