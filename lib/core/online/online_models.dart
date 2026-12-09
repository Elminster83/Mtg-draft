import '../models/booster_pack.dart';
import '../models/mtg_card.dart';

/// Stato di una stanza online.
enum RoomStatus { lobby, drafting }

/// Una stanza per il draft online, identificata dal codice di invito.
///
/// I dati vivono su Firestore in `rooms/{code}`; questa classe e' solo il
/// modello, senza dipendenze da Firebase, cosi' si testa facilmente.
class Room {
  const Room({
    required this.code,
    required this.hostUid,
    required this.hostName,
    required this.setCode,
    required this.totalSeats,
    required this.status,
    this.seed = 0,
    this.packsPerPlayer = 3,
    this.seats = const [],
    this.seatNames = const [],
  });

  final String code;
  final String hostUid;
  final String hostName;
  final String setCode;

  /// Posti al tavolo (amici + bot).
  final int totalSeats;
  final RoomStatus status;
  final int seed;
  final int packsPerPlayer;

  /// Dopo l'inizio: l'id di chi siede a ogni posto, '' per i bot.
  final List<String> seats;

  /// Nomi da mostrare per ogni posto ("Bot 3" per i bot).
  final List<String> seatNames;

  static const minSeats = 2;
  static const maxSeats = 8;

  bool isBot(int seat) => seats[seat].isEmpty;
  int seatOf(String uid) => seats.indexOf(uid);
  Set<int> get humanSeats => {for (var s = 0; s < seats.length; s++) if (!isBot(s)) s};

  Map<String, dynamic> toJson() => {
        'hostUid': hostUid,
        'hostName': hostName,
        'setCode': setCode,
        'totalSeats': totalSeats,
        'status': status.name,
        'seed': seed,
        'packsPerPlayer': packsPerPlayer,
        'seats': seats,
        'seatNames': seatNames,
      };

  factory Room.fromJson(String code, Map<String, dynamic> json) => Room(
        code: code,
        hostUid: json['hostUid'] as String? ?? '',
        hostName: json['hostName'] as String? ?? '',
        setCode: json['setCode'] as String? ?? '',
        totalSeats: (json['totalSeats'] as num?)?.toInt() ?? maxSeats,
        status: json['status'] == 'drafting' ? RoomStatus.drafting : RoomStatus.lobby,
        seed: (json['seed'] as num?)?.toInt() ?? 0,
        packsPerPlayer: (json['packsPerPlayer'] as num?)?.toInt() ?? 3,
        seats: List<String>.from(json['seats'] as List? ?? const []),
        seatNames: List<String>.from(json['seatNames'] as List? ?? const []),
      );
}

/// Un amico nella sala d'attesa.
class RoomPlayer {
  const RoomPlayer({required this.uid, required this.name, required this.joinedAt});

  final String uid;
  final String name;
  final DateTime joinedAt;
}

/// Una scelta inviata in rete. L'[id] e' unico: ogni numero di scelta di
/// ogni bustina capita una volta sola.
class PickRecord {
  const PickRecord({
    required this.seat,
    required this.packId,
    required this.pickNumber,
    required this.index,
    required this.cardId,
  });

  final int seat;
  final String packId;
  final int pickNumber;

  /// Posizione della carta nella bustina al momento della scelta.
  final int index;

  /// Id della carta, per controllo.
  final String cardId;

  String get id => idFor(packId, pickNumber);

  static String idFor(String packId, int pickNumber) => '$packId-p$pickNumber';

  Map<String, dynamic> toJson() => {
        'seat': seat,
        'packId': packId,
        'pick': pickNumber,
        'index': index,
        'cardId': cardId,
      };

  factory PickRecord.fromJson(Map<String, dynamic> json) => PickRecord(
        seat: (json['seat'] as num).toInt(),
        packId: json['packId'] as String,
        pickNumber: (json['pick'] as num).toInt(),
        index: (json['index'] as num).toInt(),
        cardId: json['cardId'] as String? ?? '',
      );
}

/// Bustine di un posto per tutti i giri, in un formato che Firestore accetta
/// (niente liste dentro liste: un campo per giro).
Map<String, dynamic> packsToJson(List<BoosterPack> packs) => {
      'rounds': packs.length,
      for (var r = 0; r < packs.length; r++)
        'r$r': [
          for (final c in packs[r].cards)
            {'card': c.card.toJson(), 'foil': c.foil, 'slot': c.slotLabel},
        ],
    };

List<BoosterPack> packsFromJson(String setCode, Map<String, dynamic> json) {
  final rounds = (json['rounds'] as num).toInt();
  return [
    for (var r = 0; r < rounds; r++)
      BoosterPack(setCode: setCode, cards: [
        for (final c in (json['r$r'] as List? ?? const []))
          PackCard(
            card: MtgCard.fromScryfall(
                Map<String, dynamic>.from((c as Map)['card'] as Map)),
            foil: c['foil'] as bool? ?? false,
            slotLabel: c['slot'] as String? ?? '',
          ),
      ]),
  ];
}
