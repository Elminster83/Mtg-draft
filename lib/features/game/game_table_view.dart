import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../core/game/game_board.dart';
import '../../core/models/mtg_card.dart';
import '../pack_opening/widgets/card_image.dart';
import 'game_card.dart';

/// Il tavolo di gioco: in alto il lato dell'avversario, in basso il proprio
/// con la mano. Tutto manuale, come con le carte vere: si tocca una carta in
/// mano per giocarla, una sul campo per tapparla, si tiene premuto per tutte
/// le altre azioni.
///
/// Non conosce Firebase: dopo ogni azione chiama [onChanged] e chi la usa
/// salva e invia il tavolo.
class GameTableView extends StatefulWidget {
  const GameTableView({
    super.key,
    required this.board,
    required this.match,
    required this.me,
    required this.opponentUid,
    required this.names,
    required this.onChanged,
    required this.onGameResult,
    required this.onSetStarter,
    this.opponent,
    this.random,
  });

  final GameBoard board;
  final MatchState match;
  final String me;
  final String opponentUid;
  final Map<String, String> names;

  /// Lato dell'avversario; null finche' non apre il tavolo.
  final OpponentView? opponent;

  final VoidCallback onChanged;

  /// Chi ha vinto la partita in corso ([MatchState.draw] per il pareggio).
  final void Function(String winner) onGameResult;
  final void Function(String uid) onSetStarter;

  /// Per i test (sorteggio di chi inizia).
  final Random? random;

  @override
  State<GameTableView> createState() => _GameTableViewState();
}

class _GameTableViewState extends State<GameTableView> {
  GameBoard get b => widget.board;
  OpponentView? get opp => widget.opponent;

  String _name(String uid) => widget.names[uid] ?? '?';
  String get _oppName => _name(widget.opponentUid);

  void _act(VoidCallback action) {
    setState(action);
    widget.onChanged();
  }

  // ---------------------------------------------------------------- menu

