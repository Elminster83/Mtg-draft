import 'dart:math';

/// Come si abbinano i giocatori.
enum TournamentFormat {
  /// Svizzera, come nei negozi: al primo turno a caso, poi contro chi ha gli
  /// stessi punti, mai due volte lo stesso avversario.
  swiss('Svizzera', 'Come nei negozi: si gioca contro chi ha gli stessi punti. Nessuno viene eliminato.'),

  /// Tutti contro tutti.
  roundRobin('Tutti contro tutti', 'Ognuno gioca una volta contro ogni altro giocatore.'),

  /// Eliminazione diretta: chi perde esce.
  singleElimination('Eliminazione diretta', 'Chi perde esce; i vincenti si affrontano fino alla finale.');

  const TournamentFormat(this.label, this.description);

  final String label;
  final String description;

  static TournamentFormat byName(String? name) =>
      values.where((f) => f.name == name).firstOrNull ?? swiss;

  /// Consiglio: con 4 giocatori o meno tutti contro tutti, altrimenti svizzera.
  static TournamentFormat recommended(int players) => players <= 4 ? roundRobin : swiss;
}

/// Un incontro al meglio delle 3. [b] vuoto vuol dire che [a] riposa (bye):
/// vale una vittoria 2-0.
class TournamentMatch {
  TournamentMatch({
    required this.round,
    required this.table,
    required this.a,
    required this.b,
    this.winsA = 0,
    this.winsB = 0,
    this.draws = 0,
    this.done = false,
  });

  final int round;
  final int table;
  final String a;
  final String b;
  int winsA;
  int winsB;

  /// Partite finite in parita' (rare).
  int draws;
  bool done;

  bool get isBye => b.isEmpty;
  bool involves(String uid) => a == uid || b == uid;
  String opponentOf(String uid) => a == uid ? b : a;

  /// Il vincitore, '' se pareggio o non ancora giocato.
  String get winner {
    if (isBye) return a;
    if (!done || winsA == winsB) return '';
    return winsA > winsB ? a : b;
  }

  bool get isDraw => done && !isBye && winsA == winsB;

  int winsOf(String uid) => isBye ? 2 : (a == uid ? winsA : winsB);
  int lossesOf(String uid) => isBye ? 0 : (a == uid ? winsB : winsA);

  void setResult(int winsA, int winsB, {int draws = 0}) {
    this.winsA = winsA;
    this.winsB = winsB;
    this.draws = draws;
    done = true;
  }

  Map<String, dynamic> toJson() => {
        'round': round,
        'table': table,
        'a': a,
        'b': b,
        'winsA': winsA,
        'winsB': winsB,
        'draws': draws,
        'done': done,
      };

  factory TournamentMatch.fromJson(Map<String, dynamic> json) => TournamentMatch(
        round: (json['round'] as num).toInt(),
        table: (json['table'] as num).toInt(),
        a: json['a'] as String,
        b: json['b'] as String? ?? '',
        winsA: (json['winsA'] as num?)?.toInt() ?? 0,
        winsB: (json['winsB'] as num?)?.toInt() ?? 0,
        draws: (json['draws'] as num?)?.toInt() ?? 0,
        done: json['done'] as bool? ?? false,
      );
}

/// Una riga della classifica.
class Standing {
  Standing(this.uid);

  final String uid;
  int points = 0;
  int matchWins = 0;
  int matchLosses = 0;
  int matchDraws = 0;
  int gameWins = 0;
  int gameLosses = 0;
  int gameDraws = 0;
  int matchesPlayed = 0;

  /// Spareggi (regole dei tornei Wizards): percentuale vittorie degli
  /// avversari, percentuale partite vinte, partite vinte dagli avversari.
  double opponentMatchWin = 0;
  double gameWin = 0;
  double opponentGameWin = 0;
  bool eliminated = false;

  double get matchWin =>
      matchesPlayed == 0 ? 0 : max(1 / 3, points / (3 * matchesPlayed));

