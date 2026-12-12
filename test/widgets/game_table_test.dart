import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mtg_draft/core/game/game_board.dart';
import 'package:mtg_draft/core/models/mtg_card.dart';
import 'package:mtg_draft/features/game/game_table_view.dart';

MtgCard card(int i, String type) =>
    MtgCard(id: 'c$i', name: 'Carta $i', setCode: 'tst', collectorNumber: '$i', rarity: Rarity.common, typeLine: type);

void main() {
  testWidgets('tavolo: mano iniziale, gioco, tappo, vita e fine partita', (tester) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);

    final deck = [for (var i = 0; i < 40; i++) card(i, i < 17 ? 'Basic Land — Forest' : 'Creature — Bear')];
    final board = GameBoard.newGame(deck, random: Random(1));
    final match = MatchState(players: ['me', 'opp']);
    var changes = 0;
    String? winner;
    String? starter;
    final opponent = OpponentView.fromJson({
      'life': 18,
      'hand': 6,
      'library': 30,
      'kept': true,
      'last': 'Gioca Carta 99',
      'battlefield': [
        {
          'id': 3,
          't': true,
          'c': {'id': 'x', 'n': 'Orso avversario', 'ty': 'Creature — Bear'},
        },
      ],
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => GameTableView(
              board: board,
              match: match,
              me: 'me',
              opponentUid: 'opp',
              names: const {'me': 'Marco', 'opp': 'Matteo'},
              opponent: opponent,
              random: Random(1),
              onChanged: () => changes++,
              onGameResult: (w) => winner = w,
              onSetStarter: (u) => setState(() {
                starter = u;
                match.starters[1] = u;
              }),
            ),
          ),
        ),
      ),
    );

    // L'avversario: vita, ultima azione e la sua carta sul campo.
    expect(find.byKey(const Key('opp-life')), findsOneWidget);
    expect(find.text('18'), findsOneWidget);
    expect(find.text('Matteo: Gioca Carta 99'), findsOneWidget);
    expect(find.byKey(const ValueKey('opp-bf-3')), findsOneWidget);

    // Chi inizia.
    await tester.tap(find.byKey(const Key('draw-starter')));
    await tester.pump();
    expect(starter, isNotNull);

    // Mano iniziale.
    await tester.tap(find.byKey(const Key('keep')));
    await tester.pump();
    expect(board.kept, isTrue);

    // Gioco una carta toccandola.
    final id = board.hand.first;
    await tester.tap(find.byKey(ValueKey('hand-$id')));
    await tester.pump();
    expect(board.zoneOf(id), Zone.battlefield);
    expect(find.byKey(ValueKey('my-bf-$id')), findsOneWidget);

    // La tappo.
    await tester.tap(find.byKey(ValueKey('my-bf-$id')));
    await tester.pump();
    expect(board.onTable(id)!.tapped, isTrue);

    // Vita.
    await tester.tap(find.byKey(const Key('life-minus')));
    await tester.pump();
    expect(board.life, 19);

    // Pesca.
    final inHand = board.hand.length;
    await tester.tap(find.byKey(const Key('draw')));
    await tester.pump();
    expect(board.hand.length, inHand + 1);
    expect(changes, greaterThanOrEqualTo(5));

    // Fine partita: ho vinto.
    await tester.tap(find.byKey(const Key('more')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fine partita: segna chi ha vinto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ho vinto io'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Conferma'));
    await tester.pumpAndSettle();
    expect(winner, 'me');
  });
}
