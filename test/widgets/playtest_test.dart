import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mtg_draft/core/draft/goldfish.dart';
import 'package:mtg_draft/core/models/mtg_card.dart';
import 'package:mtg_draft/features/draft/playtest_screen.dart';

void main() {
  testWidgets('prova del mazzo: tengo, gioco una carta, turno successivo', (tester) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);

    final deck = [
      for (var i = 0; i < 40; i++)
        MtgCard(
          id: '$i',
          name: i < 17 ? 'Forest' : 'Bear $i',
          setCode: 't',
          collectorNumber: '$i',
          rarity: Rarity.common,
          typeLine: i < 17 ? 'Basic Land — Forest' : 'Creature — Bear',
          manaCost: i < 17 ? '' : '{1}{G}',
        ),
    ];
    final game = Goldfish(deck, random: Random(2));
    await tester.pumpWidget(MaterialApp(home: PlaytestScreen(deck: deck, game: game)));

    expect(find.text('Mano iniziale'), findsOneWidget);
    expect(find.text('Mazzo 33'), findsOneWidget);

    await tester.tap(find.text('Mulligan'));
    await tester.pump();
    expect(find.text('Mulligan 1'), findsOneWidget);

    await tester.tap(find.text('Tengo la mano'));
    await tester.pump();
    expect(find.textContaining('da mettere in fondo'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('hand-0')));
    await tester.pump();
    expect(find.text('Turno 1'), findsOneWidget);
    expect(game.hand, hasLength(6));

    await tester.tap(find.byKey(const ValueKey('hand-0')));
    await tester.pump();
    expect(game.battlefield, hasLength(1));

    await tester.tap(find.text('Turno successivo'));
    await tester.pump();
    expect(find.text('Turno 2'), findsOneWidget);
    expect(game.hand, hasLength(6));
    await tester.pump(const Duration(seconds: 1));
  });
}
