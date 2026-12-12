import 'dart:convert';
import 'dart:io';

import '../../core/profile/user_profile.dart';

/// Il profilo (soprannome, nome, foto) salvato sul telefono.
class OnlinePrefs {
  OnlinePrefs(this.file);

  /// Impostato all'avvio dell'app.
  static OnlinePrefs? instance;

  final File file;

  Future<UserProfile> loadProfile() async {
    try {
      final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return UserProfile.fromJson(json);
    } catch (_) {
      return const UserProfile();
    }
  }

  Future<void> saveProfile(UserProfile profile) async {
    try {
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode(profile.toJson()));
    } catch (_) {
      // non importante
    }
  }
}

/// La stanza (o il torneo) in cui si e' dentro, salvata sul telefono.
///
/// Si resta dentro finche' non si tocca "Abbandona": se l'app si chiude o si
/// esce per errore, al riavvio si torna qui.
class ActiveRoom {
  ActiveRoom(this.file);

  /// Impostato all'avvio dell'app.
  static ActiveRoom? instance;

  final File file;

  /// Codice della stanza in corso, null se nessuna.
  Future<String?> load() async {
    try {
      final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      final code = json['code'] as String? ?? '';
      return code.isEmpty ? null : code;
    } catch (_) {
      return null;
    }
  }

  /// true se il file non e' mai stato scritto (versioni vecchie dell'app).
  Future<bool> get neverSaved async => !await file.exists();

  Future<void> save(String code) => _write({'code': code, 'since': DateTime.now().toIso8601String()});

  /// Si e' abbandonata la stanza: al riavvio non ci si torna piu'.
  Future<void> clear() => _write({'code': ''});

  Future<void> _write(Map<String, dynamic> json) async {
    try {
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode(json));
    } catch (_) {
      // non importante
    }
  }
}
