import 'dart:math';

import '../models/mtg_card.dart';

/// Le zone di gioco di un giocatore.
enum Zone {
  library('Grimorio'),
  hand('Mano'),
  battlefield('Campo di battaglia'),
  graveyard('Cimitero'),
  exile('Esilio'),
  command('Zona di comando');

  const Zone(this.label);
  final String label;

  static Zone byName(String? name) => values.where((z) => z.name == name).firstOrNull ?? Zone.graveyard;
}

/// Segnalini del giocatore che si possono contare (oltre ai punti vita).
const playerCounterLabels = {
  'poison': 'Veleno',
  'energy': 'Energia',
  'experience': 'Esperienza',
  'rad': 'Radiazioni',
  'cmd': 'Danni da comandante',
};

/// Segnalini che si mettono sulle carte.
const cardCounterLabels = {
  '+1/+1': '+1/+1',
  '-1/-1': '-1/-1',
  'loyalty': 'Fedelta\'',
  'charge': 'Carica',
  'other': 'Altro',
};

/// Carta minima, quella che si manda in rete per farla vedere all'avversario.
Map<String, dynamic> miniCardJson(MtgCard c) => {
  'id': c.id,
  'n': c.name,
  'ty': c.typeLine,
  if (c.manaCost.isNotEmpty) 'm': c.manaCost,
  if (c.oracleText.isNotEmpty) 'o': c.oracleText,
  if (c.imageNormal != null) 'img': c.imageNormal,
  if (c.imageLarge != null) 'lg': c.imageLarge,
  if (c.isToken) 'tk': true,
};

MtgCard miniCardFromJson(Map json) => MtgCard(
  id: json['id'] as String? ?? '',
  name: json['n'] as String? ?? '?',
  setCode: '',
  collectorNumber: '',
  rarity: Rarity.common,
  typeLine: json['ty'] as String? ?? '',
  manaCost: json['m'] as String? ?? '',
  oracleText: json['o'] as String? ?? '',
  imageNormal: json['img'] as String?,
  imageLarge: json['lg'] as String?,
  isToken: json['tk'] as bool? ?? false,
);

/// Una carta sul campo di battaglia.
class TableCard {
  TableCard(this.id, {this.tapped = false, this.faceDown = false, Map<String, int>? counters})
    : counters = counters ?? {};

  /// Id della carta nella partita (vedi [GameBoard.cards]).
  final int id;
  bool tapped;
  bool faceDown;

  /// Segnalini sulla carta (+1/+1, carica...), solo quelli diversi da zero.
  final Map<String, int> counters;

  Map<String, dynamic> toJson() => {
    'id': id,
    if (tapped) 't': true,
    if (faceDown) 'fd': true,
    if (counters.isNotEmpty) 'k': counters,
  };

  factory TableCard.fromJson(Map json) => TableCard(
    (json['id'] as num).toInt(),
    tapped: json['t'] as bool? ?? false,
    faceDown: json['fd'] as bool? ?? false,
    counters: {for (final e in (json['k'] as Map? ?? const {}).entries) e.key as String: (e.value as num).toInt()},
  );
}

/// Il proprio lato del tavolo in una partita: tutte le zone, i punti vita e
/// i segnalini. Tutto manuale: niente regole automatiche, come al tavolo vero.
///
/// Si salva intero (anche mano e grimorio, solo per se') e se ne ricava una
/// versione pubblica ([publicJson]) da far vedere all'avversario.
class GameBoard {
  GameBoard({
    required this.game,
    required Map<int, MtgCard> cards,
    Random? random,
    this.lifeAtStart = startingLife,
    List<int> commanderIds = const [],
  }) : cards = Map.of(cards),
       commanderIds = List.of(commanderIds),
       life = lifeAtStart,
       _random = random ?? Random();

