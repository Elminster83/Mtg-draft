import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/decks/deck_list.dart';
import '../../core/profile/user_profile.dart';
import '../../data/decks/archidekt_client.dart';
import '../../data/decks/deck_importer.dart';
import '../../data/online/online_prefs.dart';
import 'deck_detail_screen.dart';

/// I miei mazzi: quelli importati da una lista di testo o da Archidekt.
///
/// Con [pickFor] si sceglie un mazzo (per una partita): toccandolo si torna
/// indietro con il mazzo scelto.
class MyDecksScreen extends StatefulWidget {
  const MyDecksScreen({super.key, this.pickFor});

  /// Formato della partita per cui si sceglie il mazzo (null: solo gestione).
  final PlayFormat? pickFor;

  @override
  State<MyDecksScreen> createState() => _MyDecksScreenState();
}

class _MyDecksScreenState extends State<MyDecksScreen> {
  DeckImporter get importer => DeckImporter.instance!;
  List<ImportedDeck>? _decks;
  String _archidektUser = '';

  bool get picking => widget.pickFor != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final decks = await importer.store.list();
    final profile = await OnlinePrefs.instance?.loadProfile() ?? const UserProfile();
    if (!mounted) return;
    setState(() {
      _decks = decks;
      _archidektUser = profile.archidektUser;
    });
  }

  Future<void> _open(ImportedDeck deck) async {
    if (picking) {
      Navigator.of(context).pop(deck);
      return;
    }
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => DeckDetailScreen(deck: deck)));
    await _load();
  }

  /// Dopo un'importazione: si apre il mazzo (o lo si sceglie subito).
  Future<void> _imported(ImportedDeck? deck) async {
    if (deck == null || !mounted) return;
    await _load();
    if (!mounted) return;
    if (picking) {
      Navigator.of(context).pop(deck);
    } else {
      await _open(deck);
    }
  }

  Future<void> _importText() async {
    final deck = await Navigator.of(context)
        .push<ImportedDeck>(MaterialPageRoute(builder: (_) => ImportTextScreen(format: widget.pickFor)));
    await _imported(deck);
  }

  Future<void> _importArchidekt() async {
    final deck = await Navigator.of(context)
        .push<ImportedDeck>(MaterialPageRoute(builder: (_) => ArchidektDecksScreen(format: widget.pickFor)));
    await _imported(deck);
  }

  Widget _deckTile(ImportedDeck d) {
    final theme = Theme.of(context);
    final fits = widget.pickFor == null || widget.pickFor!.isCommander == d.format.isCommander;
    final problems = d.problems();
    final cover = d.commanders.firstOrNull?.card ?? d.section(DeckSection.main).firstOrNull?.card;
    return Card(
      child: ListTile(
        key: ValueKey('deck-${d.id}'),
        leading: CircleAvatar(
          backgroundImage: cover?.imageSmall != null || cover?.imageNormal != null
              ? NetworkImage(cover!.imageSmall ?? cover.imageNormal!)
              : null,
          child: cover == null ? Icon(d.format.isCommander ? Icons.workspace_premium : Icons.style) : null,
        ),
        title: Text(d.name),
        subtitle: Text(
          [
            d.format.label,
            '${d.playableCount} carte',
            d.source.label,
            if (problems.isNotEmpty) 'da controllare',
          ].join(' · '),
          style: problems.isNotEmpty ? TextStyle(color: theme.colorScheme.tertiary) : null,
        ),
        trailing: Icon(picking ? (fits ? Icons.check_circle_outline : Icons.warning_amber) : Icons.chevron_right),
        onTap: () => _open(d),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final decks = _decks;
    final fitting = decks == null || widget.pickFor == null
        ? decks
        : [...decks.where((d) => d.format.isCommander == widget.pickFor!.isCommander)];
    final others = decks == null || widget.pickFor == null
        ? const <ImportedDeck>[]
        : [...decks.where((d) => !fitting!.contains(d))];
    return Scaffold(
      appBar: AppBar(title: Text(picking ? 'Scegli il mazzo (${widget.pickFor!.label})' : 'I miei mazzi')),
      body: decks == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text('Importa un mazzo', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                Card(
                  child: ListTile(
                    key: const Key('import-archidekt'),
                    leading: const Icon(Icons.cloud_download),
                    title: const Text('Dai miei mazzi su Archidekt'),
                    subtitle: Text(
                      _archidektUser.isEmpty
                          ? 'Collega il tuo nome utente di archidekt.com e scegli il mazzo'
                          : 'Collegato come $_archidektUser',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _importArchidekt,
                  ),
                ),
                Card(
                  child: ListTile(
                    key: const Key('import-text'),
                    leading: const Icon(Icons.description),
                    title: const Text('Da una lista di testo o file .txt'),
                    subtitle: const Text('Incolla la lista esportata da Moxfield, Arena, MTGO o scritta a mano'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _importText,
                  ),
                ),
                const SizedBox(height: 16),
                if (decks.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Text(
                      'Non hai ancora mazzi. Importane uno qui sopra: si salva sul telefono e lo usi '
                      'per giocare con un amico, anche a distanza.',
                      textAlign: TextAlign.center,
                    ),
                  )
                else ...[
                  Text(picking ? 'Mazzi adatti' : 'Mazzi salvati', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  if (fitting!.isEmpty)
                    Text('Nessun mazzo ${widget.pickFor!.label}: importane uno o scegline un altro qui sotto.'),
                  for (final d in fitting) _deckTile(d),
                  if (others.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text('Altri formati', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 8),
                    for (final d in others) _deckTile(d),
                  ],
                ],
              ],
            ),
    );
  }
}

/// Incolla una lista (o aprila da un file .txt), scegli nome e formato.
class ImportTextScreen extends StatefulWidget {
  const ImportTextScreen({super.key, this.format});

  final PlayFormat? format;

  @override
  State<ImportTextScreen> createState() => _ImportTextScreenState();
}

class _ImportTextScreenState extends State<ImportTextScreen> {
  final _text = TextEditingController();
  final _name = TextEditingController();
  late PlayFormat? _format = widget.format;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text != null && mounted) setState(() => _text.text = data!.text!);
  }

  Future<void> _openFile() async {
    try {
      final file = await FilePicker.pickFile(dialogTitle: 'Scegli la lista (.txt)');
      if (file == null) return;
      final text = utf8.decode(await file.readAsBytes(), allowMalformed: true);
      if (!mounted) return;
      setState(() {
        _text.text = text;
        if (_name.text.isEmpty) _name.text = file.name.replaceFirst(RegExp(r'\.[A-Za-z0-9]+$'), '');
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'File non letto: $e');
    }
  }

  Future<void> _import() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final deck = await DeckImporter.instance!.fromText(_text.text, name: _name.text, format: _format);
      if (mounted) Navigator.of(context).pop(deck);
    } on DeckImportException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Importazione non riuscita: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Importa una lista')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Una carta per riga, con il numero di copie: "4 Lightning Bolt". Vanno bene anche le righe '
            'con la stampa, "1 Sol Ring (CMM) 464", e le sezioni Commander, Deck e Sideboard.\n'
            'Da Moxfield: apri il mazzo, Altro > Esporta > Copia testo, poi "Incolla" qui.',
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _paste,
                  icon: const Icon(Icons.content_paste),
                  label: const Text('Incolla'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy ? null : _openFile,
                  icon: const Icon(Icons.file_open),
                  label: const Text('Apri file .txt'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('deck-text'),
            controller: _text,
            minLines: 8,
            maxLines: 16,
            enabled: !_busy,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: 'Commander\n1 Atraxa, Praetors\' Voice\n\nDeck\n1 Sol Ring\n1 Command Tower\n...',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('deck-name'),
            controller: _name,
            enabled: !_busy,
            decoration: const InputDecoration(labelText: 'Nome del mazzo (facoltativo)', prefixIcon: Icon(Icons.edit)),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<PlayFormat?>(
            initialValue: _format,
            decoration: const InputDecoration(labelText: 'Formato', prefixIcon: Icon(Icons.rule)),
            items: [
              const DropdownMenuItem(value: null, child: Text('Riconosci da solo')),
              for (final f in PlayFormat.values) DropdownMenuItem(value: f, child: Text(f.label)),
            ],
            onChanged: _busy ? null : (f) => setState(() => _format = f),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ),
          const SizedBox(height: 16),
          if (_busy) const LinearProgressIndicator(),
          FilledButton.icon(
            key: const Key('do-import'),
            onPressed: _busy ? null : _import,
            icon: const Icon(Icons.download_done),
            label: Text(_busy ? 'Cerco le carte su Scryfall...' : 'Importa'),
          ),
        ],
      ),
    );
  }
}

