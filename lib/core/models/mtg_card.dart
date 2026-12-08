/// Rarita' di una carta Magic, come le espone Scryfall.
enum Rarity {
  common,
  uncommon,
  rare,
  mythic,
  special,
  bonus;

  static Rarity parse(String? value) {
    switch (value) {
      case 'common':
        return Rarity.common;
      case 'uncommon':
        return Rarity.uncommon;
      case 'rare':
        return Rarity.rare;
      case 'mythic':
        return Rarity.mythic;
      case 'bonus':
        return Rarity.bonus;
      default:
        return Rarity.special;
    }
  }

  String get label {
    switch (this) {
      case Rarity.common:
        return 'Comune';
      case Rarity.uncommon:
        return 'Non comune';
      case Rarity.rare:
        return 'Rara';
      case Rarity.mythic:
        return 'Mitica';
      case Rarity.special:
        return 'Speciale';
      case Rarity.bonus:
        return 'Bonus';
    }
  }
}

/// Una singola stampa di una carta (una riga di Scryfall).
///
/// Contiene solo i campi che servono all'app, cosi' la cache resta piccola.
class MtgCard {
  const MtgCard({
    required this.id,
    required this.name,
    required this.setCode,
    required this.collectorNumber,
    required this.rarity,
    required this.typeLine,
    this.manaCost = '',
    this.oracleText = '',
    this.imageSmall,
    this.imageNormal,
    this.imageLarge,
    this.borderColor = 'black',
    this.fullArt = false,
    this.frameEffects = const [],
    this.promoTypes = const [],
    this.booster = true,
    this.isToken = false,
  });

  final String id;
  final String name;
  final String setCode;
  final String collectorNumber;
  final Rarity rarity;
  final String typeLine;
  final String manaCost;
  final String oracleText;
  final String? imageSmall;
  final String? imageNormal;
  final String? imageLarge;
  final String borderColor;
  final bool fullArt;
  final List<String> frameEffects;
  final List<String> promoTypes;

  /// Scryfall: `true` se la stampa si trova nelle bustine.
  final bool booster;
  final bool isToken;

  bool get isLand => typeLine.contains('Land');
  bool get isBasicLand => typeLine.contains('Basic') && isLand;
  bool get isBorderless => borderColor == 'borderless';

  bool get isCreature => typeLine.contains('Creature');

  /// Colori della carta ricavati dal costo di mana ("W", "U", "B", "R", "G").
  /// Le carte incolori (artefatti, terre) restituiscono un insieme vuoto.
  Set<String> get colors => {
        for (final c in const ['W', 'U', 'B', 'R', 'G'])
          if (manaCost.contains(RegExp('\\{[^}]*$c[^}]*\\}'))) c,
      };

  /// Valore di mana (costo convertito) ricavato dal costo di mana.
  int get manaValue {
    var total = 0;
    for (final m in RegExp(r'\{([^}]*)\}').allMatches(manaCost)) {
      final symbol = m.group(1)!;
      final n = int.tryParse(symbol);
      if (n != null) {
        total += n;
      } else if (symbol != 'X' && symbol != 'Y' && symbol != 'Z') {
        total += 1;
      }
    }
    return total;
  }

  /// Parte numerica del numero da collezione ("123a" -> 123).
  int get collectorNumberValue {
    final match = RegExp(r'\d+').firstMatch(collectorNumber);
    return match == null ? 1 << 30 : int.parse(match.group(0)!);
  }

  /// Converte un oggetto carta dell'API Scryfall.
  factory MtgCard.fromScryfall(Map<String, dynamic> json) {
    Map<String, dynamic>? images = json['image_uris'] as Map<String, dynamic>?;
    String manaCost = (json['mana_cost'] as String?) ?? '';
    String oracle = (json['oracle_text'] as String?) ?? '';
    final faces = json['card_faces'] as List<dynamic>?;
    if (faces != null && faces.isNotEmpty) {
      final front = faces.first as Map<String, dynamic>;
      images ??= front['image_uris'] as Map<String, dynamic>?;
      if (manaCost.isEmpty) manaCost = (front['mana_cost'] as String?) ?? '';
      if (oracle.isEmpty) {
        oracle = faces
            .map((f) => (f as Map<String, dynamic>)['oracle_text'] ?? '')
            .join('\n//\n');
      }
    }
    final layout = json['layout'] as String? ?? '';
    final typeLine = (json['type_line'] as String?) ?? '';
    return MtgCard(
      id: json['id'] as String,
      name: json['name'] as String,
      setCode: (json['set'] as String? ?? '').toLowerCase(),
      collectorNumber: json['collector_number']?.toString() ?? '',
      rarity: Rarity.parse(json['rarity'] as String?),
      typeLine: typeLine,
      manaCost: manaCost,
      oracleText: oracle,
      imageSmall: images?['small'] as String?,
      imageNormal: images?['normal'] as String?,
      imageLarge: images?['large'] as String?,
      borderColor: (json['border_color'] as String?) ?? 'black',
      fullArt: json['full_art'] as bool? ?? false,
      frameEffects: List<String>.from(json['frame_effects'] as List? ?? const []),
      promoTypes: List<String>.from(json['promo_types'] as List? ?? const []),
      booster: json['booster'] as bool? ?? true,
      isToken: layout == 'token' ||
          layout == 'double_faced_token' ||
          typeLine.startsWith('Token'),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'set': setCode,
        'collector_number': collectorNumber,
        'rarity': rarity.name,
        'type_line': typeLine,
        'mana_cost': manaCost,
        'oracle_text': oracleText,
        'image_uris': {
          'small': imageSmall,
          'normal': imageNormal,
          'large': imageLarge,
        },
        'border_color': borderColor,
        'full_art': fullArt,
        'frame_effects': frameEffects,
        'promo_types': promoTypes,
        'booster': booster,
        'layout': isToken ? 'token' : 'normal',
      };

  @override
  String toString() => '$name ($setCode #$collectorNumber, ${rarity.name})';
}
