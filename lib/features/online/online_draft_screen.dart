import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/booster/card_pool.dart';
import '../../core/draft/draft_engine.dart';
import '../../core/draft/saved_draft.dart';
import '../../core/online/online_draft.dart';
import '../../core/online/online_models.dart';
import '../../core/sets/set_definition.dart';
import '../../data/card_repository.dart';
import '../../data/drafts/draft_store.dart';
import '../../data/online/room_service.dart';
import '../../core/models/booster_pack.dart';
import '../draft/draft_screen.dart';
import '../sealed/sealed_flow.dart';

/// Draft online: scarica le bustine della stanza, rimette in pari le scelte
/// gia' fatte e poi mostra la normale schermata del draft, che si aggiorna
/// quando arrivano le scelte degli amici.
class OnlineDraftScreen extends StatefulWidget {
  const OnlineDraftScreen({
    super.key,
    required this.code,
    required this.repository,
    this.drafts,
    this.cardPool,
  });

  final String code;
  final CardRepository repository;
  final DraftStore? drafts;
  final CardPool? cardPool;

  @override
  State<OnlineDraftScreen> createState() => _OnlineDraftScreenState();
}

class _OnlineDraftScreenState extends State<OnlineDraftScreen> {
  RoomService get service => RoomService.instance!;

  Room? _room;
  SetDefinition? _set;
  CardPool? _pool;
  OnlineDraft? _draft;
  SavedDraft? _saved;

  /// Sealed: le mie bustine da aprire (null se le ho gia' aperte).
  List<BoosterPack>? _sealedPacks;
  bool _sealedReady = false;
  String? _error;
  final _changes = StreamController<void>.broadcast();
  StreamSubscription<List<PickRecord>>? _picks;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _picks?.cancel();
    _changes.close();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final uid = await service.signIn();
      final room = await service.watchRoom(widget.code).first;
      if (room == null) throw RoomException('La stanza ${widget.code} non esiste piu\'.');
      final seat = room.seatOf(uid);
      if (seat < 0) throw RoomException('Non hai un posto in questo draft.');
      final set = await widget.repository.findSet(room.setCode);
      if (set == null) {
        throw RoomException('Non trovo l\'espansione ${room.setCode.toUpperCase()}: '
            'controlla la connessione o aggiorna l\'app.');
      }
      if (room.isSealed) {
        await _loadSealed(room, seat, set);
        return;
      }
      final packs = await service.loadPacks(room);
      final draft = OnlineDraft(
        packsBySeat: packs,
        mySeat: seat,
        humanSeats: room.humanSeats,
        seed: room.seed,
      );
      // Scelte gia' fatte (anche le proprie, se si rientra).
      draft.receiveAll(await service.watchPicks(widget.code).first);

      var pool = widget.cardPool;
      if (pool == null && await widget.repository.isDownloaded(set)) {
        try {
          pool = await widget.repository.loadPool(set);
        } catch (_) {
          // Serve solo per le terre base nella prova del mazzo.
        }
      }

      final id = 'online-${room.code}';
      final existing =
          (await widget.drafts?.list(setCode: set.code))?.where((d) => d.id == id).firstOrNull;
      final now = DateTime.now();
      // Un draft gia' finito resta com'e' (con il mazzo costruito).
      final saved = existing != null && existing.finished ? existing : SavedDraft(
        id: id,
        setCode: set.code,
        setName: set.name,
        createdAt: existing?.createdAt ?? now,
        players: room.totalSeats,
        packsPerPlayer: room.packsPerPlayer,
        seed: room.seed,
        roomCode: room.code,
        picks: List.of(draft.humanPicks),
        pool: List.of(draft.humanPool),
        finished: draft.isFinished,
      );
      if (!saved.finished) await widget.drafts?.save(saved);

      _picks = service.watchPicks(widget.code).listen((records) {
        if (draft.receiveAll(records)) _changes.add(null);
      }, onError: (Object e) {
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('Connessione persa: $e')));
        }
      });
      if (!mounted) return;
      setState(() {
        _room = room;
        _set = set;
        _pool = pool;
        _draft = draft;
        _saved = saved;
      });
    } on RoomException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Impossibile caricare il draft: $e');
    }
  }

  /// Sealed: niente passaggi. Prendo le mie bustine, salvo le carte e apro
  /// le bustine; poi mazzo, convalida e torneo come nel draft.
  Future<void> _loadSealed(Room room, int seat, SetDefinition set) async {
    final id = 'online-${room.code}';
    final existing =
        (await widget.drafts?.list(setCode: set.code))?.where((d) => d.id == id).firstOrNull;
    var pool = widget.cardPool;
    if (pool == null && await widget.repository.isDownloaded(set)) {
      try {
        pool = await widget.repository.loadPool(set);
      } catch (_) {
        // Serve solo per le terre base nella prova del mazzo.
      }
    }
    List<BoosterPack>? packs;
    var saved = existing;
    if (saved == null || saved.pool.isEmpty) {
      packs = await service.loadSeatPacks(room, seat);
      saved = Sealed.newSaved(
        id: id,
        set: set,
        packs: packs,
        seed: room.seed,
        players: room.totalSeats,
        roomCode: room.code,
      );
      await widget.drafts?.save(saved);
    }
    if (!mounted) return;
    setState(() {
      _room = room;
      _set = set;
      _pool = pool;
      _saved = saved;
      _sealedPacks = packs;
      _sealedReady = true;
    });
  }

  void _send(OnlineDraft draft, int index, DraftPick pick) {
    service.sendPick(widget.code, draft.recordOf(pick, index)).catchError((Object e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Scelta non inviata: $e')));
      }
    });
  }

  String _name(int seat) {
    final names = _room?.seatNames ?? const [];
    return seat < names.length ? names[seat] : 'Posto ${seat + 1}';
  }

  Widget _waiting(BuildContext context) {
    final draft = _draft!;
    final blocking = draft.waitingFor;
    final picking = draft.humansToPick.where((s) => s != draft.mySeat).map(_name).toList();
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 24),
            Text(
              blocking == null
                  ? 'In attesa della prossima bustina...'
                  : 'In attesa che ${_name(blocking)} scelga',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            const Text(
              'La bustina ti arriva appena il vicino ha preso la sua carta.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white60),
            ),
            if (picking.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('Stanno scegliendo: ${picking.join(', ')}',
                  textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70)),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_sealedReady) {
      final packs = _sealedPacks;
      return packs == null
          ? Sealed.deckScreen(set: _set!, saved: _saved!, store: widget.drafts, cardPool: _pool)
          : Sealed.openingScreen(
              set: _set!, packs: packs, saved: _saved!, store: widget.drafts, cardPool: _pool);
    }
    final draft = _draft;
    if (draft == null) {
      return Scaffold(
        appBar: AppBar(title: Text('Stanza ${widget.code}')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: _error == null
                ? const Column(mainAxisSize: MainAxisSize.min, children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text('Preparo il tavolo...'),
                  ])
                : Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: _load, child: const Text('Riprova')),
                  ]),
          ),
        ),
      );
    }
    return DraftScreen(
      set: _set!,
      draft: draft,
      saved: _saved,
      store: widget.drafts,
      cardPool: _pool,
      changes: _changes.stream,
      onPicked: (pick, index) => _send(draft, index, pick),
      waitingBuilder: _waiting,
      exitMessage: 'Puoi rientrare quando vuoi dalla pagina dell\'espansione o con il codice '
          '${widget.code}. Intanto gli amici aspettano la tua scelta.',
    );
  }
}