  /// Nuova partita con il mazzo mescolato e 7 carte in mano. Nel Commander
  /// i [commanders] partono nella zona di comando e la vita e' 40.
  factory GameBoard.newGame(
    List<MtgCard> deck, {
    int game = 1,
    Random? random,
    List<MtgCard> commanders = const [],
    int startingLife = startingLife,
  }) {
    final all = [...deck, ...commanders];
    final board = GameBoard(
      game: game,
      cards: {for (var i = 0; i < all.length; i++) i: all[i]},
      random: random,
      lifeAtStart: startingLife,
      commanderIds: [for (var i = deck.length; i < all.length; i++) i],
    );
    board.command.addAll(board.commanderIds);
    board.library.addAll(List.generate(deck.length, (i) => i));
    board.library.shuffle(board._random);
    board.draw(handSize, false);
    board.lastAction = 'Pesca 7 carte';
    return board;
  }

  static const handSize = 7;
  static const startingLife = 20;

  /// Prima carta "pedina" creata durante la partita.
  static const firstTokenId = 1000;

  final Random _random;

  /// Numero della partita nell'incontro (1, 2 o 3).
  final int game;

  /// Tutte le carte della partita per id: il mazzo (0..39) e le pedine create.
  final Map<int, MtgCard> cards;

  /// In cima al grimorio c'e' il primo elemento.
  final List<int> library = [];
  final List<int> hand = [];
  final List<TableCard> battlefield = [];

  /// L'ultima carta finita nel cimitero e' l'ultima della lista.
  final List<int> graveyard = [];
  final List<int> exile = [];

  /// Zona di comando (Commander): i comandanti che non sono in gioco.
  final List<int> command = [];

  /// Gli id dei comandanti (restano comandanti in qualsiasi zona).
  final List<int> commanderIds;

  /// Quante volte e' stato lanciato ogni comandante dalla zona di comando:
  /// la tassa e' 2 mana in piu' per ogni volta.
  final Map<int, int> commanderCasts = {};

  /// Vita all'inizio (20, o 40 nel Commander).
  final int lifeAtStart;

  int life;
  final Map<String, int> counters = {};

  /// Turno del giocatore (lo conta lui con "Nuovo turno").
  int turn = 0;
  int mulligans = 0;

  /// Mano tenuta: si gioca.
  bool kept = false;

  /// Carte da mettere in fondo dopo aver tenuto una mano con mulligan.
  int toBottom = 0;

  /// Mano mostrata all'avversario.
  bool handRevealed = false;

  /// Carte mostrate all'avversario (es. la prima del grimorio).
  final List<int> revealed = [];

  /// Ultima cosa fatta, la vede anche l'avversario.
  String lastAction = '';

  /// Conta le azioni: l'avversario capisce che e' successo qualcosa di nuovo.
  int actions = 0;

  MtgCard card(int id) => cards[id]!;

  bool isCommander(int id) => commanderIds.contains(id);

  /// Mana in piu' da pagare per lanciare il comandante [id].
  int commanderTax(int id) => 2 * (commanderCasts[id] ?? 0);

  /// Lancia il comandante dalla zona di comando (la tassa cresce di 2).
  void castCommander(int id) {
    if (!command.contains(id)) return;
    final tax = commanderTax(id);
    commanderCasts[id] = (commanderCasts[id] ?? 0) + 1;
    _remove(id);
    battlefield.add(TableCard(id));
    _did('Lancia il comandante ${card(id).name}${tax > 0 ? ' (tassa +$tax)' : ''}');
  }

  bool get choosingHand => !kept;
  bool get mustBottom => kept && toBottom > 0;

  void _did(String text) {
    lastAction = text;
    actions++;
  }

  // ---- Pescate e mulligan ----

  /// Pesca [n] carte; restituisce quante ne ha pescate davvero.
  int draw([int n = 1, bool log = true]) {
    var drawn = 0;
    for (var i = 0; i < n && library.isNotEmpty; i++) {
      hand.add(library.removeAt(0));
      drawn++;
    }
    if (log) _did(drawn == 1 ? 'Pesca una carta' : 'Pesca $drawn carte');
    return drawn;
  }

  /// Mulligan (regola di Londra): la mano torna nel grimorio, si mescola e si
  /// pescano 7 carte. Tenendo, se ne mettono in fondo tante quanti i mulligan.
  void mulligan() {
    if (kept) return;
    library.addAll(hand);
    hand.clear();
    library.shuffle(_random);
    mulligans++;
    draw(handSize, false);
    _did('Mulligan ($mulligans)');
  }

