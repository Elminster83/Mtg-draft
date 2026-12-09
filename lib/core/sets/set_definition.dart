import 'dart:convert';

import '../models/mtg_card.dart';

/// Quale stampa di una carta considerare.
enum PrintKind {
  /// La stampa "normale" del set principale.
  main,

  /// Versione senza bordo.
  borderless,

  /// Altri trattamenti da bustina (showcase, frame alternativi...).
  alt,

  /// Qualsiasi stampa diversa da quella normale (borderless o alt).
  special,

  /// Qualsiasi stampa.
  any;

  static PrintKind parse(String? v) =>
      PrintKind.values.firstWhere((e) => e.name == v, orElse: () => PrintKind.any);
}

/// Filtro dichiarativo che descrive un gruppo di carte (un "pool").
class PoolFilter {
  const PoolFilter({
    required this.name,
    this.source = 'main',
    this.rarities,
    this.print = PrintKind.any,
    this.echoedPair,
    this.land,
    this.basic,
    this.fullArt,
    this.fallback,
    this.ids,
  });

  /// Se presente, il pool e' esattamente questo elenco di carte (id Scryfall
  /// -> peso), come nei fogli di stampa di MTGJSON; gli altri filtri e la
  /// sorgente vengono ignorati.
  final Map<String, double>? ids;

  final String name;

  /// Da quale ricerca Scryfall arrivano le carte (vedi [SetDefinition.sources]).
  final String source;
  final Set<Rarity>? rarities;
  final PrintKind print;
  final bool? echoedPair;
  final bool? land;
  final bool? basic;
  final bool? fullArt;

  /// Pool da usare se questo e' vuoto (es. dati Scryfall incompleti).
  final String? fallback;

  factory PoolFilter.fromJson(String name, Map<String, dynamic> json) {
    final rarities = json['rarities'] as List?;
    return PoolFilter(
      name: name,
      source: json['source'] as String? ?? 'main',
      rarities: rarities?.map((r) => Rarity.parse(r as String)).toSet(),
      print: PrintKind.parse(json['print'] as String?),
      echoedPair: json['echoedPair'] as bool?,
      land: json['land'] as bool?,
      basic: json['basic'] as bool?,
      fullArt: json['fullArt'] as bool?,
      fallback: json['fallback'] as String?,
      ids: (json['ids'] as Map?)?.map((k, v) => MapEntry(k as String, (v as num).toDouble())),
    );
  }
}

/// Uno dei possibili risultati di uno slot, con il suo peso.
class SlotOutcome {
  const SlotOutcome({required this.pool, required this.weight, this.foil});

  final String pool;
  final double weight;

  /// Se valorizzato, sovrascrive l'impostazione foil dello slot.
  final bool? foil;

  factory SlotOutcome.fromJson(Map<String, dynamic> json) => SlotOutcome(
        pool: json['pool'] as String,
        weight: (json['weight'] as num).toDouble(),
        foil: json['foil'] as bool?,
      );
}

enum SlotType {
  /// Una o piu' carte estratte indipendentemente.
  standard,

  /// Tre carte: due formano una coppia di Echoed Pair, la terza e' scollegata.
  echoedPairs,
}

class SlotDefinition {
  const SlotDefinition({
    required this.label,
    required this.outcomes,
    this.count = 1,
    this.foil = false,
    this.token = false,
    this.optional = false,
    this.type = SlotType.standard,
  });

  final String label;
  final int count;
  final bool foil;
  final bool token;

  /// Se nessuna carta e' disponibile, lo slot viene saltato invece di fallire.
  final bool optional;
  final SlotType type;
  final List<SlotOutcome> outcomes;

  factory SlotDefinition.fromJson(Map<String, dynamic> json) => SlotDefinition(
        label: json['label'] as String,
        count: json['count'] as int? ?? 1,
        foil: json['foil'] as bool? ?? false,
        token: json['token'] as bool? ?? false,
        optional: json['optional'] as bool? ?? false,
        type: json['type'] == 'echoedPairs'
            ? SlotType.echoedPairs
            : SlotType.standard,
        outcomes: (json['outcomes'] as List)
            .map((o) => SlotOutcome.fromJson(o as Map<String, dynamic>))
            .toList(),
      );
}

/// Una delle possibili composizioni della bustina, con il suo peso (alcune
/// bustine hanno per esempio una foil al posto di una comune).
class PackVariant {
  const PackVariant({required this.weight, required this.slots});

  final double weight;
  final List<SlotDefinition> slots;

  factory PackVariant.fromJson(Map<String, dynamic> json) => PackVariant(
        weight: (json['weight'] as num).toDouble(),
        slots: (json['slots'] as List? ?? const [])
            .map((s) => SlotDefinition.fromJson(s as Map<String, dynamic>))
            .toList(),
      );
}

/// Descrizione completa di un'espansione: da dove scaricare le carte e
/// come e' fatta una Play Booster. Ogni set e' un file JSON in `assets/sets/`.
class SetDefinition {
  const SetDefinition({
    required this.code,
    required this.name,
    required this.releaseDate,
    required this.sources,
    required this.pools,
    required this.slots,
    this.echoedPairs = const {},
    this.notes = const [],
    this.primaryColor = 0xFF333333,
    this.secondaryColor = 0xFF777777,
    this.accentColor = 0xFFFFD700,
    this.packImageUrl,
    this.packAspectRatio = 0.5,
    this.packImageCrop,
    this.packImageFill = false,
    this.generic = false,
    this.symbolUrl,
    this.variants = const [],
    this.recipeSource = '',
  });

