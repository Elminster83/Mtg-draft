import 'package:material_ui/material_ui.dart';

import '../../core/game/game_board.dart';
import '../../core/models/booster_pack.dart';
import '../../core/models/mtg_card.dart';
import '../draft/widgets/pool_grid.dart';
import '../pack_opening/widgets/card_image.dart';

/// Retro della carta (faccia in giu' o mano/grimorio dell'avversario).
class CardBack extends StatelessWidget {
  const CardBack({super.key, this.label});

  final String? label;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 488 / 680,
    child: Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        gradient: const LinearGradient(
          colors: [Color(0xFF4A2C14), Color(0xFF1E120A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: const Color(0xFF8A6A3A), width: 2),
      ),
      alignment: Alignment.center,
      child: label == null
          ? const Icon(Icons.auto_awesome, color: Color(0xFFCFAE6A))
          : Text(
              label!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFFCFAE6A), fontWeight: FontWeight.bold),
            ),
    ),
  );
}

/// Una carta sul tavolo: si piega quando e' tappata e mostra i segnalini.
class TableCardTile extends StatelessWidget {
  const TableCardTile({
    super.key,
    required this.card,
    required this.state,
    this.width = 64,
    this.onTap,
    this.onLongPress,
  });

  /// Null se a faccia in giu' e non la si puo' vedere.
  final MtgCard? card;
  final TableCard state;
  final double width;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final height = width * 680 / 488;
    final face = state.faceDown || card == null
        ? Stack(
            children: [
              const CardBack(),
              if (card != null)
                Positioned(
                  left: 2,
                  right: 2,
                  bottom: 2,
                  child: Text(
                    card!.name,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 8, color: Colors.white70),
                  ),
                ),
            ],
          )
        : CardImage(card: card!);
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: SizedBox(
        // Tappata occupa lo spazio in orizzontale.
        width: state.tapped ? height : width,
        height: state.tapped ? width : height,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            RotatedBox(
              quarterTurns: state.tapped ? 1 : 0,
              child: SizedBox(width: width, height: height, child: face),
            ),
            if (state.counters.isNotEmpty)
              Positioned(
                top: 2,
                right: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final e in state.counters.entries)
                      Container(
                        margin: const EdgeInsets.only(bottom: 2),
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                        decoration: BoxDecoration(
                          color: e.key == '-1/-1' ? Colors.red.shade800 : Colors.black87,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.amber, width: 1),
                        ),
                        child: Text(
                          e.key == '+1/+1' || e.key == '-1/-1'
                              ? '${e.key[0]}${e.value}/${e.key[0]}${e.value}'
                              : '${_short(e.key)} ${e.value}',
                          style: const TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  static String _short(String kind) => switch (kind) {
    'loyalty' => 'F',
    'charge' => 'C',
    'other' => '•',
    _ => kind,
  };
}

/// Carta grande a tutto schermo.
void showGameCard(BuildContext context, MtgCard card) => showCardFull(context, PackCard(card: card, slotLabel: ''));

/// Griglia di carte in un foglio dal basso (cimitero, esilio, mano mostrata...).
Future<int?> showCardsSheet(
  BuildContext context, {
  required String title,
  required List<MtgCard> cards,
  String? hint,
}) => showModalBottomSheet<int>(
  context: context,
  isScrollControlled: true,
  builder: (context) => DraggableScrollableSheet(
    expand: false,
    initialChildSize: 0.6,
    maxChildSize: 0.95,
    builder: (context, controller) => Column(
      children: [
        ListTile(title: Text(title), subtitle: hint == null ? null : Text(hint)),
        Expanded(
          child: cards.isEmpty
              ? const Center(child: Text('Nessuna carta'))
              : GridView.builder(
                  controller: controller,
                  padding: const EdgeInsets.all(8),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 110,
                    childAspectRatio: 488 / 680,
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 6,
                  ),
                  itemCount: cards.length,
                  itemBuilder: (context, i) => GestureDetector(
                    key: ValueKey('sheet-card-$i'),
                    onTap: () => Navigator.pop(context, i),
                    onLongPress: () => showGameCard(context, cards[i]),
                    child: CardImage(card: cards[i]),
                  ),
                ),
        ),
      ],
    ),
  ),
);
