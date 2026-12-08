import 'package:material_ui/material_ui.dart';

import '../../core/draft/goldfish.dart';
import '../../core/models/booster_pack.dart';
import '../../core/models/mtg_card.dart';
import '../pack_opening/widgets/card_image.dart';
import 'widgets/pool_grid.dart';

/// Prova del mazzo da soli: mano iniziale, mulligan, pescate e turni.
class PlaytestScreen extends StatefulWidget {
  const PlaytestScreen({super.key, required this.deck, this.game});

  final List<MtgCard> deck;

  /// Per i test: partita con mescolata prestabilita.
  final Goldfish? game;

  @override
  State<PlaytestScreen> createState() => _PlaytestScreenState();
}

class _PlaytestScreenState extends State<PlaytestScreen> {
  late final Goldfish _g = widget.game ?? Goldfish(widget.deck);

  void _show(MtgCard card) => showCardFull(context, PackCard(card: card, slotLabel: ''));

  void _tapHand(int i) {
    setState(() {
      if (_g.mustBottom) {
        _g.putOnBottom(i);
      } else if (_g.turn > 0) {
        _g.play(i);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lands = [
      for (var i = 0; i < _g.battlefield.length; i++)
        if (_g.battlefield[i].card.isLand) i,
    ];
    final others = [
      for (var i = 0; i < _g.battlefield.length; i++)
        if (!_g.battlefield[i].card.isLand) i,
    ];

    return Scaffold(
      backgroundColor: const Color(0xFF10141A),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(_g.turn == 0 ? 'Mano iniziale' : 'Turno ${_g.turn}'),
        actions: [
          IconButton(
            tooltip: 'Nuova partita',
            onPressed: () => setState(_g.newGame),
            icon: const Icon(Icons.restart_alt),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Wrap(spacing: 8, runSpacing: 4, children: [
                Chip(
                    avatar: const Icon(Icons.layers, size: 16),
                    label: Text('Mazzo ${_g.library.length}'),
                    visualDensity: VisualDensity.compact),
                Chip(
                    avatar: const Icon(Icons.landscape, size: 16),
                    label: Text('Terre ${_g.untappedLands}/${_g.lands}'),
                    visualDensity: VisualDensity.compact),
                if (_g.graveyard.isNotEmpty)
                  ActionChip(
                      avatar: const Icon(Icons.delete_outline, size: 16),
                      label: Text('Cimitero ${_g.graveyard.length}'),
                      onPressed: () => showPoolSheet(context, [
                            for (final c in _g.graveyard) PackCard(card: c, slotLabel: ''),
                          ]),
                      visualDensity: VisualDensity.compact),
                if (_g.mulligans > 0)
                  Chip(label: Text('Mulligan ${_g.mulligans}'), visualDensity: VisualDensity.compact),
              ]),
            ),
            // Campo di battaglia.
            Expanded(
              child: _g.battlefield.isEmpty
                  ? Center(
                      child: Text(
                        _g.turn == 0
                            ? 'Decidi se tenere la mano o fare mulligan.'
                            : 'Tocca una carta in mano per giocarla.\n'
                                'Tocca una carta sul campo per tapparla, tienila premuta per riprenderla in mano.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white54),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.all(8),
                      children: [
                        if (others.isNotEmpty) _battlefieldRow(others),
                        if (lands.isNotEmpty) _battlefieldRow(lands),
                      ],
                    ),
            ),
            if (_g.mustBottom)
              _banner(theme, 'Tocca ${_g.toBottom == 1 ? '1 carta' : '${_g.toBottom} carte'} '
                  'da mettere in fondo al mazzo'),
            // Mano.
            SizedBox(
              height: 150,
              child: _g.hand.isEmpty
                  ? const Center(
                      child: Text('Nessuna carta in mano', style: TextStyle(color: Colors.white54)))
                  : ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      itemCount: _g.hand.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 6),
                      itemBuilder: (context, i) => GestureDetector(
                        key: ValueKey('hand-$i'),
                        onTap: () => _tapHand(i),
                        onLongPress: () => _show(_g.hand[i]),
                        child: SizedBox(width: 105, child: CardImage(card: _g.hand[i])),
                      ),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: _g.choosingHand
                  ? Row(children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => setState(_g.mulligan),
                          child: const Text('Mulligan'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: () => setState(_g.keep),
                          child: const Text('Tengo la mano'),
                        ),
                      ),
                    ])
                  : Row(children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _g.turn == 0 || _g.library.isEmpty
                              ? null
                              : () => setState(() => _g.draw()),
                          icon: const Icon(Icons.add_card),
                          label: const Text('Pesca'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _g.turn == 0 ? null : () => setState(_g.nextTurn),
                          icon: const Icon(Icons.skip_next),
                          label: const Text('Turno successivo'),
                        ),
                      ),
                    ]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _banner(ThemeData theme, String text) => Container(
        width: double.infinity,
        color: theme.colorScheme.primaryContainer,
        padding: const EdgeInsets.all(8),
        child: Text(text, textAlign: TextAlign.center),
      );

  Widget _battlefieldRow(List<int> indexes) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final i in indexes)
              GestureDetector(
                key: ValueKey('bf-$i'),
                onTap: () => setState(() => _g.toggleTap(i)),
                onLongPress: () => setState(() => _g.returnToHand(i)),
                child: AnimatedRotation(
                  turns: _g.battlefield[i].tapped ? 0.25 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: Opacity(
                    opacity: _g.battlefield[i].tapped ? 0.7 : 1,
                    child: SizedBox(width: 72, child: CardImage(card: _g.battlefield[i].card)),
                  ),
                ),
              ),
          ],
        ),
      );
}
