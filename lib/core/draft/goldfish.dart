import 'dart:math';

import '../models/mtg_card.dart';

/// Una carta sul campo di battaglia, che si puo' tappare.
class BattlefieldCard {
  BattlefieldCard(this.card);
  final MtgCard card;
  bool tapped = false;
}

/// Prova del mazzo "contro nessuno" (goldfish): mano iniziale, mulligan
/// (regola di Londra), pescate e turni. Solo logica, niente interfaccia.
class Goldfish {
  Goldfish(this.deck, {Random? random, this.onThePlay = true}) : _random = random ?? Random() {
    newGame();
  }

  static const handSize = 7;

  final List<MtgCard> deck;
  final Random _random;

  /// Chi gioca per primo non pesca al primo turno.
  bool onThePlay;

  final List<MtgCard> library = [];
  final List<MtgCard> hand = [];
  final List<BattlefieldCard> battlefield = [];
  final List<MtgCard> graveyard = [];

  /// Turno corrente; 0 = si sta ancora decidendo la mano iniziale.
  int turn = 0;
  int mulligans = 0;

  /// Carte da mettere in fondo dopo aver tenuto una mano con mulligan.
  int toBottom = 0;
  int landsPlayedThisTurn = 0;

  bool get choosingHand => turn == 0 && toBottom == 0;
  bool get mustBottom => toBottom > 0;

  void newGame() {
    library
      ..clear()
      ..addAll(deck)
      ..shuffle(_random);
    hand.clear();
    battlefield.clear();
    graveyard.clear();
    turn = 0;
    mulligans = 0;
    toBottom = 0;
    landsPlayedThisTurn = 0;
    _drawN(handSize);
  }

  /// Rimescola la mano nel mazzo e pesca di nuovo 7 carte. Quando si tiene,
  /// si mettono in fondo tante carte quanti mulligan si sono fatti.
  void mulligan() {
    if (!choosingHand) return;
    library
      ..addAll(hand)
      ..shuffle(_random);
    hand.clear();
    mulligans++;
    _drawN(handSize);
  }

  /// Tiene la mano: se ci sono stati mulligan bisogna prima scegliere le
  /// carte da mettere in fondo, poi si passa al turno 1.
  void keep() {
    if (!choosingHand) return;
    toBottom = min(mulligans, hand.length);
    if (toBottom == 0) _startGame();
  }

  /// Mette in fondo al mazzo la carta [handIndex] (dopo un mulligan).
  void putOnBottom(int handIndex) {
    if (!mustBottom) return;
    library.add(hand.removeAt(handIndex));
    toBottom--;
    if (toBottom == 0) _startGame();
  }

  void _startGame() {
    turn = 1;
    landsPlayedThisTurn = 0;
    if (!onThePlay) draw();
  }

  /// Pesca una carta (false se il mazzo e' finito).
  bool draw() {
    if (library.isEmpty) return false;
    hand.add(library.removeAt(0));
    return true;
  }

  void _drawN(int n) {
    for (var i = 0; i < n; i++) {
      draw();
    }
  }

  /// Turno successivo: stappa tutto e pesca.
  void nextTurn() {
    if (turn == 0) return;
    turn++;
    landsPlayedThisTurn = 0;
    for (final c in battlefield) {
      c.tapped = false;
    }
    draw();
  }

  /// Gioca la carta [handIndex] sul campo di battaglia.
  void play(int handIndex) {
    if (turn == 0) return;
    final card = hand.removeAt(handIndex);
    if (card.isLand) landsPlayedThisTurn++;
    if (_isInstantOrSorcery(card)) {
      graveyard.add(card);
    } else {
      battlefield.add(BattlefieldCard(card));
    }
  }

  void toggleTap(int battlefieldIndex) {
    final c = battlefield[battlefieldIndex];
    c.tapped = !c.tapped;
  }

  /// Rimanda in mano una carta dal campo (per correggere un errore).
  void returnToHand(int battlefieldIndex) {
    hand.add(battlefield.removeAt(battlefieldIndex).card);
  }

  /// Mana disponibile: terre non tappate.
  int get untappedLands => battlefield.where((c) => c.card.isLand && !c.tapped).length;
  int get lands => battlefield.where((c) => c.card.isLand).length;

  static bool _isInstantOrSorcery(MtgCard c) =>
      c.typeLine.contains('Instant') || c.typeLine.contains('Sorcery');
}