  /// Composizioni alternative della bustina: se ci sono, se ne estrae una per
  /// bustina secondo il peso e [slots] non si usa.
  final List<PackVariant> variants;

  /// Da dove viene la composizione ('' = file dell'app, 'mtgjson', 'standard').
  final String recipeSource;

  /// Gli slot di una bustina tipica (la composizione piu' frequente).
  List<SlotDefinition> get typicalSlots {
    if (variants.isEmpty) return slots;
    return variants.reduce((a, b) => b.weight > a.weight ? b : a).slots;
  }

  /// Simbolo dell'espansione (SVG), disegnato sulla bustina se manca la foto.
  final String? symbolUrl;

  /// true per i set con la bustina standard calcolata dalle rarita' (vedi
  /// GenericSet); false per quelli con la ricetta fedele in `assets/sets/`.
  final bool generic;

  final String code;
  final String name;
  final String releaseDate;

  /// Nome sorgente -> query di ricerca Scryfall.
  final Map<String, String> sources;
  final Map<String, PoolFilter> pools;
  final List<SlotDefinition> slots;

  /// Rarita' -> coppie di nomi (meccanica Echoed Pairs). Vuoto per altri set.
  final Map<Rarity, List<List<String>>> echoedPairs;
  final List<String> notes;
  final int primaryColor;
  final int secondaryColor;
  final int accentColor;

  /// Foto ufficiale della bustina (scaricata e messa in cache, non inclusa
  /// nell'app). Se manca o non si carica, la bustina viene disegnata.
  final String? packImageUrl;

  /// Larghezza / altezza della foto della bustina (dopo il ritaglio).
  final double packAspectRatio;

  /// Parte della foto da mostrare, in frazioni [sinistra, alto, destra,
  /// basso]: serve quando la foto ha margini bianchi attorno alla bustina.
  final List<double>? packImageCrop;

  /// La foto e' gia' ritagliata sulla bustina: la si allarga a tutto lo
  /// spazio invece di lasciare i bordi.
  final bool packImageFill;

  /// Carte Magic in una bustina (senza token).
  int get cardsPerPack =>
      typicalSlots.where((s) => !s.token).fold(0, (n, s) => n + s.count);

  /// "Play Booster" dal 2024, "Booster" per i set precedenti.
  String get boosterName =>
      releaseDate.compareTo('2024-02-09') >= 0 ? 'Play Booster' : 'Booster';

  Set<String> get echoedPairNames =>
      {for (final pairs in echoedPairs.values) for (final p in pairs) ...p};

  static int _color(String? hex, int fallback) {
    if (hex == null) return fallback;
    final clean = hex.replaceFirst('#', '');
    return int.parse(clean.length == 6 ? 'FF$clean' : clean, radix: 16);
  }

  factory SetDefinition.fromJson(Map<String, dynamic> json) {
    final art = json['packArt'] as Map<String, dynamic>? ?? const {};
    final pairsJson = json['echoedPairs'] as Map<String, dynamic>? ?? const {};
    return SetDefinition(
      code: json['code'] as String,
      name: json['name'] as String,
      releaseDate: json['releaseDate'] as String? ?? '',
      sources: Map<String, String>.from(json['sources'] as Map),
      pools: (json['pools'] as Map<String, dynamic>).map(
        (k, v) => MapEntry(k, PoolFilter.fromJson(k, v as Map<String, dynamic>)),
      ),
      slots: (json['slots'] as List)
          .map((s) => SlotDefinition.fromJson(s as Map<String, dynamic>))
          .toList(),
      echoedPairs: pairsJson.map(
        (rarity, pairs) => MapEntry(
          Rarity.parse(rarity),
          (pairs as List).map((p) => List<String>.from(p as List)).toList(),
        ),
      ),
      notes: List<String>.from(json['notes'] as List? ?? const []),
      primaryColor: _color(art['primaryColor'] as String?, 0xFF333333),
      secondaryColor: _color(art['secondaryColor'] as String?, 0xFF777777),
      accentColor: _color(art['accentColor'] as String?, 0xFFFFD700),
      packImageUrl: art['imageUrl'] as String?,
      packAspectRatio: (art['aspectRatio'] as num?)?.toDouble() ?? 0.5,
      generic: json['generic'] as bool? ?? false,
      recipeSource: json['recipeSource'] as String? ?? '',
      variants: [
        for (final v in json['variants'] as List? ?? const [])
          PackVariant.fromJson(v as Map<String, dynamic>),
      ],
      symbolUrl: art['symbolUrl'] as String?,
      packImageFill: art['fill'] as bool? ?? false,
      packImageCrop: (art['crop'] as List?)?.map((v) => (v as num).toDouble()).toList(),
    );
  }

  factory SetDefinition.fromJsonString(String source) =>
      SetDefinition.fromJson(jsonDecode(source) as Map<String, dynamic>);
}
