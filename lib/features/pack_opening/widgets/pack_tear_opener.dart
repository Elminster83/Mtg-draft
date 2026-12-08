import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/booster_pack.dart';
import '../../../core/sets/set_definition.dart';
import 'card_image.dart';
import 'pack_art.dart';

/// Bustina chiusa che si apre strappando il bordo superiore.
///
/// Si strappa scorrendo il dito in orizzontale (oppure con un tocco): la
/// striscia superiore vola via, le carte escono e l'involucro scende.
class PackTearOpener extends StatefulWidget {
  const PackTearOpener({
    super.key,
    required this.set,
    required this.pack,
    required this.onOpened,
  });

  final SetDefinition set;
  final BoosterPack pack;
  final VoidCallback onOpened;

  @override
  State<PackTearOpener> createState() => _PackTearOpenerState();
}

class _PackTearOpenerState extends State<PackTearOpener>
    with SingleTickerProviderStateMixin {
  late final AnimationController _open = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onOpened();
    });

  double _tear = 0; // quanto e' stato strappato col dito (0..1)
  bool _opening = false;

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  void _startOpening() {
    if (_opening) return;
    setState(() {
      _opening = true;
      _tear = 1;
    });
    HapticFeedback.mediumImpact();
    _open.forward();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      // Il riquadro ha le stesse proporzioni della foto della bustina, cosi'
      // l'immagine lo riempie tutto e le carte restano nascoste dietro.
      final aspect = widget.set.packAspectRatio;
      final h = min(min(constraints.maxWidth * 0.8, 340.0) / aspect,
          constraints.maxHeight * 0.85);
      final w = h * aspect;
      final tearY = h * 0.11;
      final tearLine = _jaggedLine(w, tearY, widget.set.code.hashCode);
      final firstCard = widget.pack.cards.first;

      return GestureDetector(
        onTap: _startOpening,
        onHorizontalDragUpdate: _opening
            ? null
            : (d) => setState(() => _tear = (_tear + d.delta.dx.abs() / w).clamp(0, 1)),
        onHorizontalDragEnd: _opening
            ? null
            : (_) => _tear > 0.45 ? _startOpening() : setState(() => _tear = 0),
        child: Center(
          child: AnimatedBuilder(
            animation: _open,
            builder: (context, _) {
              final t = _open.value;
              final flyTop = Curves.easeOut.transform((t / 0.35).clamp(0, 1));
              final rise = Curves.easeOutBack.transform(((t - 0.25) / 0.45).clamp(0, 1));
              final drop = Curves.easeIn.transform(((t - 0.6) / 0.4).clamp(0, 1));

              return SizedBox(
                width: w,
                height: h,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Le carte dentro la bustina, che salgono.
                    // Piu' strette della bustina e invisibili finche' non si
                    // strappa: non devono mai spuntare dai bordi.
                    Positioned(
                      left: w * 0.11,
                      width: w * 0.78,
                      top: h * 0.16 - rise * h * 0.45 + drop * h * 0.35,
                      child: Opacity(
                        opacity: t == 0 ? 0 : 1,
                        child: Transform.scale(
                          scale: 1 + drop * 0.15,
                          child: _CardStack(card: CardImage(card: firstCard.card)),
                        ),
                      ),
                    ),
                    // Corpo della bustina (sotto lo strappo).
                    Transform.translate(
                      offset: Offset(0, drop * h * 1.3),
                      child: Opacity(
                        opacity: 1 - drop,
                        child: ClipPath(
                          clipper: _TearClipper(tearLine, top: false),
                          child: SizedBox(width: w, height: h, child: PackArt(set: widget.set)),
                        ),
                      ),
                    ),
                    // Striscia superiore che vola via.
                    Transform(
                      transform: Matrix4.identity()
                        ..translateByDouble(
                            flyTop * w * 0.9, -flyTop * h * 0.5 - _tear * 3, 0, 1)
                        ..rotateZ(flyTop * 0.7 + _tear * 0.02),
                      child: Opacity(
                        opacity: 1 - flyTop,
                        child: ClipPath(
                          clipper: _TearClipper(tearLine, top: true),
                          child: SizedBox(width: w, height: h, child: PackArt(set: widget.set)),
                        ),
                      ),
                    ),
                    // Linea dello strappo mentre si trascina il dito.
                    if (!_opening && _tear > 0)
                      CustomPaint(
                        size: Size(w, h),
                        painter: _TearProgressPainter(tearLine, _tear),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      );
    });
  }

  static List<Offset> _jaggedLine(double w, double y, int seed) {
    final rnd = Random(seed);
    final points = <Offset>[Offset(0, y)];
    for (double x = 10; x < w; x += 10) {
      points.add(Offset(x, y + (rnd.nextDouble() - 0.5) * 12));
    }
    points.add(Offset(w, y));
    return points;
  }
}

class _CardStack extends StatelessWidget {
  const _CardStack({required this.card});
  final Widget card;

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      for (var i = 3; i > 0; i--)
        Transform.translate(
          offset: Offset(i * 2.0, i * 3.0),
          child: AspectRatio(
            aspectRatio: 488 / 680,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: const Color(0xFF1B1B1F),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.black54),
              ),
            ),
          ),
        ),
      card,
    ]);
  }
}

class _TearClipper extends CustomClipper<Path> {
  _TearClipper(this.line, {required this.top});
  final List<Offset> line;
  final bool top;

  @override
  Path getClip(Size size) {
    final path = Path()..moveTo(line.first.dx, line.first.dy);
    for (final p in line.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    if (top) {
      path
        ..lineTo(size.width, 0)
        ..lineTo(0, 0);
    } else {
      path
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height);
    }
    return path..close();
  }

  @override
  bool shouldReclip(covariant _TearClipper old) => old.line != line || old.top != top;
}

class _TearProgressPainter extends CustomPainter {
  _TearProgressPainter(this.line, this.progress);
  final List<Offset> line;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final limit = size.width * progress;
    final path = Path()..moveTo(line.first.dx, line.first.dy);
    for (final p in line.skip(1)) {
      if (p.dx > limit) break;
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.white
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke
        ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 3),
    );
  }

  @override
  bool shouldRepaint(covariant _TearProgressPainter old) => old.progress != progress;
}