  void keep() {
    if (kept) return;
    kept = true;
    toBottom = min(mulligans, hand.length);
    turn = 0;
    _did(toBottom == 0 ? 'Tiene la mano' : 'Tiene la mano: mette $toBottom in fondo');
  }

  /// Dopo il mulligan: mette in fondo al grimorio la carta [id] della mano.
  void putOnBottomFromHand(int id) {
    if (!mustBottom || !hand.remove(id)) return;
    library.add(id);
    toBottom--;
    _did(toBottom == 0 ? 'Pronto a giocare' : 'Mette una carta in fondo');
  }

  // ---- Turni ----

  /// Nuovo turno: stappa tutto e pesca (al primo turno chi inizia non pesca).
  void newTurn({bool drawCard = true}) {
    turn++;
    for (final c in battlefield) {
      c.tapped = false;
    }
    if (drawCard) draw(1, false);
    _did(drawCard ? 'Turno $turn: stappa e pesca' : 'Turno $turn: stappa');
  }

  void untapAll() {
    for (final c in battlefield) {
      c.tapped = false;
    }
    _did('Stappa tutto');
  }

  // ---- Spostamenti ----

  /// In che zona si trova la carta [id].
  Zone? zoneOf(int id) {
    if (hand.contains(id)) return Zone.hand;
    if (library.contains(id)) return Zone.library;
    if (battlefield.any((c) => c.id == id)) return Zone.battlefield;
    if (graveyard.contains(id)) return Zone.graveyard;
    if (exile.contains(id)) return Zone.exile;
    if (command.contains(id)) return Zone.command;
    return null;
  }

  TableCard? onTable(int id) => battlefield.where((c) => c.id == id).firstOrNull;

  void _remove(int id) {
    hand.remove(id);
    library.remove(id);
    graveyard.remove(id);
    exile.remove(id);
    command.remove(id);
    revealed.remove(id);
    battlefield.removeWhere((c) => c.id == id);
  }

  /// Sposta la carta [id] in [to]. Nel grimorio va in cima, o in fondo con
  /// [bottom]. Una pedina che lascia il campo sparisce.
  void move(int id, Zone to, {bool bottom = false, bool faceDown = false, bool tapped = false}) {
    final from = zoneOf(id);
    if (from == null) return;
    _remove(id);
    final name = faceDown ? 'una carta coperta' : card(id).name;
    if (card(id).isToken && to != Zone.battlefield) {
      cards.remove(id);
      _did('$name (pedina) lascia il campo');
      return;
    }
    switch (to) {
      case Zone.library:
        bottom ? library.add(id) : library.insert(0, id);
      case Zone.hand:
        hand.add(id);
      case Zone.battlefield:
        battlefield.add(TableCard(id, faceDown: faceDown, tapped: tapped));
      case Zone.graveyard:
        graveyard.add(id);
      case Zone.exile:
        exile.add(id);
      case Zone.command:
        command.add(id);
    }
    _did(switch ((from, to)) {
      (Zone.hand, Zone.battlefield) => 'Gioca $name',
      (Zone.hand, Zone.graveyard) => 'Scarta $name',
      (_, Zone.graveyard) => '$name va nel cimitero',
      (_, Zone.exile) => 'Esilia $name',
      (_, Zone.hand) => from == Zone.library ? 'Prende una carta dal grimorio' : '$name torna in mano',
      (_, Zone.library) =>
        from == Zone.hand
            ? 'Mette una carta ${bottom ? 'in fondo al' : 'in cima al'} grimorio'
            : '$name va ${bottom ? 'in fondo al' : 'in cima al'} grimorio',
      (_, Zone.battlefield) => '$name entra in campo',
      (_, Zone.command) => '$name torna nella zona di comando',
    });
  }

  /// Gioca una carta dalla mano: istantanei e stregonerie vanno nel cimitero
  /// (dopo averli fatti vedere), il resto sul campo.
  void play(int id) {
    if (!hand.contains(id)) return;
    final c = card(id);
    if (c.typeLine.contains('Instant') || c.typeLine.contains('Sorcery')) {
      _remove(id);
      graveyard.add(id);
      _did('Lancia ${c.name}');
    } else {
      move(id, Zone.battlefield);
    }
  }

  // ---- Campo di battaglia ----

