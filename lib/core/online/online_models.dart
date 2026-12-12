import 'dart:math';

import '../draft/draft_rules.dart';
import '../models/booster_pack.dart';
import '../models/mtg_card.dart';
import '../tournament/tournament.dart';

/// Stato di una stanza online.
enum RoomStatus { lobby, drafting }

/// Una stanza online, identificata dal codice di invito.
///
/// Chi la crea e' l'amministratore: sceglie espansione, formato e posti, e
/// decide chi siede dove. I dati vivono su Firestore in `rooms/{code}`;
/// questa classe e' solo il modello, senza dipendenze da Firebase, cosi' si
/// testa facilmente.
class Room {
  const Room({
    required this.code,
    required this.hostUid,
    required this.hostName,
    required this.setCode,
    required this.totalSeats,
    required this.status,
    this.format = boosterFormat,
    this.settingsVersion = 0,
    this.lobbySeats = const [],
    this.seed = 0,
    this.packsPerPlayer = 3,
    this.seats = const [],
    this.seatNames = const [],
    this.tournament,
    this.playFormat = '',
    this.playGame = 0,
  });

  final String code;
  final String hostUid;
  final String hostName;

  /// Espansione scelta dall'amministratore; '' finche' non l'ha scelta.
  final String setCode;

  /// Formato: [boosterFormat] o [sealedFormat].
  final String format;

  /// Posti al tavolo (amici + bot).
  final int totalSeats;
  final RoomStatus status;

  /// Cresce quando l'amministratore cambia espansione, formato o posti:
  /// chi era "pronto" deve confermare di nuovo.
  final int settingsVersion;

  /// Prima dell'inizio: chi siede a ogni posto, in senso orario. Vedi
  /// [TableSeating] per i valori.
  final List<String> lobbySeats;

  final int seed;
  final int packsPerPlayer;

  /// Dopo l'inizio: l'id di chi siede a ogni posto, '' per i bot.
  final List<String> seats;

  /// Nomi da mostrare per ogni posto ("Bot 3" per i bot).
  final List<String> seatNames;

  /// Torneo dopo il draft; null finche' l'amministratore non lo avvia.
  final Tournament? tournament;

  /// Partita libera con mazzi importati ([playFormatId]): il formato
  /// (nome di `PlayFormat`, per esempio 'commander').
  final String playFormat;

  /// Partita libera: numero dell'incontro in corso (0 = non ancora iniziato).
  /// Cresce a ogni "Nuovo incontro".
  final int playGame;

  bool get isFreePlay => format == playFormatId;

  /// Id dell'incontro libero sul tavolo di gioco.
  String get playTournamentId => 'free$playGame';

  static const playFormatId = 'play';

  static const minSeats = 2;
  static const maxSeats = 8;
  static const defaultSeats = 4;
  static const boosterFormat = 'booster';
  static const sealedFormat = 'sealed';

  DraftFormat get draftFormat => DraftFormat.parse(format);
  bool get isSealed => draftFormat == DraftFormat.sealed;

  bool get hasSet => setCode.isNotEmpty;

  bool isBot(int seat) => seats[seat].isEmpty;
  int seatOf(String uid) => seats.indexOf(uid);
  Set<int> get humanSeats => {for (var s = 0; s < seats.length; s++) if (!isBot(s)) s};

  /// Posti della sala d'attesa sempre lunghi [totalSeats].
  List<String> get table => TableSeating.resize(lobbySeats, totalSeats);

  Map<String, dynamic> toJson() => {
        'hostUid': hostUid,
        'hostName': hostName,
        'setCode': setCode,
        'format': format,
        'totalSeats': totalSeats,
        'status': status.name,
        'settingsVersion': settingsVersion,
        'lobbySeats': lobbySeats,
        'seed': seed,
        'packsPerPlayer': packsPerPlayer,
        'seats': seats,
        'seatNames': seatNames,
        if (tournament != null) 'tournament': tournament!.toJson(),
        if (playFormat.isNotEmpty) 'playFormat': playFormat,
        if (playGame > 0) 'playGame': playGame,
      };

