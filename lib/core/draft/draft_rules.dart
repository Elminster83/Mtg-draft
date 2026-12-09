/// Regole di base dei formati limited. La logica di draft vera e propria
/// (scelte, passaggio delle bustine tra giocatori, timer) arrivera' qui.
library;

enum DraftFormat {
  /// 3 bustine a testa: si sceglie una carta e si passa il resto.
  boosterDraft(
    id: 'booster',
    packsPerPlayer: 3,
    label: 'Booster draft',
    description: 'Booster draft: 3 bustine a testa, scegli una carta e passi il resto.',
  ),

  /// 6 bustine a testa, si costruisce il mazzo con tutto il contenuto.
  sealed(
    id: 'sealed',
    packsPerPlayer: 6,
    label: 'Sealed',
    description: 'Sealed: 6 bustine a testa, le apri e costruisci il mazzo con tutte le tue carte.',
  );

  const DraftFormat({
    required this.id,
    required this.packsPerPlayer,
    required this.label,
    required this.description,
  });

  /// Nome salvato nei dati (stanza, draft salvati).
  final String id;
  final int packsPerPlayer;
  final String label;
  final String description;

  static DraftFormat parse(String? id) =>
      values.firstWhere((f) => f.id == id, orElse: () => boosterDraft);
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
