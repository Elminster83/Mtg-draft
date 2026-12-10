import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../core/models/mtg_card.dart';
import '../../core/online/online_models.dart';
import '../../core/tournament/tournament.dart';
import '../../data/online/room_service.dart';
import '../game/game_table_screen.dart';
import '../online/room_exit.dart';
import '../profile/player_avatar.dart';

/// Il torneo della stanza dopo il draft: chi ha convalidato il mazzo,
/// sorteggio degli abbinamenti, risultati al meglio delle 3 e classifica.
///
/// Solo l'amministratore scrive il torneo: i risultati segnati dagli altri
/// arrivano dal loro profilo nella stanza e la sua app li registra.
class TournamentScreen extends StatefulWidget {
  const TournamentScreen({super.key, required this.code, this.deck});

  final String code;

  /// Il mazzo convalidato, per giocare sul tavolo dell'app.
  final List<MtgCard> Function()? deck;

  @override
  State<TournamentScreen> createState() => _TournamentScreenState();
}

class _TournamentScreenState extends State<TournamentScreen> {
  RoomService get service => RoomService.instance!;

  String? _uid;
  Room? _room;
  List<RoomPlayer> _players = const [];
  TournamentFormat? _format;
  bool _busy = false;
  String? _error;
  StreamSubscription<Room?>? _roomSub;
  StreamSubscription<List<RoomPlayer>>? _playersSub;

  @override
  void initState() {
    super.initState();
    service.signIn().then((uid) {
      if (mounted) setState(() => _uid = uid);
      _applyReports();
    });
    _roomSub = service.watchRoom(widget.code).listen((room) {
      if (!mounted) return;
      setState(() => _room = room);
      _applyReports();
      _resumeGame();
    }, onError: _onError);
    _playersSub = service.watchPlayers(widget.code).listen((p) {
      if (!mounted) return;
      setState(() => _players = p);
      _applyReports();
    }, onError: _onError);
  }

  @override
  void dispose() {
    _roomSub?.cancel();
    _playersSub?.cancel();
    super.dispose();
  }

  void _onError(Object e) {
    if (mounted) setState(() => _error = 'Connessione persa: $e');
  }

  bool get _isHost => _room != null && _uid != null && _room!.hostUid == _uid;

  Map<String, RoomPlayer> get _byUid => {for (final p in _players) p.uid: p};

  /// Giocatori veri del draft (i bot non giocano le partite), senza chi ha
  /// abbandonato prima del torneo.
  List<String> get _humans => [
        for (final s in _room?.seats ?? const <String>[])
          if (s.isNotEmpty && !(_byUid[s]?.dropped ?? false)) s,
      ];

