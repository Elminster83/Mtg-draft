import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/decks/deck_list.dart';
import '../../core/online/online_models.dart';
import '../../core/tournament/tournament.dart';
import '../../data/decks/deck_store.dart';
import '../../data/online/online_prefs.dart';
import '../../data/online/room_service.dart';
import '../game/game_table_screen.dart';
import '../online/room_exit.dart';
import '../profile/player_avatar.dart';
import '../profile/profile_screen.dart';
import 'my_decks_screen.dart';

/// Partita libera 1 contro 1 con i mazzi importati: si crea una stanza, si
/// manda il codice all'amico, ognuno sceglie il suo mazzo e si gioca sul
/// tavolo di gioco, ognuno dal suo telefono.
class FreeMatchScreen extends StatefulWidget {
  const FreeMatchScreen({super.key, required this.code});

  final String code;

  /// Crea la stanza (con il mazzo [deck] gia' scelto, se c'e') e la apre.
  static Future<void> create(BuildContext context, {required PlayFormat format, ImportedDeck? deck}) async {
    final service = RoomService.instance;
    if (service == null) return;
    final profile = await ProfileScreen.ensure(context);
    if (profile == null || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final code = await service.createPlayRoom(profile: profile, playFormat: format.name);
      await ActiveRoom.instance?.save(code);
      if (deck != null) await _choose(service, code, deck);
      if (!context.mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => FreeMatchScreen(code: code)));
    } on RoomException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  static Future<void> _choose(RoomService service, String code, ImportedDeck deck) async {
    await DeckStore.instance?.setRoomChoice(code, deck.id);
    await service.setDeck(code, ready: true, size: deck.playableCount, name: deck.name);
  }

  @override
  State<FreeMatchScreen> createState() => _FreeMatchScreenState();
}

class _FreeMatchScreenState extends State<FreeMatchScreen> {
  RoomService get service => RoomService.instance!;

  String? _uid;
  Room? _room;
  List<RoomPlayer> _players = const [];
  ImportedDeck? _myDeck;
  String? _error;
  bool _busy = false;
  bool _gone = false;

  /// L'ultimo incontro aperto da solo (per non riaprirlo ogni volta).
  int _openedGame = -1;
  bool _tableOpen = false;

