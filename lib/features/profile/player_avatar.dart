import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

/// Foto del giocatore in un cerchio; senza foto, le iniziali su un colore
/// che dipende dal nome (cosi' ognuno ha sempre lo stesso).
class PlayerAvatar extends StatelessWidget {
  const PlayerAvatar({
    super.key,
    required this.name,
    this.avatar = '',
    this.size = 40,
    this.bot = false,
  });

  final String name;

  /// JPEG in base64, '' se non c'e'.
  final String avatar;
  final double size;
  final bool bot;

  static final Map<String, Uint8List> _decoded = {};

  static Uint8List? decode(String avatar) {
    if (avatar.isEmpty) return null;
    final cached = _decoded[avatar];
    if (cached != null) return cached;
    try {
      final bytes = base64Decode(avatar);
      if (_decoded.length > 50) _decoded.clear();
      return _decoded[avatar] = bytes;
    } catch (_) {
      return null;
    }
  }

  static String initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.characters.take(2).toString().toUpperCase();
    return (parts[0].characters.first + parts[1].characters.first).toUpperCase();
  }

  static const _palette = [
    Color(0xFF8E44AD),
    Color(0xFF2980B9),
    Color(0xFF16A085),
    Color(0xFFD35400),
    Color(0xFFC0392B),
    Color(0xFF27AE60),
    Color(0xFFB7950B),
    Color(0xFF5D6D7E),
  ];

  @override
  Widget build(BuildContext context) {
    final bytes = decode(avatar);
    final color = _palette[name.hashCode.abs() % _palette.length];
    return SizedBox(
      width: size,
      height: size,
      child: ClipOval(
        child: bytes != null
            ? Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true)
            : ColoredBox(
                color: bot ? Colors.blueGrey.shade700 : color,
                child: Center(
                  child: bot
                      ? Icon(Icons.smart_toy, size: size * 0.55, color: Colors.white)
                      : Text(
                          initials(name),
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: size * 0.38,
                          ),
                        ),
                ),
              ),
      ),
    );
  }
}
