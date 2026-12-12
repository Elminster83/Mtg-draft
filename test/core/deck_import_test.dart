import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mtg_draft/core/decks/deck_list.dart';
import 'package:mtg_draft/core/models/mtg_card.dart';
import 'package:mtg_draft/data/decks/archidekt_client.dart';
import 'package:mtg_draft/data/decks/card_resolver.dart';
import 'package:mtg_draft/data/decks/deck_importer.dart';
import 'package:mtg_draft/data/decks/deck_store.dart';

Map<String, dynamic> scryCard(
  String id,
  String name, {
  String set = 'cmm',
  String cn = '1',
  String type = 'Artifact',
}) => {
  'id': id,
  'name': name,
  'set': set,
  'collector_number': cn,
  'rarity': 'rare',
  'type_line': type,
  'mana_cost': '{1}',
  'oracle_text': '',
  'image_uris': {'small': 's', 'normal': 'n', 'large': 'l'},
};

Map<String, dynamic> archidektDeck() => {
  'id': 123,
  'name': 'Vampiri',
  'deckFormat': 3,
  'categories': [
    {'name': 'Commander', 'isPremier': true, 'includedInDeck': true},
    {'name': 'Maybeboard', 'isPremier': false, 'includedInDeck': false},
    {'name': 'Ramp', 'isPremier': false, 'includedInDeck': true},
  ],
  'cards': [
    {
      'quantity': 1,
      'categories': ['Commander'],
      'card': {
        'uid': 'edgar-id',
        'collectorNumber': '36',
        'edition': {'editioncode': 'C17'},
        'oracleCard': {'name': 'Edgar Markov'},
      },
    },
    {
      'quantity': 1,
      'categories': ['Ramp'],
      'card': {
        'uid': 'ring-id',
        'collectorNumber': '464',
        'edition': {'editioncode': 'cmm'},
        'oracleCard': {'name': 'Sol Ring'},
      },
    },
    {
      'quantity': 30,
      'categories': ['Land'],
      'card': {
        'uid': 'swamp-id',
        'edition': {'editioncode': 'cmm'},
        'oracleCard': {'name': 'Swamp'},
      },
    },
    {
      'quantity': 1,
      'categories': ['Maybeboard'],
      'card': {
        'uid': 'x',
        'oracleCard': {'name': 'Bloodline Keeper'},
      },
    },
    {
      'quantity': 1,
      'deletedAt': '2024-01-01',
      'categories': ['Ramp'],
      'card': {
        'uid': 'y',
        'oracleCard': {'name': 'Arcane Signet'},
      },
    },
  ],
};