  StreamSubscription<Room?>? _roomSub;
  StreamSubscription<List<RoomPlayer>>? _playersSub;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _roomSub?.cancel();
    _playersSub?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    try {
      final uid = await service.signIn();
      final choice = await DeckStore.instance?.roomChoice(widget.code);
      final deck = choice == null ? null : await DeckStore.instance?.load(choice);
      if (!mounted) return;
      setState(() {
        _uid = uid;
        _myDeck = deck;
      });
      _roomSub = service.watchRoom(widget.code).listen(_onRoom, onError: _onError);
      _playersSub = service.watchPlayers(widget.code).listen((p) {
        if (mounted) setState(() => _players = p);
      }, onError: _onError);
    } on RoomException catch (e) {
      _onError(e);
    }
  }

  void _onError(Object e) {
    if (mounted) setState(() => _error = e is RoomException ? e.message : 'Connessione persa: $e');
  }

  void _onRoom(Room? room) {
    if (!mounted) return;
    if (room == null) {
      setState(() => _gone = true);
      ActiveRoom.instance?.clear();
      return;
    }
    setState(() => _room = room);
    // Nuovo incontro (o incontro in corso alla riapertura): si va al tavolo da soli.
    if (room.playGame > 0 && room.seats.contains(_uid) && room.playGame != _openedGame && !_tableOpen) {
      _openTable();
    }
  }

  bool get _isHost => _room != null && _room!.hostUid == _uid;

  PlayFormat get _format => PlayFormat.byName(_room?.playFormat);

  String get _inviteText =>
      'Giochiamo a Magic ${_format.label}! Apri Magic Draft, tocca "Entra in una stanza con un codice" '
      'e scrivi il codice ${widget.code}';

  Future<void> _share() async {
    final uri = Uri.parse('https://wa.me/?text=${Uri.encodeComponent(_inviteText)}');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) _copy();
  }

  void _copy() {
    Clipboard.setData(ClipboardData(text: _inviteText));
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Invito copiato: incollalo in una chat')));
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on RoomException catch (e) {
      _onError(e);
    } catch (e) {
      _onError(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickDeck() async {
    final deck = await Navigator.of(context)
        .push<ImportedDeck>(MaterialPageRoute(builder: (_) => MyDecksScreen(pickFor: _format)));
    if (deck == null || !mounted) return;
    await _run(() async {
      await FreeMatchScreen._choose(service, widget.code, deck);
      if (mounted) setState(() => _myDeck = deck);
    });
  }

  Future<void> _setFormat(PlayFormat f) => _run(() => service.setPlayFormat(widget.code, f.name));

  Future<void> _startMatch() => _run(() async {
    final room = _room!;
    final me = _players.firstWhere((p) => p.uid == _uid);
    final other = _players.firstWhere((p) => p.uid != _uid);
    _openedGame = -1;
    await service.startPlay(room, a: me, b: other);
  });

  Future<void> _openTable() async {
    final room = _room;
    final uid = _uid;
    if (room == null || uid == null || room.seats.length < 2 || _tableOpen) return;
    final deck = _myDeck;
    if (deck == null) {
      setState(() => _error = 'Scegli il tuo mazzo per giocare.');
      return;
    }
    _openedGame = room.playGame;
    _tableOpen = true;
    final commander = _format.isCommander;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GameTableScreen(
          code: room.code,
          tournamentId: room.playTournamentId,
          match: TournamentMatch(round: 1, table: 1, a: room.seats[0], b: room.seats[1]),
          me: uid,
          names: {
            for (var i = 0; i < room.seats.length && i < room.seatNames.length; i++) room.seats[i]: room.seatNames[i],
          },
          deck: commander ? deck.libraryCards() : [...deck.libraryCards(), ...deck.commanderCards()],
          commanders: commander ? deck.commanderCards() : const [],
          startingLife: _format.life,
          freePlay: true,
        ),
      ),
    );
    _tableOpen = false;
  }

  Future<void> _abandon() async {
    if (await RoomExit.abandon(context, widget.code) && mounted) Navigator.of(context).pop();
  }

  Widget _playerTile(RoomPlayer p) {
    final isMe = p.uid == _uid;
    return Card(
      child: ListTile(
        leading: PlayerAvatar(name: p.name, avatar: p.avatar),
        title: Text('${p.name}${isMe ? ' (tu)' : ''}${p.uid == _room?.hostUid ? ' · crea la stanza' : ''}'),
        subtitle: Text(
          p.deckReady
              ? 'Mazzo: ${p.deckName.isEmpty ? 'scelto' : p.deckName} (${p.deckSize} carte)'
              : 'Sta scegliendo il mazzo...',
        ),
        trailing: Icon(
          p.deckReady ? Icons.check_circle : Icons.hourglass_empty,
          color: p.deckReady ? Colors.green : null,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final room = _room;
    if (_gone) {
      return Scaffold(
        appBar: AppBar(title: Text('Stanza ${widget.code}')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('La stanza e\' stata chiusa.'),
              const SizedBox(height: 16),
              FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Torna indietro')),
            ],
          ),
        ),
      );
    }
    final both = _players.length >= 2 && _players.take(2).every((p) => p.deckReady);
    final playing = room != null && room.playGame > 0 && room.seats.contains(_uid);
    final deckMismatch = _myDeck != null && _myDeck!.format.isCommander != _format.isCommander;
    return Scaffold(
      appBar: AppBar(
        title: Text('Partita con un amico · ${widget.code}'),
        actions: [TextButton(onPressed: _abandon, child: Text(_isHost ? 'Chiudi' : 'Esci'))],
      ),
      body: room == null
          ? Center(child: _error != null ? Text(_error!) : const CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  color: theme.colorScheme.primaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        const Text('Codice della stanza'),
                        SelectableText(
                          widget.code,
                          style: theme.textTheme.displaySmall?.copyWith(letterSpacing: 8, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: _share,
                                icon: const Icon(Icons.share),
                                label: const Text('Invita su WhatsApp'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              onPressed: _copy,
                              icon: const Icon(Icons.copy),
                              label: const Text('Copia'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                if (_isHost && !playing)
                  DropdownButtonFormField<PlayFormat>(
                    key: const Key('match-format'),
                    initialValue: _format,
                    decoration: const InputDecoration(labelText: 'Formato', prefixIcon: Icon(Icons.rule)),
                    items: [for (final f in PlayFormat.values) DropdownMenuItem(value: f, child: Text(f.label))],
                    onChanged: _busy ? null : (f) => f == null ? null : _setFormat(f),
                  )
                else
                  ListTile(
                    leading: const Icon(Icons.rule),
                    title: Text('Formato: ${_format.label}'),
                    subtitle: Text(
                      '${_format.life} punti vita${_format.isCommander ? ', comandante nella zona di comando' : ''}',
                    ),
                  ),
                const SizedBox(height: 12),
                Text('Giocatori', style: theme.textTheme.titleMedium),
                for (final p in _players.take(2)) _playerTile(p),
                if (_players.length < 2)
                  const Card(
                    child: ListTile(
                      leading: Icon(Icons.person_add),
                      title: Text('In attesa dell\'amico...'),
                      subtitle: Text('Mandagli il codice: entra da "Entra in una stanza con un codice".'),
                    ),
                  ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  key: const Key('pick-deck'),
                  onPressed: _busy ? null : _pickDeck,
                  icon: const Icon(Icons.style),
                  label: Text(_myDeck == null ? 'Scegli il tuo mazzo' : 'Cambia mazzo (${_myDeck!.name})'),
                ),
                if (deckMismatch)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Il tuo mazzo e\' ${_myDeck!.format.label} ma la partita e\' ${_format.label}: si puo\' giocare lo stesso.',
                      style: TextStyle(color: theme.colorScheme.tertiary),
                    ),
                  ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                  ),
                const SizedBox(height: 16),
                if (_busy) const LinearProgressIndicator(),
                if (playing)
                  FilledButton.icon(
                    key: const Key('go-table'),
                    onPressed: _openTable,
                    icon: const Icon(Icons.table_restaurant),
                    label: Text('Vai al tavolo (incontro ${room.playGame})'),
                  ),
                if (_isHost) ...[
                  const SizedBox(height: 8),
                  FilledButton.tonalIcon(
                    key: const Key('start-match'),
                    onPressed: _busy || !both ? null : _startMatch,
                    icon: const Icon(Icons.play_arrow),
                    label: Text(room.playGame == 0 ? 'Inizia la partita' : 'Nuovo incontro (si ricomincia)'),
                  ),
                  if (!both)
                    const Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Text(
                        'Si inizia quando siete in due e avete scelto il mazzo.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey),
                      ),
                    ),
                ] else if (!playing)
                  const Text(
                    'Quando chi ha creato la stanza tocca "Inizia la partita" il tavolo si apre da solo.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.grey),
                  ),
              ],
            ),
    );
  }
}
