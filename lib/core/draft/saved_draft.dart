import '../models/booster_pack.dart';
import '../models/mtg_card.dart';

/// Un draft salvato sul telefono: impostazioni, scelte fatte, carte prese e
/// mazzo costruito. Con il seed e le scelte si puo' riprendere un draft
/// interrotto (le bustine e i bot si rigenerano uguali).
class SavedDraft {
  SavedDraft({
    required this.id,
    required this.setCode,
    required this.setName,
    required this.createdAt,
    required this.players,
    required this.seed,
    this.packsPerPlayer = 3,
    List<int>? picks,
    List<PackCard>? pool,
    this.finished = false,
    Set<int>? deckMain,
    Map<String, int>? deckBasics,
    this.deckBuilt = false,
    this.deckValidated = false,
    this.roomCode,
    this.format = 'booster',
  })  : picks = picks ?? [],
        pool = pool ?? [],
        deckMain = deckMain ?? <int>{},
        deckBasics = deckBasics ?? {};

  final String id;
  final String setCode;
  final String setName;
  final DateTime createdAt;
  final int players;
  final int packsPerPlayer;
  final int seed;

  /// Indice della carta scelta a ogni turno, nella bustina di quel momento.
  final List<int> picks;

  /// Carte prese, nell'ordine di scelta.
  final List<PackCard> pool;
  bool finished;

  /// Mazzo: indici in [pool] e terre base per colore.
  final Set<int> deckMain;
  final Map<String, int> deckBasics;

  /// Formato: 'booster' (booster draft) o 'sealed'.
  final String format;

  bool get isSealed => format == 'sealed';

  /// Codice della stanza se e' un draft online con gli amici.
  final String? roomCode;

  bool get isOnline => roomCode != null;

  /// false finche' il mazzo non e' mai stato costruito (si propone quello automatico).
  bool deckBuilt;

  /// Mazzo convalidato: non si modifica piu' (salvo sbloccarlo prima del torneo).
  bool deckValidated;

  Map<String, dynamic> toJson() => {
        'version': 1,
        'id': id,
        'set': setCode,
        'setName': setName,
        'createdAt': createdAt.toIso8601String(),
        'players': players,
        'packsPerPlayer': packsPerPlayer,
        'seed': seed,
        'picks': picks,
        'pool': [
          for (final p in pool) {'card': p.card.toJson(), 'foil': p.foil, 'slot': p.slotLabel},
        ],
        'finished': finished,
        'deckBuilt': deckBuilt,
        'deckValidated': deckValidated,
        'deckMain': deckMain.toList()..sort(),
        'deckBasics': deckBasics,
        if (roomCode != null) 'room': roomCode,
        'format': format,
      };

  factory SavedDraft.fromJson(Map<String, dynamic> json) => SavedDraft(
        id: json['id'] as String,
        setCode: json['set'] as String,
        setName: json['setName'] as String? ?? (json['set'] as String).toUpperCase(),
        createdAt: DateTime.parse(json['createdAt'] as String),
        players: json['players'] as int,
        packsPerPlayer: json['packsPerPlayer'] as int? ?? 3,
        seed: json['seed'] as int,
        picks: List<int>.from(json['picks'] as List? ?? const []),
        pool: [
          for (final p in (json['pool'] as List? ?? const []))
            PackCard(
              card: MtgCard.fromScryfall((p as Map<String, dynamic>)['card'] as Map<String, dynamic>),
              foil: p['foil'] as bool? ?? false,
              slotLabel: p['slot'] as String? ?? '',
            ),
        ],
        finished: json['finished'] as bool? ?? false,
        deckBuilt: json['deckBuilt'] as bool? ?? false,
        deckValidated: json['deckValidated'] as bool? ?? false,
        deckMain: {...List<int>.from(json['deckMain'] as List? ?? const [])},
        deckBasics: Map<String, int>.from(json['deckBasics'] as Map? ?? const {}),
        roomCode: json['room'] as String?,
        format: json['format'] as String? ?? 'booster',
      );
}