  String get record => matchDraws > 0 ? '$matchWins-$matchLosses-$matchDraws' : '$matchWins-$matchLosses';
}

/// Torneo tra i giocatori della stanza. Logica pura, senza Firebase.
class Tournament {
  Tournament({
    required this.format,
    required List<String> players,
    List<TournamentMatch>? matches,
    int? totalRounds,
    Iterable<String> dropped = const [],
    this.id = '',
  })  : players = List.unmodifiable(players),
        dropped = {...dropped},
        matches = matches ?? [],
        totalRounds = totalRounds ?? roundsFor(format, players.length);

  /// Crea il torneo: l'ordine dei giocatori si mescola e si abbina il primo turno.
  factory Tournament.start(TournamentFormat format, List<String> players, Random random) {
    final t = Tournament(
      format: format,
      players: List.of(players)..shuffle(random),
      id: List.generate(6, (_) => 'abcdefghijkmnpqrstuvwxyz23456789'[random.nextInt(32)]).join(),
    );
    t.pairNextRound(random);
    return t;
  }

  final TournamentFormat format;

  /// Distingue un torneo da quello ricominciato: le partite sul tavolo
  /// dell'app sono legate al torneo. '' per i tornei delle versioni vecchie.
  final String id;

  /// In ordine di sorteggio.
  final List<String> players;
  final List<TournamentMatch> matches;
  final int totalRounds;

  /// Chi ha abbandonato: non viene piu' abbinato e perde 0-2 gli incontri
  /// ancora aperti. Resta in classifica.
  final Set<String> dropped;

  /// Giocatori ancora in gara.
  List<String> get active => [for (final p in players) if (!dropped.contains(p)) p];

  /// [uid] abbandona il torneo. Restituisce true se e' cambiato qualcosa.
  bool drop(String uid) {
    if (!players.contains(uid) || !dropped.add(uid)) return false;
    _resolveDropped();
    return true;
  }

  /// Gli incontri aperti di chi ha abbandonato finiscono 2-0 per l'altro.
  void _resolveDropped() {
    for (final m in matches) {
      if (m.done || m.isBye) continue;
      final outA = dropped.contains(m.a);
      final outB = dropped.contains(m.b);
      if (outA && outB) {
        m.setResult(0, 0);
      } else if (outA) {
        m.setResult(0, 2);
      } else if (outB) {
        m.setResult(2, 0);
      }
    }
  }

  static int roundsFor(TournamentFormat format, int players) {
    if (players < 2) return 0;
    final log2 = (log(players) / ln2).ceil();
    return switch (format) {
      TournamentFormat.swiss => max(1, log2),
      TournamentFormat.roundRobin => players.isEven ? players - 1 : players,
      TournamentFormat.singleElimination => max(1, log2),
    };
  }

  int get currentRound => matches.isEmpty ? 0 : matches.map((m) => m.round).reduce(max);

  List<TournamentMatch> roundMatches(int round) =>
      [for (final m in matches) if (m.round == round) m]..sort((x, y) => x.table.compareTo(y.table));

  bool get roundComplete => matches.isNotEmpty && roundMatches(currentRound).every((m) => m.done);

  /// Vincitori ancora in gara (eliminazione diretta).
  List<String> get alive {
    if (format != TournamentFormat.singleElimination || matches.isEmpty) return players;
    return [for (final m in roundMatches(currentRound)) if (m.winner.isNotEmpty) m.winner];
  }

  bool get isFinished {
    if (!roundComplete) return false;
    // Sono rimasti in meno di due: non si gioca piu'.
    if (active.length < 2) return true;
    if (format == TournamentFormat.singleElimination) {
      return roundMatches(currentRound).every((m) => m.winner.isNotEmpty) && alive.length <= 1;
    }
    return currentRound >= totalRounds;
  }

