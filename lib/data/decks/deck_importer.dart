import '../../core/decks/deck_list.dart';
import '../../core/decks/decklist_parser.dart';
import 'archidekt_client.dart';
import 'card_resolver.dart';
import 'deck_store.dart';

/// Importa i mazzi: legge la lista (testo o Archidekt), trova le carte su
/// Scryfall e salva il mazzo sul telefono.
class DeckImporter {
  DeckImporter({required this.store, CardResolver? resolver, ArchidektClient? archidekt})
    : resolver = resolver ?? CardResolver(),
      archidekt = archidekt ?? ArchidektClient();

  /// Impostato all'avvio dell'app.
  static DeckImporter? instance;

  final DeckStore store;
  final CardResolver resolver;
  final ArchidektClient archidekt;

  /// Da una lista di testo (incollata o da file .txt).
  Future<ImportedDeck> fromText(String text, {String? name, PlayFormat? format}) async {
    final parsed = DeckListParser.parse(text);
    if (parsed.entries.isEmpty) {
      throw DeckImportException('Non trovo carte nella lista. Ogni riga deve essere tipo "4 Lightning Bolt".');
    }
    final chosenName = (name ?? '').trim().isNotEmpty ? name!.trim() : (parsed.name ?? 'Mazzo importato');
    final deck = ImportedDeck(
      id: DeckStore.newId(),
      name: chosenName,
      format: format ?? parsed.format ?? PlayFormat.guess(chosenName) ?? _byCount(parsed.cardCount),
      entries: parsed.entries,
    );
    await _resolveAndSave(deck);
    return deck;
  }

  /// Da Archidekt (anche per aggiornare un mazzo gia' importato).
  Future<ImportedDeck> fromArchidekt(int id) async {
    final localId = 'archidekt-$id';
    final old = await store.load(localId);
    final deck = await archidekt.deck(id, localId: localId);
    // Il formato scelto a mano nell'app resta (su Archidekt a volte manca).
    if (old != null && deck.format == PlayFormat.casual) deck.format = old.format;
    if (deck.entries.isEmpty) throw DeckImportException('Il mazzo su Archidekt e\' vuoto.');
    await _resolveAndSave(deck);
    return deck;
  }

  /// Riprova a cercare le carte che mancano.
  Future<int> retryMissing(ImportedDeck deck) async {
    final missing = await resolver.resolve(deck.entries);
    await store.save(deck);
    return missing;
  }

  Future<void> _resolveAndSave(ImportedDeck deck) async {
    try {
      await resolver.resolve(deck.entries);
    } on CardResolverException {
      // Senza Scryfall si salva lo stesso: le carte si cercano piu' tardi.
    }
    await store.save(deck);
  }

  static PlayFormat _byCount(int cards) => cards >= 98 && cards <= 101
      ? PlayFormat.commander
      : cards >= 60
      ? PlayFormat.casual
      : cards >= 40
      ? PlayFormat.limited
      : PlayFormat.casual;
}

class DeckImportException implements Exception {
  DeckImportException(this.message);
  final String message;
  @override
  String toString() => message;
}