void main() {
  test('link e id di Archidekt', () {
    expect(ArchidektClient.deckIdFrom('https://archidekt.com/decks/1234567/vampiri'), 1234567);
    expect(ArchidektClient.deckIdFrom('archidekt.com/decks/42#main'), 42);
    expect(ArchidektClient.deckIdFrom(' 99 '), 99);
    expect(ArchidektClient.deckIdFrom('https://moxfield.com/decks/abc'), isNull);
  });

  test('mazzo di Archidekt: comandante, forse, carte tolte', () {
    final deck = ArchidektClient.parseDeck(archidektDeck());
    expect(deck.id, 'archidekt-123');
    expect(deck.sourceId, '123');
    expect(deck.source, DeckSource.archidekt);
    expect(deck.format, PlayFormat.commander);
    expect(deck.commanders.single.name, 'Edgar Markov');
    expect(deck.commanders.single.setCode, 'c17');
    expect(deck.commanders.single.scryfallId, 'edgar-id');
    expect(deck.count(DeckSection.main), 31);
    expect(deck.section(DeckSection.maybe).single.name, 'Bloodline Keeper');
    expect(deck.entries.any((e) => e.name == 'Arcane Signet'), isFalse);
  });

  test('mazzi di un utente: pagine e solo i suoi', () async {
    final asked = <Uri>[];
    final client = ArchidektClient(
      httpClient: MockClient((req) async {
        asked.add(req.url);
        final page = req.url.queryParameters['page'];
        final body = page == '1'
            ? {
                'next': 'page2',
                'results': [
                  {
                    'id': 1,
                    'name': 'Edgar',
                    'deckFormat': 3,
                    'owner': {'username': 'Marco'},
                  },
                  {
                    'id': 2,
                    'name': 'Altrui',
                    'deckFormat': 3,
                    'owner': {'username': 'MarcoBis'},
                  },
                ],
              }
            : {
                'next': null,
                'results': [
                  {
                    'id': 3,
                    'name': 'Burn',
                    'deckFormat': 2,
                    'owner': {'username': 'marco'},
                  },
                ],
              };
        return http.Response(jsonEncode(body), 200);
      }),
    );
    final decks = await client.userDecks('Marco');
    expect(decks.map((d) => d.id), [1, 3]);
    expect(decks.first.format, PlayFormat.commander);
    expect(decks.last.format, PlayFormat.modern);
    expect(asked.first.path, '/api/decks/v3/');
    expect(asked.first.queryParameters['ownerUsername'], 'Marco');
  });

  test('Archidekt: mazzo privato', () async {
    final client = ArchidektClient(httpClient: MockClient((_) async => http.Response('no', 404)));
    expect(() => client.deck(5), throwsA(isA<ArchidektException>()));
  });

  test('Scryfall: prima la stampa esatta, poi solo il nome', () async {
    final bodies = <List>[];
    final resolver = CardResolver(
      httpClient: MockClient((req) async {
        final ids = (jsonDecode(req.body) as Map)['identifiers'] as List;
        bodies.add(ids);
        final data = <Map<String, dynamic>>[];
        for (final id in ids.cast<Map>()) {
          if (id['id'] == 'ring-id') data.add(scryCard('ring-id', 'Sol Ring', cn: '464'));
          if (id['set'] == 'c17' && id['collector_number'] == '36') {
            data.add(scryCard('edgar', 'Edgar Markov', set: 'c17', cn: '36'));
          }
          // La stampa "xxx" non esiste: si trova solo con il nome.
          if (id['name'] == 'Opt' && id['set'] == null) data.add(scryCard('opt', 'Opt', set: 'dom'));
          if (id['name'] == 'Delver of Secrets') {
            data.add(scryCard('delver', 'Delver of Secrets // Insectile Aberration', set: 'isd'));
          }
        }
        return http.Response(jsonEncode({'data': data, 'not_found': []}), 200);
      }),
    );
    final entries = [
      DeckEntry(name: 'Sol Ring', scryfallId: 'ring-id'),
      DeckEntry(name: 'Edgar Markov', setCode: 'c17', collectorNumber: '36'),
      DeckEntry(name: 'Opt', setCode: 'xxx'),
      DeckEntry(name: 'Delver of Secrets // Insectile Aberration'),
      DeckEntry(name: 'Carta Inventata'),
    ];
    final missing = await resolver.resolve(entries);
    expect(missing, 1);
    expect(entries[0].card!.id, 'ring-id');
    expect(entries[1].card!.setCode, 'c17');
    expect(entries[2].card!.id, 'opt');
    expect(entries[3].card!.id, 'delver');
    expect(entries[4].card, isNull);
    expect(bodies.length, 2);
    expect(bodies[1].length, 2); // Opt e la carta inventata, solo per nome
  });

  test('controlli del formato', () {
    ImportedDeck deck(PlayFormat f, List<DeckEntry> e) => ImportedDeck(id: 'x', name: 'x', format: f, entries: e);
    final cmd = deck(PlayFormat.commander, [
      DeckEntry(name: 'Edgar Markov', section: DeckSection.commander),
      DeckEntry(name: 'Swamp', quantity: 97),
      DeckEntry(name: 'Sol Ring', quantity: 2),
    ]);
    expect(cmd.problems().any((p) => p.contains('Troppe copie') && p.contains('Sol Ring')), isTrue);
    expect(cmd.problems().any((p) => p.contains('Swamp')), isFalse);
    expect(cmd.problems().any((p) => p.contains('100')), isFalse);

    final noCmd = deck(PlayFormat.commander, [DeckEntry(name: 'Swamp', quantity: 100)]);
    expect(noCmd.problems().any((p) => p.contains('Manca il comandante')), isTrue);

    final std = deck(PlayFormat.standard, [
      DeckEntry(name: 'Opt', quantity: 5),
      DeckEntry(name: 'Island', quantity: 50),
    ]);
    final problems = std.problems();
    expect(problems.any((p) => p.contains('55 carte')), isTrue);
    expect(problems.any((p) => p.contains('5 Opt')), isTrue);
  });

  test('carte per la partita, testo e salvataggio', () async {
    final dir = Directory.systemTemp.createTempSync('decks');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = DeckStore(dir);
    final deck = ArchidektClient.parseDeck(archidektDeck());
    CardResolver.match(deck.entries, [
      for (final e in deck.entries)
        if (e.scryfallId.isNotEmpty)
          MtgCard.fromScryfall(
            scryCard(e.scryfallId, e.name, set: e.setCode.isEmpty ? 'cmm' : e.setCode, cn: e.collectorNumber),
          ),
    ], exact: true);
    expect(deck.libraryCards().length, 31);
    expect(deck.commanderCards().single.name, 'Edgar Markov');
    expect(deck.toText(), contains('Commander\n1 Edgar Markov (C17) 36'));

    await store.save(deck);
    await store.setRoomChoice('ABCDE', deck.id);
    final list = await store.list();
    expect(list.single.name, 'Vampiri');
    expect(list.single.commanderCards().single.imageNormal, 'n');
    expect(await store.roomChoice('ABCDE'), deck.id);
    await store.delete(deck.id);
    expect(await store.list(), isEmpty);
  });

  test('importazione da testo: formato riconosciuto e carte cercate', () async {
    final dir = Directory.systemTemp.createTempSync('decks');
    addTearDown(() => dir.deleteSync(recursive: true));
    final importer = DeckImporter(
      store: DeckStore(dir),
      resolver: CardResolver(
        httpClient: MockClient((req) async {
          final ids = ((jsonDecode(req.body) as Map)['identifiers'] as List).cast<Map>();
          return http.Response(
            jsonEncode({
              'data': [for (final id in ids) scryCard('id-${id['name']}', id['name'] as String)],
            }),
            200,
          );
        }),
      ),
    );
    final deck = await importer.fromText('Commander\n1 Talrand, Sky Summoner\n\nDeck\n99 Island\n');
    expect(deck.format, PlayFormat.commander);
    expect(deck.unresolved, isEmpty);
    expect(deck.problems(), isEmpty);
    expect((await importer.store.list()).single.id, deck.id);
    expect(() => importer.fromText('// solo commenti\n12345\n'), throwsA(isA<DeckImportException>()));
  });
}
