import 'dart:math';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/sets/set_definition.dart';

/// La bustina chiusa: la foto ufficiale del prodotto se il set ne ha una
/// (scaricata da internet e salvata in cache), altrimenti una bustina
/// disegnata nei colori del set.
class PackArt extends StatelessWidget {
  const PackArt({super.key, required this.set});

  final SetDefinition set;

  @override
  Widget build(BuildContext context) => packPhoto(set, DrawnPack(set: set));
}

/// Foto della bustina di [set] (ritagliata se il set lo chiede), oppure
/// [fallback] se non c'e' o non si carica.
Widget packPhoto(SetDefinition set, Widget fallback) {
  final url = set.packImageUrl;
  if (url == null) return fallback;
  final crop = set.packImageCrop;
  return CachedNetworkImage(
    imageUrl: url,
    fadeInDuration: Duration.zero,
    placeholder: (_, _) => fallback,
    errorWidget: (_, _, _) => fallback,
    imageBuilder: (_, provider) => crop == null || crop.length != 4
        ? Image(image: provider, fit: set.packImageFill ? BoxFit.fill : BoxFit.contain)
        : _Cropped(crop: crop, child: Image(image: provider, fit: BoxFit.fill)),
  );
}

/// Mostra solo la parte [crop] (frazioni sinistra, alto, destra, basso)
/// del figlio, allargata a tutto lo spazio disponibile.
class _Cropped extends StatelessWidget {
  const _Cropped({required this.crop, required this.child});

  final List<double> crop;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final fullW = box.maxWidth / (crop[2] - crop[0]);
        final fullH = box.maxHeight / (crop[3] - crop[1]);
        return ClipRect(
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: fullW,
            maxWidth: fullW,
            minHeight: fullH,
            maxHeight: fullH,
            child: Transform.translate(
              offset: Offset(-crop[0] * fullW, -crop[1] * fullH),
              child: SizedBox(width: fullW, height: fullH, child: child),
            ),
          ),
        );
      });
}

/// Bustina disegnata in codice: gradiente nei colori del set, bordi
/// seghettati e nome dell'espansione.
class DrawnPack extends StatelessWidget {
  const DrawnPack({super.key, required this.set});

  final SetDefinition set;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _PackPainter(set),
      // Il contenuto e' disegnato a misura fissa e poi scalato: va bene su
      // qualsiasi dimensione di schermo.
      child: FittedBox(
        child: SizedBox(
          width: 260,
          height: 520,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
            child: Column(
              children: [
                const SizedBox(height: 40),
                Text(
                  set.name.toUpperCase(),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(set.accentColor),
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 2,
                    shadows: const [
                      Shadow(blurRadius: 12, color: Colors.black),
                    ],
                  ),
                ),
                const Spacer(),
                _Symbol(set: set),
                const Spacer(),
                Text(
                  set.boosterName.toUpperCase(),
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 4,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${set.cardsPerPack} carte Magic',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.7)),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Simbolo dell'espansione al centro della bustina disegnata.
class _Symbol extends StatelessWidget {
  const _Symbol({required this.set});
  final SetDefinition set;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(Icons.auto_awesome, size: 72, color: Color(set.accentColor));
    final url = set.symbolUrl;
    if (url == null) return icon;
    return Container(
      width: 120,
      height: 120,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white.withValues(alpha: 0.9),
        boxShadow: const [BoxShadow(blurRadius: 16, color: Colors.black54)],
      ),
      child: SvgPicture.network(
        url,
        colorFilter: const ColorFilter.mode(Colors.black, BlendMode.srcIn),
        placeholderBuilder: (_) => icon,
        errorBuilder: (_, _, _) => icon,
      ),
    );
  }
}

class _PackPainter extends CustomPainter {
  _PackPainter(this.set);
  final SetDefinition set;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final body = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(set.primaryColor),
          Color(set.secondaryColor),
          Color(set.primaryColor),
        ],
      ).createShader(rect);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(6)),
      body,
    );

    // "Frattura": linee luminose che attraversano la bustina.
    final rnd = Random(set.code.hashCode);
    final crack = Paint()
      ..color = Color(set.accentColor).withValues(alpha: 0.35)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < 6; i++) {
      final path = Path()
        ..moveTo(rnd.nextDouble() * size.width, size.height * 0.2);
      for (var j = 0; j < 6; j++) {
        path.lineTo(
          rnd.nextDouble() * size.width,
          size.height * (0.2 + 0.13 * (j + 1)),
        );
      }
      canvas.drawPath(path, crack);
    }

    // Saldature seghettate sopra e sotto.
    final crimp = Paint()..color = Colors.black.withValues(alpha: 0.25);
    const h = 18.0;
    for (final top in [true, false]) {
      final y0 = top ? 0.0 : size.height - h;
      canvas.drawRect(Rect.fromLTWH(0, y0, size.width, h), crimp);
      final lines = Paint()
        ..color = Colors.white.withValues(alpha: 0.15)
        ..strokeWidth = 1;
      for (double x = 4; x < size.width; x += 6) {
        canvas.drawLine(Offset(x, y0 + 2), Offset(x, y0 + h - 2), lines);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PackPainter old) => old.set != set;
}

/// Miniatura della bustina: la foto ufficiale, o un riquadro nei colori del set.
class PackThumbnail extends StatelessWidget {
  const PackThumbnail({super.key, required this.set, this.height = 96});

  final SetDefinition set;
  final double height;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(set.primaryColor), Color(set.secondaryColor)],
        ),
      ),
    );
    return SizedBox(
      height: height,
      width: height * set.packAspectRatio,
      child: packPhoto(set, fallback),
    );
  }
}
