import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mtg_draft/core/online/online_models.dart';
import 'package:mtg_draft/data/online/online_prefs.dart';
import 'package:mtg_draft/features/online/seating_table.dart';
import 'package:mtg_draft/features/profile/player_avatar.dart';
import 'package:mtg_draft/features/profile/profile_screen.dart';

void main() {
  testWidgets('il tavolo mostra giocatori, bot, posti liberi e chi e\' pronto', (tester) async {
    final room = Room(
      code: 'ABCDE',
      hostUid: 'marco',
      hostName: 'Marco',
      setCode: 'fra',
      totalSeats: 4,
      status: RoomStatus.lobby,
      settingsVersion: 1,
      lobbySeats: const ['marco', 'matteo', TableSeating.bot, ''],
    );
    final now = DateTime(2026, 12, 9);
    final players = {
      'marco': RoomPlayer(uid: 'marco', name: 'Marco', joinedAt: now, readyVersion: 1, lastSeen: now),
      'matteo': RoomPlayer(uid: 'matteo', name: 'Matteo', joinedAt: now, readyVersion: 0, lastSeen: now),
    };
    int? tapped;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SeatingTable(
          room: room,
          table: room.table,
          players: players,
          myUid: 'marco',
          now: now,
          onTapSeat: (s) => tapped = s,
        ),
      ),
    ));
    expect(find.text('Marco (tu)'), findsOneWidget);
    expect(find.text('Matteo'), findsOneWidget);
    expect(find.text('Bot'), findsOneWidget);
    expect(find.text('Posto libero'), findsOneWidget);
    expect(find.text('Pronto'), findsOneWidget);
    expect(find.text('Non pronto'), findsOneWidget);

    // Il mio posto e' in basso, Matteo (posto successivo) alla mia sinistra.
    final me = tester.getCenter(find.byKey(const Key('seat-0')));
    final left = tester.getCenter(find.byKey(const Key('seat-1')));
    expect(me.dy, greaterThan(left.dy));
    expect(left.dx, lessThan(me.dx));

    await tester.tap(find.text('Matteo'));
    expect(tapped, 1);
  });

  testWidgets('8 posti stanno su un telefono piccolo', (tester) async {
    tester.view.physicalSize = const Size(720, 1400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final room = Room(
      code: 'ABCDE', hostUid: 'p0', hostName: 'P0', setCode: 'fra', totalSeats: 8,
      status: RoomStatus.lobby,
      lobbySeats: [for (var i = 0; i < 8; i++) i.isEven ? 'p$i' : TableSeating.bot],
    );
    final now = DateTime(2026);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListView(children: [
          SeatingTable(
            room: room,
            table: room.table,
            players: {
              for (var i = 0; i < 8; i += 2)
                'p$i': RoomPlayer(uid: 'p$i', name: 'Giocatore con nome lungo $i', joinedAt: now),
            },
            myUid: 'p4',
            now: now,
          ),
        ]),
      ),
    ));
    expect(tester.takeException(), isNull);
    expect(find.text('Bot'), findsNWidgets(4));
  });

  testWidgets('senza foto l\'avatar mostra le iniziali', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: PlayerAvatar(name: 'Marco Rossi')));
    expect(find.text('MR'), findsOneWidget);
  });

  testWidgets('il profilo si salva sul telefono', (tester) async {
    final dir = Directory.systemTemp.createTempSync('profile');
    addTearDown(() => dir.deleteSync(recursive: true));
    OnlinePrefs.instance = OnlinePrefs(File('${dir.path}/online.json'));
    await tester.pumpWidget(const MaterialApp(home: ProfileScreen(firstTime: true)));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Salva profilo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salva profilo'));
    await tester.pump();
    expect(find.textContaining('Scrivi il tuo soprannome'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('nickname')), 'Elminster');
    await tester.enterText(find.byKey(const Key('fullName')), 'Marco');
    await tester.ensureVisible(find.text('Salva profilo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salva profilo'));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
    final saved = await tester.runAsync(() => OnlinePrefs.instance!.loadProfile());
    expect(saved!.nickname, 'Elminster');
    expect(saved.fullName, 'Marco');
    OnlinePrefs.instance = null;
  });
}
