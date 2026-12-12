import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../core/game/game_board.dart';
import '../../core/models/booster_pack.dart';
import '../../core/online/online_models.dart';
import '../../core/profile/user_profile.dart';
import '../../core/tournament/tournament.dart';
import 'firebase_config.dart';

/// Errore da mostrare all'utente cosi' com'e'.
class RoomException implements Exception {
  RoomException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Stanze, sala d'attesa e scelte del draft online su Firebase.
///
/// Struttura su Firestore:
/// - `rooms/{codice}`: la stanza ([Room])
/// - `rooms/{codice}/players/{uid}`: chi e' entrato, con il nome
/// - `rooms/{codice}/packs/{posto}`: le bustine generate da chi ospita
/// - `rooms/{codice}/picks/{id}`: una scelta per documento ([PickRecord])
class RoomService {
  RoomService._();

  static RoomService? _instance;

  /// Null se Firebase non e' configurato o non si e' avviato.
  static RoomService? get instance => _instance;

  /// Da chiamare all'avvio dell'app. Non lancia mai: se qualcosa va storto
  /// il draft online resta semplicemente disattivato.
  static Future<void> init() async {
    final options = firebaseOptions;
    if (options == null) return;
    try {
      await Firebase.initializeApp(options: options);
      _instance = RoomService._();
    } catch (_) {
      _instance = null;
    }
  }

  FirebaseFirestore get _db => FirebaseFirestore.instance;
  CollectionReference<Map<String, dynamic>> get _rooms => _db.collection('rooms');

  /// Id anonimo di questo telefono (resta lo stesso tra un avvio e l'altro).
  Future<String> signIn() async {
    final auth = FirebaseAuth.instance;
    try {
      final user = auth.currentUser ?? (await auth.signInAnonymously()).user;
      if (user == null) throw RoomException('Accesso non riuscito');
      return user.uid;
    } on FirebaseAuthException catch (e) {
      throw RoomException('Accesso non riuscito (${e.code}). Controlla la connessione.');
    }
  }

  // Niente lettere o numeri che si confondono (0/O, 1/I/L).
  static const _alphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

  static String normalizeCode(String code) => code.trim().toUpperCase().replaceAll(' ', '');

  /// Crea una stanza nuova e ci entra come amministratore. L'espansione si
  /// puo' scegliere dopo, nella sala d'attesa ([setCode] vuoto).
  /// Restituisce il codice.
  Future<String> createRoom({
    required UserProfile profile,
    String setCode = '',
    int totalSeats = Room.defaultSeats,
  }) async {
    final uid = await signIn();
    final random = Random.secure();
    for (var attempt = 0; attempt < 5; attempt++) {
      final code = String.fromCharCodes(
          List.generate(5, (_) => _alphabet.codeUnitAt(random.nextInt(_alphabet.length))));
      final ref = _rooms.doc(code);
      try {
        final created = await _db.runTransaction((tx) async {
          final snap = await tx.get(ref);
          if (snap.exists) return false;
          tx.set(ref, {
            ...Room(
              code: code,
              hostUid: uid,
              hostName: profile.nickname,
              setCode: setCode,
              totalSeats: totalSeats,
              status: RoomStatus.lobby,
              lobbySeats: TableSeating.sync(const [], totalSeats, [uid]),
            ).toJson(),
            'createdAt': FieldValue.serverTimestamp(),
          });
          return true;
        });
        if (!created) continue;
        await _setPlayer(code, uid, profile);
        return code;
      } on FirebaseException catch (e) {
        throw RoomException(_explain(e));
      }
    }
    throw RoomException('Non riesco a creare la stanza, riprova.');
  }

  /// Crea una stanza per una partita libera 1 contro 1 con i mazzi importati
  /// ([playFormat]: nome di `PlayFormat`). Restituisce il codice.
  Future<String> createPlayRoom({required UserProfile profile, required String playFormat}) async {
    final code = await createRoom(profile: profile, totalSeats: 2);
    try {
      await _rooms.doc(code).update({'format': Room.playFormatId, 'playFormat': playFormat});
    } on FirebaseException catch (e) {
      throw RoomException(_explain(e));
    }
    return code;
  }

  /// Partita libera: chi ospita cambia il formato (prima dell'inizio).
  Future<void> setPlayFormat(String code, String playFormat) async {
    try {
      await _rooms.doc(code).update({'playFormat': playFormat});
    } on FirebaseException catch (e) {
      throw RoomException(_explain(e));
    }
  }

