import 'package:material_ui/material_ui.dart';

import '../../../core/models/booster_pack.dart';
import 'card_image.dart';

/// Scorrimento orizzontale delle carte della bustina, con la carta al
/// centro ingrandita. Toccando una carta la si vede a tutto schermo.
///
/// [actionBuilder] permettera' di aggiungere il pulsante "Scegli" nel draft.
class CardCarousel extends StatefulWidget {
  const CardCarousel({super.key, required this.cards, this.actionBuilder, this.onPageChanged});

  final List<PackCard> cards;
  final Widget Function(BuildContext context, PackCard card)? actionBuilder;
  final ValueChanged<int>? onPageChanged;

  @override
  State<CardCarousel> createState() => _CardCarouselState();
}

class _CardCarouselState extends State<CardCarousel> {
  final _controller = PageController(viewportFraction: 0.78);
  double _page = 0;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() => _page = _controller.page ?? 0));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final index = _page.round().clamp(0, widget.cards.length - 1);
    final current = widget.cards[index];
    return Column(
      children: [
        Expanded(
          child: PageView.builder(
            controller: _controller,
            itemCount: widget.cards.length,
            onPageChanged: widget.onPageChanged,
            itemBuilder: (context, i) {
              final distance = (_page - i).abs().clamp(0.0, 1.0);
              final pc = widget.cards[i];
              return Center(
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.001)
                    ..rotateY((_page - i).clamp(-1.0, 1.0) * 0.35)
                    ..scaleByDouble(1 - distance * 0.15, 1 - distance * 0.15, 1, 1),
                  child: GestureDetector(
                    onTap: () => _showFull(context, pc),
                    child: Hero(
                      tag: 'card-$i-${pc.card.id}',
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: CardImage(card: pc.card, foil: pc.foil),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        _CardInfo(card: current, index: index, total: widget.cards.length),
        if (widget.actionBuilder != null) widget.actionBuilder!(context, current),
        const SizedBox(height: 12),
      ],
    );
  }

  void _showFull(BuildContext context, PackCard pc) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (_) => GestureDetector(
        onTap: () => Navigator.of(context).pop(),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: InteractiveViewer(
              child: CardImage(card: pc.card, foil: pc.foil, large: true),
            ),
          ),
        ),
      ),
    );
  }
}

class _CardInfo extends StatelessWidget {
  const _CardInfo({required this.card, required this.index, required this.total});

  final PackCard card;
  final int index;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(card.card.name,
            style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          alignment: WrapAlignment.center,
          children: [
            Chip(
              label: Text(card.card.rarity.label),
              backgroundColor: rarityColor(card.card.rarity).withValues(alpha: 0.3),
              visualDensity: VisualDensity.compact,
            ),
            if (card.foil)
              const Chip(
                  avatar: Icon(Icons.auto_awesome, size: 16),
                  label: Text('Foil'),
                  visualDensity: VisualDensity.compact),
            Chip(label: Text('${index + 1} / $total'), visualDensity: VisualDensity.compact),
          ],
        ),
      ],
    );
  }
}
