import 'package:flutter/services.dart' show AssetManifest, rootBundle;

import 'set_definition.dart';

/// Elenco delle espansioni disponibili nell'app.
///
/// Per aggiungere un set basta creare `assets/sets/<codice>.json` (stesso
/// formato di `fra.json`): l'app trova da sola tutti i file della cartella.
/// Le carte e le immagini arrivano da Scryfall, quindi il file contiene solo
/// le ricerche Scryfall e la composizione della bustina.
class SetRegistry {
  static const folder = 'assets/sets/';

  /// Percorsi dei file dei set inclusi nell'app.
  static Future<List<String>> assetPaths() async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    return [
      for (final a in manifest.listAssets())
        if (a.startsWith(folder) && a.endsWith('.json')) a,
    ];
  }

  /// Tutti i set, dal piu' recente.
  static Future<List<SetDefinition>> loadAll() async {
    final sets = <SetDefinition>[];
    for (final path in await assetPaths()) {
      sets.add(SetDefinition.fromJsonString(await rootBundle.loadString(path)));
    }
    return sortSets(sets);
  }

  static List<SetDefinition> sortSets(List<SetDefinition> sets) =>
      sets..sort((a, b) => b.releaseDate.compareTo(a.releaseDate));
}
