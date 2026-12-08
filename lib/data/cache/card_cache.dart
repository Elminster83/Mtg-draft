import 'dart:convert';
import 'dart:io';

import '../../core/models/mtg_card.dart';

/// Salva su disco le carte scaricate, un file JSON per set.
/// Dopo il primo download l'app funziona anche senza connessione.
class CardCache {
  CardCache(this.directory);

  final Directory directory;

  File _file(String setCode) => File('${directory.path}/cards_$setCode.json');

  Future<bool> has(String setCode) => _file(setCode).exists();

  Future<DateTime?> savedAt(String setCode) async {
    final f = _file(setCode);
    return await f.exists() ? f.lastModified() : null;
  }

  Future<void> save(String setCode, Map<String, List<MtgCard>> cardsBySource) async {
    await directory.create(recursive: true);
    final json = {
      'version': 1,
      'sources': cardsBySource.map(
        (k, v) => MapEntry(k, v.map((c) => c.toJson()).toList()),
      ),
    };
    final tmp = File('${_file(setCode).path}.tmp');
    await tmp.writeAsString(jsonEncode(json));
    await tmp.rename(_file(setCode).path);
  }

  Future<Map<String, List<MtgCard>>?> load(String setCode) async {
    final f = _file(setCode);
    if (!await f.exists()) return null;
    final json = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
    final sources = json['sources'] as Map<String, dynamic>;
    return sources.map((k, v) => MapEntry(
          k,
          (v as List)
              .map((c) => MtgCard.fromScryfall(c as Map<String, dynamic>))
              .toList(),
        ));
  }

  Future<void> clear(String setCode) async {
    final f = _file(setCode);
    if (await f.exists()) await f.delete();
  }
}
