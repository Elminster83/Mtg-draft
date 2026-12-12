import 'package:material_ui/material_ui.dart';

import '../../core/sets/set_definition.dart';
import '../../data/card_repository.dart';
import '../../data/drafts/draft_store.dart';
import '../../data/online/online_prefs.dart';
import '../../data/online/room_service.dart';
import '../../core/decks/deck_list.dart';
import '../decks/free_match_screen.dart';
import '../decks/my_decks_screen.dart';
import '../online/online_start_screen.dart';
import '../online/room_exit.dart';
import '../online/room_resume_screen.dart';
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
  late final Future<List<SetDefinition>> _sets = widget.repository.latestSets();

  CardRepository get repository => widget.repository;

  /// Stanza in cui si e' dentro (null se nessuna).
  String? _activeRoom;

  /// Al primo avvio si torna da soli nella stanza in corso, una volta sola.
  static bool _autoResumed = false;

  @override
  void initState() {
    super.initState();
    if (widget.checkUpdates) {
      WidgetsBinding.instance.addPostFrameCallback((_) => UpdateChecker.checkAndPrompt(context));
    }
    _loadActiveRoom(autoOpen: !_autoResumed);
    _autoResumed = true;
  }

  Future<void> _loadActiveRoom({bool autoOpen = false}) async {
    final store = ActiveRoom.instance;
    if (store == null || RoomService.instance == null) return;
    var code = await store.load();
    // Versioni vecchie dell'app non salvavano la stanza: si riprende l'ultimo
    // draft online recente.
    if (code == null && await store.neverSaved) {
      final recent = (await widget.drafts.list())
          .where((d) => d.isOnline && DateTime.now().difference(d.createdAt) < const Duration(days: 3))
          .firstOrNull;
      code = recent?.roomCode;
      if (code != null) {
        await store.save(code);
      } else {
        await store.clear();
      }
    }
    if (!mounted) return;
    setState(() => _activeRoom = code);
    if (autoOpen && code != null) _resume(code);
  }

  Future<void> _resume(String code) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => RoomResumeScreen(code: code, repository: repository, drafts: widget.drafts),
    ));
    await _loadActiveRoom();
  }

  /// Apre una schermata della stanza e al ritorno ricontrolla la stanza in corso.
  Future<void> _openOnline() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => OnlineStartScreen(repository: repository, drafts: widget.drafts),
    ));
    await _loadActiveRoom();
  }

  /// Partita libera con i mazzi importati: si sceglie il formato e si crea la stanza.
  Future<void> _freeMatch() async {
    final format = await showModalBottomSheet<PlayFormat>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(title: Text('Che formato giocate?', style: TextStyle(fontWeight: FontWeight.bold))),
            ListTile(
              leading: const Icon(Icons.workspace_premium),
              title: const Text('Commander'),
              subtitle: const Text('100 carte, comandante, 40 punti vita'),
              onTap: () => Navigator.pop(c, PlayFormat.commander),
            ),
            ListTile(
              leading: const Icon(Icons.style),
              title: const Text('Standard e altri formati da 60 carte'),
              subtitle: const Text('20 punti vita'),
              onTap: () => Navigator.pop(c, PlayFormat.standard),
            ),
            ListTile(
              leading: const Icon(Icons.casino),
              title: const Text('Libero'),
              subtitle: const Text('Qualsiasi mazzo, 20 punti vita'),
              onTap: () => Navigator.pop(c, PlayFormat.casual),
            ),
          ],
        ),
      ),
    );
    if (format == null || !mounted) return;
    await FreeMatchScreen.create(context, format: format);
    await _loadActiveRoom();
  }

  Future<void> _abandon(String code) async {
    if (await RoomExit.abandon(context, code)) await _loadActiveRoom();
  }

  Widget _activeRoomCard(BuildContext context, String code) {
    final theme = Theme.of(context);
    return Card(
      key: const Key('active-room'),
      color: theme.colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              const Icon(Icons.meeting_room, size: 32),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Sei nella stanza $code', style: theme.textTheme.titleMedium),
                  const Text('Mazzo e torneo restano salvati finche\' non abbandoni.'),
                ]),
              ),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _resume(code),
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Riprendi'),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () => _abandon(code),
                child: const Text('Abbandona'),
              ),
            ]),
          ],
        ),
      ),
    );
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
              if (_activeRoom != null) ...[
                _activeRoomCard(context, _activeRoom!),
                const SizedBox(height: 16),
              ],
              Text('Gioca con gli amici', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.add_home),
                  title: const Text('Crea una stanza'),
                  subtitle: const Text('Sei l\'amministratore: scegli espansione, posti e chi siede dove'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _openOnline,
                ),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.vpn_key),
                  title: const Text('Entra in una stanza con un codice'),
                  subtitle: const Text('Un amico ti ha invitato'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _openOnline,
                ),
              ),
              Card(
                child: ListTile(
                  key: const Key('free-match'),
                  leading: const Icon(Icons.people),
                  title: const Text('Partita 1 contro 1 con i tuoi mazzi'),
                  subtitle: const Text('Commander o 60 carte, con un amico anche a distanza'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: RoomService.instance == null ? null : _freeMatch,
                ),
              ),
              Card(
                child: ListTile(
                  key: const Key('my-decks'),
                  leading: const Icon(Icons.style),
                  title: const Text('I miei mazzi'),
                  subtitle: const Text('Importa da Archidekt o da una lista (Moxfield, Arena, file .txt)'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MyDecksScreen())),
                ),
              ),
              const SizedBox(height: 24),
              Text('Ultime uscite', style: Theme.of(context).textTheme.titleMedium),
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
                          PackThumbnail(set: set),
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
                  subtitle: const Text('Scorri o cerca qualsiasi set uscito in bustine, dal 1993 a oggi'),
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
