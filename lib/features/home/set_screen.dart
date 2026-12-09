import 'package:material_ui/material_ui.dart';

import '../../core/booster/booster_generator.dart';
import '../../core/booster/card_pool.dart';
import '../../core/sets/set_definition.dart';
import '../../data/card_repository.dart';
import '../../data/drafts/draft_store.dart';
import '../draft/deck_builder_screen.dart';
import '../draft/draft_screen.dart';
import '../../core/draft/draft_rules.dart';
import '../../core/draft/local_draft.dart';
import '../../core/draft/saved_draft.dart';
import '../draft/draft_setup_screen.dart';
import '../../data/online/room_service.dart';
import '../online/online_draft_screen.dart';
import '../online/online_start_screen.dart';
import '../pack_opening/pack_opening_screen.dart';
import '../sealed/sealed_flow.dart';

/// Dettaglio di un'espansione: download dei dati e apertura bustine.
class SetScreen extends StatefulWidget {
  const SetScreen({super.key, required this.set, required this.repository, this.drafts});

  final SetDefinition set;
  final CardRepository repository;
  final DraftStore? drafts;

  @override
  State<SetScreen> createState() => _SetScreenState();
}

class _SetScreenState extends State<SetScreen> {
  /// Il set, eventualmente con la composizione reale di MTGJSON al posto di
  /// quella standard.
  late SetDefinition _set = widget.set;
  CardPool? _pool;
  String? _status;
  String? _error;
  bool _busy = false;
  List<SavedDraft> _saved = const [];

  @override
  void initState() {
    super.initState();
    _load();
    _loadSaved();
  }

  Future<void> _loadSaved() async {
    final store = widget.drafts;
    if (store == null) return;
    final list = await store.list(setCode: _set.code);
    if (mounted) setState(() => _saved = list);
  }

  /// Apre una schermata e, al ritorno, ricarica i draft salvati.
  Future<void> _push(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    await _loadSaved();
  }