  void toggleTap(int id) {
    final c = onTable(id);
    if (c == null) return;
    c.tapped = !c.tapped;
    _did('${c.tapped ? 'Tappa' : 'Stappa'} ${c.faceDown ? 'una carta coperta' : card(id).name}');
  }

  void toggleFaceDown(int id) {
    final c = onTable(id);
    if (c == null) return;
    c.faceDown = !c.faceDown;
    _did(c.faceDown ? 'Gira a faccia in giu\' una carta' : 'Gira a faccia in su ${card(id).name}');
  }

  void addCardCounter(int id, String kind, int delta) {
    final c = onTable(id);
    if (c == null) return;
    final value = (c.counters[kind] ?? 0) + delta;
    if (value == 0) {
      c.counters.remove(kind);
    } else {
      c.counters[kind] = value;
    }
    _did('${card(id).name}: segnalini ${cardCounterLabels[kind] ?? kind} $value');
  }

  /// Crea una pedina (o la copia di una carta) sul campo.
  int createToken(MtgCard token) {
    final id = max(firstTokenId - 1, cards.keys.fold(0, max)) + 1;
    cards[id] = token;
    battlefield.add(TableCard(id));
    _did('Crea la pedina ${token.name}');
    return id;
  }

  // ---- Grimorio ----

  void shuffleLibrary() {
    library.shuffle(_random);
    _did('Mescola il grimorio');
  }

  /// Le prime [n] carte del grimorio.
  List<int> top(int n) => library.take(n).toList();

  /// Sorveglia/scry: [keep] restano in cima in quest'ordine, [bottom] vanno in fondo.
  void scry(List<int> keepOnTop, List<int> bottom) {
    final looked = keepOnTop.length + bottom.length;
    for (final id in [...keepOnTop, ...bottom]) {
      library.remove(id);
    }
    library.insertAll(0, keepOnTop);
    library.addAll(bottom);
    _did('Sorveglia $looked: ${keepOnTop.length} in cima, ${bottom.length} in fondo');
  }

  /// Macina: le prime [n] carte nel cimitero.
  void mill(int n) {
    final ids = top(n);
    for (final id in ids) {
      library.remove(id);
      graveyard.add(id);
    }
    _did('Macina ${ids.length}: ${ids.map((i) => card(i).name).join(', ')}');
  }

  /// Mostra all'avversario la prima carta del grimorio.
  void revealTop() {
    if (library.isEmpty) return;
    revealed
      ..clear()
      ..add(library.first);
    _did('Rivela la prima carta: ${card(library.first).name}');
  }

  void clearRevealed() {
    revealed.clear();
    _did('Smette di rivelare');
  }

  void toggleHandRevealed() {
    handRevealed = !handRevealed;
    _did(handRevealed ? 'Mostra la mano' : 'Nasconde la mano');
  }

  // ---- Vita e segnalini ----

  void changeLife(int delta) {
    life += delta;
    _did('Punti vita $life (${delta > 0 ? '+' : ''}$delta)');
  }

  void changeCounter(String kind, int delta) {
    final value = max(0, (counters[kind] ?? 0) + delta);
    if (value == 0) {
      counters.remove(kind);
    } else {
      counters[kind] = value;
    }
    _did('${playerCounterLabels[kind] ?? kind}: $value');
  }

  // ---- Salvataggio ----

  /// Tutto lo stato, per riprendere la partita (lo legge solo il proprietario).
  Map<String, dynamic> toJson() => {
    'v': 1,
    'game': game,
    'cards': {for (final e in cards.entries) '${e.key}': miniCardJson(e.value)},
    'library': library,
    'hand': hand,
    'battlefield': [for (final c in battlefield) c.toJson()],
    'graveyard': graveyard,
    'exile': exile,
    if (commanderIds.isNotEmpty) 'command': command,
    if (commanderIds.isNotEmpty) 'cmdIds': commanderIds,
    if (commanderCasts.isNotEmpty) 'casts': {for (final e in commanderCasts.entries) '${e.key}': e.value},
    'start': lifeAtStart,
    'life': life,
    'counters': counters,
    'turn': turn,
    'mulligans': mulligans,
    'kept': kept,
    'toBottom': toBottom,
    'handRevealed': handRevealed,
    'revealed': revealed,
    'last': lastAction,
    'actions': actions,
  };