  factory Room.fromJson(String code, Map<String, dynamic> json) => Room(
        code: code,
        hostUid: json['hostUid'] as String? ?? '',
        hostName: json['hostName'] as String? ?? '',
        setCode: json['setCode'] as String? ?? '',
        format: json['format'] as String? ?? boosterFormat,
        totalSeats: (json['totalSeats'] as num?)?.toInt() ?? defaultSeats,
        status: json['status'] == 'drafting' ? RoomStatus.drafting : RoomStatus.lobby,
        settingsVersion: (json['settingsVersion'] as num?)?.toInt() ?? 0,
        lobbySeats: List<String>.from(json['lobbySeats'] as List? ?? const []),
        seed: (json['seed'] as num?)?.toInt() ?? 0,
        packsPerPlayer: (json['packsPerPlayer'] as num?)?.toInt() ?? 3,
        seats: List<String>.from(json['seats'] as List? ?? const []),
        seatNames: List<String>.from(json['seatNames'] as List? ?? const []),
        tournament: json['tournament'] is Map
            ? Tournament.fromJson(Map<String, dynamic>.from(json['tournament'] as Map))
            : null,
        playFormat: json['playFormat'] as String? ?? '',
        playGame: (json['playGame'] as num?)?.toInt() ?? 0,
      );
}

/// Un amico nella stanza, con il suo profilo.
class RoomPlayer {
  const RoomPlayer({
    required this.uid,
    required this.name,
    required this.joinedAt,
    this.fullName = '',
    this.avatar = '',
    this.readyVersion = -1,
    this.lastSeen,
    this.deckReady = false,
    this.deckSize = 0,
    this.deckName = '',
    this.report,
    this.dropped = false,
  });

  final String uid;

  /// Soprannome, quello che si vede al tavolo.
  final String name;
  final String fullName;

  /// Foto del profilo: JPEG piccolo in base64, '' se non c'e'.
  final String avatar;
  final DateTime joinedAt;

  /// Versione delle impostazioni per cui ha detto "pronto" (-1: non pronto).
  final int readyVersion;

  /// Ultimo segno di vita dell'app.
  final DateTime? lastSeen;

  /// Ha convalidato il mazzo dopo il draft.
  final bool deckReady;
  final int deckSize;

  /// Partita libera: il nome del mazzo importato scelto.
  final String deckName;

  /// Ultimo risultato segnato da questo giocatore, da registrare nel torneo.
  final ResultReport? report;

  /// Ha abbandonato il torneo (o la stanza dopo l'inizio).
  final bool dropped;

  /// Dopo quanto tempo senza segni di vita si considera scollegato.
  static const offlineAfter = Duration(seconds: 100);

  bool isReady(Room room) => readyVersion == room.settingsVersion;

  bool isOnline(DateTime now) => lastSeen == null || now.difference(lastSeen!) < offlineAfter;
}

/// Risultato di un incontro segnato da un giocatore. L'amministratore lo
/// registra nel torneo.
class ResultReport {
  const ResultReport({
    required this.round,
    required this.table,
    required this.winsA,
    required this.winsB,
    this.draws = 0,
  });

  final int round;
  final int table;
  final int winsA;
  final int winsB;
  final int draws;

  Map<String, dynamic> toJson() =>
      {'round': round, 'table': table, 'winsA': winsA, 'winsB': winsB, 'draws': draws};

  static ResultReport? fromJson(Object? json) {
    if (json is! Map) return null;
    return ResultReport(
      round: (json['round'] as num?)?.toInt() ?? 0,
      table: (json['table'] as num?)?.toInt() ?? 0,
      winsA: (json['winsA'] as num?)?.toInt() ?? 0,
      winsB: (json['winsB'] as num?)?.toInt() ?? 0,
      draws: (json['draws'] as num?)?.toInt() ?? 0,
    );
  }