/// I mazzi pubblici di un utente di Archidekt. Il nome utente si collega al
/// profilo dell'app, cosi' la volta dopo e' gia' pronto.
class ArchidektDecksScreen extends StatefulWidget {
  const ArchidektDecksScreen({super.key, this.format});

  final PlayFormat? format;

  @override
  State<ArchidektDecksScreen> createState() => _ArchidektDecksScreenState();
}

class _ArchidektDecksScreenState extends State<ArchidektDecksScreen> {
  DeckImporter get importer => DeckImporter.instance!;
  final _user = TextEditingController();
  final _link = TextEditingController();
  List<ArchidektDeckSummary>? _decks;
  late bool? _commanderOnly = widget.format?.isCommander;
  bool _busy = false;
  String? _error;
  String? _linked;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final p = await OnlinePrefs.instance?.loadProfile() ?? const UserProfile();
    if (!mounted) return;
    _user.text = p.archidektUser;
    if (p.archidektUser.isNotEmpty) {
      _linked = p.archidektUser;
      await _search();
    } else {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _user.dispose();
    _link.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on ArchidektException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on DeckImportException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'Qualcosa e\' andato storto: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Cerca i mazzi e collega il nome utente al profilo.
  Future<void> _search() => _run(() async {
    final name = _user.text.trim();
    final decks = await importer.archidekt.userDecks(name);
    final prefs = OnlinePrefs.instance;
    if (prefs != null && name != _linked) {
      final p = await prefs.loadProfile();
      await prefs.saveProfile(p.copyWith(archidektUser: name));
      _linked = name;
    }
    if (mounted) setState(() => _decks = decks);
  });

  Future<void> _import(int id) => _run(() async {
    final deck = await importer.fromArchidekt(id);
    if (mounted) Navigator.of(context).pop(deck);
  });

  void _importLink() {
    final id = ArchidektClient.deckIdFrom(_link.text);
    if (id == null) {
      setState(() => _error = 'Incolla il link del mazzo, tipo https://archidekt.com/decks/123456');
      return;
    }
    _import(id);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final decks = _decks;
    final shown = decks == null || _commanderOnly == null
        ? decks
        : [...decks.where((d) => d.format.isCommander == _commanderOnly)];
    return Scaffold(
      appBar: AppBar(title: const Text('Mazzi da Archidekt')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Crea e gestisci i mazzi su archidekt.com (gratis), poi scrivi qui il tuo nome utente: '
            'l\'app lo ricorda nel profilo e ti mostra i tuoi mazzi pubblici o "non in elenco".',
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('archidekt-user'),
                  controller: _user,
                  enabled: !_busy,
                  autocorrect: false,
                  decoration: const InputDecoration(labelText: 'Nome utente Archidekt', prefixIcon: Icon(Icons.person)),
                  onSubmitted: (_) => _search(),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const Key('archidekt-search'),
                onPressed: _busy ? null : _search,
                child: Text(_linked == null ? 'Collega' : 'Aggiorna'),
              ),
            ],
          ),
          if (_busy) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ),
          if (decks != null) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: Text('Tutti (${decks.length})'),
                  selected: _commanderOnly == null,
                  onSelected: (_) => setState(() => _commanderOnly = null),
                ),
                ChoiceChip(
                  label: const Text('Commander'),
                  selected: _commanderOnly == true,
                  onSelected: (_) => setState(() => _commanderOnly = true),
                ),
                ChoiceChip(
                  label: const Text('Altri formati'),
                  selected: _commanderOnly == false,
                  onSelected: (_) => setState(() => _commanderOnly = false),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (shown!.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('Nessun mazzo pubblico trovato. Su Archidekt i mazzi privati non si possono leggere.'),
              ),
            for (final d in shown)
              Card(
                child: ListTile(
                  key: ValueKey('archidekt-${d.id}'),
                  leading: Icon(d.format.isCommander ? Icons.workspace_premium : Icons.style),
                  title: Text(d.name),
                  subtitle: Text(d.format.label),
                  trailing: const Icon(Icons.download),
                  onTap: _busy ? null : () => _import(d.id),
                ),
              ),
          ],
          const SizedBox(height: 24),
          Text('Oppure dal link di un mazzo', style: theme.textTheme.titleSmall),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _link,
                  enabled: !_busy,
                  decoration: const InputDecoration(hintText: 'https://archidekt.com/decks/...'),
                ),
              ),
              IconButton(onPressed: _busy ? null : _importLink, icon: const Icon(Icons.download)),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Dati dei mazzi da Archidekt, carte e immagini da Scryfall.',
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
