import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/booster/card_pool.dart';
import '../../core/draft/draft_rules.dart';
import '../../core/draft/local_draft.dart';
import '../../core/online/online_models.dart';
import '../../core/sets/set_definition.dart';
import '../../data/card_repository.dart';
import '../../data/drafts/draft_store.dart';
import '../../data/online/online_prefs.dart';
import '../../data/online/room_service.dart';
import '../home/all_sets_screen.dart';
import 'online_draft_screen.dart';
import 'room_exit.dart';
import 'seating_table.dart';

/// Sala d'attesa della stanza, come la lobby di Arena: il tavolo con chi
/// siede dove, chi e' collegato e chi e' pronto.
///
/// L'amministratore (chi ha creato la stanza) sceglie espansione e posti,
/// sposta i giocatori per rifare l'ordine del tavolo vero, mette i bot nei
/// posti liberi e fa partire il draft quando tutti i posti sono occupati e
/// tutti sono pronti.
class LobbyScreen extends StatefulWidget {
  const LobbyScreen({super.key, required this.code, required this.repository, this.drafts, this.set, this.pool});

  final String code;
  final CardRepository repository;
  final DraftStore? drafts;
  final SetDefinition? set;
  final CardPool? pool;

  @override
  State<LobbyScreen> createState() => _LobbyScreenState();
}

/// Valore speciale del menu delle espansioni: apre l'elenco completo.
const _otherSet = '#altro';

class _LobbyScreenState extends State<LobbyScreen> {
  RoomService get service => RoomService.instance!;

  String? _uid;
  Room? _room;
  List<RoomPlayer> _players = const [];
  List<SetDefinition> _sets = const [];

  /// Espansione della stanza presa dall'elenco completo (non tra quelle in
  /// evidenza).
  SetDefinition? _extraSet;
  String? _extraLoading;
  CardPool? _pool;
  String? _poolLoading;
  int? _selectedSeat;
  bool _starting = false;
  bool _left = false;
  bool _wasIn = false;
  bool _kicked = false;
  String? _error;
  List<String>? _lastSeatsWrite;
  StreamSubscription<Room?>? _roomSub;
  StreamSubscription<List<RoomPlayer>>? _playersSub;
  Timer? _heartbeat;

  @override
  void initState() {
    super.initState();
    _pool = widget.pool;
    ActiveRoom.instance?.save(widget.code);
    widget.repository.latestSets().then((sets) {
      if (mounted) setState(() => _sets = sets);
      _maybeLoadPool();
      _resolveSet();
    });
    service.signIn().then((uid) {
      if (mounted) setState(() => _uid = uid);
      _syncSeats();
    });
    _roomSub = service.watchRoom(widget.code).listen(_onRoom, onError: _onError);
    _playersSub = service.watchPlayers(widget.code).listen(_onPlayers, onError: _onError);
    // Segno di vita ogni tanto; ridisegna anche i pallini "collegato".
    _heartbeat = Timer.periodic(const Duration(seconds: 40), (_) {
      if (!_kicked) service.heartbeat(widget.code).catchError((_) {});
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _roomSub?.cancel();
    _playersSub?.cancel();
    _heartbeat?.cancel();
    super.dispose();
  }

  void _onError(Object e) {
    if (mounted) setState(() => _error = 'Connessione persa: $e');
  }

  bool get _isHost => _room != null && _uid != null && _room!.hostUid == _uid;

  SetDefinition? get _set {
    final code = _room?.setCode ?? widget.set?.code;
    return _sets.where((s) => s.code == code).firstOrNull ??
        (widget.set?.code == code ? widget.set : null) ??
        (_extraSet?.code == code ? _extraSet : null);
  }

  /// Se la stanza usa un set fuori da quelli in evidenza, lo cerca
  /// nell'elenco completo di Scryfall.
  Future<void> _resolveSet() async {
    final code = _room?.setCode ?? '';
    if (code.isEmpty || _set != null || _extraLoading == code) return;
    _extraLoading = code;
    try {
      final set = await widget.repository.findSet(code);
      if (mounted && set != null) setState(() => _extraSet = set);
      _maybeLoadPool();
    } catch (_) {
      // Senza internet si mostra solo il codice.
    } finally {
      _extraLoading = null;
    }
  }

  Future<void> _pickOtherSet(Room room) async {
    final set = await Navigator.of(
      context,
    ).push<SetDefinition>(MaterialPageRoute(builder: (_) => AllSetsScreen(repository: widget.repository, pick: true)));
    if (set == null || !mounted) return;
    // Composizione reale della bustina (MTGJSON) prima di preparare le carte.
    final real = await widget.repository.withRealBooster(set);
    if (!mounted) return;
    setState(() => _extraSet = real);
    if (set.code != room.setCode) _write(() => service.updateSettings(room, setCode: set.code));
  }

  Future<void> _onRoom(Room? room) async {
    if (!mounted || _left) return;
    if (room == null) {
      ActiveRoom.instance?.clear();
      setState(() => _error = 'La stanza non esiste piu\': l\'amministratore l\'ha chiusa.');
      return;
    }
    setState(() => _room = room);
    if (room.status == RoomStatus.drafting) {
      _left = true;
      if (_uid != null && room.seatOf(_uid!) < 0) {
        setState(() => _error = 'Il draft e\' iniziato senza di te.');
        return;
      }
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => OnlineDraftScreen(
            code: room.code,
            repository: widget.repository,
            drafts: widget.drafts,
            cardPool: _pool?.definition.code == room.setCode ? _pool : null,
          ),
        ),
      );
      return;
    }
    _syncSeats();
    _maybeLoadPool();
    _resolveSet();
  }