  /// Registra i risultati segnati dai giocatori negli incontri del turno
  /// ancora aperti. Restituisce true se il torneo e' cambiato.
  static bool applyAll(Tournament t, Iterable<RoomPlayer> players) {
    var changed = false;
    for (final p in players) {
      if (p.dropped && t.drop(p.uid)) changed = true;
    }
    for (final p in players) {
      final r = p.report;
      if (r == null || r.round != t.currentRound) continue;
      final m = t.roundMatches(r.round).where((m) => m.table == r.table).firstOrNull;
      if (m == null || m.done || !m.involves(p.uid)) continue;
      if (t.format == TournamentFormat.singleElimination && r.winsA == r.winsB) continue;
      m.setResult(r.winsA, r.winsB, draws: r.draws);
      changed = true;
    }
    return changed;
  }
}

/// Chi siede dove prima dell'inizio. Ogni posto e' '' (libero), [bot] o
/// l'id di un giocatore. I posti sono in senso orario: il posto `s+1` e' alla
/// sinistra del posto `s`, quindi riceve le bustine 1 e 3 da lui.
class TableSeating {
  static const bot = '#bot';
  static const empty = '';

  static bool isPlayer(String seat) => seat.isNotEmpty && seat != bot;

  /// Allunga o accorcia la lista a [total] posti. Accorciando si tolgono
  /// prima i posti liberi e i bot, poi gli ultimi giocatori.
  static List<String> resize(List<String> seats, int total) {
    final result = List.of(seats);
    while (result.length < total) {
      result.add(empty);
    }
    while (result.length > total) {
      var i = result.lastIndexOf(empty);
      if (i < 0) i = result.lastIndexOf(bot);
      if (i < 0) i = result.length - 1;
      result.removeAt(i);
    }
    return result;
  }

  /// Rimette in ordine il tavolo dopo che qualcuno e' entrato o uscito:
  /// chi non c'e' piu' lascia il posto libero, chi e' arrivato si siede nel
  /// primo posto libero (o al posto di un bot). Chi resta senza posto aspetta.
  /// [players] in ordine di arrivo.
  static List<String> sync(List<String> seats, int total, List<String> players) {
    final present = players.toSet();
    final result = [
      for (final s in resize(seats, total)) isPlayer(s) && !present.contains(s) ? empty : s,
    ];
    // Un giocatore non deve stare in due posti.
    final seen = <String>{};
    for (var i = 0; i < result.length; i++) {
      if (isPlayer(result[i]) && !seen.add(result[i])) result[i] = empty;
    }
    for (final uid in players) {
      if (seen.contains(uid)) continue;
      var i = result.indexOf(empty);
      if (i < 0) i = result.indexOf(bot);
      if (i < 0) break;
      result[i] = uid;
      seen.add(uid);
    }
    return result;
  }

  /// Giocatori entrati che non hanno un posto (tavolo pieno).
  static List<String> waiting(List<String> seats, List<String> players) =>
      [for (final p in players) if (!seats.contains(p)) p];

  static List<String> swap(List<String> seats, int a, int b) {
    final result = List.of(seats);
    final t = result[a];
    result[a] = result[b];
    result[b] = t;
    return result;
  }

  /// Mescola i posti, come si fa nei negozi.
  static List<String> shuffle(List<String> seats, Random random) => List.of(seats)..shuffle(random);

  /// Mette un bot in ogni posto libero.
  static List<String> fillWithBots(List<String> seats) =>
      [for (final s in seats) s == empty ? bot : s];

  static List<String> setSeat(List<String> seats, int i, String value) =>
      List.of(seats)..[i] = value;

  static bool isComplete(List<String> seats) => seats.isNotEmpty && !seats.contains(empty);

  static int freeSeats(List<String> seats) => seats.where((s) => s == empty).length;

  /// Il vicino di sinistra di [seat]: riceve le bustine 1 e 3.
  static int leftOf(int seat, int total) => (seat + 1) % total;

  /// Il vicino di destra di [seat]: riceve la bustina 2.
  static int rightOf(int seat, int total) => (seat - 1 + total) % total;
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
