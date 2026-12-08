import 'package:material_ui/material_ui.dart';

import '../../core/sets/set_definition.dart';
import '../../core/sets/set_registry.dart';
import '../../data/card_repository.dart';
import '../update/update_checker.dart';
import 'set_screen.dart';

/// Schermata iniziale: elenco delle espansioni disponibili.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.repository, this.checkUpdates = true});

  final CardRepository repository;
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
      appBar: AppBar(title: const Text('Magic Draft tra amici')),
      body: FutureBuilder<List<SetDefinition>>(
        future: _sets,
        builder: (context, snap) {
          if (snap.hasError) return Center(child: Text('Errore: ${snap.error}'));
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final sets = snap.data!;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('Scegli l\'espansione', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              for (final set in sets)
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    contentPadding: const EdgeInsets.all(12),
                    leading: Container(
                      width: 44,
                      height: 64,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(set.primaryColor), Color(set.secondaryColor)],
                        ),
                      ),
                    ),
                    title: Text(set.name),
                    subtitle: Text('${set.code.toUpperCase()} · uscita ${set.releaseDate}'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => SetScreen(set: set, repository: repository),
                    )),
                  ),
                ),
              const SizedBox(height: 24),
              const Text(
                'Altre espansioni, inviti tra amici e il draft vero e proprio arriveranno nei prossimi passi.',
                style: TextStyle(color: Colors.grey),
              ),
            ],
          );
        },
      ),
    );
  }
}
