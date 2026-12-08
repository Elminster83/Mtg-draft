import 'package:flutter_test/flutter_test.dart';
import 'package:mtg_draft/features/draft/draft_rules.dart';

void main() {
  test('sinistra, destra, sinistra', () {
    expect(DraftRules.passDirection(0), PassDirection.left);
    expect(DraftRules.passDirection(1), PassDirection.right);
    expect(DraftRules.passDirection(2), PassDirection.left);
  });

  test('il posto successivo gira intorno al tavolo', () {
    expect(DraftRules.nextSeat(3, 4, PassDirection.left), 0);
    expect(DraftRules.nextSeat(0, 4, PassDirection.right), 3);
  });
}
