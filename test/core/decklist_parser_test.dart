import 'package:flutter_test/flutter_test.dart';
import 'package:mtg_draft/core/decks/deck_list.dart';
import 'package:mtg_draft/core/decks/decklist_parser.dart';

DeckEntry find(ParsedDeckList p, String name) => p.entries.firstWhere((e) => e.name == name);

void main() {
  test('lista semplice con e senza la x, e righe senza numero', () {
    final p = DeckListParser.parse('4 Lightning Bolt\n2x Counterspell\nSol Ring\n\n');
    expect(p.entries.length, 3);
    expect(find(p, 'Lightning Bolt').quantity, 4);
    expect(find(p, 'Counterspell').quantity, 2);
    expect(find(p, 'Sol Ring').quantity, 1);
    expect(p.entries.every((e) => e.section == DeckSection.main), isTrue);
  });

  test('Arena / Moxfield con sezioni Commander e Deck, stampa e foil', () {
    final p = DeckListParser.parse('''
About
Name Atraxa superfriends

Commander
1 Atraxa, Praetors' Voice (2X2) 190 *F*

Deck
1 Sol Ring (CMM) 464
1 Command Tower (CMM) 1027
98 Forest
''');
    expect(p.name, 'Atraxa superfriends');
    expect(p.format, PlayFormat.commander);
    final atraxa = find(p, "Atraxa, Praetors' Voice");
    expect(atraxa.section, DeckSection.commander);
    expect(atraxa.setCode, '2x2');
    expect(atraxa.collectorNumber, '190');
    final ring = find(p, 'Sol Ring');
    expect(ring.section, DeckSection.main);
    expect(ring.setCode, 'cmm');
    expect(ring.collectorNumber, '464');
  });

  test('MTGO: SB: e sideboard dopo la riga vuota', () {
    final sb = DeckListParser.parse('4 Duress\nSB: 2 Negate\n');
    expect(find(sb, 'Negate').section, DeckSection.sideboard);

    final main = List.generate(15, (i) => '4 Carta $i').join('\n');
    final p = DeckListParser.parse('$main\n\n3 Pyroblast\n2 Smash to Smithereens\n');
    expect(find(p, 'Pyroblast').section, DeckSection.sideboard);
    expect(find(p, 'Carta 0').section, DeckSection.main);
  });

  test('senza sezioni: 99 carte e poi una sola carta = comandante', () {
    final main = '${List.generate(9, (i) => '1 Carta $i').join('\n')}\n90 Island';
    final p = DeckListParser.parse('$main\n\n1 Talrand, Sky Summoner\n');
    expect(find(p, 'Talrand, Sky Summoner').section, DeckSection.commander);
    expect(p.format, PlayFormat.commander);
  });

  test('intestazioni con due punti, conteggi e commenti', () {
    final p = DeckListParser.parse('''
// Commander
1 Krenko, Mob Boss
// Mainboard (2)
1 Goblin Guide
# un commento
Sideboard:
1 Pyroblast
Maybeboard (1)
1 Goblin King
''');
    expect(find(p, 'Krenko, Mob Boss').section, DeckSection.commander);
    expect(find(p, 'Goblin Guide').section, DeckSection.main);
    expect(find(p, 'Pyroblast').section, DeckSection.sideboard);
    expect(find(p, 'Goblin King').section, DeckSection.maybe);
    expect(p.skipped, isEmpty);
  });

  test('Archidekt: categorie tra quadre e tag', () {
    final p = DeckListParser.parse('''
1x Edgar Markov (c17) 36 [Commander{top}]
1x Sol Ring (cmm) 464 [Ramp] ^Have,#37d67a^
1x Swords to Plowshares (sta) 10 [Maybeboard{noDeck}{noPrice},Removal]
2x Duress (m19) 94 [Sideboard]
''');
    expect(find(p, 'Edgar Markov').section, DeckSection.commander);
    expect(find(p, 'Edgar Markov').setCode, 'c17');
    expect(find(p, 'Sol Ring').section, DeckSection.main);
    expect(find(p, 'Swords to Plowshares').section, DeckSection.maybe);
    expect(find(p, 'Duress').section, DeckSection.sideboard);
  });

  test('carte doppie, righe ripetute unite, righe non capite', () {
    final p = DeckListParser.parse('1 Delver of Secrets / Insectile Aberration\n2 Opt\n1 Opt\n12345\n');
    expect(find(p, 'Delver of Secrets // Insectile Aberration').quantity, 1);
    expect(find(p, 'Opt').quantity, 3);
    expect(p.skipped, ['12345']);
  });

  test('tag di Moxfield e vecchio stile con il set tra quadre', () {
    final p = DeckListParser.parse('1 Sol Ring (CMM) 464 #Ramp #!Staple\n4 Lightning Bolt [M10]\n');
    expect(find(p, 'Sol Ring').collectorNumber, '464');
    expect(find(p, 'Lightning Bolt').setCode, 'm10');
  });
}
