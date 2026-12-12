import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/game/game_board.dart';
import '../../core/models/mtg_card.dart';
import '../../core/online/online_models.dart';
import '../../core/tournament/tournament.dart';
import '../../data/online/room_service.dart';
import 'game_table_view.dart';

/// La partita vera tra i due giocatori di un incontro del torneo, ognuno sul
/// suo telefono. Il proprio lato si salva su Firebase a ogni azione: se si
/// esce o si chiude l'app si riprende da dove si era.
class GameTableScreen extends StatefulWidget {
  const GameTableScreen({
    super.key,
    required this.code,
    required this.tournamentId,
    required this.match,
    required this.me,
    required this.names,
    this.deck,
    this.commanders = const [],
    this.startingLife = GameBoard.startingLife,
    this.freePlay = false,
  });

  final String code;
  final String tournamentId;
  final TournamentMatch match;
  final String me;
  final Map<String, String> names;

  /// Il mazzo convalidato; serve solo la prima volta (poi si riprende dal
  /// tavolo salvato).
  final List<MtgCard>? deck;

  /// Commander: i comandanti (partono nella zona di comando).
  final List<MtgCard> commanders;

  /// Vita iniziale: 20, o 40 nel Commander.
  final int startingLife;

  /// Partita libera tra amici (mazzi importati): il risultato non va a nessun torneo.
  final bool freePlay;

  @override
  State<GameTableScreen> createState() => _GameTableScreenState();
}

class _GameTableScreenState extends State<GameTableScreen> {
  RoomService get service => RoomService.instance!;

  String get _id => RoomService.matchId(widget.tournamentId, widget.match.round, widget.match.table);
  String get _opponent => widget.match.opponentOf(widget.me);

