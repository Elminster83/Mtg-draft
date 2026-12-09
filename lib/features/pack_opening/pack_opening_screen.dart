import 'package:material_ui/material_ui.dart';

import '../../core/models/booster_pack.dart';
import '../../core/sets/set_definition.dart';
import 'widgets/card_carousel.dart';
import 'widgets/card_image.dart';
import 'widgets/pack_tear_opener.dart';

/// Apre una o piu' bustine in sequenza: strappo, scorrimento delle carte e,
/// alla fine, il riepilogo di tutte le carte aperte.
class PackOpeningScreen extends StatefulWidget {
  const PackOpeningScreen({
    super.key,
    required this.set,
    required this.packs,
    this.onDone,
    this.doneLabel = 'Continua',
  });

  final SetDefinition set;
  final List<BoosterPack> packs;

  /// Se presente, nel riepilogo compare un pulsante per andare avanti (per
  /// esempio alla costruzione del mazzo nel sealed). Si puo' anche saltare
  /// l'apertura delle bustine dal menu in alto.
  final void Function(BuildContext context)? onDone;
  final String doneLabel;

  @override
  State<PackOpeningScreen> createState() => _PackOpeningScreenState();
}

enum _Stage { sealed, browsing, summary }

class _PackOpeningScreenState extends State<PackOpeningScreen> {
  int _packIndex = 0;
  _Stage _stage = _Stage.sealed;

  BoosterPack get _pack => widget.packs[_packIndex];
  bool get _isLast => _packIndex == widget.packs.length - 1;

  void _next() {
    setState(() {
      if (_isLast) {
        _stage = _Stage.summary;
      } else {
        _packIndex++;
        _stage = _Stage.sealed;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.packs.length;
    return Scaffold(
      backgroundColor: const Color(0xFF121016),
      appBar: AppBar(
        title: Text(_stage == _Stage.summary
            ? 'Le tue carte'
            : total > 1
                ? 'Bustina ${_packIndex + 1} di $total'
                : widget.set.name),
        backgroundColor: Colors.transparent,
        actions: [
          if (widget.onDone != null && _stage != _Stage.summary)
            TextButton(
              onPressed: () => setState(() => _stage = _Stage.summary),
              child: const Text('Salta'),
            ),
        ],
      ),
      body: SafeArea(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 400),
          child: switch (_stage) {
            _Stage.sealed => Column(
                key: ValueKey('sealed-$_packIndex'),
                children: [
                  Expanded(
                    child: PackTearOpener(
                      set: widget.set,
                      pack: _pack,
                      onOpened: () => setState(() => _stage = _Stage.browsing),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Scorri il dito sul bordo della bustina per strapparla (o toccala)',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white70),
                    ),
                  ),
                ],
              ),
            _Stage.browsing => Column(
                key: ValueKey('browse-$_packIndex'),
                children: [
                  Expanded(child: CardCarousel(cards: _pack.cards)),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                    child: FilledButton.icon(
                      onPressed: _next,
                      icon: Icon(_isLast ? Icons.grid_view : Icons.redeem),
                      label: Text(_isLast ? 'Vedi tutte le carte' : 'Apri la prossima bustina'),
                    ),
                  ),
                ],
              ),
            _Stage.summary => widget.onDone == null
                ? _Summary(packs: widget.packs)
                : Column(
                    key: const ValueKey('summary'),
                    children: [
                      Expanded(child: _Summary(packs: widget.packs)),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                        child: FilledButton.icon(
                          key: const Key('pack-opening-done'),
                          onPressed: () => widget.onDone!(context),
                          icon: const Icon(Icons.style),
                          label: Text(widget.doneLabel),
                        ),
                      ),
                    ],
                  ),
          },
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.packs});
  final List<BoosterPack> packs;

  @override
  Widget build(BuildContext context) {
    final cards = [for (final p in packs) ...p.cards]
      ..sort((a, b) => b.card.rarity.index.compareTo(a.card.rarity.index));
    return GridView.builder(
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 140,
        childAspectRatio: 488 / 680,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
      ),
      itemCount: cards.length,
      itemBuilder: (_, i) => CardImage(card: cards[i].card, foil: cards[i].foil),
    );
  }
}