  factory GameBoard.fromJson(Map json, {Random? random}) {
    List<int> ints(Object? v) => [for (final x in (v as List? ?? const [])) (x as num).toInt()];
    final b = GameBoard(
      game: (json['game'] as num?)?.toInt() ?? 1,
      cards: {
        for (final e in (json['cards'] as Map? ?? const {}).entries)
          int.parse(e.key as String): miniCardFromJson(e.value as Map),
      },
      random: random,
      lifeAtStart: (json['start'] as num?)?.toInt() ?? startingLife,
      commanderIds: ints(json['cmdIds']),
    );
    b.command.addAll(ints(json['command']));
    b.commanderCasts.addAll({
      for (final e in (json['casts'] as Map? ?? const {}).entries) int.parse(e.key as String): (e.value as num).toInt(),
    });
    b.library.addAll(ints(json['library']));
    b.hand.addAll(ints(json['hand']));
    b.battlefield.addAll([for (final c in (json['battlefield'] as List? ?? const [])) TableCard.fromJson(c as Map)]);
    b.graveyard.addAll(ints(json['graveyard']));
    b.exile.addAll(ints(json['exile']));
    b.life = (json['life'] as num?)?.toInt() ?? b.lifeAtStart;
    b.counters.addAll({
      for (final e in (json['counters'] as Map? ?? const {}).entries) e.key as String: (e.value as num).toInt(),
    });
    b.turn = (json['turn'] as num?)?.toInt() ?? 0;
    b.mulligans = (json['mulligans'] as num?)?.toInt() ?? 0;
    b.kept = json['kept'] as bool? ?? false;
    b.toBottom = (json['toBottom'] as num?)?.toInt() ?? 0;
    b.handRevealed = json['handRevealed'] as bool? ?? false;
    b.revealed.addAll(ints(json['revealed']));
    b.lastAction = json['last'] as String? ?? '';
    b.actions = (json['actions'] as num?)?.toInt() ?? 0;
    return b;
  }

  /// Quello che vede l'avversario: il campo, cimitero, esilio, vita e
  /// segnalini; della mano e del grimorio solo quante carte ci sono.
  Map<String, dynamic> publicJson() => {
    'game': game,
    'life': life,
    'counters': counters,
    'hand': hand.length,
    'library': library.length,
    'battlefield': [
      for (final c in battlefield) {...c.toJson(), if (!c.faceDown) 'c': miniCardJson(card(c.id))},
    ],
    'graveyard': [for (final id in graveyard) miniCardJson(card(id))],
    'exile': [for (final id in exile) miniCardJson(card(id))],
    if (commanderIds.isNotEmpty)
      'commanders': [
        for (final id in commanderIds)
          if (cards.containsKey(id))
            {...miniCardJson(card(id)), 'tax': commanderTax(id), 'inCommand': command.contains(id)},
      ],
    'turn': turn,
    'mulligans': mulligans,
    'kept': kept && toBottom == 0,
    if (handRevealed) 'shownHand': [for (final id in hand) miniCardJson(card(id))],
    if (revealed.isNotEmpty) 'revealed': [for (final id in revealed) miniCardJson(card(id))],
    'last': lastAction,
    'actions': actions,
  };
}

/// Il lato dell'avversario come lo si vede dal proprio telefono.
class OpponentView {
  OpponentView({
    required this.game,
    required this.life,
    required this.counters,
    required this.handCount,
    required this.libraryCount,
    required this.battlefield,
    required this.graveyard,
    required this.exile,
    required this.turn,
    required this.mulligans,
    required this.kept,
    required this.shownHand,
    required this.revealed,
    required this.lastAction,
    required this.actions,
    this.commanders = const [],
  });

  final int game;
  final int life;
  final Map<String, int> counters;
  final int handCount;
  final int libraryCount;

  /// Carte sul campo: [MtgCard] null se e' a faccia in giu'.
  final List<(TableCard, MtgCard?)> battlefield;
  final List<MtgCard> graveyard;
  final List<MtgCard> exile;
  final int turn;
  final int mulligans;
  final bool kept;
  final List<MtgCard>? shownHand;
  final List<MtgCard> revealed;
  final String lastAction;
  final int actions;

