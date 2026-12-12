import 'deck_list.dart';

/// Risultato della lettura di una lista di testo.
class ParsedDeckList {
  ParsedDeckList({required this.entries, this.name, this.format, this.skipped = const []});

  final List<DeckEntry> entries;

  /// Nome del mazzo, se la lista lo dice (Arena: "Name ...").
  final String? name;

  /// Formato indovinato (per esempio se c'e' una sezione "Commander").
  final PlayFormat? format;

  /// Righe non capite (si mostrano all'utente).
  final List<String> skipped;

  int get cardCount => entries.fold(0, (n, e) => n + e.quantity);
}

/// Legge le liste di carte nei formati piu' comuni:
///
/// - `4 Lightning Bolt`, `4x Lightning Bolt`, o solo `Lightning Bolt`
/// - con la stampa: `1 Sol Ring (CMM) 464`, `1 Sol Ring [C21]`, `*F*` per le foil
/// - sezioni: `Commander`, `Deck`, `Sideboard`, `Maybeboard`, `Companion`
///   (anche con i due punti, i conteggi o `//` davanti)
/// - MTGO: `SB: 2 Duress`, o la sideboard dopo una riga vuota
/// - Archidekt: categorie tra quadre, `[Commander{top}]`, `[Sideboard]`
/// - Arena: `About` / `Name Il mio mazzo`
///
/// Cosi' funziona con le esportazioni di Moxfield, Archidekt, Arena, MTGO,
/// MTGGoldfish e con le liste scritte a mano.
class DeckListParser {
  static final _cardLine = RegExp(r'^(\d+)\s*[xX]?\s+(.+)$');
  static final _setNumber = RegExp(r'\s+\(([A-Za-z0-9]{2,6})\)(?:\s+([A-Za-z0-9★†\-]+))?');
  static final _bracketSet = RegExp(r'^\s*\[([A-Za-z0-9]{2,6})\]');
  static final _brackets = RegExp(r'\[([^\]]*)\]');
  static final _headerCount = RegExp(r'\s*[\(\[]?\d+[\)\]]?\s*$');

  static ParsedDeckList parse(String text) {
    final blocks = <List<DeckEntry>>[[]];
    final skipped = <String>[];
    String? name;
    PlayFormat? format;
    var section = DeckSection.main;
    var sawHeader = false;
    var inAbout = false;

    for (final raw in text.split(RegExp(r'\r?\n'))) {
      var line = raw.trim();
      if (line.isEmpty) {
        inAbout = false;
        if (blocks.last.isNotEmpty) blocks.add([]);
        continue;
      }

      // Arena: "About" e poi "Name Il mio mazzo".
      if (line.toLowerCase() == 'about') {
        inAbout = true;
        continue;
      }
      if (inAbout || line.toLowerCase().startsWith('name ')) {
        if (line.toLowerCase().startsWith('name ')) name = line.substring(5).trim();
        continue;
      }

      final header = _header(line);
      if (header != null) {
        sawHeader = true;
        section = header;
        if (header == DeckSection.commander) format = PlayFormat.commander;
        if (blocks.last.isNotEmpty) blocks.add([]);
        continue;
      }
      if (line.startsWith('#') || line.startsWith('//')) continue;

      var lineSection = section;
      if (RegExp(r'^SB:\s*', caseSensitive: false).hasMatch(line)) {
        line = line.replaceFirst(RegExp(r'^SB:\s*', caseSensitive: false), '');
        lineSection = DeckSection.sideboard;
        sawHeader = true;
      }

      final entry = _entry(line, lineSection);
      if (entry == null) {
        skipped.add(raw.trim());
        continue;
      }
      blocks.last.add(entry);
    }
    blocks.removeWhere((b) => b.isEmpty);

    // MTGO e liste scritte a mano: senza sezioni, l'ultimo blocco dopo una
    // riga vuota e' la sideboard (o il comandante, se sono 1 o 2 carte).
    if (!sawHeader && blocks.length >= 2) {
      final last = blocks.last;
      final lastCount = last.fold(0, (n, e) => n + e.quantity);
      final before = blocks.take(blocks.length - 1).fold(0, (n, b) => n + b.fold(0, (m, e) => m + e.quantity));
      final DeckSection? target = (lastCount <= 2 && before >= 97 && before <= 99)
          ? DeckSection.commander
          : (lastCount <= 15 && before >= 40)
          ? DeckSection.sideboard
          : null;
      if (target != null) {
        blocks[blocks.length - 1] = [
          for (final e in last) e.section == DeckSection.main ? e.copyWith(section: target) : e,
        ];
        if (target == DeckSection.commander) format = PlayFormat.commander;
      }
    }

    final entries = _merge([for (final b in blocks) ...b]);
    if (entries.any((e) => e.section == DeckSection.commander)) format = PlayFormat.commander;
    return ParsedDeckList(entries: entries, name: name, format: format, skipped: skipped);
  }

