import '../models/booster_pack.dart';
import 'draft_rules.dart';

/// Una bustina che gira intorno al tavolo durante il draft.
class DraftPack {
  DraftPack({required this.id, required this.round, required this.originSeat, required List<PackCard> cards})
      : cards = List.of(cards);

  /// Identificativo stabile ("r0-s3" = bustina 1 aperta dal posto 3): serve
  /// anche per riconoscere la bustina quando le scelte arrivano dalla rete.
  final String id;
  final int round;
  final int originSeat;

  /// Carte ancora nella bustina.
  final List<PackCard> cards;

  bool get isEmpty => cards.isEmpty;
}

/// Una scelta fatta da un giocatore.
class DraftPick {
  const DraftPick({
    required this.seat,
    required this.round,
    required this.pickNumber,
    required this.packId,
    required this.card,
  });

  final int seat;
  final int round;

  /// Numero della scelta nella bustina corrente, da 1.
  final int pickNumber;
  final String packId;
  final PackCard card;
}

/// Motore del booster draft: solo regole e stato, niente interfaccia e niente
/// rete. Ogni posto (umano, bot o in futuro un amico collegato) chiama
/// [pick] quando ha scelto; il motore passa il resto della bustina al posto
/// giusto e apre il giro successivo quando tutte le bustine sono finite.
///
/// Come in un draft reale, ogni posto ha una coda di bustine: se un giocatore
/// e' lento, le bustine si accumulano davanti a lui.
class DraftEngine {
  DraftEngine({required List<List<BoosterPack>> packsBySeat})
      : players = packsBySeat.length,
        rounds = packsBySeat.isEmpty ? 0 : packsBySeat.first.length,
        _packsBySeat = packsBySeat {
    if (players < 2) throw ArgumentError('Servono almeno 2 giocatori');
    if (packsBySeat.any((p) => p.length != rounds)) {
      throw ArgumentError('Ogni giocatore deve avere lo stesso numero di bustine');
    }
    _queues = List.generate(players, (_) => <DraftPack>[]);
    _pools = List.generate(players, (_) => <PackCard>[]);
    _openRound(0);
  }

  /// Numero di giocatori al tavolo (posti 0..players-1, in senso orario).
  final int players;

  /// Numero di bustine a testa (3 nel booster draft).
  final int rounds;

  final List<List<BoosterPack>> _packsBySeat;
  late final List<List<DraftPack>> _queues;
  late final List<List<PackCard>> _pools;
  final List<DraftPick> _history = [];
  int _round = 0;
  bool _finished = false;

  /// Giro corrente (0 = prima bustina). Dopo la fine resta all'ultimo giro.
  int get round => _round;
  bool get isFinished => _finished;
  PassDirection get direction => DraftRules.passDirection(_round);

  /// Tutte le scelte in ordine, utile per rivedere il draft o sincronizzarlo.
  List<DraftPick> get history => List.unmodifiable(_history);

  /// Carte scelte dal posto [seat].
  List<PackCard> poolOf(int seat) => List.unmodifiable(_pools[seat]);

  /// Bustine in attesa davanti al posto [seat] (la prima e' quella da cui scegliere).
  List<DraftPack> queueOf(int seat) => List.unmodifiable(_queues[seat]);

  /// Bustina da cui il posto [seat] deve scegliere adesso, o null se aspetta.
  DraftPack? currentPack(int seat) => _queues[seat].isEmpty ? null : _queues[seat].first;

  /// La bustina che il posto [seat] ha aperto nel giro corrente.
  BoosterPack openedPack(int seat, int round) => _packsBySeat[seat][round];

  /// Posti che hanno una bustina davanti e devono scegliere.
  List<int> get seatsToPick => [for (var s = 0; s < players; s++) if (_queues[s].isNotEmpty) s];

  /// Il posto [seat] prende la carta [cardIndex] dalla sua bustina corrente.
  /// Restituisce la scelta registrata.
  DraftPick pick(int seat, int cardIndex) {
    if (_finished) throw StateError('Il draft e\' finito');
    final pack = currentPack(seat);
    if (pack == null) throw StateError('Il posto $seat non ha bustine da cui scegliere');
    if (cardIndex < 0 || cardIndex >= pack.cards.length) {
      throw RangeError.index(cardIndex, pack.cards, 'cardIndex');
    }
    final pickNumber = _packSize(pack) - pack.cards.length + 1;
    final card = pack.cards.removeAt(cardIndex);
    _queues[seat].removeAt(0);
    _pools[seat].add(card);
    final pick = DraftPick(
        seat: seat, round: _round, pickNumber: pickNumber, packId: pack.id, card: card);
    _history.add(pick);

    if (!pack.isEmpty) {
      _queues[DraftRules.nextSeat(seat, players, direction)].add(pack);
    } else if (_queues.every((q) => q.isEmpty)) {
      // Tutte le bustine del giro sono finite.
      if (_round + 1 < rounds) {
        _openRound(_round + 1);
      } else {
        _finished = true;
      }
    }
    return pick;
  }

  /// Numero della prossima scelta da [pack] (da 1).
  int nextPickNumber(DraftPack pack) => _packSize(pack) - pack.cards.length + 1;

  final Map<String, int> _sizes = {};
  int _packSize(DraftPack p) => _sizes[p.id]!;

  void _openRound(int round) {
    _round = round;
    for (var seat = 0; seat < players; seat++) {
      final pack = DraftPack(
        id: 'r$round-s$seat',
        round: round,
        originSeat: seat,
        cards: _packsBySeat[seat][round].playableCards,
      );
      _sizes[pack.id] = pack.cards.length;
      if (pack.cards.isNotEmpty) _queues[seat].add(pack);
    }
    if (_queues.every((q) => q.isEmpty)) _finished = true;
  }
}
