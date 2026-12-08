import 'dart:io';

import 'package:mtg_draft/core/models/mtg_card.dart';
import 'package:mtg_draft/core/sets/set_definition.dart';

SetDefinition loadFra() =>
    SetDefinition.fromJsonString(File('assets/sets/fra.json').readAsStringSync());

int _n = 0;

MtgCard fakeCard(
  String name,
  Rarity rarity, {
  String set = 'fra',
  String type = 'Creature — Test',
  String border = 'black',
  bool fullArt = false,
  List<String> frameEffects = const [],
  bool booster = true,
  bool token = false,
  int? number,
}) {
  _n++;
  return MtgCard(
    id: 'id-$_n',
    name: name,
    setCode: set,
    collectorNumber: '${number ?? _n}',
    rarity: rarity,
    typeLine: type,
    imageNormal: 'https://example.com/$_n.jpg',
    borderColor: border,
    fullArt: fullArt,
    frameEffects: frameEffects,
    booster: booster,
    isToken: token,
  );
}

/// Un set finto con la stessa struttura di Reality Fracture
/// (71 C, 43 U, 50 R, 20 M non in coppia + coppie Echoed Pair + varianti).
Map<String, List<MtgCard>> fakeFraCards(SetDefinition def,
    {bool withVariants = true, bool withSpecialGuests = true}) {
  final main = <MtgCard>[];
  for (var i = 0; i < 71; i++) {
    main.add(fakeCard('Common $i', Rarity.common));
  }
  for (var i = 0; i < 43; i++) {
    main.add(fakeCard('Uncommon $i', Rarity.uncommon));
  }
  for (var i = 0; i < 50; i++) {
    main.add(fakeCard('Rare $i', Rarity.rare));
  }
  for (var i = 0; i < 20; i++) {
    main.add(fakeCard('Mythic $i', Rarity.mythic));
  }
  def.echoedPairs.forEach((rarity, pairs) {
    for (final pair in pairs) {
      for (final name in pair) {
        main.add(fakeCard(name, rarity));
      }
    }
  });
  for (var i = 0; i < 10; i++) {
    main.add(fakeCard('Dual $i', Rarity.common, type: 'Land'));
  }
  for (final b in ['Plains', 'Island', 'Swamp', 'Mountain', 'Forest']) {
    main.add(fakeCard(b, Rarity.common, type: 'Basic Land — $b'));
    main.add(fakeCard(b, Rarity.common, type: 'Basic Land — $b'));
    main.add(fakeCard(b, Rarity.common, type: 'Basic Land — $b', fullArt: true));
  }
  if (withVariants) {
    for (var i = 0; i < 5; i++) {
      main.add(fakeCard('Uncommon $i', Rarity.uncommon,
          frameEffects: ['showcase'], number: 400 + i));
    }
    for (var i = 0; i < 10; i++) {
      main.add(fakeCard('Rare $i', Rarity.rare, frameEffects: ['showcase'], number: 420 + i));
    }
    for (var i = 0; i < 4; i++) {
      main.add(fakeCard('Mythic $i', Rarity.mythic, frameEffects: ['showcase'], number: 440 + i));
    }
    for (var i = 0; i < 5; i++) {
      main.add(fakeCard('Portal Land $i', Rarity.rare, type: 'Land', number: 100 + i));
      main.add(fakeCard('Portal Land $i', Rarity.rare,
          type: 'Land', frameEffects: ['showcase'], number: 460 + i));
    }
    final firstPair = def.echoedPairs[Rarity.uncommon]!.first;
    for (final name in firstPair) {
      main.add(fakeCard(name, Rarity.uncommon, border: 'borderless', number: 500));
    }
    // Una variante solo Collector Booster: non deve mai uscire.
    main.add(fakeCard('Rare 0', Rarity.rare, frameEffects: ['extendedart'],
        booster: false, number: 600));
  }
  return {
    'main': main,
    'specialGuests': withSpecialGuests
        ? [for (var i = 0; i < 10; i++) fakeCard('Guest $i', Rarity.mythic, set: 'spg')]
        : [],
    'tokens': [
      for (var i = 0; i < 5; i++)
        fakeCard('Token $i', Rarity.common, set: 'tfra', type: 'Token Creature', token: true)
    ],
  };
}
