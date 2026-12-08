import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mtg_draft/core/models/mtg_card.dart';
import 'package:mtg_draft/data/cache/card_cache.dart';
import 'package:mtg_draft/data/scryfall/scryfall_client.dart';

Map<String, dynamic> _card(String id, String name, {Map<String, dynamic>? extra}) => {
      'object': 'card',
      'id': id,
      'name': name,
      'set': 'fra',
      'collector_number': '12',
      'rarity': 'uncommon',
      'type_line': 'Legendary Creature — Human',
      'mana_cost': '{1}{W}',
      'oracle_text': 'Vigilance',
      'border_color': 'black',
      'full_art': false,
      'booster': true,
      'layout': 'normal',
      'image_uris': {'small': 's.jpg', 'normal': 'n.jpg', 'large': 'l.jpg'},
      ...?extra,
    };

void main() {
  test('converte una carta Scryfall, anche bifronte', () {
    final c = MtgCard.fromScryfall(_card('a', 'Arni, Humble Scribe'));
    expect(c.rarity, Rarity.uncommon);
    expect(c.imageNormal, 'n.jpg');
    expect(c.isLand, isFalse);

    final dfc = MtgCard.fromScryfall(_card('b', 'Front // Back', extra: {
      'image_uris': null,
      'mana_cost': null,
      'oracle_text': null,
      'layout': 'transform',
      'card_faces': [
        {'mana_cost': '{2}{G}', 'oracle_text': 'A', 'image_uris': {'normal': 'f.jpg'}},
        {'mana_cost': '', 'oracle_text': 'B', 'image_uris': {'normal': 'b.jpg'}},
      ],
    }));
    expect(dfc.imageNormal, 'f.jpg');
    expect(dfc.manaCost, '{2}{G}');
  });

  test('il client segue tutte le pagine e tratta il 404 come vuoto', () async {
    var calls = 0;
    final client = ScryfallClient(httpClient: MockClient((req) async {
      calls++;
      expect(req.headers['User-Agent'], isNotEmpty);
      if (req.url.queryParameters['q'] == 'e:none') {
        return http.Response('{"object":"error","code":"not_found"}', 404);
      }
      if (req.url.queryParameters['page'] == '2') {
        return http.Response.bytes(
            utf8.encode(jsonEncode({'data': [_card('2', 'Two')], 'has_more': false})), 200);
      }
      return http.Response.bytes(
          utf8.encode(jsonEncode({
            'data': [_card('1', 'One')],
            'has_more': true,
            'next_page': 'https://api.scryfall.com/cards/search?q=e%3Afra&page=2',
          })),
          200);
    }));
    final cards = await client.search('e:fra');
    expect(cards.map((c) => c.name), ['One', 'Two']);
    expect(await client.search('e:none'), isEmpty);
    expect(calls, 3);
  });

  test('la cache salva e ricarica le carte', () async {
    final dir = await Directory.systemTemp.createTemp('cache_test');
    final cache = CardCache(dir);
    final card = MtgCard.fromScryfall(_card('x', 'Cached', extra: {'frame_effects': ['showcase']}));
    expect(await cache.has('fra'), isFalse);
    await cache.save('fra', {'main': [card]});
    final loaded = (await cache.load('fra'))!;
    expect(loaded['main']!.single.name, 'Cached');
    expect(loaded['main']!.single.frameEffects, ['showcase']);
    expect(loaded['main']!.single.imageNormal, 'n.jpg');
    await dir.delete(recursive: true);
  });
}
