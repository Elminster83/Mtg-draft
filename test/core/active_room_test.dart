import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mtg_draft/data/online/online_prefs.dart';

void main() {
  test('la stanza in corso resta salvata finche\' non si abbandona', () async {
    final dir = await Directory.systemTemp.createTemp('active_room');
    addTearDown(() => dir.delete(recursive: true));
    final store = ActiveRoom(File('${dir.path}/active_room.json'));
    expect(await store.neverSaved, isTrue);
    expect(await store.load(), isNull);

    await store.save('ABCDE');
    expect(await store.neverSaved, isFalse);
    // Come dopo un riavvio: un oggetto nuovo legge lo stesso file.
    expect(await ActiveRoom(File('${dir.path}/active_room.json')).load(), 'ABCDE');

    await store.clear();
    expect(await store.load(), isNull);
    expect(await store.neverSaved, isFalse);
  });
}
