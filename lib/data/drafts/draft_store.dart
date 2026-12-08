import 'dart:convert';
import 'dart:io';

import '../../core/draft/saved_draft.dart';

/// Salva i draft sul telefono, un file JSON per draft.
class DraftStore {
  DraftStore(this.directory);

  final Directory directory;

  File _file(String id) => File('${directory.path}/draft_$id.json');

  Future<void> save(SavedDraft draft) async {
    await directory.create(recursive: true);
    final tmp = File('${_file(draft.id).path}.tmp');
    await tmp.writeAsString(jsonEncode(draft.toJson()));
    await tmp.rename(_file(draft.id).path);
  }

  /// Tutti i draft salvati, dal piu' recente. I file illeggibili si saltano.
  Future<List<SavedDraft>> list({String? setCode}) async {
    if (!await directory.exists()) return [];
    final result = <SavedDraft>[];
    await for (final f in directory.list()) {
      if (f is! File || !f.path.endsWith('.json')) continue;
      try {
        final d = SavedDraft.fromJson(jsonDecode(await f.readAsString()) as Map<String, dynamic>);
        if (setCode == null || d.setCode == setCode) result.add(d);
      } catch (_) {
        // file rovinato: lo ignoriamo
      }
    }
    result.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return result;
  }

  Future<void> delete(String id) async {
    final f = _file(id);
    if (await f.exists()) await f.delete();
  }
}
