import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'data/cache/card_cache.dart';
import 'data/card_repository.dart';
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
