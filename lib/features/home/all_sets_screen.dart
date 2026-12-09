import 'package:material_ui/material_ui.dart';

import '../../core/sets/generic_set.dart';
import '../../core/sets/set_definition.dart';
import '../../core/sets/set_registry.dart';
import '../../data/card_repository.dart';
import '../../data/drafts/draft_store.dart';
import 'set_screen.dart';

/// Tutte le espansioni di Magic uscite in bustine, prese da Scryfall, con
/// ricerca per nome, codice o anno.
///
/// Senza [pick] tocca un set per aprirlo; con [pick] la schermata serve a
/// sceglierne uno (per esempio nella stanza) e lo restituisce.
class AllSetsScreen extends StatefulWidget {
  const AllSetsScreen({super.key, required this.repository, this.drafts, this.pick = false});

  final CardRepository repository;
  final DraftStore? drafts;
  final bool pick;

  @override
  State<AllSetsScreen> createState() => _AllSetsScreenState();
}

class _AllSetsScreenState extends State<AllSetsScreen> {
  List<ScryfallSetInfo>? _sets;
  Map<String, SetDefinition> _curated = const {};
  String? _error;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool refresh = false}) async {
    setState(() => _error = null);
    try {
      final curated = await SetRegistry.loadAll();
      final sets = await widget.repository.draftableSets(refresh: refresh);
      if (!mounted) return;
      setState(() {
        _curated = {for (final s in curated) s.code: s};
        _sets = sets;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Impossibile scaricare l\'elenco delle espansioni. '
            'Serve internet la prima volta.\n$e');
      }
    }
  }

  List<ScryfallSetInfo> get _filtered {
    final q = _query.trim().toLowerCase();
    final sets = _sets ?? const [];
    if (q.isEmpty) return sets;
    return [
      for (final s in sets)
        if (s.name.toLowerCase().contains(q) || s.code == q || s.year == q) s,
    ];
  }

  void _open(ScryfallSetInfo info) {
    final set = _curated[info.code] ?? GenericSet.build(info);
    if (widget.pick) {
      Navigator.of(context).pop(set);
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => SetScreen(set: set, repository: widget.repository, drafts: widget.drafts),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final sets = _filtered;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.pick ? 'Scegli l\'espansione' : 'Tutte le espansioni'),
        actions: [
          IconButton(
            tooltip: 'Aggiorna elenco',
            onPressed: () => _load(refresh: true),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              key: const Key('set-search'),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Cerca per nome, codice o anno (es. Innistrad, M19, 2015)',
                border: OutlineInputBorder(),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Expanded(
            child: _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        FilledButton(onPressed: _load, child: const Text('Riprova')),
                      ]),
                    ),
                  )
                : _sets == null
                    ? const Center(child: CircularProgressIndicator())
                    : sets.isEmpty
                        ? const Center(child: Text('Nessuna espansione trovata'))
                        : ListView.builder(
                            itemCount: sets.length + 1,
                            itemBuilder: (context, i) {
                              if (i == sets.length) {
                                return const Padding(
                                  padding: EdgeInsets.all(16),
                                  child: Text(
                                    'Le espansioni con la stella hanno la bustina fedele (probabilita\' '
                                    'ufficiali e foto). Le altre usano una bustina standard calcolata '
                                    'dalle rarita\': per i set piu\' vecchi e\' un\'approssimazione.',
                                    style: TextStyle(color: Colors.grey, fontSize: 12),
                                  ),
                                );
                              }
                              final s = sets[i];
                              final curated = _curated.containsKey(s.code);
                              return ListTile(
                                leading: Icon(curated ? Icons.star : Icons.collections_bookmark,
                                    color: curated ? Colors.amber : null),
                                title: Text(s.name),
                                subtitle: Text('${s.code.toUpperCase()} · ${s.year} · ${s.typeLabel}'),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => _open(s),
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }
}