  void _onPlayers(List<RoomPlayer> players) {
    if (!mounted) return;
    final inRoom = _uid != null && players.any((p) => p.uid == _uid);
    setState(() {
      _players = players;
      if (inRoom) _wasIn = true;
      if (_wasIn && !inRoom && !_isHost && !_left) _kicked = true;
    });
    if (_kicked) ActiveRoom.instance?.clear();
    _syncSeats();
  }

  /// Solo l'amministratore scrive chi siede dove: chi entra si siede nel
  /// primo posto libero, chi esce lascia il posto libero.
  void _syncSeats() {
    final room = _room;
    if (!_isHost || room == null || room.status != RoomStatus.lobby) return;
    final synced = TableSeating.sync(room.lobbySeats, room.totalSeats, [for (final p in _players) p.uid]);
    if (listEquals(synced, room.lobbySeats) || listEquals(synced, _lastSeatsWrite)) return;
    _lastSeatsWrite = synced;
    service.setLobbySeats(room.code, synced).catchError((Object e) => _onError(e));
  }

  /// L'amministratore ha bisogno delle carte per generare le bustine.
  Future<void> _maybeLoadPool() async {
    final set = _set;
    if (!_isHost || set == null) return;
    if (_pool?.definition.code == set.code || _poolLoading == set.code) return;
    setState(() => _poolLoading = set.code);
    try {
      final pool = await widget.repository.loadPool(set);
      if (mounted) setState(() => _pool = pool);
    } catch (e) {
      if (mounted) setState(() => _error = 'Impossibile caricare le carte di ${set.name}: $e');
    } finally {
      if (mounted) setState(() => _poolLoading = null);
    }
  }

  Map<String, RoomPlayer> get _byUid => {for (final p in _players) p.uid: p};

  String _seatName(List<String> table, int seat) {
    final v = table[seat];
    if (v == TableSeating.bot) return 'un bot';
    if (v.isEmpty) return 'il posto ${seat + 1} (libero)';
    final p = _byUid[v];
    return p == null ? '?' : (v == _uid ? 'te' : p.name);
  }