  Future<T?> _sheet<T>(String title, List<(IconData, String, T)> items, {String? subtitle}) => showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: subtitle == null ? null : Text(subtitle),
            ),
            for (final (icon, label, value) in items)
              ListTile(leading: Icon(icon), title: Text(label), onTap: () => Navigator.pop(context, value)),
          ],
        ),
      ),
    ),
  );

  Future<int?> _askNumber(String title, {int initial = 1, int maxValue = 60}) => showDialog<int>(
    context: context,
    builder: (context) {
      var n = initial;
      return StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(title),
          content: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                onPressed: n > 1 ? () => setLocal(() => n--) : null,
                icon: const Icon(Icons.remove_circle_outline),
              ),
              Text('$n', style: Theme.of(context).textTheme.headlineMedium),
              IconButton(
                onPressed: n < maxValue ? () => setLocal(() => n++) : null,
                icon: const Icon(Icons.add_circle_outline),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annulla')),
            FilledButton(onPressed: () => Navigator.pop(context, n), child: const Text('Ok')),
          ],
        ),
      );
    },
  );

  Future<bool> _confirm(String title, String text, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(text),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annulla')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(action)),
          ],
        ),
      ) ??
      false;

  /// Dove spostare una carta (tutte le zone tranne quella in cui e').
  List<(IconData, String, String)> _moveItems(Zone from, {int? id}) => [
    if (id != null && b.isCommander(id) && from != Zone.command)
      (Icons.workspace_premium, 'Rimetti nella zona di comando', 'command'),
    if (from != Zone.hand) (Icons.back_hand, 'Metti in mano', 'hand'),
    if (from != Zone.battlefield) (Icons.play_arrow, 'Metti sul campo', 'battlefield'),
    if (from != Zone.graveyard) (Icons.delete_outline, 'Metti nel cimitero', 'graveyard'),
    if (from != Zone.exile) (Icons.block, 'Esilia', 'exile'),
    (Icons.vertical_align_top, 'Metti in cima al grimorio', 'top'),
    (Icons.vertical_align_bottom, 'Metti in fondo al grimorio', 'bottom'),
  ];

  bool _applyMove(int id, String? choice) {
    switch (choice) {
      case 'hand':
        b.move(id, Zone.hand);
      case 'battlefield':
        b.move(id, Zone.battlefield);
      case 'graveyard':
        b.move(id, Zone.graveyard);
      case 'exile':
        b.move(id, Zone.exile);
      case 'command':
        b.move(id, Zone.command);
      case 'top':
        b.move(id, Zone.library);
      case 'bottom':
        b.move(id, Zone.library, bottom: true);
      default:
        return false;
    }
    return true;
  }

  Future<void> _handMenu(int id) async {
    final card = b.card(id);
    final choice = await _sheet<String>(card.name, [
      (Icons.zoom_in, 'Guarda la carta', 'look'),
      if (b.isCommander(id)) (Icons.workspace_premium, 'Rimetti nella zona di comando', 'command'),
      if (b.kept && !b.mustBottom) (Icons.play_arrow, 'Gioca', 'play'),
      if (b.kept && !b.mustBottom) (Icons.flip, 'Gioca a faccia in giu\'', 'faceDown'),
      (Icons.delete_outline, 'Scarta (cimitero)', 'graveyard'),
      (Icons.block, 'Esilia', 'exile'),
      (Icons.vertical_align_top, 'Metti in cima al grimorio', 'top'),
      (Icons.vertical_align_bottom, 'Metti in fondo al grimorio', 'bottom'),
    ]);
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'look':
        showGameCard(context, card);
      case 'play':
        _act(() => b.play(id));
      case 'faceDown':
        _act(() => b.move(id, Zone.battlefield, faceDown: true));
      default:
        _act(() => _applyMove(id, choice));
    }
  }

  void _tapHand(int id) {
    if (b.mustBottom) {
      _act(() => b.putOnBottomFromHand(id));
    } else if (b.kept) {
      _act(() => b.play(id));
    } else {
      showGameCard(context, b.card(id));
    }
  }

  Future<void> _battlefieldMenu(int id) async {
    final c = b.onTable(id);
    if (c == null) return;
    final card = b.card(id);
    final choice = await _sheet<String>(c.faceDown ? '${card.name} (coperta)' : card.name, [
      (Icons.zoom_in, 'Guarda la carta', 'look'),
      (Icons.rotate_90_degrees_cw, c.tapped ? 'Stappa' : 'Tappa', 'tap'),
      (Icons.exposure_plus_1, 'Segnalini sulla carta', 'counters'),
      (Icons.flip, c.faceDown ? 'Gira a faccia in su' : 'Gira a faccia in giu\'', 'flip'),
      (Icons.copy, 'Crea una copia (pedina)', 'copy'),
      ..._moveItems(Zone.battlefield, id: id),
    ]);
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'look':
        showGameCard(context, card);
      case 'tap':
        _act(() => b.toggleTap(id));
      case 'counters':
        await _cardCounters(id);
      case 'flip':
        _act(() => b.toggleFaceDown(id));
      case 'copy':
        _act(() => b.createToken(_tokenCopy(card)));
      default:
        _act(() => _applyMove(id, choice));
    }
  }

  static MtgCard _tokenCopy(MtgCard c) => MtgCard(
    id: c.id,
    name: c.name,
    setCode: c.setCode,
    collectorNumber: c.collectorNumber,
    rarity: c.rarity,
    typeLine: c.typeLine,
    manaCost: c.manaCost,
    oracleText: c.oracleText,
    imageNormal: c.imageNormal,
    imageLarge: c.imageLarge,
    isToken: true,
  );

  Future<void> _cardCounters(int id) => showModalBottomSheet<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setLocal) {
        final c = b.onTable(id);
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(title: Text('Segnalini su ${b.card(id).name}')),
              for (final e in cardCounterLabels.entries)
                ListTile(
                  title: Text(e.value),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        onPressed: () {
                          _act(() => b.addCardCounter(id, e.key, -1));
                          setLocal(() {});
                        },
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                      SizedBox(
                        width: 28,
                        child: Text(
                          '${c?.counters[e.key] ?? 0}',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      IconButton(
                        key: ValueKey('card-counter-${e.key}'),
                        onPressed: () {
                          _act(() => b.addCardCounter(id, e.key, 1));
                          setLocal(() {});
                        },
                        icon: const Icon(Icons.add_circle_outline),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    ),
  );

  Future<void> _playerCounters() => showModalBottomSheet<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setLocal) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(title: Text('I tuoi segnalini')),
            for (final e in playerCounterLabels.entries)
              ListTile(
                title: Text(e.value),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      onPressed: () {
                        _act(() => b.changeCounter(e.key, -1));
                        setLocal(() {});
                      },
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                    SizedBox(
                      width: 28,
                      child: Text(
                        '${b.counters[e.key] ?? 0}',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      key: ValueKey('player-counter-${e.key}'),
                      onPressed: () {
                        _act(() => b.changeCounter(e.key, 1));
                        setLocal(() {});
                      },
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
  );

  Future<void> _zoneSheet(Zone zone) async {
    final ids = zone == Zone.graveyard ? b.graveyard.reversed.toList() : b.exile.reversed.toList();
    final i = await showCardsSheet(
      context,
      title: '${zone.label} (${ids.length})',
      cards: [for (final id in ids) b.card(id)],
      hint: 'Tocca una carta per spostarla, tieni premuto per vederla grande.',
    );
    if (i == null || !mounted) return;
    final id = ids[i];
    final choice = await _sheet<String>(b.card(id).name, _moveItems(zone, id: id));
    if (choice != null && mounted) _act(() => _applyMove(id, choice));
  }

  /// Zona di comando: i comandanti, dove sono e la tassa.
  Future<void> _commandSheet() async {
    final ids = b.commanderIds.where(b.cards.containsKey).toList();
    String where(int id) => switch (b.zoneOf(id)) {
      Zone.command => 'nella zona di comando',
      Zone.battlefield => 'sul campo',
      final z? => 'in ${z.label.toLowerCase()}',
      null => '',
    };
    final i = await showCardsSheet(
      context,
      title: ids.length == 1 ? 'Comandante' : 'Comandanti',
      cards: [for (final id in ids) b.card(id)],
      hint: [
        for (final id in ids) '${b.card(id).name}: ${where(id)}, tassa +${b.commanderTax(id)}',
      ].join('\n'),
    );
    if (i == null || !mounted) return;
    final id = ids[i];
    final inCommand = b.zoneOf(id) == Zone.command;
    final choice = await _sheet<String>(b.card(id).name, [
      (Icons.zoom_in, 'Guarda la carta', 'look'),
      if (inCommand && b.kept && !b.mustBottom)
        (Icons.play_arrow, 'Lancia (tassa +${b.commanderTax(id)})', 'cast'),
      ..._moveItems(b.zoneOf(id) ?? Zone.command, id: id),
    ], subtitle: 'Tassa del comandante: +${b.commanderTax(id)} mana');
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'look':
        showGameCard(context, b.card(id));
      case 'cast':
        _act(() => b.castCommander(id));
      default:
        _act(() => _applyMove(id, choice));
    }
  }

  Future<void> _libraryMenu() async {
    final choice = await _sheet<String>('Grimorio (${b.library.length} carte)', [
      (Icons.add_card, 'Pesca una carta', 'draw'),
      (Icons.filter_none, 'Pesca piu\' carte...', 'drawN'),
      (Icons.visibility, 'Sorveglia / guarda le prime carte...', 'scry'),
      (Icons.search, 'Cerca una carta (poi si mescola)', 'search'),
      (Icons.shuffle, 'Mescola', 'shuffle'),
      (Icons.delete_sweep, 'Macina (nel cimitero)...', 'mill'),
      (Icons.block, 'Esilia la prima carta', 'exileTop'),
      (Icons.campaign, 'Rivela la prima carta all\'avversario', 'reveal'),
      if (b.revealed.isNotEmpty) (Icons.visibility_off, 'Smetti di rivelare', 'unreveal'),
    ]);
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'draw':
        _act(() => b.draw());
      case 'drawN':
        final n = await _askNumber('Quante carte peschi?', initial: 2);
        if (n != null) _act(() => b.draw(n));
      case 'scry':
        final n = await _askNumber('Quante carte guardi?', initial: 1, maxValue: max(1, b.library.length));
        if (n != null && mounted) await _scry(n);
      case 'search':
        await _search();
      case 'shuffle':
        _act(b.shuffleLibrary);
      case 'mill':
        final n = await _askNumber('Quante carte macini?');
        if (n != null) _act(() => b.mill(n));
      case 'exileTop':
        if (b.library.isNotEmpty) _act(() => b.move(b.library.first, Zone.exile));
      case 'reveal':
        _act(b.revealTop);
      case 'unreveal':
        _act(b.clearRevealed);
    }
  }

  /// Sorveglia: per ogni carta si sceglie se tenerla in cima o metterla in fondo.
  Future<void> _scry(int n) async {
    final ids = b.top(n);
    final bottom = <int>{};
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text('Le prime ${ids.length} carte'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(
              shrinkWrap: true,
              children: [
                const Text(
                  'Tocca una carta per mandarla in fondo (o riportarla in cima). '
                  'Quelle in cima restano in quest\'ordine, la prima in alto.',
                ),
                const SizedBox(height: 8),
                for (final id in ids)
                  ListTile(
                    key: ValueKey('scry-$id'),
                    contentPadding: EdgeInsets.zero,
                    leading: SizedBox(width: 40, child: CardImage(card: b.card(id))),
                    title: Text(b.card(id).name),
                    subtitle: Text(bottom.contains(id) ? 'In fondo' : 'In cima'),
                    trailing: Icon(bottom.contains(id) ? Icons.vertical_align_bottom : Icons.vertical_align_top),
                    onTap: () => setLocal(() => bottom.contains(id) ? bottom.remove(id) : bottom.add(id)),
                    onLongPress: () => showGameCard(context, b.card(id)),
                  ),
              ],
            ),
          ),
          actions: [FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Fatto'))],
        ),
      ),
    );
    if (ok != true) return;
    _act(
      () => b.scry(
        [
          for (final id in ids)
            if (!bottom.contains(id)) id,
        ],
        [
          for (final id in ids)
            if (bottom.contains(id)) id,
        ],
      ),
    );
  }

  Future<void> _search() async {
    final ids = List.of(b.library)..sort((x, y) => b.card(x).name.compareTo(b.card(y).name));
    final i = await showCardsSheet(
      context,
      title: 'Cerca nel grimorio',
      cards: [for (final id in ids) b.card(id)],
      hint: 'Tocca la carta che cerchi.',
    );
    if (i == null || !mounted) return;
    final id = ids[i];
    final choice = await _sheet<String>(b.card(id).name, [
      (Icons.back_hand, 'Metti in mano', 'hand'),
      (Icons.play_arrow, 'Metti sul campo', 'battlefield'),
      (Icons.delete_outline, 'Metti nel cimitero', 'graveyard'),
      (Icons.block, 'Esilia', 'exile'),
      (Icons.vertical_align_top, 'Metti in cima (dopo la mescolata)', 'top'),
    ]);
    if (choice == null || !mounted) return;
    _act(() {
      if (choice == 'top') {
        b.library.remove(id);
        b.shuffleLibrary();
        b.library.insert(0, id);
      } else {
        _applyMove(id, choice);
        b.shuffleLibrary();
      }
      b.lastAction = 'Cerca nel grimorio e mescola';
    });
  }

  Future<void> _createToken() async {
    final name = TextEditingController();
    final pt = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Crea una pedina'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('token-name'),
              controller: name,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Nome (es. Soldato, Tesoro)'),
            ),
            TextField(
              controller: pt,
              decoration: const InputDecoration(labelText: 'Forza/Costituzione (es. 1/1), se e\' una creatura'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annulla')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Crea')),
        ],
      ),
    );
    final n = name.text.trim();
    if (ok != true || n.isEmpty) return;
    final p = pt.text.trim();
    _act(
      () => b.createToken(
        MtgCard(
          id: 'token',
          name: p.isEmpty ? n : '$n $p',
          setCode: '',
          collectorNumber: '',
          rarity: Rarity.common,
          typeLine: p.isEmpty ? 'Token' : 'Token Creature',
          isToken: true,
        ),
      ),
    );
  }

  Future<void> _gameResult() async {
    final game = widget.match.currentGame;
    final choice = await _sheet<String>('Fine della partita $game', [
      (Icons.emoji_events, 'Ho vinto io', widget.me),
      (Icons.flag, 'Ha vinto $_oppName', widget.opponentUid),
      (Icons.handshake, 'Pareggio', MatchState.draw),
    ], subtitle: 'Il risultato vale per tutti e due. Poi si passa alla partita successiva.');
    if (choice == null || !mounted) return;
    final label = choice == MatchState.draw ? 'pareggio' : 'vince ${choice == widget.me ? 'tu' : _oppName}';
    if (await _confirm('Partita $game: $label?', 'Non si puo\' annullare.', 'Conferma')) {
      widget.onGameResult(choice);
    }
  }

  Future<void> _moreMenu() async {
    final choice = await _sheet<String>('Azioni', [
      (Icons.flag, 'Fine partita: segna chi ha vinto', 'result'),
      (Icons.refresh, 'Stappa tutto', 'untap'),
      (Icons.add_box, 'Crea una pedina', 'token'),
      (Icons.bubble_chart, 'Segnalini (veleno, energia...)', 'counters'),
      (
        b.handRevealed ? Icons.visibility_off : Icons.visibility,
        b.handRevealed ? 'Nascondi la mano' : 'Mostra la mano all\'avversario',
        'reveal',
      ),
      (Icons.swap_horiz, 'Cambia chi inizia', 'starter'),
    ]);
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'result':
        await _gameResult();
      case 'untap':
        _act(b.untapAll);
      case 'token':
        await _createToken();
      case 'counters':
        await _playerCounters();
      case 'reveal':
        _act(b.toggleHandRevealed);
      case 'starter':
        final current = widget.match.starters[widget.match.currentGame];
        widget.onSetStarter(current == widget.me ? widget.opponentUid : widget.me);
    }
  }

  void _drawStarter() {
    final r = widget.random ?? Random();
    widget.onSetStarter(r.nextBool() ? widget.me : widget.opponentUid);
  }

  // ---------------------------------------------------------------- disegno

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        _opponentBar(theme),
        Expanded(flex: 4, child: _opponentField()),
        _middleBar(theme),
        Expanded(flex: 5, child: _myField()),
        _myBar(theme),
        _hand(),
        _actions(theme),
      ],
    );
  }

  Widget _stat(IconData icon, String text, {VoidCallback? onTap, Key? key, Color? color}) => InkWell(
    key: key,
    onTap: onTap,
    borderRadius: BorderRadius.circular(12),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color ?? Colors.white70),
          const SizedBox(width: 3),
          Text(text, style: TextStyle(color: color)),
        ],
      ),
    ),
  );

  Widget _opponentBar(ThemeData theme) {
    final o = opp;
    return Container(
      color: Colors.black26,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          Flexible(
            child: Text(
              _oppName,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(width: 4),
          if (o == null)
            const Expanded(
              child: Text(
                'non ha ancora aperto il tavolo',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Colors.white54),
              ),
            )
          else ...[
            const Spacer(),
            _stat(Icons.favorite, '${o.life}', color: Colors.redAccent, key: const Key('opp-life')),
            if (o.commanders.isNotEmpty)
              _stat(
                Icons.workspace_premium,
                '${o.commanders.where((c) => c.$3).length}',
                key: const Key('opp-commander'),
                color: Colors.amberAccent,
                onTap: () => showCardsSheet(
                  context,
                  title: 'Comandante di $_oppName',
                  cards: [for (final c in o.commanders) c.$1],
                  hint: [
                    for (final c in o.commanders)
                      '${c.$1.name}: ${c.$3 ? 'nella zona di comando' : 'in gioco'}, tassa +${c.$2}',
                  ].join('\n'),
                ),
              ),
            for (final e in o.counters.entries)
              _stat(
                Icons.bubble_chart,
                '${playerCounterLabels[e.key] ?? e.key} ${e.value}',
                color: Colors.lightGreenAccent,
              ),
            _stat(
              o.shownHand != null ? Icons.visibility : Icons.back_hand,
              '${o.handCount}',
              onTap: o.shownHand == null
                  ? null
                  : () => showCardsSheet(context, title: 'Mano di $_oppName', cards: o.shownHand!),
            ),
            _stat(Icons.layers, '${o.libraryCount}'),
            _stat(
              Icons.delete_outline,
              '${o.graveyard.length}',
              onTap: () =>
                  showCardsSheet(context, title: 'Cimitero di $_oppName', cards: o.graveyard.reversed.toList()),
            ),
            if (o.exile.isNotEmpty)
              _stat(
                Icons.block,
                '${o.exile.length}',
                onTap: () => showCardsSheet(context, title: 'Esilio di $_oppName', cards: o.exile.reversed.toList()),
              ),
          ],
        ],
      ),
    );
  }

  Widget _fieldRows({
    required List<(TableCard, MtgCard?)> cards,
    required double width,
    required bool landsFirst,
    void Function(TableCard)? onTap,
    void Function(TableCard, MtgCard?)? onLongPress,
    String empty = '',
  }) {
    final lands = [
      for (final c in cards)
        if (c.$2?.isLand ?? false) c,
    ];
    final others = [
      for (final c in cards)
        if (!(c.$2?.isLand ?? false)) c,
    ];
    Widget row(List<(TableCard, MtgCard?)> list) => Wrap(
      spacing: 4,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final (state, card) in list)
          TableCardTile(
            key: ValueKey('${landsFirst ? 'opp' : 'my'}-bf-${state.id}'),
            card: card,
            state: state,
            width: width,
            onTap: onTap == null ? null : () => onTap(state),
            onLongPress: onLongPress == null ? null : () => onLongPress(state, card),
          ),
      ],
    );
    if (cards.isEmpty) {
      return Center(
        child: Text(
          empty,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white38),
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (landsFirst && lands.isNotEmpty) row(lands),
          if (landsFirst && lands.isNotEmpty && others.isNotEmpty) const SizedBox(height: 6),
          if (others.isNotEmpty) row(others),
          if (!landsFirst && lands.isNotEmpty && others.isNotEmpty) const SizedBox(height: 6),
          if (!landsFirst && lands.isNotEmpty) row(lands),
        ],
      ),
    );
  }

  Widget _opponentField() {
    final o = opp;
    return Container(
      color: const Color(0xFF1A1218),
      child: Column(
        children: [
          if (o != null && o.revealed.isNotEmpty)
            InkWell(
              onTap: () => showCardsSheet(context, title: 'Rivelate da $_oppName', cards: o.revealed),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Text(
                  'Rivela: ${o.revealed.map((c) => c.name).join(', ')}',
                  style: const TextStyle(color: Colors.amberAccent),
                ),
              ),
            ),
          Expanded(
            child: _fieldRows(
              cards: o?.battlefield ?? const [],
              width: 50,
              landsFirst: true,
              onLongPress: (_, card) {
                if (card != null) showGameCard(context, card);
              },
              onTap: (state) {
                final card = o?.battlefield.where((c) => c.$1.id == state.id).firstOrNull?.$2;
                if (card != null) showGameCard(context, card);
              },
              empty: o == null
                  ? 'In attesa di $_oppName...'
                  : (o.kept ? 'Campo di $_oppName' : '$_oppName sta scegliendo la mano iniziale'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _middleBar(ThemeData theme) {
    final m = widget.match;
    final game = m.currentGame;
    final starter = m.starters[game];
    final myWins = m.winsOf(widget.me);
    final oppWins = m.winsOf(widget.opponentUid);
    final last = opp?.lastAction ?? '';
    return Container(
      color: theme.colorScheme.primaryContainer,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Partita $game di 3 · tu $myWins - $oppWins $_oppName',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              if (starter != null)
                Text(
                  starter == widget.me ? 'Inizi tu' : 'Inizia $_oppName',
                  style: const TextStyle(color: Colors.amberAccent),
                )
              else
                TextButton.icon(
                  key: const Key('draw-starter'),
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                  onPressed: _drawStarter,
                  icon: const Icon(Icons.casino, size: 18),
                  label: const Text('Chi inizia?'),
                ),
            ],
          ),
          if (last.isNotEmpty)
            Text(
              '$_oppName: $last',
              key: const Key('opp-last'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
        ],
      ),
    );
  }

  Widget _myField() => Container(
    color: const Color(0xFF12181F),
    child: _fieldRows(
      cards: [for (final c in b.battlefield) (c, b.card(c.id))],
      width: 62,
      landsFirst: false,
      onTap: (state) => _act(() => b.toggleTap(state.id)),
      onLongPress: (state, _) => _battlefieldMenu(state.id),
      empty: !b.kept
          ? 'Mano iniziale: tienila o fai mulligan.'
          : 'Tocca una carta in mano per giocarla.\n'
                'Tocca una carta sul campo per tapparla, tienila premuta per le altre azioni.',
    ),
  );

  Widget _myBar(ThemeData theme) => Container(
    color: Colors.black26,
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Row(
      children: [
        IconButton(
          key: const Key('life-minus'),
          visualDensity: VisualDensity.compact,
          onPressed: () => _act(() => b.changeLife(-1)),
          icon: const Icon(Icons.remove_circle_outline),
        ),
        GestureDetector(
          onTap: () async {
            final n = await _askNumber('Quanti punti vita perdi?', initial: 3, maxValue: 99);
            if (n != null) _act(() => b.changeLife(-n));
          },
          child: Row(
            children: [
              const Icon(Icons.favorite, color: Colors.redAccent, size: 20),
              const SizedBox(width: 2),
              Text('${b.life}', key: const Key('my-life'), style: theme.textTheme.titleLarge),
            ],
          ),
        ),
        IconButton(
          key: const Key('life-plus'),
          visualDensity: VisualDensity.compact,
          onPressed: () => _act(() => b.changeLife(1)),
          icon: const Icon(Icons.add_circle_outline),
        ),
        for (final e in b.counters.entries)
          _stat(
            Icons.bubble_chart,
            '${playerCounterLabels[e.key] ?? e.key} ${e.value}',
            color: Colors.lightGreenAccent,
            onTap: _playerCounters,
          ),
        const Spacer(),
        if (b.commanderIds.isNotEmpty)
          _stat(
            Icons.workspace_premium,
            '${b.command.length}',
            key: const Key('my-command'),
            color: Colors.amberAccent,
            onTap: _commandSheet,
          ),
        _stat(Icons.layers, '${b.library.length}', key: const Key('my-library'), onTap: _libraryMenu),
        _stat(
          Icons.delete_outline,
          '${b.graveyard.length}',
          key: const Key('my-graveyard'),
          onTap: () => _zoneSheet(Zone.graveyard),
        ),
        _stat(Icons.block, '${b.exile.length}', onTap: () => _zoneSheet(Zone.exile)),
      ],
    ),
  );

  Widget _hand() => Container(
    height: 124,
    color: const Color(0xFF0C0F14),
    child: b.hand.isEmpty
        ? const Center(
            child: Text('Nessuna carta in mano', style: TextStyle(color: Colors.white38)),
          )
        : ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            itemCount: b.hand.length,
            separatorBuilder: (_, _) => const SizedBox(width: 4),
            itemBuilder: (context, i) {
              final id = b.hand[i];
              return GestureDetector(
                key: ValueKey('hand-$id'),
                onTap: () => _tapHand(id),
                onLongPress: () => _handMenu(id),
                child: SizedBox(width: 84, child: CardImage(card: b.card(id))),
              );
            },
          ),
  );

  Widget _actions(ThemeData theme) {
    Widget bar(List<Widget> children) => Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
      child: Row(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: children[i]),
          ],
        ],
      ),
    );
    if (b.choosingHand) {
      return bar([
        OutlinedButton(
          key: const Key('mulligan'),
          onPressed: () => _act(b.mulligan),
          child: Text(b.mulligans == 0 ? 'Mulligan' : 'Mulligan (${b.mulligans + 1})'),
        ),
        FilledButton(key: const Key('keep'), onPressed: () => _act(b.keep), child: const Text('Tengo la mano')),
      ]);
    }
    if (b.mustBottom) {
      return Container(
        width: double.infinity,
        color: theme.colorScheme.primaryContainer,
        padding: const EdgeInsets.all(10),
        child: Text(
          'Tocca ${b.toBottom == 1 ? '1 carta' : '${b.toBottom} carte'} della mano da mettere in fondo al grimorio',
          textAlign: TextAlign.center,
        ),
      );
    }
    final starter = widget.match.starters[widget.match.currentGame];
    final skipDraw = b.turn == 0 && starter == widget.me;
    return bar([
      OutlinedButton.icon(
        key: const Key('draw'),
        onPressed: b.library.isEmpty ? null : () => _act(() => b.draw()),
        icon: const Icon(Icons.add_card),
        label: const Text('Pesca'),
      ),
      FilledButton.tonalIcon(
        key: const Key('new-turn'),
        onPressed: () => _act(() => b.newTurn(drawCard: !skipDraw)),
        icon: const Icon(Icons.skip_next),
        label: Text(skipDraw ? 'Turno 1' : 'Nuovo turno'),
      ),
      FilledButton.icon(
        key: const Key('more'),
        onPressed: _moreMenu,
        icon: const Icon(Icons.more_horiz),
        label: const Text('Altro'),
      ),
    ]);
  }
}