  /// Partita libera: chi ospita fa partire un nuovo incontro tra i due
  /// giocatori [a] (lui) e [b].
  Future<void> startPlay(Room room, {required RoomPlayer a, required RoomPlayer b}) async {
    try {
      await _rooms.doc(room.code).update({
        'playGame': room.playGame + 1,
        'seats': [a.uid, b.uid],
        'seatNames': [a.name, b.name],
      });
    } on FirebaseException catch (e) {
      throw RoomException(_explain(e));
    }
  }

  /// Entra nella stanza [code]. Se il draft e' gia' iniziato si puo' solo
  /// rientrare al proprio posto.
  Future<Room> joinRoom(String code, {required UserProfile profile}) async {
    code = normalizeCode(code);
    if (code.isEmpty) throw RoomException('Scrivi il codice della stanza.');
    final uid = await signIn();
    try {
      final snap = await _rooms.doc(code).get();
      if (!snap.exists) throw RoomException('Nessuna stanza con il codice $code.');
      final room = Room.fromJson(code, snap.data()!);
      if (room.isFreePlay) {
        // Partita 1 contro 1: al massimo due giocatori.
        final players = await _rooms.doc(code).collection('players').get();
        if (players.docs.length >= 2 && !players.docs.any((d) => d.id == uid)) {
          throw RoomException('In questa stanza stanno gia\' giocando in due.');
        }
      }
      if (room.status == RoomStatus.drafting) {
        if (room.seatOf(uid) < 0) throw RoomException('Il draft in questa stanza e\' gia\' iniziato.');
        return room;
      }
      await _setPlayer(code, uid, profile);
      return room;
    } on FirebaseException catch (e) {
      throw RoomException(_explain(e));
    }
  }

