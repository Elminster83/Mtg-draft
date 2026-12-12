import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/decks/deck_list.dart';
import '../../data/decks/archidekt_client.dart';
import '../../data/decks/deck_importer.dart';
import '../../data/online/room_service.dart';
import '../draft/playtest_screen.dart';
import '../game/game_card.dart';
import 'free_match_screen.dart';

/// Un mazzo importato: carte per sezione, formato, controlli, e da qui si
/// prova da soli o si gioca con un amico.
class DeckDetailScreen extends StatefulWidget {
  const DeckDetailScreen({super.key, required this.deck});

  final ImportedDeck deck;

  @override
  State<DeckDetailScreen> createState() => _DeckDetailScreenState();
}

class _DeckDetailScreenState extends State<DeckDetailScreen> {
  DeckImporter get importer => DeckImporter.instance!;
  late ImportedDeck _deck = widget.deck;
  bool _busy = false;
  String? _message;

  Future<void> _save() async {
    _deck.updatedAt = DateTime.now();
    await importer.store.save(_deck);
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _message = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refresh() => _run(() async {
    final id = int.parse(_deck.sourceId);
    final fresh = await importer.fromArchidekt(id);
    if (mounted) {
      setState(() {
        _deck = fresh;
        _message = 'Aggiornato da Archidekt.';
      });
    }
  });

  Future<void> _retry() => _run(() async {
    final missing = await importer.retryMissing(_deck);
    if (mounted) setState(() => _message = missing == 0 ? 'Trovate tutte le carte.' : 'Mancano ancora $missing carte.');
  });

  Future<void> _rename() async {
    final controller = TextEditingController(text: _deck.name);
    final name = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Nome del mazzo'),
        content: TextField(controller: controller, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Annulla')),
          FilledButton(onPressed: () => Navigator.pop(c, controller.text.trim()), child: const Text('Salva')),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    setState(() => _deck.name = name);
    await _save();
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Eliminare il mazzo?'),
        content: Text(
          '"${_deck.name}" sparisce dal telefono${_deck.source == DeckSource.archidekt ? ' (su Archidekt resta)' : ''}.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annulla')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Elimina')),
        ],
      ),
    );
    if (ok != true) return;
    await importer.store.delete(_deck.id);
    if (mounted) Navigator.of(context).pop();
  }

  /// Sposta una riga in un'altra sezione (es. per scegliere il comandante).
  Future<void> _entryMenu(DeckEntry e) async {
    final choice = await showModalBottomSheet<Object>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(e.name, style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
            if (e.card != null)
              ListTile(
                leading: const Icon(Icons.zoom_in),
                title: const Text('Guarda la carta'),
                onTap: () => Navigator.pop(c, 'look'),
              ),
            for (final s in DeckSection.values)
              if (s != e.section)
                ListTile(
                  leading: Icon(switch (s) {
                    DeckSection.commander => Icons.workspace_premium,
                    DeckSection.main => Icons.style,
                    DeckSection.sideboard => Icons.view_sidebar,
                    DeckSection.maybe => Icons.help_outline,
                  }),
                  title: Text('Sposta in: ${s.label}'),
                  onTap: () => Navigator.pop(c, s),
                ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'look') {
      showGameCard(context, e.card!);
      return;
    }
    final s = choice as DeckSection;
    setState(() {
      final i = _deck.entries.indexOf(e);
      _deck.entries[i] = e.copyWith(section: s);
      if (s == DeckSection.commander && !_deck.format.isCommander) _deck.format = PlayFormat.commander;
    });
    await _save();
  }

  void _playtest() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlaytestScreen(deck: [..._deck.libraryCards(), ..._deck.commanderCards()]),
      ),
    );
  }

  Future<void> _playWithFriend() async {
    if (RoomService.instance == null) {
      setState(() => _message = 'Il gioco online non e\' attivo in questa versione dell\'app.');
      return;
    }
    await FreeMatchScreen.create(context, format: _deck.format, deck: _deck);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final problems = _deck.problems();
    return Scaffold(
      appBar: AppBar(
        title: Text(_deck.name),
        actions: [
          IconButton(tooltip: 'Rinomina', onPressed: _rename, icon: const Icon(Icons.edit)),
          PopupMenuButton<String>(
            onSelected: (v) async {
              switch (v) {
                case 'copy':
                  await Clipboard.setData(ClipboardData(text: _deck.toText()));
                  if (mounted) setState(() => _message = 'Lista copiata.');
                case 'site':
                  await launchUrl(
                    Uri.parse(ArchidektClient.deckUrl(int.parse(_deck.sourceId))),
                    mode: LaunchMode.externalApplication,
                  );
                case 'delete':
                  await _delete();
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'copy', child: Text('Copia la lista')),
              if (_deck.source == DeckSource.archidekt)
                const PopupMenuItem(value: 'site', child: Text('Apri su Archidekt')),
              const PopupMenuItem(value: 'delete', child: Text('Elimina')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DropdownButtonFormField<PlayFormat>(
            key: const Key('deck-format'),
            initialValue: _deck.format,
            decoration: const InputDecoration(labelText: 'Formato', prefixIcon: Icon(Icons.rule)),
            items: [for (final f in PlayFormat.values) DropdownMenuItem(value: f, child: Text(f.label))],
            onChanged: (f) async {
              if (f == null) return;
              setState(() => _deck.format = f);
              await _save();
            },
          ),
          const SizedBox(height: 8),
          Text(
            '${_deck.playableCount} carte · ${_deck.source.label}'
            '${_deck.count(DeckSection.sideboard) > 0 ? ' · sideboard ${_deck.count(DeckSection.sideboard)}' : ''}',
          ),
          if (problems.isNotEmpty)
            Card(
              color: theme.colorScheme.tertiaryContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Da controllare (si puo\' giocare lo stesso):',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    for (final p in problems) Text('• $p'),
                  ],
                ),
              ),
            ),
          if (_busy) const LinearProgressIndicator(),
          if (_message != null) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(_message!)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _playtest,
                  icon: const Icon(Icons.back_hand),
                  label: const Text('Prova da solo'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  key: const Key('play-friend'),
                  onPressed: _busy ? null : _playWithFriend,
                  icon: const Icon(Icons.people),
                  label: const Text('Gioca con un amico'),
                ),
              ),
            ],
          ),
          Row(
            children: [
              if (_deck.source == DeckSource.archidekt)
                TextButton.icon(
                  onPressed: _busy ? null : _refresh,
                  icon: const Icon(Icons.sync),
                  label: const Text('Aggiorna da Archidekt'),
                ),
              if (_deck.unresolved.isNotEmpty)
                TextButton.icon(
                  onPressed: _busy ? null : _retry,
                  icon: const Icon(Icons.search),
                  label: const Text('Cerca le carte mancanti'),
                ),
            ],
          ),
          const Text(
            'Tieni premuta una carta per spostarla (per esempio per scegliere il comandante).',
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),
          for (final s in DeckSection.values)
            if (_deck.section(s).isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('${s.label} (${_deck.count(s)})', style: theme.textTheme.titleMedium),
              for (final e in _deck.section(s))
                ListTile(
                  key: ValueKey('entry-${e.section.name}-${e.name}-${e.setCode}'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: SizedBox(
                    width: 28,
                    child: Text('${e.quantity}', textAlign: TextAlign.right, style: theme.textTheme.titleSmall),
                  ),
                  title: Text(e.name),
                  subtitle: e.card == null
                      ? Text('Non trovata su Scryfall', style: TextStyle(color: theme.colorScheme.error))
                      : Text(e.card!.typeLine, maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: e.card?.manaCost.isNotEmpty ?? false
                      ? Text(e.card!.manaCost, style: const TextStyle(fontSize: 12))
                      : null,
                  onTap: e.card == null ? null : () => showGameCard(context, e.card!),
                  onLongPress: () => _entryMenu(e),
                ),
            ],
        ],
      ),
    );
  }
}