  /// Abbandono esplicito: e' l'unico modo per uscire dal torneo.
  Future<void> _abandon() async {
    if (!await RoomExit.abandon(context, widget.code) || !mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  String _name(String uid) {
    if (uid.isEmpty) return 'Riposo';
    final p = _byUid[uid];
    if (p != null) return p.name;
    final room = _room;
    final i = room?.seats.indexOf(uid) ?? -1;
    return room != null && i >= 0 && i < room.seatNames.length ? room.seatNames[i] : '?';
  }

  Widget _avatar(String uid, {double size = 36}) =>
      PlayerAvatar(name: _name(uid), avatar: _byUid[uid]?.avatar ?? '', size: size);

  /// L'amministratore registra i risultati segnati dagli altri.
  bool _applying = false;
  Future<void> _applyReports() async {
    final room = _room;
    final t = room?.tournament;
    if (!_isHost || t == null || _applying) return;
    final copy = Tournament.fromJson(t.toJson());
    if (!ResultReport.applyAll(copy, _players)) return;
    _applying = true;
    try {
      await service.saveTournament(widget.code, copy);
    } catch (e) {
      _onError(e);
    } finally {
      _applying = false;
    }
  }

  /// Se si stava giocando una partita (riavvio, uscita per errore) si torna
  /// dritti al tavolo. Una volta sola.
  bool _resumeChecked = false;
  Future<void> _resumeGame() async {
    final t = _room?.tournament;
    final uid = _uid ?? await service.signIn();
    if (_resumeChecked || t == null || !mounted) return;
    _resumeChecked = true;
    final m = t.matchOf(uid);
    if (m == null || m.done || m.isBye) return;
    try {
      final board = await service.loadBoard(widget.code, RoomService.matchId(t.id, m.round, m.table));
      if (board != null && mounted && ModalRoute.of(context)?.isCurrent == true) _openGame(t, m);
    } catch (_) {
      // Senza rete si resta sul torneo.
    }
  }

  void _openGame(Tournament t, TournamentMatch m) {
    final uid = _uid;
    if (uid == null) return;
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => GameTableScreen(
        code: widget.code,
        tournamentId: t.id,
        match: m,
        me: uid,
        names: {m.a: _name(m.a), m.b: _name(m.b)},
        deck: widget.deck?.call(),
      ),
    ));
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on RoomException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Qualcosa e\' andato storto: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _start(TournamentFormat format) => _run(() async {
        final t = Tournament.start(format, _humans, Random());
        await service.saveTournament(widget.code, t);
      });

  void _nextRound(Tournament t) => _run(() async {
        final copy = Tournament.fromJson(t.toJson())..pairNextRound(Random());
        await service.saveTournament(widget.code, copy);
      });

  Future<void> _restart() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Ricominciare il torneo?'),
        content: const Text('Abbinamenti e risultati si cancellano. I mazzi restano convalidati.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('No')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Ricomincia')),
        ],
      ),
    );
    if (ok == true) _run(() => service.saveTournament(widget.code, null));
  }

  Future<void> _enterResult(Tournament t, TournamentMatch m) async {
    final a = _name(m.a);
    final b = _name(m.b);
    final options = <(String, int, int)>[
      ('$a vince 2-0', 2, 0),
      ('$a vince 2-1', 2, 1),
      ('$b vince 2-1', 1, 2),
      ('$b vince 2-0', 0, 2),
      if (t.format != TournamentFormat.singleElimination) ('Pareggio 1-1', 1, 1),
    ];
    final choice = await showModalBottomSheet<(String, int, int)>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: Text('Tavolo ${m.table}: $a contro $b'), subtitle: const Text('Al meglio delle 3')),
            for (final o in options)
              ListTile(
                leading: const Icon(Icons.flag),
                title: Text(o.$1),
                onTap: () => Navigator.pop(context, o),
              ),
          ],
        ),
      ),
    );
    if (choice == null) return;
    if (_isHost) {
      final copy = Tournament.fromJson(t.toJson());
      copy.roundMatches(m.round).firstWhere((x) => x.table == m.table).setResult(choice.$2, choice.$3);
      _run(() => service.saveTournament(widget.code, copy));
    } else {
      _run(() => service.reportResult(
            widget.code,
            ResultReport(round: m.round, table: m.table, winsA: choice.$2, winsB: choice.$3),
          ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final room = _room;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Torneo'),
        actions: [
          if (_isHost && room?.tournament != null)
            IconButton(tooltip: 'Ricomincia il torneo', onPressed: _restart, icon: const Icon(Icons.restart_alt)),
          PopupMenuButton<String>(
            key: const Key('tournament-menu'),
            onSelected: (v) {
              if (v == 'abandon') _abandon();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'abandon',
                child: ListTile(leading: Icon(Icons.logout), title: Text('Abbandona il torneo')),
              ),
            ],
          ),
        ],
      ),
      body: room == null
          ? Center(child: _error == null ? const CircularProgressIndicator() : Text(_error!))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                if (_busy) const LinearProgressIndicator(),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  ),
                if (room.tournament == null) ..._setup(context, room) else ..._running(context, room.tournament!),
              ],
            ),
    );
  }

  List<Widget> _setup(BuildContext context, Room room) {
    final theme = Theme.of(context);
    final humans = _humans;
    final players = _byUid;
    final waiting = [for (final h in humans) if (!(players[h]?.deckReady ?? false)) h];
    final format = _format ?? TournamentFormat.recommended(humans.length);
    final enough = humans.length >= 2;
    return [
      Text('Mazzi', style: theme.textTheme.titleMedium),
      const SizedBox(height: 4),
      for (final h in humans)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: _avatar(h),
          title: Text(h == _uid ? '${_name(h)} (tu)' : _name(h)),
          subtitle: Text((players[h]?.deckReady ?? false)
              ? 'Mazzo convalidato (${players[h]!.deckSize} carte)'
              : 'Sta ancora costruendo il mazzo'),
          trailing: Icon(
            (players[h]?.deckReady ?? false) ? Icons.verified : Icons.hourglass_top,
            color: (players[h]?.deckReady ?? false) ? Colors.greenAccent : Colors.white54,
          ),
        ),
      if (room.seats.length > humans.length)
        Text('I bot non giocano le partite: il torneo e\' solo tra i giocatori veri.',
            style: theme.textTheme.bodySmall),
      const SizedBox(height: 16),
      if (!enough)
        const Card(
          child: Padding(
            padding: EdgeInsets.all(12),
            child: Text('Per il torneo servono almeno 2 giocatori veri. '
                'Questa stanza aveva un solo giocatore, gli altri erano bot.'),
          ),
        )
      else if (_isHost) ...[
        Text('Formato del torneo', style: theme.textTheme.titleMedium),
        RadioGroup<TournamentFormat>(
          groupValue: format,
          onChanged: (f) => setState(() => _format = f),
          child: Column(
            children: [
              for (final f in TournamentFormat.values)
                RadioListTile<TournamentFormat>(
                  contentPadding: EdgeInsets.zero,
                  value: f,
                  title: Text(f == TournamentFormat.recommended(humans.length) ? '${f.label} (consigliato)' : f.label),
                  subtitle: Text('${f.description} '
                      '${Tournament.roundsFor(f, humans.length)} turni, partite al meglio delle 3.'),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (waiting.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('Aspettiamo il mazzo di: ${waiting.map(_name).join(', ')}.', textAlign: TextAlign.center),
          ),
        FilledButton.icon(
          onPressed: _busy || waiting.isNotEmpty ? null : () => _start(format),
          icon: const Icon(Icons.casino),
          label: const Text('Sorteggia gli abbinamenti e inizia'),
        ),
      ] else
        Text(
          waiting.isNotEmpty
              ? 'Aspettiamo il mazzo di: ${waiting.map(_name).join(', ')}.'
              : 'Tutti i mazzi sono pronti: l\'amministratore sta per sorteggiare gli abbinamenti.',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleSmall,
        ),
    ];
  }

  List<Widget> _running(BuildContext context, Tournament t) {
    final theme = Theme.of(context);
    final round = t.currentRound;
    final mine = _uid == null ? null : t.matchOf(_uid!);
    final standings = t.standings();
    return [
      Text(
        t.format == TournamentFormat.singleElimination
            ? '${t.format.label} · turno $round'
            : '${t.format.label} · turno $round di ${t.totalRounds}',
        style: theme.textTheme.titleMedium,
      ),
      const SizedBox(height: 8),
      if (t.isFinished)
        Card(
          color: Colors.amber.shade900,
          child: ListTile(
            leading: const Icon(Icons.emoji_events, color: Colors.amber, size: 36),
            title: Text('Vince ${_name(t.champion)}!', style: theme.textTheme.titleLarge),
            subtitle: const Text('Torneo finito'),
          ),
        ),
      if (mine != null && !t.isFinished) _myMatch(theme, t, mine),
      const SizedBox(height: 12),
      Text('Abbinamenti del turno $round', style: theme.textTheme.titleSmall),
      for (final m in t.roundMatches(round)) _matchTile(t, m),
      if (_isHost && t.canPairNext) ...[
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: _busy ? null : () => _nextRound(t),
          icon: const Icon(Icons.skip_next),
          label: Text('Sorteggia il turno ${round + 1}'),
        ),
      ] else if (!t.isFinished && t.roundComplete && t.format == TournamentFormat.singleElimination)
        const Text('Nell\'eliminazione diretta serve un vincitore: correggi i pareggi.'),
      const SizedBox(height: 16),
      Text('Classifica', style: theme.textTheme.titleSmall),
      _standingsTable(theme, standings),
      const SizedBox(height: 4),
      Text('Punti: vittoria 3, pareggio 1. A pari punti contano la percentuale di vittorie degli avversari '
          '(Avv.) e poi le partite vinte.', style: theme.textTheme.bodySmall),
      for (var r = round - 1; r >= 1; r--)
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text('Turno $r'),
          children: [for (final m in t.roundMatches(r)) _matchTile(t, m)],
        ),
    ];
  }

  Widget _myMatch(ThemeData theme, Tournament t, TournamentMatch m) {
    final opponent = m.opponentOf(_uid!);
    final report = _byUid[_uid]?.report;
    final reported = report != null && report.round == m.round && report.table == m.table;
    return Card(
      color: theme.colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('La tua partita', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            if (m.isBye)
              const Text('In questo turno riposi: vale come vittoria 2-0.')
            else ...[
              Row(children: [
                _avatar(_uid!, size: 48),
                const Expanded(child: Center(child: Text('contro', style: TextStyle(fontSize: 16)))),
                _avatar(opponent, size: 48),
              ]),
              const SizedBox(height: 4),
              Row(children: [
                Expanded(child: Text(_name(_uid!), style: const TextStyle(fontWeight: FontWeight.bold))),
                Text(_name(opponent), style: const TextStyle(fontWeight: FontWeight.bold)),
              ]),
              const SizedBox(height: 8),
              Text('Tavolo ${m.table} · al meglio delle 3. Giocate sul tavolo dell\'app, ognuno dal suo '
                  'telefono, oppure con le carte vere e segnate qui il risultato.'),
              const SizedBox(height: 8),
              if (!m.done)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: FilledButton.icon(
                    key: const Key('open-game'),
                    style: FilledButton.styleFrom(backgroundColor: Colors.green.shade700),
                    onPressed: () => _openGame(t, m),
                    icon: const Icon(Icons.style),
                    label: const Text('Gioca sul tavolo dell\'app'),
                  ),
                ),
              if (m.done)
                Text('Risultato: ${_score(m)}', style: theme.textTheme.titleMedium)
              else ...[
                if (reported && !_isHost)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 4),
                    child: Text('Risultato inviato: l\'amministratore lo registra appena ha l\'app aperta.'),
                  ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _enterResult(t, m),
                  icon: const Icon(Icons.edit_note),
                  label: const Text('Segna il risultato'),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  String _score(TournamentMatch m) {
    if (m.isBye) return 'riposo';
    if (!m.done) return 'in corso';
    if (m.isDraw) return 'pareggio ${m.winsA}-${m.winsB}';
    final a = m.winsA > m.winsB;
    return '${_name(a ? m.a : m.b)} vince ${a ? m.winsA : m.winsB}-${a ? m.winsB : m.winsA}';
  }

  Widget _matchTile(Tournament t, TournamentMatch m) {
    final canEdit = _isHost && !m.isBye && m.round == t.currentRound && !t.isFinished;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: CircleAvatar(radius: 14, child: Text('${m.table}', style: const TextStyle(fontSize: 12))),
      title: Text(m.isBye ? '${_name(m.a)} riposa' : '${_name(m.a)} contro ${_name(m.b)}'),
      subtitle: Text(_score(m)),
      trailing: canEdit ? const Icon(Icons.edit) : null,
      onTap: canEdit ? () => _enterResult(t, m) : null,
    );
  }

  Widget _standingsTable(ThemeData theme, List<Standing> rows) {
    String pct(double v) => '${(v * 100).round()}%';
    return Table(
      columnWidths: const {
        0: FixedColumnWidth(28),
        1: FlexColumnWidth(),
        2: FixedColumnWidth(44),
        3: FixedColumnWidth(52),
        4: FixedColumnWidth(48),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        TableRow(
          children: [
            for (final h in ['#', 'Giocatore', 'Punti', 'V-S', 'Avv.'])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(h, style: theme.textTheme.labelSmall),
              ),
          ],
        ),
        for (var i = 0; i < rows.length; i++)
          TableRow(
            children: [
              Text('${i + 1}'),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  _avatar(rows[i].uid, size: 28),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      (_room?.tournament?.dropped.contains(rows[i].uid) ?? false)
                          ? '${_name(rows[i].uid)} (ritirato)'
                          : _name(rows[i].uid),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: rows[i].uid == _uid ? FontWeight.bold : null,
                        decoration: rows[i].eliminated ? TextDecoration.lineThrough : null,
                      ),
                    ),
                  ),
                ]),
              ),
              Text('${rows[i].points}', style: const TextStyle(fontWeight: FontWeight.bold)),
              Text(rows[i].record),
              Text(pct(rows[i].opponentMatchWin)),
            ],
          ),
      ],
    );
  }
}