  Future<void> _setPlayer(String code, String uid, UserProfile profile) =>
      _rooms.doc(code).collection('players').doc(uid).set({
        'name': profile.nickname,
        'fullName': profile.fullName,
        'avatar': profile.avatar,
        'joinedAt': FieldValue.serverTimestamp(),
        'lastSeen': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

  /// Esce dalla sala d'attesa (prima dell'inizio).
  Future<void> leaveRoom(String code) async {
    final uid = await signIn();
    try {
      await _rooms.doc(code).collection('players').doc(uid).delete();
    } on FirebaseException {
      // Se non riesce pazienza: chi ospita vedra' ancora il nome.
    }
  }

  /// Abbandona una stanza in cui il draft e' gia' iniziato: il posto resta
  /// (le carte gia' scelte non cambiano) ma si esce dal torneo.
  Future<void> dropOut(String code) async {
    final uid = await signIn();
    try {
      await _rooms.doc(code).collection('players').doc(uid).set({'dropped': true}, SetOptions(merge: true));
    } on FirebaseException catch (e) {
      throw RoomException(_explain(e));
    }
  }

  /// Chi ospita chiude la stanza prima dell'inizio.
  Future<void> closeRoom(String code) async {
    try {
      await _rooms.doc(code).delete();
    } on FirebaseException catch (e) {
      throw RoomException(_explain(e));
    }
  }

  /// Chi ospita toglie un giocatore dalla stanza.
  Future<void> removePlayer(String code, String uid) =>
      _rooms.doc(code).collection('players').doc(uid).delete();

  /// Segno di vita: la sala d'attesa mostra chi e' collegato.
  Future<void> heartbeat(String code) async {
    final uid = await signIn();
    await _rooms
        .doc(code)
        .collection('players')
        .doc(uid)
        .update({'lastSeen': FieldValue.serverTimestamp()});
  }

  /// "Pronto" (o non piu' pronto) per le impostazioni attuali della stanza.
  Future<void> setReady(Room room, bool ready) async {
    final uid = await signIn();
    await _rooms
        .doc(room.code)
        .collection('players')
        .doc(uid)
        .update({'ready': ready ? room.settingsVersion : -1});
  }

  Stream<Room?> watchRoom(String code) => _rooms
      .doc(code)
      .snapshots()
      .map((s) => s.exists ? Room.fromJson(code, s.data()!) : null);

  /// Giocatori nella stanza, in ordine di arrivo.
  Stream<List<RoomPlayer>> watchPlayers(String code) =>
      _rooms.doc(code).collection('players').snapshots().map((q) {
        final list = [
          for (final d in q.docs)
            RoomPlayer(
              uid: d.id,
              name: d.data()['name'] as String? ?? '?',
              fullName: d.data()['fullName'] as String? ?? '',
              avatar: d.data()['avatar'] as String? ?? '',
              readyVersion: (d.data()['ready'] as num?)?.toInt() ?? -1,
              lastSeen: (d.data()['lastSeen'] as Timestamp?)?.toDate(),
              deckReady: d.data()['deckReady'] as bool? ?? false,
              deckSize: (d.data()['deckSize'] as num?)?.toInt() ?? 0,
              deckName: d.data()['deckName'] as String? ?? '',
              report: ResultReport.fromJson(d.data()['report']),
              dropped: d.data()['dropped'] as bool? ?? false,
              joinedAt: (d.data()['joinedAt'] as Timestamp?)?.toDate() ??
                  DateTime.now().add(const Duration(days: 1)),
            ),
        ];
        list.sort((a, b) => a.joinedAt.compareTo(b.joinedAt));
        return list;
      });

  /// L'amministratore cambia espansione, formato o numero di posti: chi era
  /// pronto deve confermare di nuovo.
  Future<void> updateSettings(Room room, {String? setCode, String? format, int? totalSeats}) async {
    final seats = totalSeats ?? room.totalSeats;
    try {
      await _rooms.doc(room.code).update({
        'setCode': ?setCode,
        'format': ?format,
        'totalSeats': seats,
        'lobbySeats': TableSeating.resize(room.lobbySeats, seats),
        'settingsVersion': FieldValue.increment(1),
      });
    } on FirebaseException catch (e) {
      throw RoomException(_explain(e));
    }
  }

  /// L'amministratore cambia chi siede dove.
  Future<void> setLobbySeats(String code, List<String> seats) =>
      _rooms.doc(code).update({'lobbySeats': seats});

  /// Chi ospita fa partire il draft: salva le bustine di ogni posto e chi
  /// siede dove, tutto insieme. [table] e' l'ordine dei posti della sala
  /// d'attesa, gia' completo.
  Future<void> startDraft({
    required Room room,
    required List<String> table,
    required List<RoomPlayer> players,
    required List<List<BoosterPack>> packsBySeat,
    required int seed,
  }) async {
    final byUid = {for (final p in players) p.uid: p};
    final seats = <String>[];
    final names = <String>[];
    var bot = 0;
    for (final s in table) {
      final player = byUid[s];
      if (player != null) {
        seats.add(player.uid);
        names.add(player.name);
      } else {
        seats.add('');
        names.add('Bot ${++bot}');
      }
    }
    final ref = _rooms.doc(room.code);
    final batch = _db.batch();
    for (var s = 0; s < packsBySeat.length; s++) {
      batch.set(ref.collection('packs').doc('$s'), packsToJson(packsBySeat[s]));
    }
    batch.update(ref, {
      'status': RoomStatus.drafting.name,
      'seed': seed,
      'packsPerPlayer': packsBySeat.first.length,
      'totalSeats': packsBySeat.length,
      'seats': seats,
      'seatNames': names,
    });
    try {
      await batch.commit();
    } on FirebaseException catch (e) {
      throw RoomException(_explain(e));
    }
  }

  /// Mazzo convalidato (o di nuovo in modifica) dopo il draft. La lista
  /// serve all'amministratore e, piu' avanti, alla partita.
  Future<void> setDeck(String code, {required bool ready, int size = 0, String list = '', String? name}) async {
    final uid = await signIn();
    try {
      await _rooms.doc(code).collection('players').doc(uid).set(
        {'deckReady': ready, 'deckSize': size, 'deckList': list, 'deckName': ?name},
        SetOptions(merge: true),
      );
    } on FirebaseException catch (e) {
      throw RoomException(_explain(e));
    }
  }

  /// L'amministratore salva il torneo (avvio, risultati, nuovo turno).
  Future<void> saveTournament(String code, Tournament? tournament) async {
    try {
      await _rooms.doc(code).update({'tournament': tournament?.toJson() ?? FieldValue.delete()});
    } on FirebaseException catch (e) {
      throw RoomException(_explain(e));
    }
  }

  /// Un giocatore segna il risultato del suo incontro.
  Future<void> reportResult(String code, ResultReport report) async {
    final uid = await signIn();
    try {
      await _rooms.doc(code).collection('players').doc(uid).update({'report': report.toJson()});
    } on FirebaseException catch (e) {
      throw RoomException(_explain(e));
    }
  }

  /// Bustine di tutto il tavolo: [posto][giro].
  Future<List<List<BoosterPack>>> loadPacks(Room room) async {
    final result = <List<BoosterPack>>[];
    for (var s = 0; s < room.totalSeats; s++) {
      final snap = await _rooms.doc(room.code).collection('packs').doc('$s').get();
      final data = snap.data();
      if (data == null) throw RoomException('Bustine della stanza non trovate.');
      result.add(packsFromJson(room.setCode, data));
    }
    return result;
  }

  /// Bustine di un solo posto (sealed: ognuno apre le sue).
  Future<List<BoosterPack>> loadSeatPacks(Room room, int seat) async {
    final snap = await _rooms.doc(room.code).collection('packs').doc('$seat').get();
    final data = snap.data();
    if (data == null) throw RoomException('Bustine della stanza non trovate.');
    return packsFromJson(room.setCode, data);
  }

  /// Tutte le scelte, quelle vecchie subito e poi le nuove man mano.
  Stream<List<PickRecord>> watchPicks(String code) =>
      _rooms.doc(code).collection('picks').snapshots().map((q) => [
            for (final c in q.docChanges)
              if (c.type == DocumentChangeType.added && c.doc.data() != null)
                PickRecord.fromJson(c.doc.data()!),
          ]);

  /// Invia una scelta. Se si e' offline, Firestore la manda appena torna la rete.
  Future<void> sendPick(String code, PickRecord pick) =>
      _rooms.doc(code).collection('picks').doc(pick.id).set(pick.toJson());

  // ---- Tavolo di gioco ----
  //
  // - `rooms/{codice}/games/{incontro}`: l'incontro al meglio delle 3
  //   ([MatchState]), lo scrivono i due giocatori
  // - `.../games/{incontro}/seats/{uid}`: il lato del tavolo di ognuno come lo
  //   vede l'avversario ([GameBoard.publicJson])
  // - `.../games/{incontro}/secret/{uid}`: tutto il proprio lato, mano e
  //   grimorio compresi; lo legge solo il proprietario

  /// Id dell'incontro sul tavolo di gioco: torneo, turno e tavolo.
  static String matchId(String tournamentId, int round, int table) =>
      '${tournamentId.isEmpty ? '' : '$tournamentId-'}r$round-t$table';

  DocumentReference<Map<String, dynamic>> _game(String code, String id) =>
      _rooms.doc(code).collection('games').doc(id);

  /// Crea l'incontro se non c'e' ancora.
  Future<void> ensureMatch(String code, String id, List<String> players) async {
    try {
      await _game(code, id).set({'players': players}, SetOptions(merge: true));
    } on FirebaseException catch (e) {
      throw RoomException(_explain(e));
    }
  }

  Stream<MatchState?> watchMatch(String code, String id) =>
      _game(code, id).snapshots().map((s) => s.exists ? MatchState.fromJson(s.data()!) : null);

  Future<void> setStarter(String code, String id, int game, String uid) =>
      _game(code, id).update({'starters.$game': uid});

  /// Risultato di una partita; chi ha perso inizia la successiva.
  Future<void> setGameWinner(String code, String id, MatchState match, int game, String winner) {
    final next = MatchState(
      players: match.players,
      starters: match.starters,
      winners: {...match.winners, game: winner},
    ).defaultStarter(game + 1);
    return _game(code, id).update({
      'winners.$game': winner,
      if (next != null && next.isNotEmpty) 'starters.${game + 1}': next,
    });
  }

  /// Il proprio lato del tavolo salvato (null se non si e' ancora giocato).
  Future<GameBoard?> loadBoard(String code, String id) async {
    final uid = await signIn();
    try {
      final snap = await _game(code, id).collection('secret').doc(uid).get();
      final data = snap.data();
      return data == null ? null : GameBoard.fromJson(data);
    } on FirebaseException catch (e) {
      throw RoomException(_explain(e));
    }
  }

  /// Salva il proprio lato: tutto per se', la parte pubblica per l'avversario.
  /// Offline Firestore lo manda appena torna la rete.
  Future<void> saveBoard(String code, String id, GameBoard board) async {
    final uid = await signIn();
    final ref = _game(code, id);
    final batch = _db.batch()
      ..set(ref.collection('secret').doc(uid), board.toJson())
      ..set(ref.collection('seats').doc(uid), {...board.publicJson(), 'at': FieldValue.serverTimestamp()});
    await batch.commit();
  }

  Stream<OpponentView?> watchSeat(String code, String id, String uid) => _game(code, id)
      .collection('seats')
      .doc(uid)
      .snapshots()
      .map((s) => s.exists ? OpponentView.fromJson(s.data()!) : null);

  static String _explain(FirebaseException e) => switch (e.code) {
        'permission-denied' => 'Operazione non permessa (controlla le regole di Firestore).',
        'unavailable' => 'Server non raggiungibile: controlla la connessione.',
        _ => 'Errore di rete (${e.code}).',
      };
}
