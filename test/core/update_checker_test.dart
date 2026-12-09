import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mtg_draft/features/update/update_checker.dart';

Map<String, dynamic> _release(String tag) => {
      'tag_name': tag,
      'name': 'Magic Draft 1.0.7',
      'body': 'Bustina vera',
      'assets': [
        {'name': 'magic-draft.apk', 'browser_download_url': 'https://github.com/x/magic-draft.apk'}
      ],
    };

UpdateChecker _checker(int status, Object body) => UpdateChecker(
    client: MockClient((_) async => http.Response.bytes(utf8.encode(jsonEncode(body)), status)));

void main() {
  test('propone la release solo se piu\' nuova', () async {
    final checker = _checker(200, _release('build-7'));
    final newer = await checker.check(5);
    expect(newer?.buildNumber, 7);
    expect(newer?.apkUrl, endsWith('.apk'));
    expect(await checker.check(7), isNull);
    expect(await checker.check(9), isNull);
  });

  test('ignora errori e release senza APK', () async {
    expect(await _checker(404, {'message': 'Not Found'}).check(1), isNull);
    expect(await _checker(200, {'tag_name': 'build-3', 'assets': []}).check(1), isNull);
    final failing = UpdateChecker(client: MockClient((_) async => throw Exception('offline')));
    expect(await failing.check(1), isNull);
  });

  test('il controllo manuale distingue "aggiornato" da "errore"', () async {
    expect(await _checker(200, _release('build-7')).checkOrThrow(7), isNull);
    expect((await _checker(200, _release('build-8')).checkOrThrow(7))?.buildNumber, 8);
    expect(_checker(500, {'message': 'boom'}).checkOrThrow(1), throwsException);
    final failing = UpdateChecker(client: MockClient((_) async => throw Exception('offline')));
    expect(failing.checkOrThrow(1), throwsException);
  });
}
