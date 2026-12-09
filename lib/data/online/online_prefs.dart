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
