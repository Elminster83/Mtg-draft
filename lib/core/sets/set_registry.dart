import 'package:flutter/services.dart' show rootBundle;

import 'set_definition.dart';

/// Elenco delle espansioni disponibili nell'app.
///
/// Per aggiungere un set: crea `assets/sets/<codice>.json` (stesso formato di
/// `fra.json`) e aggiungi il percorso qui sotto.
class SetRegistry {
  static const List<String> assetPaths = [
    'assets/sets/fra.json',
  ];

  static Future<List<SetDefinition>> loadAll() async {
    final sets = <SetDefinition>[];
    for (final path in assetPaths) {
      sets.add(SetDefinition.fromJsonString(await rootBundle.loadString(path)));
    }
    return sets;
  }
}
