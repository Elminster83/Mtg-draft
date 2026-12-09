import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mtg_draft/core/booster/booster_generator.dart';
import 'package:mtg_draft/core/booster/card_pool.dart';
import 'package:mtg_draft/core/models/mtg_card.dart';
import 'package:mtg_draft/core/sets/generic_set.dart';
import 'package:mtg_draft/core/sets/mtgjson_recipe.dart';
import 'package:mtg_draft/core/sets/set_definition.dart';
import 'package:mtg_draft/data/mtgjson/mtgjson_client.dart';

import '../helpers/fake_set.dart';

/// Un set in stile Innistrad: 10 comuni, 5 non comuni, 4 rare, 2 mitiche,
/// 3 bifronte, 2 terre base. Due composizioni: senza foil (peso 3) e con
/// una foil al posto di una comune (peso 1).
({Map<String, dynamic> data, List<MtgCard> cards}) fakeIsd() {
  final cards = <MtgCard>[];
  final mtgjsonCards = <Map<String, dynamic>>[];
  final sheets = <String, Map<String, num>>{};
  void add(String sheet, String name, Rarity rarity, {num weight = 1, String type = 'Creature'}) {
    final card = fakeCard(name, rarity, set: 'isd', type: type);
    cards.add(card);
    final uuid = 'uuid-${card.id}';
    mtgjsonCards.add({
      'uuid': uuid,
      'identifiers': {'scryfallId': card.id},
    });
    sheets.putIfAbsent(sheet, () => {})[uuid] = weight;
    sheets.putIfAbsent('foil', () => {})[uuid] = 1;
  }

  for (var i = 0; i < 10; i++) {
    add('sfcCommon', 'C$i', Rarity.common);
  }
  for (var i = 0; i < 5; i++) {
    add('sfcUncommon', 'U$i', Rarity.uncommon);
  }
  for (var i = 0; i < 4; i++) {
    add('sfcRareMythic', 'R$i', Rarity.rare, weight: 2);
  }
  for (var i = 0; i < 2; i++) {
    add('sfcRareMythic', 'M$i', Rarity.mythic);
  }
  for (var i = 0; i < 3; i++) {
    add('dfc', 'D$i', Rarity.common, weight: 6);
  }
  add('basic', 'Plains', Rarity.common, type: 'Basic Land — Plains');
  add('basic', 'Island', Rarity.common, type: 'Basic Land — Island');
  // Una carta di un altro set (The List): non c'e' tra le carte del file.
  sheets['sfcRareMythic']!['uuid-altro-set'] = 1;

  Map<String, dynamic> sheet(String name) => {
        'cards': sheets[name],
        'foil': name == 'foil',
      };
  return (
    cards: cards,
    data: {
      'code': 'ISD',
      'cards': mtgjsonCards,
      'booster': {
        'draft': {
          'boosters': [
            {
              'contents': {'basic': 1, 'dfc': 1, 'sfcCommon': 9, 'sfcRareMythic': 1, 'sfcUncommon': 3},
              'weight': 3,
            },
            {
              'contents': {'basic': 1, 'dfc': 1, 'foil': 1, 'sfcCommon': 8, 'sfcRareMythic': 1, 'sfcUncommon': 3},
              'weight': 1,
            },
          ],
          'sheets': {for (final n in sheets.keys) n: sheet(n)},
        },
        'collector': {'boosters': [], 'sheets': {}},
      },
      'sealedProduct': [
        {'category': 'booster_pack', 'subtype': 'six-card', 'identifiers': {}},
        {'category': 'booster_pack', 'subtype': 'draft', 'identifiers': {'tcgplayerProductId': '47787'}},
      ],
    },
  );
}

void main() {
  const info = ScryfallSetInfo(
      code: 'isd', name: 'Innistrad', setType: 'expansion', releasedAt: '2011-09-30', cardCount: 276);

  test('la bustina reale di MTGJSON diventa la descrizione del set', () {
    final fake = fakeIsd();
    final json = MtgjsonRecipe.toSetJson(fake.data, info)!;
    final def = SetDefinition.fromJson(json);
    expect(def.recipeSource, 'mtgjson');
    expect(def.generic, isFalse);
    expect(def.variants, hasLength(2));
    expect(def.cardsPerPack, 15);
    expect(def.packImageUrl, MtgjsonRecipe.packImageUrl('47787'));
    expect(def.packImageFill, isTrue);
    // Comuni prima, poi non comuni, rara, bifronte/foil, terra.
    expect(def.typicalSlots.first.label, 'Comune');
    expect(def.typicalSlots.last.label, 'Terra');
    expect(def.notes.any((n) => n.contains('1 carte di altri set')), isTrue);
  });

  test('le bustine rispettano composizioni e pesi', () {
    final fake = fakeIsd();
    final def = SetDefinition.fromJson(MtgjsonRecipe.toSetJson(fake.data, info)!);
    final pool = CardPool(def, {'main': fake.cards});
    final gen = BoosterGenerator(pool, random: Random(7));
    var withFoil = 0;
    var mythic = 0;
    const n = 2000;
    for (var i = 0; i < n; i++) {
      final pack = gen.generate();
      expect(pack.cards.length, 15);
      expect(pack.cards.where((c) => c.slotLabel == 'Carta bifronte').length, 1);
      expect(pack.cards.where((c) => c.card.isBasicLand && !c.foil).length, 1);
      if (pack.cards.any((c) => c.foil)) withFoil++;
      final rare = pack.cards.where((c) => c.slotLabel == 'Rara / Mitica').single;
      if (rare.card.rarity == Rarity.mythic) mythic++;
    }
    // Foil in 1 bustina su 4; mitica 2 volte su 10 (pesi 2 per le rare).
    expect(withFoil / n, closeTo(0.25, 0.04));
    expect(mythic / n, closeTo(0.2, 0.04));
  });

  test('senza composizioni utilizzabili si resta con la bustina standard', () {
    expect(MtgjsonRecipe.toSetJson({'booster': null}, info), isNull);
    expect(
        MtgjsonRecipe.toSetJson({
          'booster': {
            'collector': {'boosters': [], 'sheets': {}},
          },
        }, info),
        isNull);
  });

  test('foto delle bustine dall\'elenco dei set: preferisce Play e Draft, mai Collector', () {
    Map<String, dynamic> pack(String subtype, String? id) => {
          'category': 'booster_pack',
          'subtype': subtype,
          'identifiers': {'tcgplayerProductId': ?id},
        };
    final result = MtgjsonClient.packProductsFromSetList({
      'data': [
        {
          'code': 'NEO',
          'sealedProduct': [pack('collector', '1'), pack('set', '2'), pack('draft', '3')],
        },
        {
          'code': 'CON_',
          'sealedProduct': [pack('default', '4')],
        },
        {
          'code': 'SLD',
          'sealedProduct': [pack('collector', '5'), {'category': 'box', 'identifiers': {'tcgplayerProductId': '6'}}],
        },
        {'code': 'LEA', 'sealedProduct': [pack('default', null)]},
      ],
    });
    expect(result, {'neo': '3', 'con': '4'});
  });

  test('un set con la bustina standard mostra la foto se c\'e\'', () {
    final def = GenericSet.build(info, packImageUrl: 'https://example.com/p.jpg');
    expect(def.packImageUrl, 'https://example.com/p.jpg');
    expect(def.packImageFill, isTrue);
    expect(GenericSet.build(info).packImageUrl, isNull);
  });
}
