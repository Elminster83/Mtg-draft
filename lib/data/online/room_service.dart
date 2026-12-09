import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../core/models/booster_pack.dart';
import '../../core/online/online_models.dart';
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

  /// Crea una stanza nuova e ci entra come ospite. Restituisce il codice.
  Future<String> createRoom({required String name, required String setCode, int totalSeats = 8}) async {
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
              hostName: name,
              setCode: setCode,
              totalSeats: totalSeats,
              status: RoomStatus.lobby,
            ).toJson(),
            'createdAt': FieldValue.serverTimestamp(),
          });
          return true;
        });
        if (!created) continue;
        await _setPlayer(code, uid, name);
        return code;
      } on FirebaseException catch (e) {
        throw RoomException(_explain(e));
      }
    }
    throw RoomException('Non riesco a creare la stanza, riprova.');
  }

  /// Entra nella stanza [code]. Se il draft e' gia' iniziato si puo' solo
  /// rientrare al proprio posto.
  Future<Room> joinRoom(String code, {required String name}) async {
    code = normalizeCode(code);
    if (code.isEmpty) throw RoomException('Scrivi il codice della stanza.');
    final uid = await signIn();
    try {
      final snap = await _rooms.doc(code).get();
      if (!snap.exists) throw RoomException('Nessuna stanza con il codice $code.');
      final room = Room.fromJson(code, snap.data()!);
      if (room.status == RoomStatus.drafting) {
        if (room.seatOf(uid) < 0) throw RoomException('Il draft in questa stanza e\' gia\' iniziato.');
        return room;
      }
      await _setPlayer(code, uid, name);
      return room;
    } on FirebaseException catch (e) {
      throw RoomException(_explain(e));
    }
  }

  Future<void> _setPlayer(String code, String uid, String name) => _rooms
      .doc(code)
      .collection('players')
      .doc(uid)
      .set({'name': name, 'joinedAt': FieldValue.serverTimestamp()}, SetOptions(merge: true));

  /// Esce dalla sala d'attesa (prima dell'inizio).
  Future<void> leaveRoom(String code) async {
    final uid = await signIn();
    try {
      await _rooms.doc(code).collection('players').doc(uid).delete();
    } on FirebaseException {
      // Se non riesce pazienza: chi ospita vedra' ancora il nome.
    }
  }

  /// Chi ospita toglie un giocatore dalla sala d'attesa.
  Future<void> removePlayer(String code, String uid) =>
      _rooms.doc(code).collection('players').doc(uid).delete();

  Stream<Room?> watchRoom(String code) => _rooms
      .doc(code)
      .snapshots()
      .map((s) => s.exists ? Room.fromJson(code, s.data()!) : null);

  /// Giocatori nella sala d'attesa, in ordine di arrivo.
  Stream<List<RoomPlayer>> watchPlayers(String code) =>
      _rooms.doc(code).collection('players').snapshots().map((q) {
        final list = [
          for (final d in q.docs)
            RoomPlayer(
              uid: d.id,
              name: d.data()['name'] as String? ?? '?',
              joinedAt: (d.data()['joinedAt'] as Timestamp?)?.toDate() ??
                  DateTime.now().add(const Duration(days: 1)),
            ),
        ];
        list.sort((a, b) => a.joinedAt.compareTo(b.joinedAt));
        return list;
      });

  Future<void> setTotalSeats(String code, int seats) =>
      _rooms.doc(code).update({'totalSeats': seats});

  /// Chi ospita fa partire il draft: salva le bustine di ogni posto e chi
  /// siede dove, tutto insieme.
  Future<void> startDraft({
    required Room room,
    required List<RoomPlayer> players,
    required List<List<BoosterPack>> packsBySeat,
    required int seed,
  }) async {
    final seats = <String>[];
    final names = <String>[];
    var bot = 0;
    for (var s = 0; s < packsBySeat.length; s++) {
      if (s < players.length) {
        seats.add(players[s].uid);
        names.add(players[s].name);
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

  static String _explain(FirebaseException e) => switch (e.code) {
        'permission-denied' => 'Operazione non permessa (controlla le regole di Firestore).',
        'unavailable' => 'Server non raggiungibile: controlla la connessione.',
        _ => 'Errore di rete (${e.code}).',
      };
}
