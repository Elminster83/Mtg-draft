/// Regole di base dei formati limited. La logica di draft vera e propria
/// (scelte, passaggio delle bustine tra giocatori, timer) arrivera' qui.
library;

enum DraftFormat {
  /// 3 bustine a testa: si sceglie una carta e si passa il resto.
  boosterDraft(packsPerPlayer: 3, label: 'Booster draft'),

  /// 6 bustine a testa, si costruisce il mazzo con tutto il contenuto.
  sealed(packsPerPlayer: 6, label: 'Sealed');

  const DraftFormat({required this.packsPerPlayer, required this.label});

  final int packsPerPlayer;
  final String label;
}

enum PassDirection { left, right }

class DraftRules {
  /// Bustina 1 a sinistra, bustina 2 a destra, bustina 3 a sinistra.
  static PassDirection passDirection(int packRound) =>
      packRound.isEven ? PassDirection.left : PassDirection.right;

  /// Posto a cui passare la bustina, con [seat] da 0 a [players]-1 in senso
  /// orario.
  static int nextSeat(int seat, int players, PassDirection direction) =>
      direction == PassDirection.left
          ? (seat + 1) % players
          : (seat - 1 + players) % players;
}
