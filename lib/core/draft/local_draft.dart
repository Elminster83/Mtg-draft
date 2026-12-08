import 'dart:math';

import '../booster/booster_generator.dart';
import '../booster/card_pool.dart';
import '../models/booster_pack.dart';
import 'bot_drafter.dart';
import 'draft_engine.dart';
import 'draft_rules.dart';
import 'draft_session.dart';

/// Impostazioni di un draft.
class DraftConfig {
  const DraftConfig({required this.players, this.packsPerPlayer = 3, required this.seed});

  final int players;
  final int packsPerPlayer;

  /// Con lo stesso seed e lo stesso set si ottengono le stesse bustine: in
  /// futuro servira' per far generare le bustine uguali su tutti i telefoni.
  final int seed;

  static const minPlayers = 2;
  static const maxPlayers = 8;
}

/// Genera le bustine di tutto il tavolo: [packsBySeat][posto][giro].
List<List<BoosterPack>> generateDraftPacks(CardPool pool, DraftConfig config) {
  final generator = BoosterGenerator(pool, random: Random(config.seed));
  return List.generate(
      config.players, (_) => List.generate(config.packsPerPlayer, (_) => generator.generate()));
}

/// Draft in locale: il giocatore umano siede al posto [humanSeat], tutti gli
/// altri posti sono bot che scelgono subito.
///
/// Il [DraftEngine] non sa chi siede ai posti: per il multiplayer bastera'
/// sostituire i bot con giocatori remoti che inviano le loro scelte.
class LocalDraft implements DraftSession {
  LocalDraft({required List<List<BoosterPack>> packsBySeat, this.humanSeat = 0, int seed = 0})
      : engine = DraftEngine(packsBySeat: packsBySeat) {
    final random = Random(seed ^ 0x5eed);
    bots = {
      for (var s = 0; s < engine.players; s++)
        if (s != humanSeat) s: BotDrafter(random: Random(random.nextInt(1 << 31))),
    };
    _runBots();
  }

  factory LocalDraft.fromPool(CardPool pool, DraftConfig config) =>
      LocalDraft(packsBySeat: generateDraftPacks(pool, config), seed: config.seed);

  /// Riprende un draft interrotto: rigenera le bustine con lo stesso seed e
  /// ripete le scelte del giocatore. I bot rifanno le stesse scelte.
  /// Lancia un errore se le carte del set sono cambiate e le scelte non
  /// sono piu' valide.
  factory LocalDraft.replay(CardPool pool, DraftConfig config, List<int> picks) {
    final draft = LocalDraft.fromPool(pool, config);
    for (final i in picks) {
      draft.pick(i);
    }
    return draft;
  }

  final DraftEngine engine;
  final int humanSeat;
  late final Map<int, BotDrafter> bots;

  /// Indici scelti dal giocatore, in ordine: bastano (con il seed) per
  /// salvare e riprendere il draft.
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

  /// Bustina da cui il giocatore deve scegliere (null a draft finito).
  @override
  DraftPack? get currentPack => engine.currentPack(humanSeat);

  /// Bustine in attesa dopo quella corrente.
  @override
  int get waitingPacks => max(0, engine.queueOf(humanSeat).length - 1);

  /// Numero della scelta nella bustina corrente, da 1.
  @override
  int get pickNumber {
    final picks = engine.history.where((p) => p.seat == humanSeat && p.round == round).length;
    return picks + 1;
  }

  @override
  List<PackCard> get humanPool => engine.poolOf(humanSeat);

  /// Bustina aperta dal giocatore all'inizio del giro corrente.
  @override
  BoosterPack get openedPack => engine.openedPack(humanSeat, round);

  /// Il giocatore sceglie la carta [index] della bustina corrente; poi i bot
  /// scelgono finche' non devono aspettare.
  @override
  DraftPick pick(int index) {
    final result = engine.pick(humanSeat, index);
    humanPicks.add(index);
    _runBots();
    return result;
  }

  void _runBots() {
    var progress = true;
    while (progress && !engine.isFinished) {
      progress = false;
      for (final seat in engine.seatsToPick) {
        final bot = bots[seat];
        if (bot == null) continue;
        final pack = engine.currentPack(seat)!;
        engine.pick(seat, bot.choose(pack.cards, engine.poolOf(seat)));
        progress = true;
        if (engine.isFinished) break;
      }
    }
  }
}
