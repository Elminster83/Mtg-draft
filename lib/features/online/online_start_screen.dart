import 'package:material_ui/material_ui.dart';

import '../../core/booster/card_pool.dart';
import '../../core/online/online_models.dart';
import '../../core/profile/user_profile.dart';
import '../../core/sets/set_definition.dart';
import '../../data/card_repository.dart';
import '../../data/drafts/draft_store.dart';
import '../../data/online/online_prefs.dart';
import '../../data/online/room_service.dart';
import '../decks/free_match_screen.dart';
import '../profile/player_avatar.dart';
import '../profile/profile_screen.dart';
import 'lobby_screen.dart';
import 'online_draft_screen.dart';

/// Giocare con gli amici: si crea una stanza (e se ne diventa
/// l'amministratore) o si entra con un codice. Si entra sempre con il
/// proprio profilo.
class OnlineStartScreen extends StatefulWidget {
  const OnlineStartScreen({
    super.key,
    required this.repository,
    this.drafts,
    this.set,
    this.pool,
  });

  final CardRepository repository;
  final DraftStore? drafts;

  /// Espansione gia' scelta (se si arriva dalla pagina di un'espansione).
  /// L'amministratore la puo' sempre cambiare nella stanza.
  final SetDefinition? set;
  final CardPool? pool;

  @override
  State<OnlineStartScreen> createState() => _OnlineStartScreenState();
}

class _OnlineStartScreenState extends State<OnlineStartScreen> {
  final _code = TextEditingController();
  UserProfile? _profile;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final p = await OnlinePrefs.instance?.loadProfile() ?? const UserProfile();
    if (mounted) setState(() => _profile = p);
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _editProfile() async {
    final p = await Navigator.of(context)
        .push<UserProfile>(MaterialPageRoute(builder: (_) => const ProfileScreen()));
    if (p != null && mounted) setState(() => _profile = p);
  }

  Future<void> _run(Future<void> Function(RoomService service, UserProfile profile) action) async {
    final service = RoomService.instance;
    if (service == null) return;
    final profile = await ProfileScreen.ensure(context);
    if (profile == null || !mounted) return;
    setState(() {
      _profile = profile;
      _busy = true;
      _error = null;
    });
    try {
      await action(service, profile);
    } on RoomException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Qualcosa e\' andato storto: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openLobby(String code, {bool sameSet = true}) =>
      Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => LobbyScreen(
          code: code,
          repository: widget.repository,
          drafts: widget.drafts,
          set: sameSet ? widget.set : null,
          pool: sameSet ? widget.pool : null,
        ),
      ));

  void _create() => _run((service, profile) async {
        final code = await service.createRoom(profile: profile, setCode: widget.set?.code ?? '');
        await ActiveRoom.instance?.save(code);
        if (!mounted) return;
        await _openLobby(code);
      });

  void _join() => _run((service, profile) async {
        final room = await service.joinRoom(_code.text, profile: profile);
        await ActiveRoom.instance?.save(room.code);
        if (!mounted) return;
        if (room.isFreePlay) {
          await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => FreeMatchScreen(code: room.code)));
          return;
        }
        if (room.status == RoomStatus.drafting) {
          await Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) =>
                OnlineDraftScreen(code: room.code, repository: widget.repository, drafts: widget.drafts),
          ));
          return;
        }
        await _openLobby(room.code, sameSet: widget.set?.code == room.setCode);
      });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final available = RoomService.instance != null;
    final profile = _profile;
    return Scaffold(
      appBar: AppBar(title: const Text('Gioca con gli amici')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (!available)
            Card(
              color: theme.colorScheme.errorContainer,
              child: const Padding(
                padding: EdgeInsets.all(12),
                child: Text('Il gioco online non e\' ancora attivo in questa versione dell\'app.'),
              ),
            ),
          Card(
            child: ListTile(
              leading: PlayerAvatar(name: profile?.nickname ?? '', avatar: profile?.avatar ?? ''),
              title: Text(profile == null || !profile.isComplete ? 'Crea il tuo profilo' : profile.nickname),
              subtitle: Text(profile != null && profile.fullName.isNotEmpty
                  ? profile.fullName
                  : 'Entri nelle stanze con questo nome e questa foto'),
              trailing: const Icon(Icons.edit),
              onTap: _busy ? null : _editProfile,
            ),
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ),
          const SizedBox(height: 16),
          Text('Crea una stanza', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(widget.set == null
              ? 'Sarai l\'amministratore: scegli espansione, posti al tavolo e chi siede dove, '
                  'poi mandi il codice agli amici.'
              : 'Sarai l\'amministratore. Espansione: ${widget.set!.name} (la puoi cambiare nella stanza).'),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _busy || !available ? null : _create,
            icon: const Icon(Icons.add_home),
            label: const Text('Crea una stanza'),
          ),
          const SizedBox(height: 32),
          Text('Entra con un codice', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          const Text('Scrivi il codice che ti ha mandato chi ha creato la stanza.'),
          const SizedBox(height: 8),
          TextField(
            controller: _code,
            enabled: !_busy,
            textCapitalization: TextCapitalization.characters,
            maxLength: 5,
            style: const TextStyle(letterSpacing: 6, fontSize: 22),
            decoration: const InputDecoration(
              labelText: 'Codice stanza',
              prefixIcon: Icon(Icons.vpn_key),
            ),
            onSubmitted: (_) => _join(),
          ),
          FilledButton.tonalIcon(
            onPressed: _busy || !available ? null : _join,
            icon: const Icon(Icons.login),
            label: const Text('Entra'),
          ),
        ],
      ),
    );
  }
}
