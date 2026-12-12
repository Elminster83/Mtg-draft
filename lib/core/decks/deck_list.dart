import '../models/mtg_card.dart';

/// I formati per cui si puo' importare un mazzo. Servono per i controlli
/// (numero di carte, copie) e per la partita (punti vita, comandante).
enum PlayFormat {
  commander('Commander', minMain: 100, maxCopies: 1, life: 40),
  standard('Standard', minMain: 60, maxCopies: 4, life: 20),
  pioneer('Pioneer', minMain: 60, maxCopies: 4, life: 20),
  modern('Modern', minMain: 60, maxCopies: 4, life: 20),
  legacy('Legacy', minMain: 60, maxCopies: 4, life: 20),
  vintage('Vintage', minMain: 60, maxCopies: 4, life: 20),
  pauper('Pauper', minMain: 60, maxCopies: 4, life: 20),
  limited('Limited (40 carte)', minMain: 40, maxCopies: 0, life: 20),
  casual('Libero', minMain: 0, maxCopies: 0, life: 20);

  const PlayFormat(this.label, {required this.minMain, required this.maxCopies, required this.life});

  final String label;

  /// Carte minime nel mazzo (per il Commander il totale esatto, comandante compreso).
  final int minMain;

  /// Copie massime di una carta che non sia una terra base (0: nessun limite).
  final int maxCopies;

  /// Punti vita all'inizio della partita.
  final int life;

  bool get isCommander => this == PlayFormat.commander;

  static PlayFormat byName(String? name) => values.where((f) => f.name == name).firstOrNull ?? PlayFormat.casual;

  /// Formato di Archidekt (numero) nel formato dell'app.
  static PlayFormat fromArchidekt(int code) => switch (code) {
    1 || 9 => PlayFormat.standard,
    2 => PlayFormat.modern,
    3 || 11 || 12 || 17 || 23 => PlayFormat.commander,
    4 => PlayFormat.legacy,
    5 => PlayFormat.vintage,
    6 => PlayFormat.pauper,
    15 => PlayFormat.pioneer,
    _ => PlayFormat.casual,
  };

  /// Formato indovinato dal nome scritto da qualche parte ("Commander", "EDH").
  static PlayFormat? guess(String text) {
    final t = text.toLowerCase();
    if (t.contains('commander') || t.contains('edh')) return PlayFormat.commander;
    for (final f in values) {
      if (f != PlayFormat.casual && t.contains(f.name)) return f;
    }
    return null;
  }
}

/// Dove sta una carta della lista.
enum DeckSection {
  commander('Comandante'),
  main('Mazzo'),
  sideboard('Sideboard'),
  maybe('Forse');

  const DeckSection(this.label);
  final String label;

  static DeckSection byName(String? name) => values.where((s) => s.name == name).firstOrNull ?? DeckSection.main;
}

/// Una riga della lista: quante copie di quale carta. Set e numero da
/// collezione sono facoltativi (scelgono la stampa, cioe' l'immagine).
class DeckEntry {
  DeckEntry({
    required this.name,
    this.quantity = 1,
    this.section = DeckSection.main,
    this.setCode = '',
    this.collectorNumber = '',
    this.scryfallId = '',
    this.card,
  });

  final String name;
  final int quantity;
  final DeckSection section;
  final String setCode;
  final String collectorNumber;

  /// Id Scryfall della stampa, se la fonte lo conosce (Archidekt si').
  final String scryfallId;

  /// La carta trovata su Scryfall; null finche' non e' stata cercata o se non esiste.
  MtgCard? card;

  bool get resolved => card != null;

  DeckEntry copyWith({int? quantity, DeckSection? section, MtgCard? card}) => DeckEntry(
    name: name,
    quantity: quantity ?? this.quantity,
    section: section ?? this.section,
    setCode: setCode,
    collectorNumber: collectorNumber,
    scryfallId: scryfallId,
    card: card ?? this.card,
  );

  Map<String, dynamic> toJson() => {
    'n': name,
    'q': quantity,
    's': section.name,
    if (setCode.isNotEmpty) 'set': setCode,
    if (collectorNumber.isNotEmpty) 'cn': collectorNumber,
    if (scryfallId.isNotEmpty) 'sid': scryfallId,
    if (card != null) 'card': card!.toJson(),
  };

  factory DeckEntry.fromJson(Map json) => DeckEntry(
    name: json['n'] as String? ?? '?',
    quantity: (json['q'] as num?)?.toInt() ?? 1,
    section: DeckSection.byName(json['s'] as String?),
    setCode: json['set'] as String? ?? '',
    collectorNumber: json['cn'] as String? ?? '',
    scryfallId: json['sid'] as String? ?? '',
    card: json['card'] is Map ? MtgCard.fromScryfall(Map<String, dynamic>.from(json['card'] as Map)) : null,
  );

  @override
  String toString() => '$quantity $name${setCode.isEmpty ? '' : ' (${setCode.toUpperCase()})'}';
}

/// Da dove arriva un mazzo.
enum DeckSource {
  text('Lista di testo'),
  archidekt('Archidekt');

  const DeckSource(this.label);
  final String label;

  static DeckSource byName(String? name) => values.where((s) => s.name == name).firstOrNull ?? DeckSource.text;
}

/// Un mazzo importato e salvato sul telefono.
class ImportedDeck {
  ImportedDeck({
    required this.id,
    required this.name,
    required this.format,
    required this.entries,
    this.source = DeckSource.text,
    this.sourceId = '',
    DateTime? updatedAt,
  }) : updatedAt = updatedAt ?? DateTime.now();

