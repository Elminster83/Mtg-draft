import 'mtg_card.dart';

/// Una carta dentro una bustina: la stampa piu' le informazioni sullo slot.
class PackCard {
  const PackCard({
    required this.card,
    required this.slotLabel,
    this.foil = false,
    this.pool = '',
  });

  final MtgCard card;
  final String slotLabel;
  final bool foil;

  /// Nome del gruppo di carte da cui e' stata estratta (utile per debug/test).
  final String pool;

  /// I token e le carte segnalino non si scelgono durante il draft.
  bool get isPlayable => !card.isToken;

  @override
  String toString() => '${foil ? '[FOIL] ' : ''}$card <$pool>';
}

/// Una bustina generata.
class BoosterPack {
  const BoosterPack({required this.setCode, required this.cards});

  final String setCode;
  final List<PackCard> cards;

  /// Solo le carte Magic (senza token): sono quelle che si passano nel draft.
  List<PackCard> get playableCards =>
      cards.where((c) => c.isPlayable).toList(growable: false);
}
