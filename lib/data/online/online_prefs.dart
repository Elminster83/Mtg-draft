import 'dart:convert';
import 'dart:io';

/// Il nome con cui ci si presenta agli amici, salvato sul telefono.
class OnlinePrefs {
  OnlinePrefs(this.file);

  /// Impostato all'avvio dell'app.
  static OnlinePrefs? instance;

  final File file;

  Future<String> loadName() async {
    try {
      final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return json['name'] as String? ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<void> saveName(String name) async {
    try {
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode({'name': name}));
    } catch (_) {
      // non importante
    }
  }
}