  /// Si puo' abbinare il turno successivo? Nell'eliminazione diretta serve
  /// un vincitore in ogni incontro.
  bool get canPairNext {
    if (!roundComplete || isFinished) return false;
    if (format == TournamentFormat.singleElimination) {
      return roundMatches(currentRound).every((m) => m.winner.isNotEmpty);
    }
    return true;
  }

  TournamentMatch? matchOf(String uid, [int? round]) =>
      roundMatches(round ?? currentRound).where((m) => m.involves(uid)).firstOrNull;

  /// Abbina il turno successivo.
  void pairNextRound(Random random) {
    final round = currentRound + 1;
    final pairs = switch (format) {
      TournamentFormat.swiss => _swissPairs(random),
      TournamentFormat.roundRobin => _roundRobinPairs(round - 1),
      TournamentFormat.singleElimination => _eliminationPairs(),
    };
    var table = 1;
    for (final (a, b) in pairs) {
      final m = TournamentMatch(round: round, table: table++, a: a, b: b);
      if (m.isBye) m.setResult(2, 0);
      matches.add(m);
    }
    _resolveDropped();
  }

  bool _played(String a, String b) => matches.any((m) => m.involves(a) && m.involves(b));
  bool _hadBye(String uid) => matches.any((m) => m.isBye && m.a == uid);

  List<(String, String)> _swissPairs(Random random) {
    final table = standings();
    final order = {for (var i = 0; i < table.length; i++) table[i].uid: i};
    // Stessi punti: ordine casuale tra loro.
    final noise = {for (final p in players) p: random.nextDouble()};
    final sorted = List.of(active)
      ..sort((x, y) {
        final px = table[order[x]!].points;
        final py = table[order[y]!].points;
        if (px != py) return py.compareTo(px);
        return noise[x]!.compareTo(noise[y]!);
      });
    final pairs = <(String, String)>[];
    if (sorted.length.isOdd) {
      // Riposa il piu' basso in classifica che non ha ancora riposato.
      final bye = sorted.reversed.firstWhere((p) => !_hadBye(p), orElse: () => sorted.last);
      sorted.remove(bye);
      pairs.add((bye, ''));
    }
    final result = _pairAvoidingRematches(sorted, strict: true) ?? _pairAvoidingRematches(sorted, strict: false)!;
    return [...result, ...pairs];
  }

  List<(String, String)>? _pairAvoidingRematches(List<String> list, {required bool strict}) {
    if (list.isEmpty) return [];
    final first = list.first;
    for (var i = 1; i < list.length; i++) {
      if (strict && _played(first, list[i])) continue;
      final rest = [...list.sublist(1, i), ...list.sublist(i + 1)];
      final sub = _pairAvoidingRematches(rest, strict: strict);
      if (sub != null) return [(first, list[i]), ...sub];
    }
    return null;
  }

  /// Metodo del cerchio: il primo resta fermo, gli altri ruotano.
  List<(String, String)> _roundRobinPairs(int r) {
    final list = [...players, if (players.length.isOdd) ''];
    final m = list.length;
    final rest = list.sublist(1);
    final shift = r % rest.length;
    final rotated = [list.first, ...rest.sublist(rest.length - shift), ...rest.sublist(0, rest.length - shift)];
    final pairs = <(String, String)>[];
    for (var i = 0; i < m ~/ 2; i++) {
      final a = rotated[i];
      final b = rotated[m - 1 - i];
      if (a.isEmpty) {
        pairs.add((b, ''));
      } else {
        pairs.add((a, b));
      }
    }
    // I riposi in fondo.
    pairs.sort((x, y) => (x.$2.isEmpty ? 1 : 0).compareTo(y.$2.isEmpty ? 1 : 0));
    return pairs;
  }

