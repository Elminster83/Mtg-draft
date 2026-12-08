import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/booster/card_pool.dart';
import '../../core/draft/draft_rules.dart';
import '../../core/draft/draft_engine.dart';
import '../../core/draft/draft_session.dart';
import '../../core/draft/saved_draft.dart';
import '../../core/models/booster_pack.dart';
import '../../core/sets/set_definition.dart';
import '../../data/drafts/draft_store.dart';
import '../pack_opening/widgets/card_carousel.dart';
import '../pack_opening/widgets/pack_tear_opener.dart';
import 'deck_builder_screen.dart';
import 'widgets/pool_grid.dart';

/// Il draft vero e proprio: all'inizio di ogni giro si strappa la bustina,
/// poi si scorrono le carte e se ne sceglie una alla volta.
class DraftScreen extends StatefulWidget {
  const DraftScreen({
    super.key,
    required this.set,
    required this.draft,
    this.saved,
    this.store,
    this.cardPool,
    this.changes,
    this.onPicked,
    this.waitingBuilder,
    this.exitMessage,
  });

  final SetDefinition set;
  final DraftSession draft;

  /// Draft online: segnala che sono arrivate scelte dalla rete.
  final Stream<void>? changes;

  /// Draft online: chiamata dopo ogni scelta del giocatore, per inviarla.
  final void Function(DraftPick pick, int index)? onPicked;

  /// Cosa mostrare mentre si aspetta la bustina dal vicino.
  final WidgetBuilder? waitingBuilder;

  /// Testo della finestra "Abbandonare il draft?".
  final String? exitMessage;

  /// Salvataggio sul telefono (si aggiorna a ogni scelta).
  final SavedDraft? saved;
  final DraftStore? store;

  /// Carte del set, per le stampe delle terre base nella prova del mazzo.
  final CardPool? cardPool;

  @override
  State<DraftScreen> createState() => _DraftScreenState();
}

class _DraftScreenState extends State<DraftScreen> {
  DraftSession get draft => widget.draft;
  StreamSubscription<void>? _changes;
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    _changes = widget.changes?.listen((_) {
      if (!mounted) return;
      setState(() {});
      _save();
      if (draft.isFinished) _finish();
    });
    // Si rientra in un draft online che nel frattempo e' finito.
    if (draft.isFinished) WidgetsBinding.instance.addPostFrameCallback((_) => _finish());
  }

  @override
  void dispose() {
    _changes?.cancel();
    super.dispose();
  }

  /// Ultimo giro di cui e' stata mostrata l'apertura della bustina.
  int _openedRound = -1;

  /// Nome dell'ultima carta presa, mostrato sopra il carosello.
  String? _lastPick;

  bool get _opening => !draft.isFinished && _openedRound != draft.round;

  void _pick(PackCard card) {
    final pack = draft.currentPack;
    if (pack == null) return;
    final index = pack.cards.indexOf(card);
    if (index < 0) return;
    late DraftPick picked;
    setState(() {
      picked = draft.pick(index);
      _lastPick = card.card.name;
    });
    widget.onPicked?.call(picked, index);
    _save();
    if (draft.isFinished) _finish();
  }

  void _save() {
    final saved = widget.saved;
    if (saved == null) return;
    saved.picks
      ..clear()
      ..addAll(draft.humanPicks);
    saved.pool
      ..clear()
      ..addAll(draft.humanPool);
    saved.finished = draft.isFinished;
    widget.store?.save(saved);
  }

  void _finish() {
    if (_finishing || !mounted) return;
    _finishing = true;
    final saved = widget.saved ??
        SavedDraft(
          id: 'temp',
          setCode: widget.set.code,
          setName: widget.set.name,
          createdAt: DateTime.now(),
          players: draft.players,
          seed: 0,
          pool: List.of(draft.humanPool),
          finished: true,
        );
    Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
      builder: (_) => DeckBuilderScreen(
        set: widget.set,
        saved: saved,
        store: widget.saved == null ? null : widget.store,
        cardPool: widget.cardPool,
      ),
    ));
  }

  Future<bool> _confirmExit() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Abbandonare il draft?'),
        content: Text(widget.exitMessage ??
            (widget.store != null
                ? 'Il draft resta salvato: puoi riprenderlo dalla pagina dell\'espansione.'
                : 'Le carte scelte finora andranno perse.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Continua')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Esci')),
        ],
      ),
    );
    return leave ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final pool = draft.humanPool;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (await _confirmExit()) navigator.pop();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF121016),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: Text('Bustina ${draft.round + 1} di ${draft.rounds}'),
          actions: [
            TextButton.icon(
              onPressed: () => showPoolSheet(context, pool),
              icon: const Icon(Icons.collections_bookmark),
              label: Text('${pool.length}'),
            ),
          ],
        ),
        body: SafeArea(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 350),
            child: _opening ? _buildOpening() : _buildPicking(),
          ),
        ),
      ),
    );
  }

  Widget _buildOpening() {
    final direction = draft.direction;
    return Column(
      key: ValueKey('open-${draft.round}'),
      children: [
        const SizedBox(height: 8),
        _DirectionBanner(direction: direction, players: draft.players),
        Expanded(
          child: PackTearOpener(
            set: widget.set,
            pack: draft.openedPack,
            onOpened: () => setState(() => _openedRound = draft.round),
          ),
        ),
        const Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Scorri il dito sul bordo della bustina per strapparla (o toccala)',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70),
          ),
        ),
      ],
    );
  }

  Widget _buildPicking() {
    final pack = draft.currentPack;
    if (pack == null) {
      // Con i bot non succede (scelgono subito); con gli amici in rete si
      // aspetta la bustina dal vicino.
      return KeyedSubtree(
        key: const ValueKey('waiting'),
        child: widget.waitingBuilder?.call(context) ??
            const Center(child: Text('In attesa della prossima bustina...')),
      );
    }
    final waiting = draft.waitingPacks;
    return Column(
      key: ValueKey('pick-${pack.id}-${draft.pickNumber}'),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 8,
            alignment: WrapAlignment.center,
            children: [
              Chip(
                label: Text('Scelta ${draft.pickNumber}'),
                visualDensity: VisualDensity.compact,
              ),
              Chip(
                avatar: Icon(
                    draft.direction == PassDirection.left ? Icons.arrow_back : Icons.arrow_forward,
                    size: 16),
                label: Text(draft.direction == PassDirection.left
                    ? 'Passi a sinistra'
                    : 'Passi a destra'),
                visualDensity: VisualDensity.compact,
              ),
              if (waiting > 0)
                Chip(
                  avatar: const Icon(Icons.layers, size: 16),
                  label: Text(waiting == 1 ? '1 bustina in attesa' : '$waiting bustine in attesa'),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
        ),
        if (_lastPick != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('Hai preso: $_lastPick',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white60, fontSize: 13)),
          ),
        Expanded(
          child: CardCarousel(
            cards: pack.cards,
            actionBuilder: (context, card) => Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => _pick(card),
                  icon: const Icon(Icons.check),
                  label: const Text('Scegli questa carta'),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DirectionBanner extends StatelessWidget {
  const _DirectionBanner({required this.direction, required this.players});
  final PassDirection direction;
  final int players;

  @override
  Widget build(BuildContext context) {
    final left = direction == PassDirection.left;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(left ? Icons.arrow_back : Icons.arrow_forward, color: Colors.white70),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            '$players giocatori - si passa a ${left ? 'sinistra' : 'destra'}',
            style: const TextStyle(color: Colors.white70),
          ),
        ),
      ],
    );
  }
}
