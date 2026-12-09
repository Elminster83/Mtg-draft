import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mtg_draft/core/draft/draft_rules.dart';
import 'package:mtg_draft/core/online/online_models.dart';
import 'package:mtg_draft/core/profile/user_profile.dart';

void main() {
  const bot = TableSeating.bot;

  group('TableSeating', () {
    test('chi entra si siede nel primo posto libero, in ordine di arrivo', () {
      final seats = TableSeating.sync(const ['host', '', '', ''], 4, ['host', 'matteo', 'luca']);
      expect(seats, ['host', 'matteo', 'luca', '']);
      expect(TableSeating.isComplete(seats), isFalse);
      expect(TableSeating.freeSeats(seats), 1);
    });

    test('chi esce lascia il posto libero, gli altri restano dove sono', () {
      final seats = TableSeating.sync(const ['host', 'matteo', 'luca', bot], 4, ['host', 'luca']);
      expect(seats, ['host', '', 'luca', bot]);
    });

    test('un amico che arriva prende il posto di un bot se non ci sono posti liberi', () {
      final seats = TableSeating.sync(const ['host', bot, bot], 3, ['host', 'anna']);
      expect(seats, ['host', 'anna', bot]);
    });

    test('a tavolo pieno chi arriva aspetta senza posto', () {
      final seats = TableSeating.sync(const ['host', 'a'], 2, ['host', 'a', 'b']);
      expect(seats, ['host', 'a']);
      expect(TableSeating.waiting(seats, ['host', 'a', 'b']), ['b']);
    });

    test('meno posti: si tolgono prima i posti liberi e i bot', () {
      expect(TableSeating.resize(const ['host', '', 'a', bot, ''], 3), ['host', 'a', bot]);
      expect(TableSeating.resize(const ['host', 'a', bot], 2), ['host', 'a']);
      expect(TableSeating.resize(const ['host'], 3), ['host', '', '']);
    });

    test('scambio, bot nei posti liberi e posti a caso', () {
      expect(TableSeating.swap(const ['a', 'b', 'c'], 0, 2), ['c', 'b', 'a']);
      final full = TableSeating.fillWithBots(const ['a', '', 'b', '']);
      expect(full, ['a', bot, 'b', bot]);
      expect(TableSeating.isComplete(full), isTrue);
      final shuffled = TableSeating.shuffle(const ['a', 'b', 'c', 'd'], Random(1));
      expect(shuffled.toSet(), {'a', 'b', 'c', 'd'});
    });

    test('vicini: la bustina 1 va a sinistra come nel motore del draft', () {
      expect(TableSeating.leftOf(0, 4), DraftRules.nextSeat(0, 4, PassDirection.left));
      expect(TableSeating.rightOf(0, 4), DraftRules.nextSeat(0, 4, PassDirection.right));
      expect(TableSeating.leftOf(3, 4), 0);
      expect(TableSeating.rightOf(0, 4), 3);
    });
  });

  group('Room', () {
    test('stanza senza espansione e con i posti della sala d\'attesa', () {
      final room = Room(
        code: 'ABCDE',
        hostUid: 'host',
        hostName: 'Marco',
        setCode: '',
        totalSeats: 4,
        status: RoomStatus.lobby,
        settingsVersion: 2,
        lobbySeats: const ['host', bot],
      );
      final back = Room.fromJson('ABCDE', room.toJson());
      expect(back.hasSet, isFalse);
      expect(back.settingsVersion, 2);
      expect(back.table, ['host', bot, '', '']);
    });

    test('pronto vale solo per le impostazioni attuali', () {
      const room = Room(
          code: 'X', hostUid: 'h', hostName: 'h', setCode: 'fra', totalSeats: 2,
          status: RoomStatus.lobby, settingsVersion: 3);
      final ready = RoomPlayer(uid: 'a', name: 'A', joinedAt: DateTime(2026), readyVersion: 3);
      final old = RoomPlayer(uid: 'b', name: 'B', joinedAt: DateTime(2026), readyVersion: 2);
      expect(ready.isReady(room), isTrue);
      expect(old.isReady(room), isFalse);
    });

    test('collegato se ha dato segni di vita da poco', () {
      final now = DateTime(2026, 12, 9, 20);
      final p = RoomPlayer(uid: 'a', name: 'A', joinedAt: now, lastSeen: now.subtract(const Duration(seconds: 30)));
      final gone = RoomPlayer(uid: 'b', name: 'B', joinedAt: now, lastSeen: now.subtract(const Duration(minutes: 5)));
      expect(p.isOnline(now), isTrue);
      expect(gone.isOnline(now), isFalse);
    });
  });

  test('profilo: legge anche il file delle versioni vecchie (solo nome)', () {
    final old = UserProfile.fromJson({'name': 'Marco'});
    expect(old.nickname, 'Marco');
    expect(old.isComplete, isTrue);
    const p = UserProfile(nickname: 'Elminster', fullName: 'Marco B.', avatar: 'abc');
    final back = UserProfile.fromJson(p.toJson());
    expect(back.fullName, 'Marco B.');
    expect(back.avatar, 'abc');
    expect(const UserProfile().isComplete, isFalse);
  });
}
