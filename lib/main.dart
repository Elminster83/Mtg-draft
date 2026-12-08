import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'data/cache/card_cache.dart';
import 'data/card_repository.dart';
import 'features/home/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final docs = await getApplicationDocumentsDirectory();
  final repository = CardRepository(
    cache: CardCache(Directory('${docs.path}/card_cache')),
  );
  runApp(MtgDraftApp(repository: repository));
}

class MtgDraftApp extends StatelessWidget {
  const MtgDraftApp({super.key, required this.repository});

  final CardRepository repository;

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
      home: HomeScreen(repository: repository),
    );
  }
}
