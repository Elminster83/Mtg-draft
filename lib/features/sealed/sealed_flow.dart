import 'package:material_ui/material_ui.dart';

import '../../core/booster/card_pool.dart';
import '../../core/models/booster_pack.dart';
import '../../core/draft/saved_draft.dart';
import '../../core/sets/set_definition.dart';
import '../../data/drafts/draft_store.dart';
import '../draft/deck_builder_screen.dart';
import '../pack_opening/pack_opening_screen.dart';

/// Sealed: si aprono le proprie bustine (niente passaggi) e si costruisce il
/// mazzo con tutte le carte trovate.
class Sealed {
  /// Le carte giocabili (senza token) di tutte le bustine.
  static List<PackCard> poolOf(List<BoosterPack> packs) =>
      [for (final p in packs) ...p.playableCards];

  /// Nuovo sealed salvato sul telefono, gia' "finito": resta solo il mazzo.
  static SavedDraft newSaved({
    required String id,
    required SetDefinition set,
    required List<BoosterPack> packs,
    required int seed,
    int players = 1,
    String? roomCode,
  }) =>
      SavedDraft(
        id: id,
        setCode: set.code,
        setName: set.name,
        createdAt: DateTime.now(),
        players: players,
        packsPerPlayer: packs.length,
        seed: seed,
        pool: poolOf(packs),
        finished: true,
        roomCode: roomCode,
        format: 'sealed',
      );

  /// Schermata di apertura delle bustine che alla fine porta al mazzo.
  static Widget openingScreen({
    required SetDefinition set,
    required List<BoosterPack> packs,
    required SavedDraft saved,
    DraftStore? store,
    CardPool? cardPool,
  }) =>
      PackOpeningScreen(
        set: set,
        packs: packs,
        doneLabel: 'Costruisci il mazzo',
        onDone: (context) => Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
          builder: (_) => deckScreen(set: set, saved: saved, store: store, cardPool: cardPool),
        )),
      );

  static Widget deckScreen({
    required SetDefinition set,
    required SavedDraft saved,
    DraftStore? store,
    CardPool? cardPool,
  }) =>
      DeckBuilderScreen(set: set, saved: saved, store: store, cardPool: cardPool);
}
