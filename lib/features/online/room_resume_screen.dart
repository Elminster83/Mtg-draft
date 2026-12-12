import 'package:material_ui/material_ui.dart';

import '../../core/online/online_models.dart';
import '../../data/card_repository.dart';
import '../../data/drafts/draft_store.dart';
import '../../data/online/online_prefs.dart';
import '../../data/online/room_service.dart';
import '../decks/free_match_screen.dart';
import 'lobby_screen.dart';
import 'online_draft_screen.dart';
import 'room_exit.dart';

/// Riporta nella stanza in cui si era (dopo un riavvio o un'uscita per
/// errore): sala d'attesa, draft, mazzo o torneo, a seconda di dove si e'
/// arrivati.
class RoomResumeScreen extends StatefulWidget {
  const RoomResumeScreen({super.key, required this.code, required this.repository, this.drafts});

  final String code;
  final CardRepository repository;
  final DraftStore? drafts;

  @override
  State<RoomResumeScreen> createState() => _RoomResumeScreenState();
}

class _RoomResumeScreenState extends State<RoomResumeScreen> {
  String? _error;

  /// La stanza non c'e' piu' o non si ha piu' un posto: non si riprova.
  bool _gone = false;

  @override
  void initState() {
    super.initState();
    _go();
  }

  Future<void> _go() async {
    setState(() {
      _error = null;
      _gone = false;
    });
    final service = RoomService.instance;
    if (service == null) {
      setState(() => _error = 'Il gioco online non e\' attivo in questa versione dell\'app.');
      return;
    }
    try {
      final uid = await service.signIn();
      final room = await service.watchRoom(widget.code).first.timeout(const Duration(seconds: 15));
      if (!mounted) return;
      if (room == null) {
        await ActiveRoom.instance?.clear();
        setState(() {
          _gone = true;
          _error = 'La stanza ${widget.code} non esiste piu\'.';
        });
        return;
      }
      if (room.status == RoomStatus.drafting && room.seatOf(uid) < 0) {
        await ActiveRoom.instance?.clear();
        setState(() {
          _gone = true;
          _error = 'Il draft della stanza ${widget.code} e\' iniziato senza di te.';
        });
        return;
      }
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
        builder: (_) => room.isFreePlay
            ? FreeMatchScreen(code: room.code)
            : room.status == RoomStatus.lobby
            ? LobbyScreen(code: room.code, repository: widget.repository, drafts: widget.drafts)
            : OnlineDraftScreen(code: room.code, repository: widget.repository, drafts: widget.drafts),
      ));
    } on RoomException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Non riesco a raggiungere la stanza: controlla la connessione.');
    }
  }

  Future<void> _abandon() async {
    if (await RoomExit.abandon(context, widget.code) && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Stanza ${widget.code}')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: _error == null
              ? const Column(mainAxisSize: MainAxisSize.min, children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('Ti riporto dove eri rimasto...'),
                ])
              : Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  if (_gone)
                    FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Torna all\'inizio'))
                  else ...[
                    FilledButton(onPressed: _go, child: const Text('Riprova')),
                    const SizedBox(height: 8),
                    TextButton(onPressed: _abandon, child: const Text('Abbandona la stanza')),
                  ],
                ]),
        ),
      ),
    );
  }
}
