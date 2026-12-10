import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mtg_draft/core/online/online_models.dart';
import 'package:mtg_draft/core/tournament/tournament.dart';

List<String> names(int n) => [for (var i = 0; i < n; i++) 'p$i'];

/// Gioca il turno: vince sempre il giocatore con il nome "piu' piccolo".
void playRound(Tournament t, {bool close = false}) {
  for (final m in t.roundMatches(t.currentRound)) {
    if (m.done) continue;
    final aWins = m.a.compareTo(m.b) < 0;
    m.setResult(aWins ? 2 : (close ? 1 : 0), aWins ? (close ? 1 : 0) : 2);
  }
}

void main() {
  test('svizzera da 8: 3 turni, mai due volte lo stesso avversario', () {
    final random = Random(3);
    final t = Tournament.start(TournamentFormat.swiss, names(8), random);
    expect(t.totalRounds, 3);
    while (!t.isFinished) {
      expect(t.roundMatches(t.currentRound), hasLength(4));
      playRound(t);
      if (t.canPairNext) t.pairNextRound(random);
    }
    expect(t.currentRound, 3);
    final pairs = <String>{};
    for (final m in t.matches) {
      expect(pairs.add(([m.a, m.b]..sort()).join('-')), isTrue, reason: 'rivincita ${m.a} ${m.b}');
    }
    // p0 vince sempre: 3-0 e primo in classifica.
    final s = t.standings();
    expect(s.first.uid, 'p0');
    expect(s.first.record, '3-0');
    expect(t.champion, 'p0');
  });

  test('svizzera dispari: un riposo a turno, mai due volte alla stessa persona', () {
    final random = Random(1);
    final t = Tournament.start(TournamentFormat.swiss, names(5), random);
    while (!t.isFinished) {
      playRound(t);
      if (t.canPairNext) t.pairNextRound(random);
    }
    final byes = [for (final m in t.matches) if (m.isBye) m.a];
    expect(byes, hasLength(t.totalRounds));
    expect(byes.toSet(), hasLength(byes.length));
    // Il riposo vale una vittoria 2-0.
    final row = t.standings().firstWhere((s) => s.uid == byes.first);
    expect(row.matchWins, greaterThanOrEqualTo(1));
  });

  test('tutti contro tutti in 4: 3 turni e ognuno incontra tutti', () {
    final random = Random(2);
    final t = Tournament.start(TournamentFormat.roundRobin, names(4), random);
    expect(t.totalRounds, 3);
    while (!t.isFinished) {
      playRound(t, close: true);
      if (t.canPairNext) t.pairNextRound(random);
    }
    for (final p in names(4)) {
      final opp = {for (final m in t.matches) if (m.involves(p)) m.opponentOf(p)};
      expect(opp, names(4).toSet()..remove(p));
    }
    expect(t.standings().map((s) => s.points), [9, 6, 3, 0]);
  });

  test('tutti contro tutti in 3: ognuno riposa una volta', () {
    final random = Random(2);
    final t = Tournament.start(TournamentFormat.roundRobin, names(3), random);
    expect(t.totalRounds, 3);
    while (!t.isFinished) {
      playRound(t);
      if (t.canPairNext) t.pairNextRound(random);
    }
    expect({for (final m in t.matches) if (m.isBye) m.a}, names(3).toSet());
  });

  test('eliminazione diretta in 6: chi perde esce, resta un campione', () {
    final random = Random(5);
    final t = Tournament.start(TournamentFormat.singleElimination, names(6), random);
    var rounds = 0;
    while (!t.isFinished) {
      rounds++;
      playRound(t);
      if (t.canPairNext) t.pairNextRound(random);
    }
    expect(t.champion, 'p0');
    expect(rounds, lessThanOrEqualTo(3));
    expect(t.standings().first.uid, 'p0');
    expect(t.standings().where((s) => !s.eliminated), hasLength(1));
  });

  test('eliminazione diretta: con un pareggio non si va avanti', () {
    final random = Random(5);
    final t = Tournament.start(TournamentFormat.singleElimination, names(2), random);
    t.matches.single.setResult(1, 1);
    expect(t.roundComplete, isTrue);
    expect(t.isFinished, isFalse);
    expect(t.canPairNext, isFalse);
    t.matches.single.setResult(2, 1);
    expect(t.isFinished, isTrue);
  });

  test('spareggi: a pari punti conta chi ha incontrato avversari piu\' forti', () {
    final t = Tournament(format: TournamentFormat.swiss, players: ['a', 'b', 'c', 'd']);
    t.matches.addAll([
      TournamentMatch(round: 1, table: 1, a: 'a', b: 'b')..setResult(2, 0),
      TournamentMatch(round: 1, table: 2, a: 'c', b: 'd')..setResult(2, 1),
      TournamentMatch(round: 2, table: 1, a: 'a', b: 'c')..setResult(2, 1),
      TournamentMatch(round: 2, table: 2, a: 'b', b: 'd')..setResult(2, 0),
    ]);
    final s = t.standings();
    expect(s.first.uid, 'a');
    // b e c hanno 3 punti; c ha affrontato a (2-0) e d (0-2): OMW uguali, decide la % partite.
    expect(s[1].points, 3);
    expect(s.last.uid, 'd');
  });

  test('si salva e si rilegge uguale', () {
    final t = Tournament.start(TournamentFormat.swiss, names(5), Random(9));
    t.matches.first.setResult(2, 1);
    final back = Tournament.fromJson(t.toJson());
    expect(back.players, t.players);
    expect(back.matches.first.winsB, 1);
    expect(back.totalRounds, t.totalRounds);
    expect(back.format, TournamentFormat.swiss);
  });

  test('formato consigliato', () {
    expect(TournamentFormat.recommended(4), TournamentFormat.roundRobin);
    expect(TournamentFormat.recommended(8), TournamentFormat.swiss);
  });

  test('il risultato segnato da un giocatore entra nel suo incontro', () {
    final t = Tournament.start(TournamentFormat.swiss, names(4), Random(1));
    final m = t.roundMatches(1).first;
    final now = DateTime(2026);
    final players = [
      RoomPlayer(uid: m.b, name: 'B', joinedAt: now,
          report: ResultReport(round: 1, table: m.table, winsA: 1, winsB: 2)),
      // Chi non gioca a quel tavolo non puo' segnarlo.
      RoomPlayer(uid: 'estraneo', name: 'X', joinedAt: now,
          report: const ResultReport(round: 1, table: 2, winsA: 2, winsB: 0)),
    ];
    expect(ResultReport.applyAll(t, players), isTrue);
    expect(m.done, isTrue);
    expect(m.winner, m.b);
    expect(t.roundMatches(1)[1].done, isFalse);
    // Una seconda volta non cambia niente.
    expect(ResultReport.applyAll(t, players), isFalse);
  });

  test('chi abbandona perde 0-2 l\'incontro aperto e non viene piu\' abbinato', () {
    final random = Random(5);
    final t = Tournament.start(TournamentFormat.swiss, names(4), random);
    final m = t.matchOf('p2')!;
    expect(t.drop('p2'), isTrue);
    expect(t.drop('p2'), isFalse);
    expect(m.done, isTrue);
    expect(m.winner, m.opponentOf('p2'));
    playRound(t);
    t.pairNextRound(random);
    // In 3 rimasti: un riposo e un incontro, p2 non c'e'.
    expect(t.matchOf('p2'), isNull);
    expect(t.roundMatches(2), hasLength(2));
    // Resta in classifica e si salva.
    final copy = Tournament.fromJson(t.toJson());
    expect(copy.dropped, {'p2'});
    expect(copy.standings().map((s) => s.uid), contains('p2'));
  });

  test('il ritiro segnato dal giocatore arriva al torneo', () {
    final t = Tournament.start(TournamentFormat.roundRobin, names(3), Random(1));
    final players = [
      RoomPlayer(uid: 'p1', name: 'p1', joinedAt: DateTime(2026), dropped: true),
    ];
    expect(ResultReport.applyAll(t, players), isTrue);
    expect(t.dropped, {'p1'});
    expect(ResultReport.applyAll(t, players), isFalse);
    // Tutti contro tutti: gli incontri futuri di p1 finiscono subito.
    while (!t.isFinished) {
      playRound(t);
      if (t.canPairNext) t.pairNextRound(Random(1));
    }
    for (final m in t.matches.where((m) => m.involves('p1') && !m.isBye)) {
      expect(m.winner, m.opponentOf('p1'));
    }
  });

  test('se restano in meno di due il torneo finisce', () {
    final t = Tournament.start(TournamentFormat.swiss, names(2), Random(1));
    t.drop('p0');
    expect(t.isFinished, isTrue);
    expect(t.champion, 'p1');
  });
}
