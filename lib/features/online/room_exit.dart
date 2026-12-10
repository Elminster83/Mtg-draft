import 'package:material_ui/material_ui.dart';

import '../../core/online/online_models.dart';
import '../../data/online/online_prefs.dart';
import '../../data/online/room_service.dart';

/// Uscita esplicita da una stanza o da un torneo. E' l'unico modo per
/// uscirne: chiudere l'app o tornare indietro non fa perdere il posto.
class RoomExit {
  /// Chiede conferma e abbandona la stanza [code]. Restituisce true se si e'
  /// davvero usciti.
  static Future<bool> abandon(BuildContext context, String code) async {
    final service = RoomService.instance;
    Room? room;
    String? uid;
    if (service != null) {
      try {
        uid = await service.signIn();
        room = await service.watchRoom(code).first.timeout(const Duration(seconds: 8));
      } catch (_) {
        // Senza rete si puo' comunque uscire.
      }
    }
    if (!context.mounted) return false;
    final isHost = room != null && room.hostUid == uid;
    final lobby = room?.status == RoomStatus.lobby;
    final (title, text, action) = switch ((room, lobby, isHost)) {
      (null, _, _) => (
          'Abbandonare la stanza $code?',
          'Al prossimo avvio l\'app non ti riportera\' piu\' in questa stanza.',
          'Abbandona',
        ),
      (_, true, true) => (
          'Chiudere la stanza?',
          'Sei l\'amministratore: la stanza $code si chiude per tutti.',
          'Chiudi la stanza',
        ),
      (_, true, false) => (
          'Uscire dalla stanza?',
          'Liberi il tuo posto al tavolo. Puoi rientrare con il codice $code finche\' il draft non inizia.',
          'Esci',
        ),
      _ => (
          'Abbandonare il torneo?',
          [
            'Le carte e il mazzo restano salvati sul telefono, ma non giocherai piu\' il torneo della stanza $code: '
                'gli incontri ancora aperti li perdi 0-2.',
            if (room!.tournament == null)
              'Se il draft e\' ancora in corso, gli altri restano ad aspettare le tue scelte.',
            if (isHost)
              'Sei l\'amministratore: senza di te gli altri non possono sorteggiare i turni ne\' registrare i risultati.',
          ].join('\n\n'),
          'Abbandona il torneo',
        ),
    };
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Resto')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(c).colorScheme.error),
            onPressed: () => Navigator.pop(c, true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (ok != true) return false;
    try {
      if (service != null && room != null) {
        if (lobby && isHost) {
          await service.closeRoom(code);
        } else if (lobby) {
          await service.leaveRoom(code);
        } else {
          await service.dropOut(code);
        }
      }
    } on RoomException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
      return false;
    }
    await ActiveRoom.instance?.clear();
    return true;
  }
}
