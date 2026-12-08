import 'package:material_ui/material_ui.dart';

import '../../core/booster/card_pool.dart';
import '../../core/draft/local_draft.dart';
import '../../core/draft/saved_draft.dart';
import '../../core/sets/set_definition.dart';
import '../../data/drafts/draft_store.dart';
import 'draft_screen.dart';

/// Impostazioni prima di iniziare un booster draft contro i bot.
class DraftSetupScreen extends StatefulWidget {
  const DraftSetupScreen({super.key, required this.set, required this.pool, this.store});

  final SetDefinition set;
  final CardPool pool;
  final DraftStore? store;

  @override
  State<DraftSetupScreen> createState() => _DraftSetupScreenState();
}

class _DraftSetupScreenState extends State<DraftSetupScreen> {
  int _players = 8;

  void _start() {
    final config = DraftConfig(
      players: _players,
      seed: DateTime.now().millisecondsSinceEpoch & 0x7fffffff,
    );
    final draft = LocalDraft.fromPool(widget.pool, config);
    final now = DateTime.now();
    final saved = SavedDraft(
      id: '${now.millisecondsSinceEpoch}',
      setCode: widget.set.code,
      setName: widget.set.name,
      createdAt: now,
      players: config.players,
      packsPerPlayer: config.packsPerPlayer,
      seed: config.seed,
    );
    widget.store?.save(saved);
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
      builder: (_) => DraftScreen(
        set: widget.set,
        draft: draft,
        saved: saved,
        store: widget.store,
        cardPool: widget.pool,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Nuovo booster draft')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text('Espansione', style: theme.textTheme.labelLarge),
          const SizedBox(height: 4),
          Text(widget.set.name, style: theme.textTheme.titleLarge),
          const SizedBox(height: 24),
          Text('Giocatori al tavolo: $_players', style: theme.textTheme.titleMedium),
          Slider(
            value: _players.toDouble(),
            min: 4,
            max: DraftConfig.maxPlayers.toDouble(),
            divisions: DraftConfig.maxPlayers - 4,
            label: '$_players',
            onChanged: (v) => setState(() => _players = v.round()),
          ),
          Text('Tu + ${_players - 1} giocatori simulati (bot)',
              style: theme.textTheme.bodyMedium),
          const SizedBox(height: 24),
          const _Rule(icon: Icons.redeem, text: '3 bustine a testa'),
          const _Rule(icon: Icons.touch_app, text: 'Scegli una carta e passi il resto'),
          const _Rule(icon: Icons.arrow_back, text: 'Bustina 1: passa a sinistra'),
          const _Rule(icon: Icons.arrow_forward, text: 'Bustina 2: passa a destra'),
          const _Rule(icon: Icons.arrow_back, text: 'Bustina 3: passa a sinistra'),
          const _Rule(icon: Icons.style, text: 'Alla fine costruisci un mazzo da 40 carte'),
          const SizedBox(height: 32),
          FilledButton.icon(
            onPressed: _start,
            icon: const Icon(Icons.play_arrow),
            label: const Text('Inizia il draft'),
          ),
        ],
      ),
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon),
        title: Text(text),
      );
}
