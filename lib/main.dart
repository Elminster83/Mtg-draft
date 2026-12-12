import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'data/cache/card_cache.dart';
import 'data/card_repository.dart';
import 'data/decks/deck_importer.dart';
import 'data/decks/deck_store.dart';
import 'data/drafts/draft_store.dart';
import 'data/online/online_prefs.dart';
import 'data/online/room_service.dart';
import 'features/home/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final docs = await getApplicationDocumentsDirectory();
  final repository = CardRepository(
    cache: CardCache(Directory('${docs.path}/card_cache')),
  );
  final drafts = DraftStore(Directory('${docs.path}/drafts'));
  OnlinePrefs.instance = OnlinePrefs(File('${docs.path}/online.json'));
  ActiveRoom.instance = ActiveRoom(File('${docs.path}/active_room.json'));
  DeckStore.instance = DeckStore(Directory('${docs.path}/decks'));
  DeckImporter.instance = DeckImporter(store: DeckStore.instance!);
  await RoomService.init();
  runApp(MtgDraftApp(repository: repository, drafts: drafts));
}

class MtgDraftApp extends StatelessWidget {
  const MtgDraftApp({super.key, required this.repository, required this.drafts});

  final CardRepository repository;
  final DraftStore drafts;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Magic Draft',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF3B1F6B),
          brightness: Brightness.dark,
        ),
      ),
      home: HomeScreen(repository: repository, drafts: drafts),
    );
  }
}
