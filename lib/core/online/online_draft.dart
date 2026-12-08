import 'dart:math';

import '../draft/bot_drafter.dart';
import '../draft/draft_engine.dart';
import '../draft/draft_rules.dart';
import '../draft/draft_session.dart';
import '../models/booster_pack.dart';
import 'online_models.dart';

/// Draft online: ogni telefono tiene una copia del [DraftEngine] e la fa
/// avanzare con le scelte che arrivano dalla rete.
///
/// I bot non passano dalla rete: ogni telefono li fa scegliere da solo, con
/// lo stesso seed. Funziona perche' ogni posto riceve bustine da un solo
/// vicino, quindi l'ordine delle bustine davanti a un posto non dipende da
/// quando arrivano le scelte degli altri: tutti i telefoni ottengono lo
/// stesso draft, anche se ricevono le scelte in ordine diverso.
class OnlineDraft implements DraftSession {
  OnlineDraft({
    required List<List<BoosterPack>> packsBySeat,
    required this.mySeat,
    required Set<int> humanSeats,
    required int seed,
  })  : engine = DraftEngine(packsBySeat: packsBySeat),
        humanSeats = Set.unmodifiable(humanSeats) {
    final random = Random(seed ^ 0x5eed);
    final bots = <int, BotDrafter>{};
    for (var s = 0; s < engine.players; s++) {
      // Si estrae un numero per ogni posto, cosi' il seed di un bot non
      // dipende da quanti umani ci sono prima di lui.
      final botSeed = random.nextInt(1 << 31);
      if (!humanSeats.contains(s)) bots[s] = BotDrafter(random: Random(botSeed));
    }
    this.bots = bots;
    _advance();
  }

  final DraftEngine engine;
  final int mySeat;
  final Set<int> humanSeats;
  late final Map<int, BotDrafter> bots;

  /// Scelte arrivate dalla rete ma non ancora applicabili (la bustina non e'
  /// ancora arrivata a quel posto).
  final Map<String, PickRecord> _pending = {};
  final Set<String> _applied = {};

  /// Scelte arrivate ma incoerenti (carta non trovata): non dovrebbe succedere.
  final List<PickRecord> rejected = [];

  /// Indici scelti dal giocatore di questo telefono.
  @override
  final List<int> humanPicks = [];

  @override
  int get players => engine.players;
  @override
  int get round => engine.round;
  @override
  int get rounds => engine.rounds;
  @override
  bool get isFinished => engine.isFinished;
  @override
  PassDirection get direction => engine.direction;

  @override
  DraftPack? get currentPack => engine.currentPack(mySeat);

  @override
  int get waitingPacks => max(0, engine.queueOf(mySeat).length - 1);

  @override
  int get pickNumber {
    final pack = currentPack;
    if (pack != null) return engine.nextPickNumber(pack);
    return engine.history.where((p) => p.seat == mySeat && p.round == round).length + 1;
  }

  @override
  List<PackCard> get humanPool => engine.poolOf(mySeat);

  @override
  BoosterPack get openedPack => engine.openedPack(mySeat, round);

  /// Il giocatore di questo telefono sceglie. Restituisce la scelta da
  /// inviare agli altri con [recordOf].
  @override
  DraftPick pick(int index) {
    final pack = currentPack;
    if (pack == null) throw StateError('Nessuna bustina da cui scegliere');
    final result = engine.pick(mySeat, index);
    humanPicks.add(index);
    _applied.add(PickRecord.idFor(result.packId, result.pickNumber));
    _advance();
    return result;
  }

  /// La scelta [pick] nel formato da inviare in rete.
  PickRecord recordOf(DraftPick pick, int index) => PickRecord(
        seat: pick.seat,
        packId: pick.packId,
        pickNumber: pick.pickNumber,
        index: index,
        cardId: pick.card.card.id,
      );

  /// Riceve una scelta dalla rete (anche le proprie, per esempio quando si
  /// rientra in un draft). Restituisce true se lo stato e' cambiato.
  bool receive(PickRecord record) {
    if (_applied.contains(record.id) || _pending.containsKey(record.id)) return false;
    _pending[record.id] = record;
    final before = engine.history.length;
    _advance();
    return engine.history.length != before;
  }

  /// Riceve tante scelte insieme.
  bool receiveAll(Iterable<PickRecord> records) {
    var changed = false;
    for (final r in records) {
      if (receive(r)) changed = true;
    }
    return changed;
  }

  /// Il posto da cui si aspetta una scelta perche' la prossima bustina arrivi
  /// qui: il primo vicino "a monte" che ha una bustina davanti.
  /// Null se il giocatore ha una bustina o il draft e' finito.
  int? get waitingFor {
    if (isFinished || currentPack != null) return null;
    final back = direction == PassDirection.left ? PassDirection.right : PassDirection.left;
    var seat = mySeat;
    for (var i = 1; i < players; i++) {
      seat = DraftRules.nextSeat(seat, players, back);
      if (engine.currentPack(seat) != null) return seat;
    }
    return null;
  }

  /// Posti umani che hanno una bustina davanti e devono scegliere.
  List<int> get humansToPick => [for (final s in engine.seatsToPick) if (humanSeats.contains(s)) s];

  /// Fa scegliere i bot e applica le scelte in attesa finche' si puo'.
  void _advance() {
    var progress = true;
    while (progress && !engine.isFinished) {
      progress = false;
      for (final seat in engine.seatsToPick) {
        final pack = engine.currentPack(seat)!;
        final bot = bots[seat];
        if (bot != null) {
          final pick = engine.pick(seat, bot.choose(pack.cards, engine.poolOf(seat)));
          _applied.add(PickRecord.idFor(pick.packId, pick.pickNumber));
          progress = true;
        } else {
          final id = PickRecord.idFor(pack.id, engine.nextPickNumber(pack));
          final record = _pending.remove(id);
          if (record == null) continue;
          var index = record.index;
          if (record.cardId.isNotEmpty &&
              (index < 0 || index >= pack.cards.length || pack.cards[index].card.id != record.cardId)) {
            index = pack.cards.indexWhere((c) => c.card.id == record.cardId);
          }
          if (record.seat != seat || index < 0 || index >= pack.cards.length) {
            rejected.add(record);
            continue;
          }
          engine.pick(seat, index);
          _applied.add(id);
          if (seat == mySeat) humanPicks.add(index);
          progress = true;
        }
        if (engine.isFinished) break;
      }
    }
  }
}