  List<(String, String)> _eliminationPairs() {
    final list = [for (final p in alive) if (!dropped.contains(p)) p];
    final pairs = <(String, String)>[];
    if (list.length.isOdd) {
      // Riposa chi non ha ancora riposato, partendo dal primo.
      final bye = list.firstWhere((p) => !_hadBye(p), orElse: () => list.first);
      list.remove(bye);
      pairs.add((bye, ''));
    }
    for (var i = 0; i + 1 < list.length; i += 2) {
      pairs.add((list[i], list[i + 1]));
    }
    return [...pairs.where((p) => p.$2.isNotEmpty), ...pairs.where((p) => p.$2.isEmpty)];
  }

  /// Classifica con gli spareggi ufficiali.
  List<Standing> standings() {
    final rows = {for (final p in players) p: Standing(p)};
    final opponents = {for (final p in players) p: <String>[]};
    for (final m in matches.where((m) => m.done)) {
      for (final uid in [m.a, if (!m.isBye) m.b]) {
        final s = rows[uid];
        if (s == null) continue;
        s.matchesPlayed++;
        if (m.isDraw) {
          s.matchDraws++;
          s.points += 1;
        } else if (m.winner == uid) {
          s.matchWins++;
          s.points += 3;
        } else {
          s.matchLosses++;
          if (format == TournamentFormat.singleElimination) s.eliminated = true;
        }
        s.gameWins += m.winsOf(uid);
        s.gameLosses += m.lossesOf(uid);
        s.gameDraws += m.isBye ? 0 : m.draws;
        if (!m.isBye) opponents[uid]!.add(m.opponentOf(uid));
      }
    }
    for (final s in rows.values) {
      final games = s.gameWins + s.gameLosses + s.gameDraws;
      s.gameWin = games == 0 ? 0 : max(1 / 3, (3 * s.gameWins + s.gameDraws) / (3 * games));
    }
    for (final s in rows.values) {
      final opp = [for (final o in opponents[s.uid]!) if (rows[o] != null) rows[o]!];
      s.opponentMatchWin = opp.isEmpty ? 0 : opp.map((o) => o.matchWin).reduce((a, b) => a + b) / opp.length;
      s.opponentGameWin = opp.isEmpty ? 0 : opp.map((o) => o.gameWin).reduce((a, b) => a + b) / opp.length;
    }
    final list = rows.values.toList();
    int cmp(double a, double b) => (b - a).abs() < 1e-9 ? 0 : b.compareTo(a);
    list.sort((x, y) {
      if (format == TournamentFormat.singleElimination && x.eliminated != y.eliminated) {
        return x.eliminated ? 1 : -1;
      }
      if (x.points != y.points) return y.points.compareTo(x.points);
      final c1 = cmp(x.opponentMatchWin, y.opponentMatchWin);
      if (c1 != 0) return c1;
      final c2 = cmp(x.gameWin, y.gameWin);
      if (c2 != 0) return c2;
      return cmp(x.opponentGameWin, y.opponentGameWin);
    });
    return list;
  }

  /// Il vincitore del torneo, '' se non e' finito.
  String get champion {
    if (!isFinished) return '';
    if (format == TournamentFormat.singleElimination) return alive.firstOrNull ?? '';
    return standings().first.uid;
  }

  Map<String, dynamic> toJson() => {
        'format': format.name,
        if (id.isNotEmpty) 'id': id,
        'players': players,
        'totalRounds': totalRounds,
        'matches': [for (final m in matches) m.toJson()],
        if (dropped.isNotEmpty) 'dropped': dropped.toList(),
      };

  factory Tournament.fromJson(Map<String, dynamic> json) => Tournament(
        format: TournamentFormat.byName(json['format'] as String?),
        players: List<String>.from(json['players'] as List? ?? const []),
        totalRounds: (json['totalRounds'] as num?)?.toInt(),
        dropped: List<String>.from(json['dropped'] as List? ?? const []),
        id: json['id'] as String? ?? '',
        matches: [
          for (final m in (json['matches'] as List? ?? const []))
            TournamentMatch.fromJson(Map<String, dynamic>.from(m as Map)),
        ],
      );
}
