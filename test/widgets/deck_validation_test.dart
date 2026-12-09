import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mtg_draft/core/booster/card_pool.dart';
import 'package:mtg_draft/core/draft/local_draft.dart';
import 'package:mtg_draft/core/draft/saved_draft.dart';
import 'package:mtg_draft/core/models/booster_pack.dart';
import 'package:mtg_draft/core/models/mtg_card.dart';
import 'package:mtg_draft/core/sets/set_definition.dart';
import 'package:mtg_draft/features/draft/deck_builder_screen.dart';

import '../helpers/fake_set.dart';

void main() {
  testWidgets('il mazzo si convalida e poi non si modifica piu\'', (tester) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);

    final json = jsonDecode(File('assets/sets/fra.json').readAsStringSync()) as Map<String, dynamic>;
    (json['packArt'] as Map<String, dynamic>).remove('imageUrl');
    final def = SetDefinition.fromJson(json);
    final draft = LocalDraft.fromPool(CardPool(def, fakeFraCards(def)), const DraftConfig(players: 4, seed: 3));
    while (!draft.isFinished) {
      draft.pick(0);
    }
    final pool = [
      for (final c in draft.humanPool)
        PackCard(
          card: MtgCard(
            id: c.card.id,
            name: c.card.name,
            setCode: c.card.setCode,
            collectorNumber: c.card.collectorNumber,
            rarity: c.card.rarity,
            typeLine: c.card.typeLine,
          ),
          slotLabel: c.slotLabel,
        ),
    ];
    final saved = SavedDraft(
      id: 'x', setCode: 'fra', setName: 'FRA', createdAt: DateTime(2026), players: 4, seed: 3,
      pool: pool, finished: true,
    );
    await tester.pumpWidget(MaterialApp(home: DeckBuilderScreen(set: def, saved: saved)));
    expect(find.text('Mazzo 40 / 40'), findsOneWidget);

    await tester.tap(find.byKey(const Key('validate-deck')));
    await tester.pumpAndSettle();
    expect(find.text('Convalidi il mazzo?'), findsOneWidget);
    await tester.tap(find.text('Convalida'));
    await tester.pumpAndSettle();

    expect(saved.deckValidated, isTrue);
    expect(find.text('Mazzo convalidato'), findsOneWidget);
    expect(find.textContaining('creane una'), findsOneWidget);

    // Le terre non si cambiano piu'.
    final before = saved.deckBasics.values.fold(0, (a, b) => a + b);
    await tester.tap(find.byIcon(Icons.add_circle_outline).first);
    await tester.pump();
    expect(saved.deckBasics.values.fold(0, (a, b) => a + b), before);

    // Si puo' sbloccare.
    await tester.tap(find.text('Sblocca e modifica'));
    await tester.pumpAndSettle();
    expect(saved.deckValidated, isFalse);
    expect(find.byKey(const Key('validate-deck')), findsOneWidget);
  });
}
