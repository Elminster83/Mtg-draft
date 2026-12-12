import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mtg_draft/core/game/game_board.dart';
import 'package:mtg_draft/core/models/mtg_card.dart';
import 'package:mtg_draft/data/decks/card_resolver.dart';
import 'package:mtg_draft/data/decks/deck_importer.dart';
import 'package:mtg_draft/data/decks/deck_store.dart';
import 'package:mtg_draft/features/decks/my_decks_screen.dart';
import 'package:mtg_draft/features/game/game_table_view.dart';

Future<void> settle(WidgetTester tester, [int rounds = 15]) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
  }
}

void main() {
  testWidgets('incollo una lista Commander e la trovo tra i miei mazzi', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final dir = Directory.systemTemp.createTempSync('decks');
    addTearDown(() => dir.deleteSync(recursive: true));
    DeckImporter.instance = DeckImporter(
      store: DeckStore(dir),
      resolver: CardResolver(
        httpClient: MockClient((req) async {
          final ids = ((jsonDecode(req.body) as Map)['identifiers'] as List).cast<Map>();
          return http.Response.bytes(
            utf8.encode(
              jsonEncode({
                'data': [
                  for (final id in ids)
                    {
                      'id': 'id-${id['name']}',
                      'name': id['name'],
                      'set': 'tst',
                      'collector_number': '1',
                      'rarity': 'rare',
                      'type_line': id['name'] == 'Island' ? 'Basic Land — Island' : 'Legendary Creature — Merfolk',
                    },
                ],
              }),
            ),
            200,
          );
        }),
      ),
    );
    addTearDown(() => DeckImporter.instance = null);

    await tester.pumpWidget(const MaterialApp(home: MyDecksScreen()));
    await settle(tester);
    expect(find.textContaining('Non hai ancora mazzi'), findsOneWidget);

    await tester.tap(find.byKey(const Key('import-text')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('deck-text')),
      'Commander\n1 Talrand, Sky Summoner\n\nDeck\n99 Island\n',
    );
    await tester.enterText(find.byKey(const Key('deck-name')), 'Talrand');
    await tester.ensureVisible(find.byKey(const Key('do-import')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('do-import')));
    await settle(tester, 30);

    // Si apre il mazzo importato.
    expect(find.text('Talrand'), findsWidgets);
    expect(find.text('Comandante (1)'), findsOneWidget);
    expect(find.text('Mazzo (99)'), findsOneWidget);
    expect(find.textContaining('• '), findsNothing);

    await tester.pumpAndSettle();
    await tester.pageBack();
    await settle(tester);
    expect(find.textContaining('Commander · 100 carte'), findsOneWidget);
  });

  testWidgets('tavolo Commander: zona di comando e lancio con la tassa', (tester) async {
    tester.view.physicalSize = const Size(1080, 2200);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    MtgCard card(int i, String type) => MtgCard(
      id: 'c$i',
      name: 'Carta $i',
      setCode: 'tst',
      collectorNumber: '$i',
      rarity: Rarity.common,
      typeLine: type,
    );
    final board = GameBoard.newGame(
      [for (var i = 0; i < 99; i++) card(i, 'Basic Land — Island')],
      commanders: [card(500, 'Legendary Creature — Merfolk')],
      startingLife: 40,
      random: Random(1),
    );
    board.keep();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: GameTableView(
            board: board,
            match: MatchState(players: ['me', 'opp']),
            me: 'me',
            opponentUid: 'opp',
            names: const {'me': 'Marco', 'opp': 'Matteo'},
            onChanged: () {},
            onGameResult: (_) {},
            onSetStarter: (_) {},
          ),
        ),
      ),
    );
    expect(find.text('40'), findsOneWidget);
    await tester.tap(find.byKey(const Key('my-command')));
    await tester.pumpAndSettle();
    expect(find.text('Comandante'), findsOneWidget);
    await tester.tap(find.text('Carta 500').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lancia (tassa +0)'));
    await tester.pumpAndSettle();
    expect(board.zoneOf(board.commanderIds.single), Zone.battlefield);
    expect(board.commanderTax(board.commanderIds.single), 2);
  });
}
