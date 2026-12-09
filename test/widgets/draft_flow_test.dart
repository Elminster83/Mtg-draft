import 'dart:convert';
import 'dart:io';

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mtg_draft/core/booster/card_pool.dart';
import 'package:mtg_draft/core/draft/local_draft.dart';
import 'package:mtg_draft/core/models/booster_pack.dart';
import 'package:mtg_draft/core/models/mtg_card.dart';
import 'package:mtg_draft/core/online/online_draft.dart';
import 'package:mtg_draft/core/online/online_models.dart';
import 'package:mtg_draft/core/sets/set_definition.dart';
import 'package:mtg_draft/features/draft/deck_builder_screen.dart';
import 'package:mtg_draft/features/draft/draft_screen.dart';

import '../helpers/fake_set.dart';

/// Toglie gli URL delle immagini: nei test non si va in rete.
BoosterPack _offline(BoosterPack p) => BoosterPack(
      setCode: p.setCode,
      cards: [
        for (final c in p.cards)
          PackCard(
            card: MtgCard(
              id: c.card.id,
              name: c.card.name,
              setCode: c.card.setCode,
              collectorNumber: c.card.collectorNumber,
              rarity: c.card.rarity,
              typeLine: c.card.typeLine,
              isToken: c.card.isToken,
            ),
            slotLabel: c.slotLabel,
            foil: c.foil,
          ),
      ],
    );

void main() {
  testWidgets('draft online: dopo la scelta si aspetta il vicino, poi arriva la bustina',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);

    final json = jsonDecode(File('assets/sets/fra.json').readAsStringSync()) as Map<String, dynamic>;
    (json['packArt'] as Map<String, dynamic>).remove('imageUrl');
    final def = SetDefinition.fromJson(json);
    final packs = generateDraftPacks(
            CardPool(def, fakeFraCards(def)), const DraftConfig(players: 4, seed: 5))
        .map((seat) => seat.map(_offline).toList())
        .toList();
    final me = OnlineDraft(packsBySeat: packs, mySeat: 1, humanSeats: {0, 1}, seed: 1);
    final friend = OnlineDraft(packsBySeat: packs, mySeat: 0, humanSeats: {0, 1}, seed: 1);
    final changes = StreamController<void>();
    addTearDown(changes.close);
    final sent = <PickRecord>[];

    await tester.pumpWidget(MaterialApp(
      home: DraftScreen(
        set: def,
        draft: me,
        changes: changes.stream,
        onPicked: (pick, index) => sent.add(me.recordOf(pick, index)),
        waitingBuilder: (_) => Text('Aspetto posto ${me.waitingFor}'),
      ),
    ));
    await tester.tap(find.byType(GestureDetector).first);
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.text('Scegli questa carta'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(sent, hasLength(1));
    expect(sent.single.packId, 'r0-s1');
    expect(find.text('Aspetto posto 0'), findsOneWidget);

    // L'amico al posto 0 sceglie: la sua bustina arriva qui.
    me.receive(friend.recordOf(friend.pick(0), 0));
    changes.add(null);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Scelta 2'), findsOneWidget);
    expect(find.textContaining('Aspetto'), findsNothing);
  });

  testWidgets('draft completo contro 3 bot fino alla costruzione del mazzo', (tester) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);

    final json = jsonDecode(File('assets/sets/fra.json').readAsStringSync()) as Map<String, dynamic>;
    (json['packArt'] as Map<String, dynamic>).remove('imageUrl');
    final def = SetDefinition.fromJson(json);
    final packs = generateDraftPacks(
            CardPool(def, fakeFraCards(def)), const DraftConfig(players: 4, seed: 3))
        .map((seat) => seat.map(_offline).toList())
        .toList();
    final draft = LocalDraft(packsBySeat: packs, seed: 3);
    final perPack = draft.currentPack!.cards.length;

    await tester.pumpWidget(MaterialApp(home: DraftScreen(set: def, draft: draft)));

    for (var round = 0; round < 3; round++) {
      expect(find.text('Bustina ${round + 1} di 3'), findsOneWidget);
      expect(find.textContaining(round == 1 ? 'si passa a destra' : 'si passa a sinistra'),
          findsOneWidget);
      // Strappo la bustina con un tocco.
      await tester.tap(find.byType(GestureDetector).first);
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 500));

      for (var pick = 1; pick <= perPack; pick++) {
        expect(find.text('Scelta $pick'), findsOneWidget);
        await tester.tap(find.text('Scegli questa carta'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      }
    }

    // Fine draft: si passa alla costruzione del mazzo.
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(DeckBuilderScreen), findsOneWidget);
    expect(find.text('Hai ${perPack * 3} carte dal draft. Il mazzo si salva da solo.'), findsOneWidget);
    expect(find.text('Mazzo 40 / 40'), findsOneWidget);
    expect(draft.humanPool, hasLength(perPack * 3));
    await tester.pump(const Duration(seconds: 3));
  });
}
