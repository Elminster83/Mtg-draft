import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mtg_draft/core/game/game_board.dart';
import 'package:mtg_draft/core/models/mtg_card.dart';

MtgCard card(int i, {String type = 'Creature — Bear'}) => MtgCard(
  id: 'c$i',
  name: 'Carta $i',
  setCode: 'tst',
  collectorNumber: '$i',
  rarity: Rarity.common,
  typeLine: type,
  imageNormal: 'https://example.com/$i.jpg',
);

List<MtgCard> deck() => [
  for (var i = 0; i < 23; i++) card(i, type: i == 0 ? 'Instant' : 'Creature — Bear'),
  for (var i = 23; i < 40; i++) card(i, type: 'Basic Land — Forest'),
];

void main() {
  test('nuova partita: 7 in mano, 33 nel grimorio, 20 punti vita', () {
    final b = GameBoard.newGame(deck(), random: Random(1));
    expect(b.hand, hasLength(7));
    expect(b.library, hasLength(33));
    expect(b.life, 20);
    expect({...b.hand, ...b.library}, hasLength(40));
  });

  test('mulligan di Londra: 7 carte, poi una in fondo', () {
    final b = GameBoard.newGame(deck(), random: Random(1));
    b.mulligan();
    expect(b.hand, hasLength(7));
    expect(b.mulligans, 1);
    b.keep();
    expect(b.mustBottom, isTrue);
    final id = b.hand.first;
    b.putOnBottomFromHand(id);
    expect(b.hand, hasLength(6));
    expect(b.library.last, id);
    expect(b.mustBottom, isFalse);
  });

  test('si gioca, si tappa, si sposta tra le zone', () {
    final b = GameBoard.newGame(deck(), random: Random(2))..keep();
    final creature = b.hand.firstWhere((id) => !b.card(id).typeLine.contains('Instant'));
    b.play(creature);
    expect(b.zoneOf(creature), Zone.battlefield);
    expect(b.lastAction, 'Gioca Carta $creature');
    b.toggleTap(creature);
    expect(b.onTable(creature)!.tapped, isTrue);
    b.addCardCounter(creature, '+1/+1', 2);
    expect(b.onTable(creature)!.counters['+1/+1'], 2);
    b.newTurn();
    expect(b.onTable(creature)!.tapped, isFalse);
    expect(b.turn, 1);
    b.move(creature, Zone.graveyard);
    expect(b.graveyard, [creature]);
    b.move(creature, Zone.exile);
    expect(b.exile, [creature]);
    b.move(creature, Zone.library);
    expect(b.library.first, creature);
  });

  test('istantanei e stregonerie vanno nel cimitero', () {
    final b = GameBoard.newGame(deck(), random: Random(3))..keep();
    // Prende l'istantaneo dal grimorio se non e' in mano.
    if (!b.hand.contains(0)) b.move(0, Zone.hand);
    b.play(0);
    expect(b.graveyard, [0]);
    expect(b.lastAction, 'Lancia Carta 0');
  });

  test('sorveglia, macina e pedine', () {
    final b = GameBoard.newGame(deck(), random: Random(4))..keep();
    final top = b.top(2);
    b.scry([top[1]], [top[0]]);
    expect(b.library.first, top[1]);
    expect(b.library.last, top[0]);
    b.mill(3);
    expect(b.graveyard, hasLength(3));
    final token = b.createToken(
      MtgCard(
        id: 'token',
        name: 'Soldato 1/1',
        setCode: '',
        collectorNumber: '',
        rarity: Rarity.common,
        typeLine: 'Token Creature',
        isToken: true,
      ),
    );
    expect(token, GameBoard.firstTokenId);
    expect(b.zoneOf(token), Zone.battlefield);
    // Una pedina che lascia il campo sparisce.
    b.move(token, Zone.graveyard);
    expect(b.zoneOf(token), isNull);
    expect(b.cards.containsKey(token), isFalse);
  });

  test('si salva e si riprende; l\'avversario non vede mano e grimorio', () {
    final b = GameBoard.newGame(deck(), random: Random(5))..keep();
    final id = b.hand.first;
    b.move(id, Zone.battlefield, faceDown: true);
    b.changeLife(-3);
    b.changeCounter('poison', 2);
    final copy = GameBoard.fromJson(jsonDecode(jsonEncode(b.toJson())) as Map);
    expect(copy.hand, b.hand);
    expect(copy.library, b.library);
    expect(copy.life, 17);
    expect(copy.counters['poison'], 2);
    expect(copy.onTable(id)!.faceDown, isTrue);

    final pub = jsonDecode(jsonEncode(b.publicJson())) as Map;
    expect(pub['hand'], 6);
    expect(pub['library'], 33);
    final view = OpponentView.fromJson(pub);
    expect(view.life, 17);
    // Carta coperta: l'avversario non sa cos'e'.
    expect(view.battlefield.single.$2, isNull);
    expect(view.shownHand, isNull);
    b.toggleHandRevealed();
    expect(OpponentView.fromJson(b.publicJson()).shownHand, hasLength(6));
  });

  test('incontro al meglio delle 3: chi perde inizia la successiva', () {
    final m = MatchState(players: ['a', 'b'], starters: {1: 'a'});
    expect(m.currentGame, 1);
    m.winners[1] = 'a';
    expect(m.defaultStarter(2), 'b');
    expect(m.currentGame, 2);
    expect(m.isOver, isFalse);
    m.winners[2] = 'a';
    expect(m.isOver, isTrue);
    expect(m.winner, 'a');
    final copy = MatchState.fromJson(jsonDecode(jsonEncode(m.toJson())) as Map);
    expect(copy.winsOf('a'), 2);
    expect(copy.starters[1], 'a');
  });

  test('Commander: comandante nella zona di comando, 40 vita, tassa', () {
    final cmd = card(500, type: 'Legendary Creature — Vampire');
    final library = [for (var i = 0; i < 99; i++) card(i)];
    final b = GameBoard.newGame(library, commanders: [cmd], startingLife: 40, random: Random(2));
    expect(b.life, 40);
    expect(b.command, hasLength(1));
    expect(b.library.length + b.hand.length, 99);
    final id = b.command.single;
    expect(b.isCommander(id), isTrue);
    expect(b.zoneOf(id), Zone.command);
    expect(b.commanderTax(id), 0);

    b.keep();
    b.castCommander(id);
    expect(b.zoneOf(id), Zone.battlefield);
    expect(b.commanderTax(id), 2);
    expect(b.lastAction, contains('Lancia il comandante'));

    b.move(id, Zone.command);
    expect(b.zoneOf(id), Zone.command);
    b.castCommander(id);
    expect(b.lastAction, contains('tassa +2'));
    expect(b.commanderTax(id), 4);

    // Salvataggio e ripresa.
    final again = GameBoard.fromJson(jsonDecode(jsonEncode(b.toJson())) as Map);
    expect(again.lifeAtStart, 40);
    expect(again.commanderIds, [id]);
    expect(again.commanderTax(id), 4);
    expect(again.zoneOf(id), Zone.battlefield);

    // L'avversario vede il comandante e la tassa.
    final view = OpponentView.fromJson(jsonDecode(jsonEncode(b.publicJson())) as Map);
    expect(view.commanders.single.$1.name, 'Carta 500');
    expect(view.commanders.single.$2, 4);
    expect(view.commanders.single.$3, isFalse);
  });

  test('senza comandante il tavolo resta come prima', () {
    final b = GameBoard.newGame(deck(), random: Random(1));
    expect(b.commanderIds, isEmpty);
    expect(b.toJson().containsKey('cmdIds'), isFalse);
    expect(b.publicJson().containsKey('commanders'), isFalse);
    final again = GameBoard.fromJson(jsonDecode(jsonEncode(b.toJson())) as Map);
    expect(again.life, 20);
  });
}