  Future<void> _write(Future<void> Function() action) async {
    try {
      await action();
    } on RoomException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      _onError(e);
    }
  }

  void _setTable(List<String> seats) => _write(() => service.setLobbySeats(widget.code, seats));

  Future<void> _onTapSeat(int seat) async {
    final room = _room;
    if (room == null || !_isHost) return;
    final table = room.table;
    final selected = _selectedSeat;
    if (selected != null) {
      setState(() => _selectedSeat = null);
      if (selected != seat) _setTable(TableSeating.swap(table, selected, seat));
      return;
    }
    final value = table[seat];
    final player = _byUid[value];
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(
                player != null
                    ? player.name
                    : value == TableSeating.bot
                    ? 'Bot al posto ${seat + 1}'
                    : 'Posto ${seat + 1} libero',
              ),
              subtitle: player != null && player.fullName.isNotEmpty ? Text(player.fullName) : null,
            ),
            if (value.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.swap_horiz),
                title: const Text('Sposta in un altro posto'),
                subtitle: const Text('Poi tocca il posto dove metterlo'),
                onTap: () => Navigator.pop(context, 'move'),
              ),
            if (value.isEmpty)
              ListTile(
                leading: const Icon(Icons.smart_toy),
                title: const Text('Metti un bot qui'),
                onTap: () => Navigator.pop(context, 'bot'),
              ),
            if (value == TableSeating.bot)
              ListTile(
                leading: const Icon(Icons.event_seat),
                title: const Text('Togli il bot (posto libero per un amico)'),
                onTap: () => Navigator.pop(context, 'free'),
              ),
            if (player != null && value != _uid)
              ListTile(
                leading: const Icon(Icons.person_remove),
                title: const Text('Togli dalla stanza'),
                onTap: () => Navigator.pop(context, 'kick'),
              ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    switch (action) {
      case 'move':
        setState(() => _selectedSeat = seat);
      case 'bot':
        _setTable(TableSeating.setSeat(table, seat, TableSeating.bot));
      case 'free':
        _setTable(TableSeating.setSeat(table, seat, TableSeating.empty));
      case 'kick':
        _write(() => service.removePlayer(widget.code, value));
    }
  }

  Future<void> _start() async {
    final room = _room;
    final pool = _pool;
    if (room == null || pool == null) return;
    final table = room.table;
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      final seed = DateTime.now().millisecondsSinceEpoch & 0x7fffffff;
      final format = room.draftFormat;
      final packs = generateDraftPacks(
        pool,
        DraftConfig(players: table.length, packsPerPlayer: format.packsPerPlayer, seed: seed),
      );
      await service.startDraft(room: room, table: table, players: _players, packsBySeat: packs, seed: seed);
    } on RoomException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  String get _inviteText =>
      'Facciamo un draft di Magic! Apri Magic Draft, tocca "Entra in una stanza con un codice" '
      'e scrivi il codice ${widget.code}';

  Future<void> _shareWhatsApp() async {
    final uri = Uri.parse('https://wa.me/?text=${Uri.encodeComponent(_inviteText)}');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) _copy();
  }

  void _copy() {
    Clipboard.setData(ClipboardData(text: _inviteText));
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Invito copiato: incollalo in una chat')));
  }

  /// Uscita esplicita: tornare indietro invece lascia il posto occupato.
  Future<void> _abandon() async {
    if (!await RoomExit.abandon(context, widget.code) || !mounted) return;
    _left = true;
    Navigator.of(context).pop();
  }

  /// Cosa manca per partire, in parole semplici. Null se si puo' partire.
  String? _missing(Room room, List<String> table) {
    if (!room.hasSet) {
      return _isHost ? 'Scegli l\'espansione.' : 'L\'amministratore sta scegliendo l\'espansione.';
    }
    final free = TableSeating.freeSeats(table);
    if (free > 0) {
      return free == 1
          ? 'Manca 1 giocatore: aspetta che entri o metti un bot nel posto libero.'
          : 'Mancano $free giocatori: aspetta che entrino o metti dei bot nei posti liberi.';
    }
    final notReady = [
      for (final s in table)
        if (TableSeating.isPlayer(s) && !(_byUid[s]?.isReady(room) ?? false)) s == _uid ? 'tu' : _byUid[s]?.name ?? '?',
    ];
    if (notReady.isNotEmpty) return 'Aspettiamo che siano pronti: ${notReady.join(', ')}.';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final room = _room;
    return Scaffold(
      appBar: AppBar(
        title: Text(_isHost ? 'La tua stanza' : 'Stanza ${widget.code}'),
        actions: [
          if (!_kicked)
            TextButton.icon(
              key: const Key('abandon-room'),
              onPressed: _abandon,
              icon: const Icon(Icons.logout),
              label: Text(_isHost ? 'Chiudi' : 'Esci'),
            ),
        ],
      ),
      body: room == null
          ? Center(child: _error == null ? const CircularProgressIndicator() : Text(_error!))
          : _kicked
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text('L\'amministratore ti ha tolto dalla stanza.', textAlign: TextAlign.center),
              ),
            )
          : _body(context, theme, room),
    );
  }

  Widget _body(BuildContext context, ThemeData theme, Room room) {
    final table = room.table;
    final players = _byUid;
    final mySeat = _uid == null ? -1 : table.indexOf(_uid!);
    final me = players[_uid];
    final waiting = TableSeating.waiting(table, [for (final p in _players) p.uid]);
    final missing = _missing(room, table);
    final poolReady = _pool != null && _pool!.definition.code == room.setCode;
    final set = _set;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        // Codice e inviti
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Text('Codice della stanza', style: theme.textTheme.labelLarge),
                SelectableText(
                  widget.code,
                  style: theme.textTheme.displaySmall?.copyWith(letterSpacing: 10, fontWeight: FontWeight.bold),
                ),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: _shareWhatsApp,
                      icon: const Icon(Icons.share),
                      label: const Text('Invita su WhatsApp'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _copy,
                      icon: const Icon(Icons.copy),
                      label: const Text('Copia invito'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          ),
        const SizedBox(height: 8),
        // Impostazioni
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.collections_bookmark),
                title: const Text('Espansione'),
                subtitle: _isHost
                    ? DropdownButton<String>(
                        key: const Key('set-picker'),
                        isExpanded: true,
                        value: room.hasSet ? room.setCode : null,
                        hint: const Text('Scegli l\'espansione'),
                        items: [
                          for (final s in _sets) DropdownMenuItem(value: s.code, child: Text(s.name)),
                          if (room.hasSet && !_sets.any((s) => s.code == room.setCode))
                            DropdownMenuItem(value: room.setCode, child: Text(set?.name ?? room.setCode.toUpperCase())),
                          const DropdownMenuItem(
                            value: _otherSet,
                            child: Text('Altra espansione (tutte quelle di Magic)...'),
                          ),
                        ],
                        onChanged: (code) {
                          if (code == _otherSet) {
                            _pickOtherSet(room);
                          } else if (code != null && code != room.setCode) {
                            _write(() => service.updateSettings(room, setCode: code));
                          }
                        },
                      )
                    : Text(set?.name ?? (room.hasSet ? room.setCode.toUpperCase() : 'Non ancora scelta')),
              ),
              ListTile(
                leading: const Icon(Icons.style),
                title: const Text('Formato'),
                subtitle: _isHost
                    ? Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: SegmentedButton<DraftFormat>(
                          key: const Key('format-picker'),
                          segments: const [
                            ButtonSegment(value: DraftFormat.boosterDraft, label: Text('Booster draft')),
                            ButtonSegment(value: DraftFormat.sealed, label: Text('Sealed')),
                          ],
                          selected: {room.draftFormat},
                          onSelectionChanged: (v) {
                            final f = v.first;
                            if (f != room.draftFormat) {
                              _write(() => service.updateSettings(room, format: f.id));
                            }
                          },
                        ),
                      )
                    : Text(room.draftFormat.description),
              ),
              if (_isHost)
                Padding(
                  padding: const EdgeInsets.fromLTRB(72, 0, 16, 8),
                  child: Text(room.draftFormat.description, style: theme.textTheme.bodySmall),
                ),
              ListTile(
                leading: const Icon(Icons.event_seat),
                title: const Text('Posti al tavolo'),
                subtitle: Text(
                  '${room.totalSeats} posti · ${_players.length} '
                  '${_players.length == 1 ? 'persona entrata' : 'persone entrate'}',
                ),
                trailing: _isHost
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Un posto in meno',
                            onPressed: room.totalSeats > Room.minSeats
                                ? () => _write(() => service.updateSettings(room, totalSeats: room.totalSeats - 1))
                                : null,
                            icon: const Icon(Icons.remove_circle_outline),
                          ),
                          Text('${room.totalSeats}', style: theme.textTheme.titleLarge),
                          IconButton(
                            tooltip: 'Un posto in piu\'',
                            onPressed: room.totalSeats < Room.maxSeats
                                ? () => _write(() => service.updateSettings(room, totalSeats: room.totalSeats + 1))
                                : null,
                            icon: const Icon(Icons.add_circle_outline),
                          ),
                        ],
                      )
                    : null,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text('Il tavolo', style: theme.textTheme.titleMedium),
        Text(
          _isHost
              ? (_selectedSeat != null
                    ? 'Tocca il posto dove spostarlo (o lo stesso posto per annullare).'
                    : 'Mettete i posti nello stesso ordine in cui siete seduti davvero. '
                          'Tocca un posto per spostare un giocatore o mettere un bot.')
              : 'L\'amministratore decide chi siede dove.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        SeatingTable(
          room: room,
          table: table,
          players: players,
          myUid: _uid,
          selectedSeat: _selectedSeat,
          onTapSeat: _isHost ? _onTapSeat : null,
        ),
        if (_isHost)
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => _setTable(TableSeating.shuffle(table, Random())),
                icon: const Icon(Icons.shuffle),
                label: const Text('Posti a caso'),
              ),
              if (TableSeating.freeSeats(table) > 0)
                OutlinedButton.icon(
                  onPressed: () => _setTable(TableSeating.fillWithBots(table)),
                  icon: const Icon(Icons.smart_toy),
                  label: const Text('Bot nei posti liberi'),
                ),
            ],
          ),
        if (mySeat >= 0 && table.length > 1 && !room.isSealed)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Card(
              child: ListTile(
                leading: const Icon(Icons.compare_arrows),
                title: Text(
                  'Passi le bustine 1 e 3 a ${_seatName(table, TableSeating.leftOf(mySeat, table.length))} '
                  '(alla tua sinistra)',
                ),
                subtitle: Text(
                  'La bustina 2 a ${_seatName(table, TableSeating.rightOf(mySeat, table.length))} '
                  '(alla tua destra)',
                ),
              ),
            ),
          ),
        if (waiting.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Senza posto (tavolo pieno): ${waiting.map((u) => players[u]?.name ?? '?').join(', ')}. '
              '${_isHost ? 'Aggiungi un posto o togli un bot.' : ''}',
              style: TextStyle(color: theme.colorScheme.tertiary),
            ),
          ),
        const SizedBox(height: 16),
        // Stato e pulsanti
        if (missing != null)
          Text(missing, textAlign: TextAlign.center, style: theme.textTheme.titleSmall)
        else
          Text(
            'Tutti pronti!',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(color: Colors.greenAccent),
          ),
        const SizedBox(height: 12),
        if (me != null && mySeat >= 0)
          me.isReady(room)
              ? OutlinedButton.icon(
                  key: const Key('ready'),
                  onPressed: () => _write(() => service.setReady(room, false)),
                  icon: const Icon(Icons.check_circle, color: Colors.greenAccent),
                  label: const Text('Sei pronto (tocca per annullare)'),
                )
              : FilledButton.tonalIcon(
                  key: const Key('ready'),
                  onPressed: room.hasSet ? () => _write(() => service.setReady(room, true)) : null,
                  icon: const Icon(Icons.check),
                  label: const Text('Sono pronto'),
                ),
        if (_isHost) ...[
          const SizedBox(height: 8),
          if (_starting || _poolLoading != null) const LinearProgressIndicator(),
          if (_poolLoading != null) const Text('Preparo le carte dell\'espansione...', textAlign: TextAlign.center),
          FilledButton.icon(
            onPressed: _starting || missing != null || !poolReady ? null : _start,
            icon: const Icon(Icons.play_arrow),
            label: Text(room.isSealed ? 'Inizia il sealed' : 'Inizia il draft'),
          ),
        ] else if (missing == null)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('In attesa che l\'amministratore inizi...', textAlign: TextAlign.center),
          ),
      ],
    );
  }
}
