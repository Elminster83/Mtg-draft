import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mtg_draft/core/booster/booster_generator.dart';
import 'package:mtg_draft/core/booster/card_pool.dart';
import 'package:mtg_draft/core/models/booster_pack.dart';
import 'package:mtg_draft/core/models/mtg_card.dart';
import 'package:mtg_draft/core/sets/set_definition.dart';
import 'package:mtg_draft/features/pack_opening/pack_opening_screen.dart';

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
  testWidgets('si strappa la bustina e si scorrono le carte', (tester) async {
    // Senza foto della bustina: nei test non si va in rete.
    final json = jsonDecode(File('assets/sets/fra.json').readAsStringSync()) as Map<String, dynamic>;
    (json['packArt'] as Map<String, dynamic>).remove('imageUrl');
    final def = SetDefinition.fromJson(json);
    final packs = BoosterGenerator(CardPool(def, fakeFraCards(def)), random: Random(1))
        .generateMany(2)
        .map(_offline)
        .toList();

    await tester.pumpWidget(MaterialApp(home: PackOpeningScreen(set: def, packs: packs)));
    expect(find.text('Bustina 1 di 2'), findsOneWidget);
    expect(find.textContaining('Scorri il dito'), findsOneWidget);

    // Prima dello strappo le carte sono nascoste dietro la bustina.
    final firstName = find.text(packs[0].cards.first.card.name);
    final hidden = tester.widget<Opacity>(
        find.ancestor(of: firstName.first, matching: find.byType(Opacity)).first);
    expect(hidden.opacity, 0);

    // Strappo con un trascinamento orizzontale.
    await tester.drag(find.byType(GestureDetector).first, const Offset(300, 0));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    expect(find.text('1 / 15'), findsOneWidget);
    expect(find.text(packs[0].cards.first.card.name), findsWidgets);

    // Scorro alla seconda carta.
    await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('2 / 15'), findsOneWidget);

    await tester.tap(find.text('Apri la prossima bustina'));
    await tester.pumpAndSettle();
    expect(find.text('Bustina 2 di 2'), findsOneWidget);
  });

  testWidgets('sealed: si puo\' saltare l\'apertura e andare al mazzo', (tester) async {
    final json = jsonDecode(File('assets/sets/fra.json').readAsStringSync()) as Map<String, dynamic>;
    (json['packArt'] as Map<String, dynamic>).remove('imageUrl');
    final def = SetDefinition.fromJson(json);
    final packs = BoosterGenerator(CardPool(def, fakeFraCards(def)), random: Random(2))
        .generateMany(6)
        .map(_offline)
        .toList();
    var done = false;
    await tester.pumpWidget(MaterialApp(
      home: PackOpeningScreen(
        set: def,
        packs: packs,
        doneLabel: 'Costruisci il mazzo',
        onDone: (_) => done = true,
      ),
    ));
    expect(find.text('Bustina 1 di 6'), findsOneWidget);
    await tester.tap(find.text('Salta'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Le tue carte'), findsOneWidget);
    await tester.tap(find.text('Costruisci il mazzo'));
    expect(done, isTrue);
  });
}
