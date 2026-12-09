import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mtg_draft/core/booster/card_pool.dart';
import 'package:mtg_draft/core/draft/local_draft.dart';
import 'package:mtg_draft/core/draft/saved_draft.dart';
import 'package:mtg_draft/core/models/booster_pack.dart';
import 'package:mtg_draft/core/online/online_draft.dart';
import 'package:mtg_draft/core/online/online_models.dart';

import '../helpers/fake_set.dart';

/// Un telefono con la sua copia del draft e la sua coda di messaggi in arrivo.
class _Phone {
  _Phone(this.draft);
  final OnlineDraft draft;
  final List<PickRecord> inbox = [];
}

List<String> _ids(List<PackCard> cards) => [for (final c in cards) c.card.id];

void main() {
  late List<List<BoosterPack>> packs;

  setUp(() {
    final def = loadFra();
    final pool = CardPool(def, fakeFraCards(def));
    packs = generateDraftPacks(pool, const DraftConfig(players: 6, seed: 7));
  });

  OnlineDraft newDraft(int seat, Set<int> humans) =>
      OnlineDraft(packsBySeat: packs, mySeat: seat, humanSeats: humans, seed: 42);

  /// Simula un draft con gli [humans] su telefoni diversi; i messaggi arrivano
  /// in ordine casuale e in ritardo. Restituisce i telefoni e tutte le scelte inviate.
  (Map<int, _Phone>, List<PickRecord>) simulate(Set<int> humans, int seed) {
    final random = Random(seed);
    final phones = {for (final s in humans) s: _Phone(newDraft(s, humans))};
    final sent = <PickRecord>[];
    var steps = 0;
    while (phones.values.any((p) => !p.draft.isFinished)) {
      expect(++steps, lessThan(100000), reason: 'il draft si e\' bloccato');
      final phone = phones.values.elementAt(random.nextInt(phones.length));
      // A volte il telefono riceve un messaggio, a volte sceglie.
      if (phone.inbox.isNotEmpty && random.nextBool()) {
        phone.draft.receive(phone.inbox.removeAt(random.nextInt(phone.inbox.length)));
        continue;
      }
      final pack = phone.draft.currentPack;
      if (pack == null) {
        if (phone.inbox.isNotEmpty) {
          phone.draft.receive(phone.inbox.removeAt(random.nextInt(phone.inbox.length)));
        }
        continue;
      }
      final index = random.nextInt(pack.cards.length);
      final record = phone.draft.recordOf(phone.draft.pick(index), index);
      sent.add(record);
      for (final other in phones.values) {
        if (other != phone) other.inbox.add(record);
      }
    }
    // Consegna quello che resta.
    for (final p in phones.values) {
      p.draft.receiveAll(p.inbox);
      p.inbox.clear();
    }
    return (phones, sent);
  }

  test('tutti i telefoni vedono lo stesso draft anche se le scelte arrivano in ordine diverso', () {
    for (var seed = 0; seed < 5; seed++) {
      final (phones, _) = simulate({0, 2, 3}, seed);
      final reference = phones[0]!.draft;
      expect(reference.isFinished, isTrue);
      for (final phone in phones.values) {
        expect(phone.draft.isFinished, isTrue);
        expect(phone.draft.rejected, isEmpty);
        for (var s = 0; s < 6; s++) {
          expect(_ids(phone.draft.engine.poolOf(s)), _ids(reference.engine.poolOf(s)),
              reason: 'seed $seed, posto $s');
        }
      }
      // 3 bustine da 14 carte giocabili circa: ognuno ha preso un terzo delle carte.
      final total = [for (var s = 0; s < 6; s++) reference.engine.poolOf(s).length]
          .fold<int>(0, (a, b) => a + b);
      final cards = packs.expand((p) => p).fold<int>(0, (a, p) => a + p.playableCards.length);
      expect(total, cards);
    }
  });

  test('chi rientra ricostruisce il draft dalle scelte salvate', () {
    final (phones, sent) = simulate({1, 4}, 3);
    final again = newDraft(4, {1, 4});
    again.receiveAll(sent.reversed);
    expect(again.isFinished, isTrue);
    expect(_ids(again.humanPool), _ids(phones[4]!.draft.humanPool));
    expect(again.humanPicks, phones[4]!.draft.humanPicks);
  });

  test('le scelte doppie si ignorano', () {
    final a = newDraft(0, {0, 1});
    final b = newDraft(1, {0, 1});
    final record = a.recordOf(a.pick(0), 0);
    expect(b.receive(record), isTrue);
    expect(b.receive(record), isFalse);
    expect(a.receive(record), isFalse);
  });

  test('si aspetta il vicino che deve ancora scegliere', () {
    final me = newDraft(1, {0, 1});
    // Giro 1 si passa a sinistra: il posto 1 riceve dal posto 0.
    me.pick(0);
    expect(me.currentPack, isNull);
    expect(me.waitingFor, 0);
    final friend = newDraft(0, {0, 1});
    final record = friend.recordOf(friend.pick(0), 0);
    expect(me.receive(record), isTrue);
    expect(me.currentPack, isNotNull);
    expect(me.currentPack!.id, 'r0-s0');
    expect(me.waitingFor, isNull);
  });

  test('bustine e scelte si convertono per Firestore e ritorno', () {
    final json = packsToJson(packs[0]);
    expect(json.values.whereType<List>().every((l) => l.every((e) => e is Map)), isTrue);
    final back = packsFromJson('fra', json);
    expect(back.length, packs[0].length);
    for (var r = 0; r < back.length; r++) {
      expect(_ids(back[r].cards), _ids(packs[0][r].cards));
      expect(_ids(back[r].playableCards), _ids(packs[0][r].playableCards));
    }
    const pick = PickRecord(seat: 2, packId: 'r1-s3', pickNumber: 4, index: 5, cardId: 'x');
    final p = PickRecord.fromJson(pick.toJson());
    expect([p.seat, p.packId, p.pickNumber, p.index, p.cardId, p.id],
        [2, 'r1-s3', 4, 5, 'x', 'r1-s3-p4']);
  });

  test('stanza e draft online salvato si leggono uguali', () {
    final room = Room.fromJson('ABCDE', const Room(
      code: 'ABCDE',
      hostUid: 'h',
      hostName: 'Marco',
      setCode: 'fra',
      totalSeats: 4,
      status: RoomStatus.drafting,
      seed: 9,
      seats: ['h', '', 'g', ''],
      seatNames: ['Marco', 'Bot 1', 'Luca', 'Bot 2'],
    ).toJson());
    expect(room.humanSeats, {0, 2});
    expect(room.seatOf('g'), 2);
    expect(room.status, RoomStatus.drafting);

    final saved = SavedDraft.fromJson(SavedDraft(
      id: 'online-ABCDE',
      setCode: 'fra',
      setName: 'Reality Fracture',
      createdAt: DateTime(2026),
      players: 4,
      seed: 9,
      roomCode: 'ABCDE',
    ).toJson());
    expect(saved.isOnline, isTrue);
    expect(saved.roomCode, 'ABCDE');
  });
}