  MatchState? _match;
  GameBoard? _board;
  bool _boardLoaded = false;
  OpponentView? _opp;
  String? _error;
  bool _reported = false;
  StreamSubscription<MatchState?>? _matchSub;
  StreamSubscription<OpponentView?>? _oppSub;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _matchSub?.cancel();
    _oppSub?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() => _error = null);
    try {
      await service.ensureMatch(widget.code, _id, [widget.match.a, widget.match.b]);
      final board = await service.loadBoard(widget.code, _id);
      if (!mounted) return;
      setState(() {
        _board = board;
        _boardLoaded = true;
      });
      _matchSub?.cancel();
      _matchSub = service.watchMatch(widget.code, _id).listen(_onMatch, onError: _onError);
      _oppSub?.cancel();
      _oppSub = service.watchSeat(widget.code, _id, _opponent).listen((o) {
        if (mounted) setState(() => _opp = o);
      }, onError: _onError);
    } on RoomException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Non riesco ad aprire il tavolo: $e');
    }
  }

  void _onError(Object e) {
    if (mounted) setState(() => _error = 'Connessione persa: $e');
  }

  void _onMatch(MatchState? m) {
    if (!mounted || m == null) return;
    setState(() => _match = m);
    if (m.isOver) {
      _report(m);
      return;
    }
    _syncGame(m);
  }

  /// Il mazzo: quello passato o quello salvato nel tavolo (senza le pedine
  /// e senza i comandanti).
  List<MtgCard>? get _deck {
    final b = _board;
    if (b == null) return widget.deck;
    final ids = b.cards.keys.where((k) => k < GameBoard.firstTokenId && !b.isCommander(k)).toList()..sort();
    return [for (final k in ids) b.cards[k]!];
  }

  List<MtgCard> get _commanders {
    final b = _board;
    if (b == null) return widget.commanders;
    return [
      for (final k in b.commanderIds)
        if (b.cards.containsKey(k)) b.cards[k]!,
    ];
  }

  /// Prima partita o partita successiva: si rimescola e si pescano 7 carte.
  void _syncGame(MatchState m) {
    if (!_boardLoaded) return;
    final board = _board;
    if (board != null && board.game >= m.currentGame) return;
    final deck = _deck;
    if (deck == null || deck.isEmpty) {
      setState(() => _error = 'Non trovo il tuo mazzo: apri il tavolo dal torneo, dopo aver convalidato il mazzo.');
      return;
    }
    setState(
      () => _board = GameBoard.newGame(
        deck,
        game: m.currentGame,
        commanders: _commanders,
        startingLife: board?.lifeAtStart ?? widget.startingLife,
      ),
    );
    _save();
  }

  void _save() {
    final board = _board;
    if (board == null) return;
    service.saveBoard(widget.code, _id, board).catchError((Object e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Non salvato: $e')));
      }
    });
  }

  /// Incontro finito: il risultato va al torneo (lo registra l'amministratore).
  void _report(MatchState m) {
    if (_reported || widget.freePlay) return;
    _reported = true;
    final report = ResultReport(
      round: widget.match.round,
      table: widget.match.table,
      winsA: m.winsOf(widget.match.a),
      winsB: m.winsOf(widget.match.b),
      draws: m.draws,
    );
    service.reportResult(widget.code, report).catchError((Object e) {
      _reported = false;
      _onError(e);
    });
  }

  void _setWinner(String winner) {
    final m = _match;
    if (m == null) return;
    service.setGameWinner(widget.code, _id, m, m.currentGame, winner).catchError((Object e) => _onError(e));
  }

  void _setStarter(String uid) {
    final m = _match;
    if (m == null) return;
    service.setStarter(widget.code, _id, m.currentGame, uid).catchError((Object e) => _onError(e));
  }

  String _name(String uid) => widget.names[uid] ?? '?';

  @override
  Widget build(BuildContext context) {
    final m = _match;
    final board = _board;
    return Scaffold(
      backgroundColor: const Color(0xFF10141A),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        toolbarHeight: 44,
        title: Text('Tavolo ${widget.match.table} · contro ${_name(_opponent)}', style: const TextStyle(fontSize: 17)),
      ),
      body: SafeArea(
        child: _error != null && (m == null || board == null)
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!, textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      FilledButton(onPressed: _start, child: const Text('Riprova')),
                    ],
                  ),
                ),
              )
            : m == null || (board == null && !m.isOver)
            ? const Center(child: CircularProgressIndicator())
            : m.isOver
            ? _over(context, m)
            : GameTableView(
                board: board!,
                match: m,
                me: widget.me,
                opponentUid: _opponent,
                names: widget.names,
                // Dell'avversario si mostra solo la stessa partita.
                opponent: _opp?.game == board.game ? _opp : null,
                onChanged: () {
                  setState(() {});
                  _save();
                },
                onGameResult: _setWinner,
                onSetStarter: _setStarter,
              ),
      ),
    );
  }

  Widget _over(BuildContext context, MatchState m) {
    final theme = Theme.of(context);
    final winner = m.winner;
    final mine = m.winsOf(widget.me);
    final theirs = m.winsOf(_opponent);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              winner == widget.me ? Icons.emoji_events : Icons.flag,
              size: 72,
              color: winner == widget.me ? Colors.amber : Colors.white70,
            ),
            const SizedBox(height: 12),
            Text(
              winner.isEmpty
                  ? 'Pareggio $mine-$theirs'
                  : '${winner == widget.me ? 'Hai vinto' : 'Vince ${_name(winner)}'} '
                        '${winner == widget.me ? '$mine-$theirs' : '$theirs-$mine'}',
              style: theme.textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            if (!widget.freePlay)
              const Text('Il risultato e\' stato inviato al torneo.', textAlign: TextAlign.center),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).pop(),
              icon: Icon(widget.freePlay ? Icons.meeting_room : Icons.emoji_events),
              label: Text(widget.freePlay ? 'Torna alla stanza' : 'Torna al torneo'),
            ),
          ],
        ),
      ),
    );
  }
}