  void _openSaved(SavedDraft saved) {
    final pool = _pool;
    if (saved.finished) {
      _push(DeckBuilderScreen(
          set: _set, saved: saved, store: widget.drafts, cardPool: pool));
      return;
    }
    if (saved.isOnline) {
      if (RoomService.instance == null) return;
      _push(OnlineDraftScreen(
          code: saved.roomCode!, repository: widget.repository, drafts: widget.drafts, cardPool: pool));
      return;
    }
    if (pool == null) return;
    try {
      final draft = LocalDraft.replay(
        pool,
        DraftConfig(players: saved.players, packsPerPlayer: saved.packsPerPlayer, seed: saved.seed),
        saved.picks,
      );
      _push(DraftScreen(
          set: _set, draft: draft, saved: saved, store: widget.drafts, cardPool: pool));
    } catch (_) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Impossibile riprendere questo draft: i dati delle carte sono cambiati.')));
    }
  }

  Future<void> _deleteSaved(SavedDraft saved) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Eliminare questo draft?'),
        content: const Text('Carte scelte e mazzo verranno cancellati.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annulla')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Elimina')),
        ],
      ),
    );
    if (ok != true) return;
    await widget.drafts?.delete(saved.id);
    await _loadSaved();
  }

  static String _date(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
  }

  Future<void> _load({bool forceDownload = false}) async {
    setState(() {
      _busy = true;
      _error = null;
      _status = forceDownload ? 'Aggiorno i dati da Scryfall...' : 'Carico le carte...';
    });
    try {
      if (_set.generic) {
        setState(() => _status = 'Cerco la composizione reale della bustina...');
        final real = await widget.repository.withRealBooster(_set);
        if (mounted) setState(() => _set = real);
      }
      if (forceDownload) {
        await widget.repository.download(_set,
            onProgress: (m) => setState(() => _status = m));
      }
      final pool = await widget.repository.loadPool(_set,
          onProgress: (m) => setState(() => _status = m));
      setState(() => _pool = pool);
    } catch (e) {
      setState(() => _error =
          'Impossibile caricare le carte. Serve una connessione internet al primo avvio.\n$e');
    } finally {
      setState(() {
        _busy = false;
        _status = null;
      });
    }
  }

  Future<void> _prefetch() async {
    final pool = _pool;
    if (pool == null) return;
    setState(() => _busy = true);
    await widget.repository.prefetchImages(pool,
        onProgress: (d, t) => setState(() => _status = 'Immagini $d / $t'));
    setState(() {
      _busy = false;
      _status = null;
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Immagini salvate: ora funziona anche offline')));
    }
  }

  /// Sealed da solo: 6 bustine, poi il mazzo. Si salva come un draft.
  void _sealed() {
    final pool = _pool!;
    final now = DateTime.now();
    final packs = BoosterGenerator(pool).generateMany(DraftFormat.sealed.packsPerPlayer);
    final saved = Sealed.newSaved(
      id: 'sealed-${now.millisecondsSinceEpoch}',
      set: _set,
      packs: packs,
      seed: now.millisecondsSinceEpoch & 0x7fffffff,
    );
    widget.drafts?.save(saved);
    _push(Sealed.openingScreen(
        set: _set, packs: packs, saved: saved, store: widget.drafts, cardPool: pool));
  }

  void _open(int count) {
    final packs = BoosterGenerator(_pool!).generateMany(count);
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => PackOpeningScreen(set: _set, packs: packs),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final pool = _pool;
    return Scaffold(
      appBar: AppBar(
        title: Text(_set.name),
        actions: [
          IconButton(
            tooltip: 'Aggiorna dati carte',
            onPressed: _busy ? null : () => _load(forceDownload: true),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_busy) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: 8),
            Text(_status ?? ''),
            const SizedBox(height: 16),
          ],
          if (_error != null)
            Card(
              color: Theme.of(context).colorScheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(children: [
                  Text(_error!),
                  TextButton(onPressed: _load, child: const Text('Riprova')),
                ]),
              ),
            ),
          if (_set.recipeSource == 'mtgjson')
            Card(
              child: ListTile(
                leading: const Icon(Icons.verified_outlined),
                title: const Text('Bustina reale'),
                subtitle: Text('Composizione della bustina originale (${_set.cardsPerPack} carte), '
                    'da MTGJSON.'),
              ),
            ),
          if (_set.generic)
            Card(
              child: ListTile(
                leading: const Icon(Icons.info_outline),
                title: const Text('Bustina standard'),
                subtitle: Text('Composizione calcolata dalle rarita\' (${_set.cardsPerPack} carte): '
                    'per i set piu\' vecchi la bustina vera poteva essere un po\' diversa.'),
              ),
            ),
          if (pool != null) ...[
            FilledButton.icon(
              onPressed: _busy ? null : () => _open(1),
              icon: const Icon(Icons.redeem),
              label: const Text('Apri una bustina'),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _busy ? null : _sealed,
              icon: const Icon(Icons.inventory_2),
              label: const Text('Sealed da solo: 6 bustine e mazzo'),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () => _push(
                      DraftSetupScreen(set: _set, pool: pool, store: widget.drafts)),
              icon: const Icon(Icons.groups),
              label: const Text('Booster draft contro i bot'),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () => _push(OnlineStartScreen(
                      repository: widget.repository,
                      drafts: widget.drafts,
                      set: _set,
                      pool: pool)),
              icon: const Icon(Icons.wifi),
              label: const Text('Crea una stanza (draft o sealed con gli amici)'),
            ),
            const SizedBox(height: 8),
            if (_saved.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('I tuoi draft', style: Theme.of(context).textTheme.titleMedium),
              for (final s in _saved)
                Card(
                  child: ListTile(
                    leading: Icon(s.finished ? Icons.style : (s.isOnline ? Icons.wifi : Icons.hourglass_top)),
                    title: Text(s.isSealed
                        ? 'Sealed del ${_date(s.createdAt)}'
                        : s.finished
                        ? 'Mazzo del ${_date(s.createdAt)}'
                        : 'Draft in corso del ${_date(s.createdAt)}'),
                    subtitle: Text([
                      if (s.isOnline) 'Online, stanza ${s.roomCode}',
                      s.finished
                          ? (s.isSealed
                              ? '${s.pool.length} carte · ${s.packsPerPlayer} bustine · tocca per mazzo e prova'
                              : '${s.pool.length} carte · ${s.players} giocatori · tocca per mazzo e prova')
                          : '${s.pool.length} carte scelte · ${s.players} giocatori · tocca per riprendere',
                    ].join(' · ')),
                    onTap: _busy ? null : () => _openSaved(s),
                    trailing: IconButton(
                      tooltip: 'Elimina',
                      onPressed: () => _deleteSaved(s),
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ),
                ),
              const SizedBox(height: 8),
            ],
            TextButton.icon(
              onPressed: _busy ? null : _prefetch,
              icon: const Icon(Icons.download_for_offline),
              label: const Text('Scarica le immagini per giocare offline'),
            ),
            const SizedBox(height: 16),
            ExpansionTile(
              title: const Text('Dettagli dati del set'),
              children: [
                for (final e in pool.poolSizes.entries)
                  ListTile(dense: true, title: Text(e.key), trailing: Text('${e.value}')),
                for (final d in pool.diagnostics)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.info_outline, size: 18),
                    title: Text(d),
                  ),
                for (final n in _set.notes)
                  ListTile(dense: true, title: Text(n, style: const TextStyle(fontSize: 12))),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