  /// I comandanti: la carta, la tassa attuale e se e' nella zona di comando.
  final List<(MtgCard, int, bool)> commanders;

  static List<MtgCard> _cards(Object? v) => [for (final c in (v as List? ?? const [])) miniCardFromJson(c as Map)];

  factory OpponentView.fromJson(Map json) => OpponentView(
    game: (json['game'] as num?)?.toInt() ?? 1,
    life: (json['life'] as num?)?.toInt() ?? GameBoard.startingLife,
    counters: {
      for (final e in (json['counters'] as Map? ?? const {}).entries) e.key as String: (e.value as num).toInt(),
    },
    handCount: (json['hand'] as num?)?.toInt() ?? 0,
    libraryCount: (json['library'] as num?)?.toInt() ?? 0,
    battlefield: [
      for (final c in (json['battlefield'] as List? ?? const []))
        (TableCard.fromJson(c as Map), c['c'] is Map ? miniCardFromJson(c['c'] as Map) : null),
    ],
    graveyard: _cards(json['graveyard']),
    exile: _cards(json['exile']),
    turn: (json['turn'] as num?)?.toInt() ?? 0,
    mulligans: (json['mulligans'] as num?)?.toInt() ?? 0,
    kept: json['kept'] as bool? ?? false,
    shownHand: json['shownHand'] is List ? _cards(json['shownHand']) : null,
    revealed: _cards(json['revealed']),
    lastAction: json['last'] as String? ?? '',
    actions: (json['actions'] as num?)?.toInt() ?? 0,
    commanders: [
      for (final c in (json['commanders'] as List? ?? const []))
        (miniCardFromJson(c as Map), (c['tax'] as num?)?.toInt() ?? 0, c['inCommand'] as bool? ?? false),
    ],
  );
}

/// L'incontro al meglio delle 3 tra due giocatori: chi inizia ogni partita e
/// chi l'ha vinta. Lo scrivono entrambi (documento condiviso).
class MatchState {
  MatchState({required this.players, Map<int, String>? starters, Map<int, String>? winners})
    : starters = starters ?? {},
      winners = winners ?? {};

  /// Gli id dei due giocatori, nell'ordine dell'incontro del torneo (a, b).
  final List<String> players;

  /// Chi inizia la partita N.
  final Map<int, String> starters;

  /// Chi ha vinto la partita N ([draw] per il pareggio).
  final Map<int, String> winners;

  static const draw = '=';
  static const bestOf = 3;

  /// La partita che si sta giocando (1, 2 o 3), o quella dopo l'ultima.
  int get currentGame {
    var g = 1;
    while (winners.containsKey(g)) {
      g++;
    }
    return g;
  }

  int winsOf(String uid) => winners.values.where((w) => w == uid).length;
  int get draws => winners.values.where((w) => w == draw).length;

  /// Finito: qualcuno ha vinto 2 partite o se ne sono giocate 3.
  bool get isOver => players.any((p) => winsOf(p) >= 2) || winners.length >= bestOf;

  /// Il vincitore dell'incontro ('' se pari o non finito).
  String get winner {
    if (!isOver) return '';
    final a = winsOf(players[0]);
    final b = winsOf(players[1]);
    return a == b ? '' : (a > b ? players[0] : players[1]);
  }

  /// Chi inizia di solito la partita [game]: dalla seconda, chi ha perso la
  /// precedente.
  String? defaultStarter(int game) {
    if (game <= 1) return null;
    final w = winners[game - 1];
    if (w == null || w == draw) return starters[game - 1];
    return players.firstWhere((p) => p != w, orElse: () => '');
  }

  Map<String, dynamic> toJson() => {
    'players': players,
    'starters': {for (final e in starters.entries) '${e.key}': e.value},
    'winners': {for (final e in winners.entries) '${e.key}': e.value},
  };

  factory MatchState.fromJson(Map json) => MatchState(
    players: List<String>.from(json['players'] as List? ?? const []),
    starters: {
      for (final e in (json['starters'] as Map? ?? const {}).entries) int.parse(e.key as String): e.value as String,
    },
    winners: {
      for (final e in (json['winners'] as Map? ?? const {}).entries) int.parse(e.key as String): e.value as String,
    },
  );
}
