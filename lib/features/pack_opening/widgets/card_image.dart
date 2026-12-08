import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/mtg_card.dart';

Color rarityColor(Rarity r) {
  switch (r) {
    case Rarity.common:
      return const Color(0xFFBDBDBD);
    case Rarity.uncommon:
      return const Color(0xFF9EC3D6);
    case Rarity.rare:
      return const Color(0xFFE3C05C);
    case Rarity.mythic:
      return const Color(0xFFF07A2B);
    case Rarity.special:
    case Rarity.bonus:
      return const Color(0xFFB57EDC);
  }
}

/// Immagine di una carta (scaricata da Scryfall e salvata in cache),
/// con effetto luccicante se e' foil.
class CardImage extends StatelessWidget {
  const CardImage({super.key, required this.card, this.foil = false, this.large = false});

  final MtgCard card;
  final bool foil;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final url = large ? (card.imageLarge ?? card.imageNormal) : card.imageNormal;
    Widget image = url == null
        ? _TextCard(card: card)
        : CachedNetworkImage(
            imageUrl: url,
            fit: BoxFit.cover,
            fadeInDuration: const Duration(milliseconds: 150),
            placeholder: (_, _) => _TextCard(card: card, loading: true),
            errorWidget: (_, _, _) => _TextCard(card: card),
          );
    if (foil) image = FoilShimmer(child: image);
    return AspectRatio(
      aspectRatio: 488 / 680,
      child: ClipRRect(borderRadius: BorderRadius.circular(14), child: image),
    );
  }
}

/// Carta "disegnata" con il solo testo: usata mentre l'immagine si carica
/// o se non e' disponibile offline.
class _TextCard extends StatelessWidget {
  const _TextCard({required this.card, this.loading = false});

  final MtgCard card;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      // Nelle griglie le carte sono piccole: solo nome e costo.
      if (c.maxWidth < 150) return _compact();
      return _full();
    });
  }

  Widget _compact() {
    final color = rarityColor(card.rarity);
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [const Color(0xFF2A2633), color.withValues(alpha: 0.6)],
        ),
        border: Border.all(color: Colors.black, width: 3),
      ),
      padding: const EdgeInsets.all(4),
      child: ClipRect(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(card.name,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold, fontSize: 10)),
            if (card.manaCost.isNotEmpty)
              Text(card.manaCost,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 9)),
          ],
        ),
      ),
    );
  }

  Widget _full() {
    final color = rarityColor(card.rarity);
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [const Color(0xFF2A2633), color.withValues(alpha: 0.6)],
        ),
        border: Border.all(color: Colors.black, width: 8),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(card.name,
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
          if (card.manaCost.isNotEmpty)
            Text(card.manaCost, style: const TextStyle(color: Colors.white70)),
          const Spacer(),
          Text(card.typeLine, style: const TextStyle(color: Colors.white, fontSize: 12)),
          const SizedBox(height: 6),
          Text(card.oracleText,
              maxLines: 8,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white70, fontSize: 11)),
          const Spacer(),
          if (loading)
            const Center(
                child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2))),
        ],
      ),
    );
  }
}

/// Riflesso arcobaleno animato per le carte foil.
class FoilShimmer extends StatefulWidget {
  const FoilShimmer({super.key, required this.child});
  final Widget child;

  @override
  State<FoilShimmer> createState() => _FoilShimmerState();
}

class _FoilShimmerState extends State<FoilShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 3))
        ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(fit: StackFit.expand, children: [
      widget.child,
      IgnorePointer(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, _) {
            final t = _c.value * 3 - 1; // da -1 a 2
            return DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment(-1 + t, -1),
                  end: Alignment(t, 1),
                  colors: const [
                    Color(0x00FFFFFF),
                    Color(0x33FF00CC),
                    Color(0x4400FFFF),
                    Color(0x33FFFF00),
                    Color(0x00FFFFFF),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    ]);
  }
}
