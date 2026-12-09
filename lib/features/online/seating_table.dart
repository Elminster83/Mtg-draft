import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../core/online/online_models.dart';
import '../profile/player_avatar.dart';

/// Il tavolo visto dall'alto: i posti in cerchio in senso orario, con il
/// proprio posto in basso. Chi e' alla tua sinistra sullo schermo e' alla tua
/// sinistra anche al tavolo vero: riceve da te le bustine 1 e 3.
class SeatingTable extends StatelessWidget {
  const SeatingTable({
    super.key,
    required this.room,
    required this.table,
    required this.players,
    this.myUid,
    this.selectedSeat,
    this.onTapSeat,
    this.now,
  });

  final Room room;

  /// Posti in senso orario (vedi [TableSeating]).
  final List<String> table;
  final Map<String, RoomPlayer> players;
  final String? myUid;

  /// Posto scelto dall'amministratore per spostarlo.
  final int? selectedSeat;
  final void Function(int seat)? onTapSeat;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final n = table.length;
    final mine = myUid == null ? -1 : table.indexOf(myUid!);
    final bottom = mine < 0 ? 0 : mine;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        const seatW = 84.0;
        const seatH = 100.0;
        final height = n <= 4 ? 300.0 : 360.0;
        final rx = (width - seatW) / 2;
        final ry = (height - seatH) / 2;
        final cx = width / 2;
        final cy = height / 2;
        return SizedBox(
          width: width,
          height: height,
          child: Stack(
            children: [
              Positioned(
                left: seatW * 0.55,
                right: seatW * 0.55,
                top: seatH * 0.55,
                bottom: seatH * 0.55,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E4D2B),
                    borderRadius: BorderRadius.circular(200),
                    border: Border.all(
                      color: const Color(0xFF6D4C2F),
                      width: 6,
                    ),
                  ),
                  child: const Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.rotate_right,
                            color: Colors.white70,
                            size: 32,
                          ),
                          Text(
                            'Bustine 1 e 3 a sinistra\nBustina 2 a destra',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              for (var k = 0; k < n; k++)
                () {
                  final seat = (bottom + k) % n;
                  // In basso il proprio posto, poi in senso orario: sinistra, alto, destra.
                  final angle = pi / 2 + k * 2 * pi / n;
                  return Positioned(
                    left: cx + rx * cos(angle) - seatW / 2,
                    top: cy + ry * sin(angle) - seatH / 2,
                    width: seatW,
                    height: seatH,
                    child: _Seat(
                      key: Key('seat-$seat'),
                      seat: seat,
                      value: table[seat],
                      player: players[table[seat]],
                      room: room,
                      me: table[seat] == myUid,
                      selected: selectedSeat == seat,
                      now: now ?? DateTime.now(),
                      onTap: onTapSeat == null ? null : () => onTapSeat!(seat),
                    ),
                  );
                }(),
            ],
          ),
        );
      },
    );
  }
}

class _Seat extends StatelessWidget {
  const _Seat({
    super.key,
    required this.seat,
    required this.value,
    required this.player,
    required this.room,
    required this.me,
    required this.selected,
    required this.now,
    this.onTap,
  });

  final int seat;
  final String value;
  final RoomPlayer? player;
  final Room room;
  final bool me;
  final bool selected;
  final DateTime now;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = player;
    final isBot = value == TableSeating.bot;
    final ready = p != null && p.isReady(room);
    final String label;
    Widget avatar;
    if (p != null) {
      label = me ? '${p.name} (tu)' : p.name;
      avatar = PlayerAvatar(name: p.name, avatar: p.avatar, size: 48);
    } else if (isBot) {
      label = 'Bot';
      avatar = const PlayerAvatar(name: 'Bot', bot: true, size: 48);
    } else {
      label = 'Posto libero';
      avatar = Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white38, width: 2),
        ),
        child: const Icon(Icons.event_seat, color: Colors.white38),
      );
    }
    final ringColor = selected
        ? theme.colorScheme.tertiary
        : ready || isBot
        ? Colors.greenAccent
        : Colors.transparent;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: 84,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: ringColor, width: 3),
                    ),
                    child: avatar,
                  ),
                  if (p != null && value == room.hostUid)
                    const Positioned(
                      left: -4,
                      top: -4,
                      child: Icon(Icons.star, color: Colors.amber, size: 18),
                    ),
                  if (p != null)
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: p.isOnline(now)
                              ? Colors.greenAccent
                              : Colors.grey,
                          border: Border.all(
                            color: theme.colorScheme.surface,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: me ? FontWeight.bold : null,
                ),
              ),
              Text(
                p == null
                    ? 'Posto ${seat + 1}'
                    : ready
                    ? 'Pronto'
                    : 'Non pronto',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: p != null && ready
                      ? Colors.greenAccent
                      : Colors.white54,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
