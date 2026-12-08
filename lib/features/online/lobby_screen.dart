import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/booster/card_pool.dart';
import '../../core/draft/local_draft.dart';
import '../../core/online/online_models.dart';
import '../../core/sets/set_definition.dart';
import '../../core/sets/set_registry.dart';
import '../../data/card_repository.dart';
import '../../data/drafts/draft_store.dart';
import '../../data/online/room_service.dart';
import 'online_draft_screen.dart';

/// Sala d'attesa: si vede chi e' entrato con il codice; chi ospita sceglie
/// quanti posti ha il tavolo e fa partire il draft.
class LobbyScreen extends StatefulWidget {
  const LobbyScreen({
    super.key,
    required this.code,
    required this.repository,
    this.drafts,
    this.set,
    this.pool,
  });

  final String code;
  final CardRepository repository;
  final DraftStore? drafts;
  final SetDefinition? set;
  final CardPool? pool;

  @override
  State<LobbyScreen> createState() => _LobbyScreenState();
}

class _LobbyScreenState extends State<LobbyScreen> {
  RoomService get service => RoomService.instance!;

  String? _uid;
  Room? _room;
  List<RoomPlayer> _players = const [];
  CardPool? _pool;
  SetDefinition? _set;
  bool _starting = false;
  bool _left = false;
  String? _error;
  StreamSubscription<Room?>? _roomSub;
  StreamSubscription<List<RoomPlayer>>? _playersSub;

  @override
  void initState() {
    super.initState();
    _pool = widget.pool;
    _set = widget.set;
    service.signIn().then((uid) {
      if (mounted) setState(() => _uid = uid);
    });
    _roomSub = service.watchRoom(widget.code).listen(_onRoom, onError: _onError);
    _playersSub = service.watchPlayers(widget.code).listen(
          (p) => setState(() => _players = p),
          onError: _onError,
        );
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

  Future<void> _onRoom(Room? room) async {
    if (!mounted || _left) return;
    if (room == null) {
      setState(() => _error = 'La stanza non esiste piu\'.');
      return;
    }
    setState(() => _room = room);
    if (room.status == RoomStatus.drafting) {
      _left = true;
      if (_uid != null && room.seatOf(_uid!) < 0) {
        setState(() => _error = 'Il draft e\' iniziato senza di te.');
        return;
      }
      await Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
        builder: (_) => OnlineDraftScreen(
          code: room.code,
          repository: widget.repository,
          drafts: widget.drafts,
          cardPool: _pool,
        ),
      ));
      return;
    }
    // Chi ospita ha bisogno delle carte per generare le bustine.
    if (_set == null) {
      final sets = await SetRegistry.loadAll();
      final set = sets.where((s) => s.code == room.setCode).firstOrNull;
      if (mounted) setState(() => _set = set);
    }
    if (_pool == null && _set != null && room.hostUid == _uid) {
      try {
        final pool = await widget.repository.loadPool(_set!);
        if (mounted) setState(() => _pool = pool);
      } catch (e) {
        if (mounted) setState(() => _error = 'Impossibile caricare le carte: $e');
      }
    }
  }

  bool get _isHost => _room != null && _uid != null && _room!.hostUid == _uid;

  int get _minSeats =>
      _players.length < Room.minSeats ? Room.minSeats : _players.length.clamp(Room.minSeats, Room.maxSeats);

  Future<void> _start() async {
    final room = _room;
    final pool = _pool;
    if (room == null || pool == null) return;
    final players = _players.take(Room.maxSeats).toList();
    final seats = room.totalSeats < players.length ? players.length : room.totalSeats;
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      final seed = DateTime.now().millisecondsSinceEpoch & 0x7fffffff;
      final packs = generateDraftPacks(pool, DraftConfig(players: seats, seed: seed));
      await service.startDraft(room: room, players: players, packsBySeat: packs, seed: seed);
    } on RoomException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  String get _inviteText =>
      'Facciamo un draft di Magic! Apri Magic Draft, tocca "Draft con gli amici" '
      'e scrivi il codice ${widget.code}';

  Future<void> _shareWhatsApp() async {
    final uri = Uri.parse('https://wa.me/?text=${Uri.encodeComponent(_inviteText)}');
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) _copy();
  }

  void _copy() {
    Clipboard.setData(ClipboardData(text: _inviteText));
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Invito copiato: incollalo in una chat')));
  }

  Future<void> _leave() async {
    _left = true;
    if (!_isHost) await service.leaveRoom(widget.code);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final room = _room;
    final totalSeats = room == null ? Room.maxSeats : room.totalSeats.clamp(_minSeats, Room.maxSeats);
    final bots = totalSeats - _players.length;
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(_set == null ? 'Stanza' : 'Stanza - ${_set!.name}')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text('Codice della stanza', style: theme.textTheme.labelLarge, textAlign: TextAlign.center),
            SelectableText(
              widget.code,
              textAlign: TextAlign.center,
              style: theme.textTheme.displayMedium?.copyWith(letterSpacing: 10, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: _shareWhatsApp,
                  icon: const Icon(Icons.share),
                  label: const Text('Invia su WhatsApp'),
                ),
                OutlinedButton.icon(
                  onPressed: _copy,
                  icon: const Icon(Icons.copy),
                  label: const Text('Copia invito'),
                ),
              ],
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              ),
            const SizedBox(height: 24),
            Text('Al tavolo (${_players.length})', style: theme.textTheme.titleMedium),
            for (final p in _players)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(p.uid == room?.hostUid ? Icons.star : Icons.person),
                title: Text(p.uid == _uid ? '${p.name} (tu)' : p.name),
                subtitle: p.uid == room?.hostUid ? const Text('Ha creato la stanza') : null,
                trailing: _isHost && p.uid != _uid
                    ? IconButton(
                        tooltip: 'Togli dal tavolo',
                        onPressed: () => service.removePlayer(widget.code, p.uid),
                        icon: const Icon(Icons.close),
                      )
                    : null,
              ),
            if (bots > 0)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.smart_toy),
                title: Text(bots == 1 ? '1 bot' : '$bots bot'),
                subtitle: const Text('Occupano i posti liberi'),
              ),
            const SizedBox(height: 16),
            if (_isHost) ...[
              Text('Posti al tavolo: $totalSeats', style: theme.textTheme.titleMedium),
              if (_minSeats < Room.maxSeats)
                Slider(
                  value: totalSeats.toDouble(),
                  min: _minSeats.toDouble(),
                  max: Room.maxSeats.toDouble(),
                  divisions: Room.maxSeats - _minSeats,
                  label: '$totalSeats',
                  onChanged: (v) => service.setTotalSeats(widget.code, v.round()),
                ),
              const SizedBox(height: 16),
              if (_starting || (_pool == null && _error == null)) const LinearProgressIndicator(),
              FilledButton.icon(
                onPressed: _starting || _pool == null || room == null ? null : _start,
                icon: const Icon(Icons.play_arrow),
                label: const Text('Inizia il draft'),
              ),
              const SizedBox(height: 8),
              const Text(
                'Aspetta che tutti gli amici compaiano nella lista, poi inizia. '
                'Chi entra dopo l\'inizio non puo\' piu\' unirsi.',
                style: TextStyle(color: Colors.grey),
              ),
            ] else if (room != null)
              Row(
                children: [
                  const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(width: 12),
                  Expanded(child: Text('In attesa che ${room.hostName} inizi il draft...')),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
