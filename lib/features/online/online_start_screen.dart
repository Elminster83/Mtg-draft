import 'package:material_ui/material_ui.dart';

import '../../core/booster/card_pool.dart';
import '../../core/online/online_models.dart';
import '../../core/sets/set_definition.dart';
import '../../data/card_repository.dart';
import '../../data/drafts/draft_store.dart';
import '../../data/online/online_prefs.dart';
import '../../data/online/room_service.dart';
import 'lobby_screen.dart';
import 'online_draft_screen.dart';

/// Punto di partenza del draft online: si sceglie il nome, poi si crea una
/// stanza (serve un'espansione gia' caricata) o si entra con un codice.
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

  /// Espansione per creare una stanza. Senza, si puo' solo entrare con un codice.
  final SetDefinition? set;
  final CardPool? pool;

  @override
  State<OnlineStartScreen> createState() => _OnlineStartScreenState();
}

class _OnlineStartScreenState extends State<OnlineStartScreen> {
  final _name = TextEditingController();
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    OnlinePrefs.instance?.loadName().then((n) {
      if (mounted && _name.text.isEmpty) setState(() => _name.text = n);
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    super.dispose();
  }

  String? _checkName() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Scrivi il tuo nome: lo vedranno gli amici.');
      return null;
    }
    OnlinePrefs.instance?.saveName(name);
    return name;
  }

  Future<void> _run(Future<void> Function(RoomService service, String name) action) async {
    final service = RoomService.instance;
    final name = _checkName();
    if (service == null || name == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action(service, name);
    } on RoomException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Qualcosa e\' andato storto: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _create() => _run((service, name) async {
        final set = widget.set!;
        final code = await service.createRoom(name: name, setCode: set.code);
        if (!mounted) return;
        await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => LobbyScreen(
            code: code,
            repository: widget.repository,
            drafts: widget.drafts,
            set: set,
            pool: widget.pool,
          ),
        ));
      });

  void _join() => _run((service, name) async {
        final room = await service.joinRoom(_code.text, name: name);
        if (!mounted) return;
        final screen = room.status == RoomStatus.drafting
            ? OnlineDraftScreen(code: room.code, repository: widget.repository, drafts: widget.drafts)
            : LobbyScreen(
                code: room.code,
                repository: widget.repository,
                drafts: widget.drafts,
                set: widget.set?.code == room.setCode ? widget.set : null,
                pool: widget.set?.code == room.setCode ? widget.pool : null,
              );
        await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
      });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final available = RoomService.instance != null;
    final set = widget.set;
    return Scaffold(
      appBar: AppBar(title: const Text('Draft con gli amici')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (!available)
            Card(
              color: theme.colorScheme.errorContainer,
              child: const Padding(
                padding: EdgeInsets.all(12),
                child: Text('Il draft online non e\' ancora attivo in questa versione dell\'app.'),
              ),
            ),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ),
          TextField(
            controller: _name,
            enabled: !_busy,
            textCapitalization: TextCapitalization.words,
            maxLength: 20,
            decoration: const InputDecoration(
              labelText: 'Il tuo nome',
              prefixIcon: Icon(Icons.person),
            ),
          ),
          const SizedBox(height: 16),
          if (set != null) ...[
            Text('Crea una stanza', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text('Draft di ${set.name}. Riceverai un codice da mandare agli amici; '
                'i posti liberi al tavolo li occupano i bot.'),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _busy || !available || widget.pool == null ? null : _create,
              icon: const Icon(Icons.add_home),
              label: const Text('Crea una stanza'),
            ),
            const SizedBox(height: 32),
          ],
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
