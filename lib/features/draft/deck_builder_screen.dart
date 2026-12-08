import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/draft/deck.dart';
import '../../core/models/booster_pack.dart';
import '../../core/sets/set_definition.dart';
import 'widgets/pool_grid.dart';

const _landLabels = {
  'W': 'Pianure (bianco)',
  'U': 'Isole (blu)',
  'B': 'Paludi (nero)',
  'R': 'Montagne (rosso)',
  'G': 'Foreste (verde)',
};

/// Costruzione del mazzo da 40 carte con le carte del draft.
/// Si tocca una carta per spostarla tra mazzo e panchina.
class DeckBuilderScreen extends StatefulWidget {
  const DeckBuilderScreen({super.key, required this.set, required this.pool});

  final SetDefinition set;
  final List<PackCard> pool;

  @override
  State<DeckBuilderScreen> createState() => _DeckBuilderScreenState();
}

class _DeckBuilderScreenState extends State<DeckBuilderScreen> {
  late LimitedDeck _deck = LimitedDeck.auto(widget.pool);

  /// Indici ordinati per colore e costo.
  List<int> _sorted(Iterable<int> indexes) =>
      indexes.toList()..sort((a, b) => compareForPool(widget.pool[a], widget.pool[b]));

  void _copy() {
    Clipboard.setData(ClipboardData(text: _deck.toText()));
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Lista del mazzo copiata')));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final main = _sorted(_deck.main);
    final side = _sorted([
      for (var i = 0; i < widget.pool.length; i++)
        if (!_deck.main.contains(i)) i,
    ]);
    final size = _deck.size;
    final ok = size >= LimitedDeck.targetSize;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Il tuo mazzo'),
        actions: [
          IconButton(
            tooltip: 'Copia la lista',
            onPressed: _copy,
            icon: const Icon(Icons.copy),
          ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Draft finito! Hai ${widget.pool.length} carte.',
                      style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 4, children: [
                    Chip(
                      avatar: Icon(ok ? Icons.check_circle : Icons.info_outline,
                          size: 18, color: ok ? Colors.green : Colors.orange),
                      label: Text('Mazzo $size / ${LimitedDeck.targetSize}'),
                    ),
                    Chip(label: Text('Terre ${_deck.landCount}')),
                    Chip(label: Text('Creature ${_deck.creatureCount}')),
                  ]),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    FilledButton.tonalIcon(
                      onPressed: () => setState(() => _deck = LimitedDeck.auto(widget.pool)),
                      icon: const Icon(Icons.auto_fix_high),
                      label: const Text('Mazzo automatico'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => setState(_deck.suggestBasics),
                      icon: const Icon(Icons.landscape),
                      label: const Text('Terre automatiche'),
                    ),
                  ]),
                  const SizedBox(height: 4),
                  Text('Tocca una carta per spostarla tra mazzo e panchina. '
                      'Tieni premuto per vederla grande.',
                      style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ),
          _header('Terre base (${_deck.basicCount})'),
          SliverList.list(children: [
            for (final c in basicLandNames.keys)
              ListTile(
                dense: true,
                title: Text(_landLabels[c]!),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    onPressed: _deck.basics[c]! > 0
                        ? () => setState(() => _deck.basics[c] = _deck.basics[c]! - 1)
                        : null,
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  SizedBox(
                    width: 28,
                    child: Text('${_deck.basics[c]}',
                        textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
                  ),
                  IconButton(
                    onPressed: () => setState(() => _deck.basics[c] = _deck.basics[c]! + 1),
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ]),
              ),
          ]),
          _header('Nel mazzo (${main.length} carte + ${_deck.basicCount} terre base)'),
          PoolSliverGrid(
            cards: [for (final i in main) widget.pool[i]],
            onTap: (pos) => setState(() => _deck.toggle(main[pos])),
          ),
          _header('Panchina (${side.length})'),
          PoolSliverGrid(
            cards: [for (final i in side) widget.pool[i]],
            onTap: (pos) => setState(() => _deck.toggle(side[pos])),
          ),
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Prossimamente: giocare la partita con questo mazzo e fare il draft con gli amici.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(String text) => SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
          child: Text(text, style: Theme.of(context).textTheme.titleSmall),
        ),
      );
}