  /// Riconosce le righe di sezione ("Sideboard", "// Commander", "Deck:").
  static DeckSection? _header(String line) {
    var h = line.replaceFirst(RegExp(r'^(//|#+)\s*'), '').replaceAll(':', '').trim();
    h = h.replaceFirst(_headerCount, '').trim().toLowerCase();
    return switch (h) {
      'commander' || 'commanders' || 'comandante' || 'comandanti' => DeckSection.commander,
      'deck' || 'main' || 'mainboard' || 'main deck' || 'maindeck' || 'mazzo' => DeckSection.main,
      'sideboard' || 'side' || 'companion' || 'compagno' => DeckSection.sideboard,
      'maybeboard' || 'maybe' || 'considering' || 'forse' => DeckSection.maybe,
      _ => null,
    };
  }

  static DeckEntry? _entry(String line, DeckSection section) {
    var qty = 1;
    var rest = line;
    final m = _cardLine.firstMatch(line);
    if (m != null) {
      qty = int.parse(m.group(1)!);
      rest = m.group(2)!.trim();
    } else if (RegExp(r'^\d').hasMatch(line)) {
      return null;
    }
    if (qty <= 0) return null;

    // Categorie di Archidekt: "[Commander{top}]", "[Sideboard]", "[Ramp]".
    var setCode = '';
    var number = '';
    final bracketSet = _bracketSet.firstMatch(rest.replaceFirst(RegExp(r'^[^\[]*'), ''));
    for (final b in _brackets.allMatches(rest)) {
      final cats = b.group(1)!.split(',').map((c) => c.replaceAll(RegExp(r'\{[^}]*\}'), '').trim().toLowerCase());
      if (cats.contains('commander')) {
        section = DeckSection.commander;
      } else if (cats.contains('sideboard')) {
        section = DeckSection.sideboard;
      } else if (cats.contains('maybeboard')) {
        section = DeckSection.maybe;
      }
    }

    // Set e numero: "(CMM) 464".
    final sm = _setNumber.firstMatch(rest);
    if (sm != null) {
      setCode = sm.group(1)!.toLowerCase();
      number = sm.group(2) ?? '';
      rest = rest.substring(0, sm.start);
    } else if (bracketSet != null && !rest.contains('{')) {
      // Vecchio stile: "Sol Ring [C21]".
      final code = bracketSet.group(1)!;
      if (!const {'ramp', 'draw', 'land', 'lands'}.contains(code.toLowerCase())) setCode = code.toLowerCase();
    }

    // Tutto quello che resta dopo il nome: categorie, foil, tag, colori.
    rest = rest
        .replaceAll(_brackets, '')
        .replaceAll(RegExp(r'\^[^\^]*\^'), '')
        .replaceAll(RegExp(r'\*[A-Za-z]+\*'), '')
        .replaceAll(RegExp(r'\s#\S+'), '')
        .trim();
    // Arena scrive i nomi delle carte doppie con una sola barra.
    rest = rest.replaceAll(RegExp(r'\s+/{1,2}\s+'), ' // ');
    if (rest.isEmpty || rest.length > 150) return null;
    return DeckEntry(name: rest, quantity: qty, section: section, setCode: setCode, collectorNumber: number);
  }

  /// Unisce le righe uguali (stessa carta, stampa e sezione).
  static List<DeckEntry> _merge(List<DeckEntry> list) {
    final byKey = <String, DeckEntry>{};
    for (final e in list) {
      final key = '${e.section.name}|${e.name.toLowerCase()}|${e.setCode}|${e.collectorNumber}';
      final old = byKey[key];
      byKey[key] = old == null ? e : old.copyWith(quantity: old.quantity + e.quantity);
    }
    return byKey.values.toList();
  }
}
