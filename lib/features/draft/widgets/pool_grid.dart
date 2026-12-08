import 'package:material_ui/material_ui.dart';

import '../../../core/models/booster_pack.dart';
import '../../pack_opening/widgets/card_image.dart';

/// Ordine per colore: bianco, blu, nero, rosso, verde, multicolore,
/// incolore, terre. A parita', per valore di mana.
int compareForPool(PackCard a, PackCard b) {
  int group(PackCard p) {
    final c = p.card;
    if (c.isLand) return 7;
    final colors = c.colors;
    if (colors.isEmpty) return 6;
    if (colors.length > 1) return 5;
    return const ['W', 'U', 'B', 'R', 'G'].indexOf(colors.first);
  }

  final g = group(a).compareTo(group(b));
  if (g != 0) return g;
  final m = a.card.manaValue.compareTo(b.card.manaValue);
  return m != 0 ? m : a.card.name.compareTo(b.card.name);
}

/// Griglia di carte (pool del draft, mazzo, panchina) da usare in un
/// [CustomScrollView]. Toccando una carta si chiama [onTap].
class PoolSliverGrid extends StatelessWidget {
  const PoolSliverGrid({super.key, required this.cards, this.onTap, this.maxExtent = 110});

  final List<PackCard> cards;
  final ValueChanged<int>? onTap;
  final double maxExtent;

  @override
  Widget build(BuildContext context) {
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      sliver: SliverGrid.builder(
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: maxExtent,
          childAspectRatio: 488 / 680,
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
        ),
        itemCount: cards.length,
        itemBuilder: (context, i) => GestureDetector(
          onTap: onTap == null ? () => showCardFull(context, cards[i]) : () => onTap!(i),
          onLongPress: () => showCardFull(context, cards[i]),
          child: CardImage(card: cards[i].card, foil: cards[i].foil),
        ),
      ),
    );
  }
}

/// Mostra una carta a tutto schermo.
void showCardFull(BuildContext context, PackCard pc) {
  showDialog<void>(
    context: context,
    barrierColor: Colors.black87,
    builder: (dialogContext) => GestureDetector(
      onTap: () => Navigator.of(dialogContext).pop(),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: CardImage(card: pc.card, foil: pc.foil, large: true),
        ),
      ),
    ),
  );
}

/// Pannello dal basso con le carte scelte finora.
void showPoolSheet(BuildContext context, List<PackCard> pool) {
  final sorted = List.of(pool)..sort(compareForPool);
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (context, controller) => CustomScrollView(
        controller: controller,
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text('Le tue carte (${pool.length})',
                  style: Theme.of(context).textTheme.titleMedium),
            ),
          ),
          if (pool.isEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Non hai ancora scelto nessuna carta.'),
              ),
            )
          else
            PoolSliverGrid(cards: sorted),
        ],
      ),
    ),
  );
}
