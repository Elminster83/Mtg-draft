import '../models/booster_pack.dart';
import 'draft_engine.dart';
import 'draft_rules.dart';

/// Quello che la schermata del draft vede di un draft, che sia contro i bot
/// ([LocalDraft]) o online con gli amici ([OnlineDraft]).
abstract class DraftSession {
  int get players;
  int get round;
  int get rounds;
  bool get isFinished;
  PassDirection get direction;

  /// Bustina da cui il giocatore deve scegliere, o null se aspetta.
  DraftPack? get currentPack;

  /// Bustine in attesa dopo quella corrente.
  int get waitingPacks;

  /// Numero della scelta nella bustina corrente, da 1.
  int get pickNumber;

  List<PackCard> get humanPool;

  /// Bustina aperta dal giocatore all'inizio del giro corrente.
  BoosterPack get openedPack;

  /// Indici scelti dal giocatore, in ordine.
  List<int> get humanPicks;

  /// Il giocatore sceglie la carta [index] della bustina corrente.
  DraftPick pick(int index);
}
