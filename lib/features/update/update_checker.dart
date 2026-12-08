import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// Una versione pubblicata su GitHub Releases.
class AppRelease {
  const AppRelease({required this.buildNumber, required this.name, required this.apkUrl, this.notes = ''});

  final int buildNumber;
  final String name;
  final String apkUrl;
  final String notes;

  /// Legge la risposta di `GET /repos/{owner}/{repo}/releases/latest`.
  /// Il tag ha la forma `build-<numero>`; serve un asset `.apk`.
  static AppRelease? fromGitHubJson(Map<String, dynamic> json) {
    final tag = json['tag_name'] as String? ?? '';
    final number = int.tryParse(RegExp(r'(\d+)$').firstMatch(tag)?.group(1) ?? '');
    final assets = (json['assets'] as List? ?? const []).cast<Map<String, dynamic>>();
    final apk = assets.where((a) => (a['name'] as String? ?? '').endsWith('.apk'));
    if (number == null || apk.isEmpty) return null;
    return AppRelease(
      buildNumber: number,
      name: json['name'] as String? ?? tag,
      apkUrl: apk.first['browser_download_url'] as String,
      notes: json['body'] as String? ?? '',
    );
  }
}

/// Controlla se su GitHub c'e' una versione piu' nuova di quella installata.
class UpdateChecker {
  UpdateChecker({http.Client? client}) : _http = client ?? http.Client();

  static const repository = 'Elminster83/Mtg-draft';
  final http.Client _http;

  /// Restituisce la release se e' piu' recente di [currentBuild], altrimenti null.
  /// Gli errori di rete vengono ignorati: l'app deve funzionare anche offline.
  Future<AppRelease?> check(int currentBuild) async {
    try {
      final response = await _http
          .get(Uri.https('api.github.com', '/repos/$repository/releases/latest'),
              headers: {'Accept': 'application/vnd.github+json'})
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return null;
      final release = AppRelease.fromGitHubJson(
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>);
      if (release == null || release.buildNumber <= currentBuild) return null;
      return release;
    } catch (_) {
      return null;
    }
  }

  /// Controlla e, se serve, mostra la finestra di aggiornamento.
  static Future<void> checkAndPrompt(BuildContext context) async {
    final info = await PackageInfo.fromPlatform();
    final current = int.tryParse(info.buildNumber) ?? 0;
    final release = await UpdateChecker().check(current);
    if (release == null || !context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Aggiornamento disponibile'),
        content: Text(
          'E\' uscita la versione ${release.name} (hai la ${info.version}).\n\n'
          'Tocca "Scarica", poi apri il file scaricato e conferma "Aggiorna". '
          'Le carte gia\' scaricate restano salvate.'
          '${release.notes.isEmpty ? '' : '\n\nNovita\': ${release.notes}'}',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Piu\' tardi')),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              launchUrl(Uri.parse(release.apkUrl), mode: LaunchMode.externalApplication);
            },
            child: const Text('Scarica'),
          ),
        ],
      ),
    );
  }
}
