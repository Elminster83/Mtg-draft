import 'set_definition.dart';

/// Un'espansione come la descrive Scryfall (`/sets`).
class ScryfallSetInfo {
  const ScryfallSetInfo({
    required this.code,
    required this.name,
    required this.setType,
    required this.releasedAt,
    required this.cardCount,
    this.digital = false,
    this.iconSvgUri,
  });

  final String code;
  final String name;
  final String setType;
  final String releasedAt;
  final int cardCount;
  final bool digital;

  /// Simbolo dell'espansione (SVG su Scryfall).
  final String? iconSvgUri;

  String get year => releasedAt.length >= 4 ? releasedAt.substring(0, 4) : '';

  factory ScryfallSetInfo.fromJson(Map<String, dynamic> json) => ScryfallSetInfo(
        code: (json['code'] as String).toLowerCase(),
        name: json['name'] as String? ?? '',
        setType: json['set_type'] as String? ?? '',
        releasedAt: json['released_at'] as String? ?? '',
        cardCount: (json['card_count'] as num?)?.toInt() ?? 0,
        digital: json['digital'] as bool? ?? false,
        iconSvgUri: json['icon_svg_uri'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'code': code,
        'name': name,
        'set_type': setType,
        'released_at': releasedAt,
        'card_count': cardCount,
        'digital': digital,
        'icon_svg_uri': ?iconSvgUri,
      };

  /// Tipi di set Scryfall venduti in bustine da aprire.
  static const boosterTypes = {
    'core': 'Set base',
    'expansion': 'Espansione',
    'masters': 'Masters',
    'draft_innovation': 'Draft speciale',
    'funny': 'Set comico',
    'starter': 'Set introduttivo',
  };

  String get typeLabel => boosterTypes[setType] ?? setType;

  /// true se ha senso fare draft o sealed con questo set: venduto in bustine,
  /// su carta, gia' uscito e con abbastanza carte.
  bool isDraftable(String today) =>
      !digital &&
      boosterTypes.containsKey(setType) &&
      cardCount >= 60 &&
      releasedAt.isNotEmpty &&
      releasedAt.compareTo(today) <= 0;
}

/// Bustina "standard" ricavata dalle rarita', per i set senza una ricetta
/// fedele in `assets/sets/`.
///
/// - Dal 2024 (Karlov Manor in poi): Play Booster da 14 carte.
/// - Prima: Draft Booster da 15 carte (10 comuni, 3 non comuni, 1 rara o
///   mitica, 1 terra base). Le mitiche esistono da Shards of Alara (2008).
class GenericSet {
  static const playBoosterSince = '2024-02-09';
  static const mythicSince = '2008-10-03';

  /// Coppie di colori per le bustine disegnate (scelta in base al codice).
  static const _palettes = [
    ['#3B1F6B', '#0E8FA8'],
    ['#6B1F1F', '#D9822B'],
    ['#1F4D2B', '#8DBF4A'],
    ['#14213D', '#4A7BD9'],
    ['#2B2B2B', '#9A9A9A'],
    ['#4A1F4D', '#D94A8C'],
    ['#3D2B14', '#C9A25A'],
    ['#0F3D3D', '#3FBFAF'],
  ];

  /// [packImageUrl]: foto della bustina, se si conosce (vedi
  /// MtgjsonRecipe.packImageUrl).
  static SetDefinition build(ScryfallSetInfo info, {String? packImageUrl}) {
    final play = info.releasedAt.compareTo(playBoosterSince) >= 0;
    final mythic = info.releasedAt.compareTo(mythicSince) >= 0;
    final hash = info.code.codeUnits.fold<int>(7, (h, c) => (h * 31 + c) & 0xFFFFFF);
    final colors = _palettes[hash % _palettes.length];

    Map<String, dynamic> pool(List<String>? rarities,
            {bool? land, bool? basic, String? fallback, String print = 'main'}) =>
        {
          'source': 'main',
          'rarities': ?rarities,
          'print': print,
          'land': ?land,
          'basic': ?basic,
          'fallback': ?fallback,
        };

    Map<String, dynamic> out(String pool, num weight, {bool? foil}) =>
        {'pool': pool, 'weight': weight, 'foil': ?foil};

    final rareSlot = [out('rare', mythic ? 7 : 1), if (mythic) out('mythic', 1)];
    final json = <String, dynamic>{
      'code': info.code,
      'name': info.name,
      'releaseDate': info.releasedAt,
      'generic': true,
      'packArt': {
        'primaryColor': colors[0],
        'secondaryColor': colors[1],
        'accentColor': '#F2C14E',
        'symbolUrl': ?info.iconSvgUri,
        'imageUrl': ?packImageUrl,
        if (packImageUrl != null) 'aspectRatio': 0.56,
        if (packImageUrl != null) 'fill': true,
      },
      'sources': {'main': 'e:${info.code}'},
      'notes': [
        'Bustina standard calcolata dalle rarita\' (${play ? 'Play Booster' : 'Draft Booster'}): '
            'per i set piu\' vecchi o particolari la bustina vera poteva essere diversa.',
      ],
      'pools': {
        'common': pool(['common'], basic: false, fallback: 'uncommon'),
        'uncommon': pool(['uncommon'], basic: false, fallback: 'common'),
        'rare': pool(['rare'], basic: false, fallback: 'uncommon'),
        'mythic': pool(['mythic'], basic: false, fallback: 'rare'),
        'basic': pool(null, land: true, basic: true, print: 'any'),
        'commonLand': pool(['common'], land: true, basic: false, fallback: 'basic'),
      },
      'slots': play
          ? [
              {'label': 'Comune', 'count': 7, 'outcomes': [out('common', 100)]},
              {'label': 'Non comune', 'count': 3, 'outcomes': [out('uncommon', 100)]},
              {
                'label': 'Jolly',
                'outcomes': [out('common', 20), out('uncommon', 57), out('rare', 19), out('mythic', 4)],
              },
              {'label': 'Rara / Mitica', 'outcomes': rareSlot},
              {
                'label': 'Foil',
                'foil': true,
                'outcomes': [out('common', 58), out('uncommon', 32), out('rare', 8), out('mythic', 2)],
              },
              {
                'label': 'Terra',
                'optional': true,
                'outcomes': [out('basic', 60), out('commonLand', 40)],
              },
            ]
          : [
              {'label': 'Comune', 'count': 10, 'outcomes': [out('common', 100)]},
              {'label': 'Non comune', 'count': 3, 'outcomes': [out('uncommon', 100)]},
              {'label': mythic ? 'Rara / Mitica' : 'Rara', 'outcomes': rareSlot},
              {'label': 'Terra', 'optional': true, 'outcomes': [out('basic', 100)]},
            ],
    };
    return SetDefinition.fromJson(json);
  }
}
