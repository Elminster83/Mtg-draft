import 'package:material_ui/material_ui.dart';

import '../../core/sets/set_definition.dart';
import '../../core/sets/set_registry.dart';
import '../../data/card_repository.dart';
import '../../data/drafts/draft_store.dart';
import '../online/online_start_screen.dart';
import '../profile/profile_screen.dart';
import '../pack_opening/widgets/pack_art.dart';
import '../update/update_checker.dart';
import 'all_sets_screen.dart';
import 'set_screen.dart';

/// Schermata iniziale: elenco delle espansioni disponibili.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.repository,
    required this.drafts,
    this.checkUpdates = true,
  });

  final CardRepository repository;
  final DraftStore drafts;
  final bool checkUpdates;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final Future<List<SetDefinition>> _sets = SetRegistry.loadAll();

  CardRepository get repository => widget.repository;

  @override
  void initState() {
    super.initState();
    if (widget.checkUpdates) {
      WidgetsBinding.instance.addPostFrameCallback((_) => UpdateChecker.checkAndPrompt(context));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Magic Draft tra amici'),
        actions: [
          IconButton(
            tooltip: 'Il mio profilo',
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => const ProfileScreen())),
            icon: const Icon(Icons.account_circle),
          ),
        ],
      ),
      body: FutureBuilder<List<SetDefinition>>(
        future: _sets,
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('Errore: ${snap.error}'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final sets = snap.data!;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('Gioca con gli amici', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.add_home),
                  title: const Text('Crea una stanza'),
                  subtitle: const Text('Sei l\'amministratore: scegli espansione, posti e chi siede dove'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => OnlineStartScreen(repository: repository, drafts: widget.drafts),
                  )),
                ),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.vpn_key),
                  title: const Text('Entra in una stanza con un codice'),
                  subtitle: const Text('Un amico ti ha invitato'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => OnlineStartScreen(repository: repository, drafts: widget.drafts),
                  )),
                ),
              ),
              const SizedBox(height: 24),
              Text('Espansioni', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              for (final set in sets)
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => SetScreen(set: set, repository: repository, drafts: widget.drafts),
                    )),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          _PackThumbnail(set: set),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(set.name, style: Theme.of(context).textTheme.titleMedium),
                                const SizedBox(height: 4),
                                Text('${set.code.toUpperCase()} · uscita ${set.releaseDate}',
                                    style: Theme.of(context).textTheme.bodyMedium),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right),
                        ],
                      ),
                    ),
                  ),
                ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.travel_explore),
                  title: const Text('Tutte le espansioni di Magic'),
                  subtitle: const Text('Cerca qualsiasi set uscito in bustine, dal 1993 a oggi'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => AllSetsScreen(repository: repository, drafts: widget.drafts),
                  )),
                ),
              ),
              const SizedBox(height: 24),
              const Text(
                'Apri un\'espansione per aprire bustine, fare un draft contro i bot '
                'o riprendere i tuoi draft salvati.',
                style: TextStyle(color: Colors.grey),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Miniatura della bustina: la foto ufficiale, o un riquadro nei colori del set.
class _PackThumbnail extends StatelessWidget {
  const _PackThumbnail({required this.set});

  final SetDefinition set;

  @override
  Widget build(BuildContext context) {
    const height = 96.0;
    final fallback = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(set.primaryColor), Color(set.secondaryColor)],
        ),
      ),
    );
    return SizedBox(
      height: height,
      width: height * set.packAspectRatio,
      child: packPhoto(set, fallback),
    );
  }
}
