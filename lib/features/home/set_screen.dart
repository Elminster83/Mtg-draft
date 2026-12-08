import 'package:material_ui/material_ui.dart';

import '../../core/booster/booster_generator.dart';
import '../../core/booster/card_pool.dart';
import '../../core/sets/set_definition.dart';
import '../../data/card_repository.dart';
import '../../core/draft/draft_rules.dart';
import '../draft/draft_setup_screen.dart';
import '../pack_opening/pack_opening_screen.dart';

/// Dettaglio di un'espansione: download dei dati e apertura bustine.
class SetScreen extends StatefulWidget {
  const SetScreen({super.key, required this.set, required this.repository});

  final SetDefinition set;
  final CardRepository repository;

  @override
  State<SetScreen> createState() => _SetScreenState();
}

class _SetScreenState extends State<SetScreen> {
  CardPool? _pool;
  String? _status;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool forceDownload = false}) async {
    setState(() {
      _busy = true;
      _error = null;
      _status = forceDownload ? 'Aggiorno i dati da Scryfall...' : 'Carico le carte...';
    });
    try {
      if (forceDownload) {
        await widget.repository.download(widget.set,
            onProgress: (m) => setState(() => _status = m));
      }
      final pool = await widget.repository.loadPool(widget.set,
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

  void _open(int count) {
    final packs = BoosterGenerator(_pool!).generateMany(count);
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => PackOpeningScreen(set: widget.set, packs: packs),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final pool = _pool;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.set.name),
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
          if (pool != null) ...[
            FilledButton.icon(
              onPressed: _busy ? null : () => _open(1),
              icon: const Icon(Icons.redeem),
              label: const Text('Apri una bustina'),
            ),
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              onPressed: _busy ? null : () => _open(DraftFormat.sealed.packsPerPlayer),
              icon: const Icon(Icons.inventory_2),
              label: const Text('Apri 6 bustine (prova sealed)'),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _busy
                  ? null
                  : () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => DraftSetupScreen(set: widget.set, pool: pool),
                      )),
              icon: const Icon(Icons.groups),
              label: const Text('Booster draft contro i bot'),
            ),
            const SizedBox(height: 8),
            const OutlinedButton(
              onPressed: null,
              child: Text('Draft con gli amici (in arrivo)'),
            ),
            const SizedBox(height: 8),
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
                for (final n in widget.set.notes)
                  ListTile(dense: true, title: Text(n, style: const TextStyle(fontSize: 12))),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
