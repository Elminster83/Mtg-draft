import 'dart:convert';
import 'dart:io';

import '../../core/decks/deck_list.dart';

/// I mazzi importati, salvati sul telefono (un file JSON per mazzo, con le
/// carte gia' trovate su Scryfall: si gioca anche senza internet).
class DeckStore {
  DeckStore(this.directory);

  /// Impostato all'avvio dell'app.
  static DeckStore? instance;

  final Directory directory;

  File _file(String id) => File('${directory.path}/deck_${id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}.json');

  Future<void> save(ImportedDeck deck) async {
    await directory.create(recursive: true);
    final f = _file(deck.id);
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(jsonEncode(deck.toJson()));
    await tmp.rename(f.path);
  }

  Future<ImportedDeck?> load(String id) async {
    final f = _file(id);
    if (!await f.exists()) return null;
    try {
      return ImportedDeck.fromJson(jsonDecode(await f.readAsString()) as Map);
    } catch (_) {
      return null;
    }
  }

  /// Tutti i mazzi, dal piu' recente.
  Future<List<ImportedDeck>> list() async {
    if (!await directory.exists()) return [];
    final result = <ImportedDeck>[];
    await for (final f in directory.list()) {
      if (f is! File || !f.path.endsWith('.json')) continue;
      try {
        result.add(ImportedDeck.fromJson(jsonDecode(await f.readAsString()) as Map));
      } catch (_) {
        // file rovinato: si salta
      }
    }
    result.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return result;
  }

  Future<void> delete(String id) async {
    final f = _file(id);
    if (await f.exists()) await f.delete();
  }

  File get _choicesFile => File('${directory.path}/room_choices.cfg');

  /// Il mazzo scelto per la stanza [code] (per riprendere la partita).
  Future<String?> roomChoice(String code) async {
    try {
      final json = jsonDecode(await _choicesFile.readAsString()) as Map;
      return json[code] as String?;
    } catch (_) {
      return null;
    }
  }

  Future<void> setRoomChoice(String code, String deckId) async {
    Map<String, dynamic> json = {};
    try {
      json = Map<String, dynamic>.from(jsonDecode(await _choicesFile.readAsString()) as Map);
    } catch (_) {
      // primo salvataggio
    }
    json[code] = deckId;
    // Solo le ultime 20 stanze.
    while (json.length > 20) {
      json.remove(json.keys.first);
    }
    await directory.create(recursive: true);
    await _choicesFile.writeAsString(jsonEncode(json));
  }

  static String newId() => 'txt-${DateTime.now().microsecondsSinceEpoch}';
}