  final String id;
  String name;
  PlayFormat format;
  final List<DeckEntry> entries;
  final DeckSource source;

  /// Id del mazzo sul sito (per aggiornarlo).
  final String sourceId;
  DateTime updatedAt;

  Iterable<DeckEntry> section(DeckSection s) => entries.where((e) => e.section == s);

  int count(DeckSection s) => section(s).fold(0, (n, e) => n + e.quantity);

  List<DeckEntry> get commanders => section(DeckSection.commander).toList();

  /// Carte che si giocano: mazzo e comandante.
  int get playableCount => count(DeckSection.main) + count(DeckSection.commander);

  List<DeckEntry> get unresolved => [
    for (final e in entries)
      if (!e.resolved && e.section != DeckSection.maybe) e,
  ];

  /// Il grimorio per la partita: una [MtgCard] per copia, senza comandante,
  /// sideboard e "forse". Le carte non trovate si saltano.
  List<MtgCard> libraryCards() => [
    for (final e in section(DeckSection.main))
      if (e.card != null) ...List.filled(e.quantity, e.card!),
  ];

  /// I comandanti (nella partita stanno nella zona di comando).
  List<MtgCard> commanderCards() => [
    for (final e in section(DeckSection.commander))
      if (e.card != null) ...List.filled(e.quantity, e.card!),
  ];

  /// Controlli sul formato: messaggi da mostrare, vuoto se tutto va bene.
  /// Non bloccano la partita: tra amici si gioca anche un mazzo irregolare.
  List<String> problems() {
    final result = <String>[];
    final main = count(DeckSection.main);
    final cmd = count(DeckSection.commander);
    if (format.isCommander) {
      if (cmd == 0) {
        result.add('Manca il comandante: tieni premuta una carta e scegli "Comandante".');
      } else if (cmd > 2) {
        result.add('Ci sono $cmd comandanti (al massimo 2, con "Partner").');
      }
      if (main + cmd != 100) result.add('Il mazzo ha ${main + cmd} carte con il comandante (ne servono 100).');
    } else if (format.minMain > 0 && main < format.minMain) {
      result.add('Il mazzo ha $main carte (almeno ${format.minMain} per ${format.label}).');
    }
    if (!format.isCommander && format.maxCopies > 0 && count(DeckSection.sideboard) > 15) {
      result.add('La sideboard ha ${count(DeckSection.sideboard)} carte (al massimo 15).');
    }
    if (format.maxCopies > 0) {
      final copies = <String, int>{};
      for (final e in entries) {
        if (e.section == DeckSection.maybe) continue;
        if (format.isCommander && e.section == DeckSection.sideboard) continue;
        copies[e.name] = (copies[e.name] ?? 0) + e.quantity;
      }
      final tooMany = [
        for (final c in copies.entries)
          if (c.value > format.maxCopies && !_unlimited(c.key)) '${c.value} ${c.key}',
      ];
      if (tooMany.isNotEmpty) {
        result.add(
          'Troppe copie (massimo ${format.maxCopies}${format.isCommander ? ', tranne le terre base' : ''}): '
          '${tooMany.take(5).join(', ')}${tooMany.length > 5 ? '...' : ''}',
        );
      }
    }
    final missing = unresolved.length;
    if (missing > 0) result.add('$missing carte non trovate: nella partita mancheranno.');
    return result;
  }

  bool _unlimited(String name) {
    if (_basicNames.contains(name)) return true;
    final card = entries.where((e) => e.name == name && e.card != null).firstOrNull?.card;
    return card != null &&
        (card.isBasicLand || card.oracleText.contains('A deck can have any number of cards named'));
  }

  static const _basicNames = {
    'Plains',
    'Island',
    'Swamp',
    'Mountain',
    'Forest',
    'Wastes',
    'Snow-Covered Plains',
    'Snow-Covered Island',
    'Snow-Covered Swamp',
    'Snow-Covered Mountain',
    'Snow-Covered Forest',
  };

  /// La lista in testo, nel formato che leggono Moxfield, Archidekt e Arena.
  String toText() {
    final buf = StringBuffer();
    for (final s in DeckSection.values) {
      final list = section(s).toList();
      if (list.isEmpty) continue;
      if (buf.isNotEmpty) buf.writeln();
      buf.writeln(switch (s) {
        DeckSection.commander => 'Commander',
        DeckSection.main => 'Deck',
        DeckSection.sideboard => 'Sideboard',
        DeckSection.maybe => 'Maybeboard',
      });
      for (final e in list) {
        buf.write('${e.quantity} ${e.name}');
        if (e.setCode.isNotEmpty) buf.write(' (${e.setCode.toUpperCase()})');
        if (e.setCode.isNotEmpty && e.collectorNumber.isNotEmpty) buf.write(' ${e.collectorNumber}');
        buf.writeln();
      }
    }
    return buf.toString();
  }

  Map<String, dynamic> toJson() => {
    'v': 1,
    'id': id,
    'name': name,
    'format': format.name,
    'source': source.name,
    if (sourceId.isNotEmpty) 'sourceId': sourceId,
    'updatedAt': updatedAt.toIso8601String(),
    'entries': [for (final e in entries) e.toJson()],
  };

  factory ImportedDeck.fromJson(Map json) => ImportedDeck(
    id: json['id'] as String,
    name: json['name'] as String? ?? 'Mazzo',
    format: PlayFormat.byName(json['format'] as String?),
    source: DeckSource.byName(json['source'] as String?),
    sourceId: json['sourceId'] as String? ?? '',
    updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? ''),
    entries: [for (final e in (json['entries'] as List? ?? const [])) DeckEntry.fromJson(e as Map)],
  );
}
