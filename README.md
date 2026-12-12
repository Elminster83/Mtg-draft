# Magic Draft tra amici

App Android (Flutter) per fare **booster draft** e **sealed** di Magic: The Gathering con gli amici.

**Stato attuale (passo 2):** si sceglie l'espansione, si generano bustine virtuali con la composizione reale delle Play Booster, si apre la bustina con l'animazione di strappo e si scorrono le carte. Si puo' fare un **booster draft contro giocatori simulati (bot)** da 4 a 8 posti e alla fine costruire un mazzo da 40 carte. Con il **draft online** si gioca con gli amici, ognuno dal suo telefono, entrando nella stessa stanza con un codice.

### Booster draft contro i bot

1. Nella pagina dell'espansione tocca "Booster draft contro i bot" e scegli quanti giocatori al tavolo (tu + i bot).
2. A ogni giro strappi la bustina, scorri le carte e tocchi "Scegli questa carta". Il resto passa al vicino: bustina 1 a sinistra, 2 a destra, 3 a sinistra.
3. Il pulsante in alto a destra mostra le carte scelte finora.
4. Alla fine si apre la costruzione del mazzo: l'app propone un mazzo da 23 carte + 17 terre nei tuoi due colori principali. Tocca una carta per spostarla tra mazzo e panchina, regola le terre base con + e -, e copia la lista con l'icona in alto.

5. **Tutto si salva da solo** sul telefono: draft in corso, carte scelte e mazzo. Nella pagina dell'espansione, sotto "I tuoi draft", tocchi un draft in corso per riprenderlo o un mazzo finito per modificarlo. L'icona del cestino lo elimina.
6. **Prova il mazzo**: dalla costruzione del mazzo. Peschi 7 carte, puoi fare mulligan (regola di Londra: ripeschi 7 e metti in fondo una carta per ogni mulligan), poi giochi i turni da solo: tocca una carta in mano per giocarla, tocca una carta sul campo per tapparla (tienila premuta per riprenderla in mano), "Pesca" e "Turno successivo".

### Giocare con gli amici: stanza, tavolo e lobby

1. **Profilo.** La prima volta l'app chiede soprannome, nome (facoltativo) e foto. Si compila una volta sola (icona in alto a destra nella schermata iniziale) e si entra in ogni stanza con quello.
2. **Crea una stanza** dalla schermata iniziale: chi la crea e' l'**amministratore**. Riceve un codice di 5 lettere (per esempio `K7MPQ`) da mandare con "Invita su WhatsApp" o "Copia invito".
3. Nella stanza l'amministratore sceglie l'**espansione**, il formato (booster draft, 3 bustine) e i **posti al tavolo** (da 2 a 8, all'inizio 4).
4. Gli amici toccano "Entra in una stanza con un codice" e si siedono da soli nel primo posto libero.
5. **Il tavolo** si vede dall'alto, con il proprio posto in basso: chi e' alla tua sinistra sullo schermo riceve da te le bustine 1 e 3, chi e' a destra la bustina 2. L'amministratore tocca un posto per spostare un giocatore (rifacendo l'ordine del tavolo vero), mettere o togliere un bot, o togliere qualcuno dalla stanza. Ci sono anche "Posti a caso" e "Bot nei posti liberi".
6. Ognuno tocca **"Sono pronto"**. Il pallino verde accanto alla foto dice chi e' collegato. Se l'amministratore cambia espansione o posti, tutti devono confermare di nuovo.
7. "Inizia il draft" si attiva solo quando tutti i posti sono occupati (amici o bot) e tutti sono pronti.
8. Ognuno strappa la sua bustina e sceglie. La bustina passa al vicino solo dopo la sua scelta: se il vicino ci mette di piu', compare "In attesa che ... scelga".
9. Se l'app si chiude si rientra dalla pagina dell'espansione (sotto "I tuoi draft") o riscrivendo il codice. Alla fine ognuno costruisce il suo mazzo come nel draft contro i bot.

### Mazzo convalidato e torneo

1. Finito il draft, ognuno costruisce il mazzo (restano mazzo automatico e terre automatiche) e tocca **"Convalida mazzo"** (almeno 40 carte). Il mazzo si blocca; finche' il torneo non inizia si puo' sbloccare con "Sblocca e modifica".
2. "Vai al torneo" mostra chi ha gia' convalidato. I bot non giocano le partite: il torneo e' solo tra i giocatori veri (almeno 2).
3. L'amministratore sceglie il formato: **svizzera** (come nei negozi, consigliata da 5 giocatori in su), **tutti contro tutti** (consigliato fino a 4) o **eliminazione diretta**. Poi tocca "Sorteggia gli abbinamenti e inizia".
4. Ogni incontro e' al meglio delle 3. Ognuno segna il risultato della sua partita ("Marco vince 2-1"); l'amministratore lo vede arrivare e puo' correggerlo toccando l'incontro.
5. Classifica come nei tornei ufficiali: 3 punti a vittoria, 1 a pareggio; a pari punti contano la percentuale di vittorie degli avversari, poi le partite vinte. Con un numero dispari di giocatori uno riposa a turno (vale una vittoria 2-0).
6. Finito un turno l'amministratore sorteggia il successivo; alla fine l'app mostra il vincitore.
7. **Tavolo di gioco**: nel torneo tocca "Gioca sul tavolo dell'app". Ognuno gioca dal suo telefono e vede le carte giocate dall'avversario, i suoi punti vita, quante carte ha in mano e nel grimorio, cimitero ed esilio. Tutto manuale, come con le carte vere: si sorteggia chi inizia, si tiene la mano o si fa mulligan (regola di Londra), si tocca una carta in mano per giocarla e una sul campo per tapparla; tenendo premuto ci sono le altre azioni (segnalini, faccia in giu', copia, spostare in mano/cimitero/esilio/grimorio). Dal grimorio: pesca, sorveglia, cerca, mescola, macina, rivela. Pedine, veleno ed energia da "Altro". A fine partita si segna chi ha vinto; dopo 2 vittorie il risultato va da solo al torneo. Chi perde inizia la partita successiva. Il tavolo si salva a ogni azione: se si esce si riprende da dove si era.
8. **Si resta nella stanza finche' non si abbandona.** Se si chiude l'app o si torna indietro per errore, al riavvio l'app riporta da sola dove si era (sala d'attesa, draft, mazzo convalidato o torneo); nella schermata iniziale c'e' anche "Sei nella stanza ... · Riprendi". Per uscire davvero: "Esci" nella sala d'attesa, oppure il menu del torneo > "Abbandona il torneo" (gli incontri ancora aperti si perdono 0-2 e non si viene piu' abbinati).

Il draft online usa Firebase (piano gratuito): accesso anonimo, niente registrazione. Vedi "Configurare Firebase" piu' sotto.

I bot scelgono per rarita' (mitica > rara > non comune > comune) e, dopo le prime 4 scelte, preferiscono i loro due colori principali, con un po' di casualita'.

### I miei mazzi e partita 1 contro 1 (anche Commander)

1. **I miei mazzi** (schermata iniziale) importa un mazzo in due modi:
   - **Da Archidekt**: si scrive il proprio nome utente di [archidekt.com](https://archidekt.com) (resta collegato nel profilo) e compaiono i propri mazzi pubblici o "non in elenco", con il filtro Commander / altri formati. Si importa anche dal link di un mazzo. "Aggiorna da Archidekt" riprende le modifiche fatte sul sito.
   - **Da una lista di testo**: si incolla (o si apre un file `.txt`) la lista esportata da Moxfield, Arena, MTGO, MTGGoldfish o scritta a mano: `4 Lightning Bolt`, `1 Sol Ring (CMM) 464`, sezioni `Commander` / `Deck` / `Sideboard` / `Maybeboard`, `SB: 2 Duress`.
2. Le carte si cercano su [Scryfall](https://scryfall.com) (immagini e testo) e il mazzo si salva sul telefono. Si sceglie il **formato** (Commander, Standard, Pioneer, Modern, Legacy, Vintage, Pauper, Limited, Libero): l'app controlla numero di carte e copie e avvisa, ma si puo' giocare lo stesso. Tenendo premuta una carta la si sposta (per esempio per scegliere il comandante).
3. **Partita 1 contro 1 con i tuoi mazzi** (o "Gioca con un amico" dal mazzo): si sceglie il formato, si manda il codice all'amico, che entra da "Entra in una stanza con un codice". Ognuno sceglie il suo mazzo; chi ha creato la stanza tocca "Inizia la partita" e il tavolo di gioco si apre per tutti e due.
4. Nel **Commander** si parte da 40 punti vita, il comandante sta nella **zona di comando** (icona a corona): si lancia da li' e l'app conta la tassa (+2 a ogni lancio); dal campo, dal cimitero o dall'esilio lo si rimette nella zona di comando. Tra i segnalini del giocatore ci sono i danni da comandante. L'avversario vede il tuo comandante e la tassa.

Perche' Archidekt e non Moxfield: Moxfield non ha un'API pubblica (bisogna chiedere un accordo e blocca le app non autorizzate), mentre Archidekt permette di leggere i mazzi pubblici senza chiavi. Da Moxfield si importa comunque copiando la lista (Esporta > Copia testo).

### Sealed

1. **Da solo**: nella pagina dell'espansione tocca "Sealed da solo: 6 bustine e mazzo". Apri le 6 bustine (o tocca "Salta"), poi "Costruisci il mazzo". Si salva tra "I tuoi draft".
2. **Con gli amici**: nella stanza l'amministratore sceglie il formato **Sealed**. Ognuno apre le sue 6 bustine sul proprio telefono (niente passaggi di carte), costruisce e convalida il mazzo, poi si gioca il torneo come dopo il draft. Con i bot nei posti liberi si puo' provare anche da soli (i bot non giocano il torneo).

### Espansioni

- **Ultime uscite**: nella schermata iniziale ci sono le ultime 5 espansioni, con la foto della bustina. Star Trek (`TRK`) e Reality Fracture (`FRA`) hanno anche una ricetta scritta a mano in `assets/sets/` (per aggiungerne una basta un nuovo file JSON nella cartella).
- **Tutte le espansioni**: "Tutte le espansioni di Magic" nella schermata iniziale (o "Altra espansione" nella stanza) mostra ogni set uscito in bustine, preso da Scryfall, con la foto della bustina e ricerca per nome, codice o anno. Quando si apre un set l'app scarica da [MTGJSON](https://mtgjson.com) la **composizione reale della bustina** (anche dei set vecchi: per esempio Alpha 11 comuni, 3 non comuni, 1 rara; Innistrad con la carta bifronte e la foil al posto di una comune) e la **foto della bustina** (codice prodotto TCGplayer). La ricetta si salva sul telefono. Se MTGJSON non ha la composizione, o non c'e' internet, si usa una bustina standard calcolata dalle rarita': Draft Booster (10 comuni, 3 non comuni, 1 rara o mitica, 1 terra) fino al 2023, Play Booster dal 2024, con il simbolo del set sulla bustina disegnata. Sono esclusi i prodotti senza bustine (mazzi Commander, Secret Lair, set solo digitali).

## Installare l'app sul telefono (senza programmare)

1. Apri la pagina [Releases](https://github.com/Elminster83/Mtg-draft/releases) e scarica `magic-draft.apk` dall'ultima versione.
2. Apri il file sul telefono Android. Android chiedera' di consentire l'installazione da "origini sconosciute".
3. Al primo avvio serve internet: l'app scarica i dati delle carte da [Scryfall](https://scryfall.com). Poi funziona anche offline. Con il pulsante "Scarica le immagini per giocare offline" si salvano anche tutte le immagini.

### Aggiornamenti

Ogni volta che una modifica entra nel ramo `main`, GitHub compila l'app, aumenta il numero di versione e pubblica una nuova Release. All'avvio l'app controlla le Release: se c'e' una versione nuova mostra "Aggiornamento disponibile", si tocca "Scarica", si apre il file e si conferma "Aggiorna". Non serve disinstallare e le carte salvate restano.

Perche' funzioni, tutte le versioni devono essere firmate con la stessa chiave. La chiave sta nei secret del repository (Settings > Secrets and variables > Actions):

| Secret | Contenuto |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | il file `.jks` codificato in base64 |
| `ANDROID_KEYSTORE_PASSWORD` | password del keystore |
| `ANDROID_KEY_ALIAS` | alias della chiave |
| `ANDROID_KEY_PASSWORD` | password della chiave |

Senza i secret la build funziona lo stesso ma usa una chiave di debug diversa ogni volta (non aggiornabile) e non pubblica Release. Conserva una copia del file `.jks`: se si perde, l'unico modo per installare le versioni future e' disinstallare l'app.

## Configurare Firebase (draft online)

1. Su [console.firebase.google.com](https://console.firebase.google.com) crea un progetto (Analytics non serve).
2. Authentication > Metodo di accesso: attiva **Anonimo**.
3. Firestore Database > Crea database (modalita' produzione), poi nella scheda **Regole** incolla il contenuto di [`firestore.rules`](firestore.rules) e pubblica.
4. Impostazioni progetto > Le tue app > Android, pacchetto `it.marco.mtgdraft.mtg_draft`, scarica `google-services.json`.
5. Copia i valori del file in `lib/data/online/firebase_config.dart` (`api_key.current_key`, `client_info.mobilesdk_app_id`, `project_info.project_number`, `project_info.project_id`). Non sono segreti: chi puo' fare cosa lo decidono le regole.

Senza configurazione l'app funziona lo stesso, con il draft online disattivato.

Come funziona: chi ospita genera le bustine e le salva nella stanza; ogni scelta e' un documento in `rooms/{codice}/picks`. Ogni telefono tiene la sua copia del draft (`lib/core/online/online_draft.dart`) e fa scegliere i bot da solo con lo stesso seed: siccome ogni posto riceve bustine da un solo vicino, tutti i telefoni arrivano allo stesso risultato anche se le scelte arrivano in ordine diverso.

## Compilare in locale

Serve [Flutter](https://docs.flutter.dev/get-started/install) (stable, Dart 3.14 o successivo) e Android Studio / Android SDK.

```bash
flutter pub get
flutter test               # test automatici
flutter run                # avvia su un telefono collegato o un emulatore
flutter build apk --release   # APK in build/app/outputs/flutter-apk/ (firma di debug se mancano le variabili ANDROID_KEYSTORE_*)
```

## Come funziona

```
lib/
  core/                       # logica pura, senza Flutter: facile da testare
    models/                   # MtgCard (una stampa), BoosterPack, PackCard
    sets/                     # SetDefinition (letta da assets/sets/*.json), SetRegistry
    booster/
      card_pool.dart          # divide le carte scaricate in gruppi (comuni, rare, varianti...)
      booster_generator.dart  # genera le bustine seguendo gli slot del set
    draft/
      draft_rules.dart        # passaggio sinistra/destra/sinistra
      draft_engine.dart       # stato del draft: code di bustine per posto, scelte, giri
      bot_drafter.dart        # giocatore simulato
      local_draft.dart        # tu + bot in locale; bustine generate da un seed
      deck.dart               # mazzo da 40 carte, terre base suggerite
      saved_draft.dart        # draft salvato (seed + scelte + carte + mazzo)
      draft_session.dart      # cio' che la schermata del draft usa (locale o online)
    online/                   # modelli della stanza e draft online sincronizzato
      goldfish.dart           # prova del mazzo: mano, mulligan, turni
  data/
    scryfall/                 # client API Scryfall (tutte le pagine, User-Agent, pause tra richieste)
    cache/                    # salvataggio su disco in JSON, un file per set
    drafts/                   # draft e mazzi salvati, un file JSON per draft
    online/                   # Firebase: stanze, sala d'attesa, scelte (room_service.dart)
    card_repository.dart      # cache prima, Scryfall se manca
  features/
    home/                     # scelta espansione, download dati, apertura bustine
    pack_opening/             # animazione di strappo + carosello delle carte
    update/                   # controllo aggiornamenti su GitHub Releases
    draft/                    # schermate del draft: impostazioni, scelta carte, costruzione mazzo
    online/                   # crea/entra in una stanza, sala d'attesa, draft online
assets/sets/fra.json          # composizione bustine di Reality Fracture
```

### Aggiungere un'espansione

Le espansioni sono solo dati: copia `assets/sets/fra.json`, cambia codice, query Scryfall, gruppi e slot, poi aggiungi il percorso in `lib/core/sets/set_registry.dart`. Nessun'altra modifica al codice.

Ogni slot ha una lista di risultati possibili con un peso (le percentuali ufficiali). Ogni risultato punta a un "pool", cioe' un filtro sulle carte di Scryfall (rarita', stampa normale/senza bordo/alternativa, terre, Echoed Pair...). Se un pool e' vuoto si usa il suo `fallback`.

### Composizione della Play Booster di Reality Fracture

Fonti: [Collecting Reality Fracture](https://magic.wizards.com/en/news/feature/collecting-reality-fracture) (Wizards of the Coast) e la [fact sheet di MTG Scribe](https://mtgscribe.com/2026/09/08/reality-fracture-play-booster-fact-sheet/). Elenco delle coppie Echoed Pair da [Draftsim](https://draftsim.com/mtg-reality-fracture-echoed-pairs/).

| Slot | Contenuto |
|---|---|
| 1-5 | Comune |
| 6 | Comune (98,18%) oppure Special Guest (1,82%, circa 1 bustina su 55) |
| 7 | Non comune non in coppia (3,8% versione braintwister) |
| 8 | Comune 23% / non comune 74% / non comune braintwister 3% |
| 9-11 | Echoed Pairs: due carte formano una coppia della stessa rarita', la terza e' scollegata (non comune 88,9%, rara 6,7%, mitica 1,4%, piu' versioni senza bordo) |
| 12 | Rara 74,4% / mitica 14,8% / trattamenti speciali / terra portal view 1% |
| 13 | Foil di qualsiasi rarita' (comune 49,5%, non comune 40,5%, rara 6%, mitica 1,2%, varianti) |
| 14 | Terra: base normale, base "tower", o terra doppia comune, anche foil |
| 15 | Token o segnalino (non giocabile, escluso dal draft) |

### Ipotesi e semplificazioni

- **Trattamenti speciali raggruppati.** Shattered mirror, sculptor's stronghold e braintwister non sono distinti: lo slot estrae una "stampa alternativa da bustina" della rarita' giusta (ogni stampa con `booster: true` su Scryfall diversa da quella principale). Le percentuali totali sono rispettate.
- **Stampa principale:** per ogni nome e' quella col numero da collezione piu' basso senza bordo speciale, full art o frame showcase/extended.
- **Terre base:** "default" = non full art, "tower" = full art o senza bordo. Se Scryfall non distingue, si usano le base normali.
- **Special Guests:** ricerca `e:spg date=2026-10-02`. Se non trova carte, lo slot torna una comune.
- **Le coppie Echoed Pair** sono riconosciute per nome. Se un nome su Scryfall e' diverso, compare in "Dettagli dati del set" nell'app.
- Durante lo sviluppo l'API Scryfall non era raggiungibile dall'ambiente di build, quindi i filtri sono testati su dati finti con la stessa struttura del set. Al primo avvio controlla "Dettagli dati del set": mostra quante carte ci sono in ogni gruppo.

## Prossimi passi

1. ~~Draft locale contro i bot~~ (fatto).
2. ~~Draft online con gli amici~~ (fatto).
3. ~~Stanza con amministratore, tavolo, lobby e profilo~~ (fatto).
4. ~~Mazzo obbligatorio con convalida prima del torneo~~ (fatto).
5. ~~Torneo: abbinamenti (svizzera, tutti contro tutti, eliminazione diretta), meglio delle 3, classifica~~ (fatto).
6. Tavolo di gioco 1 contro 1 su due dispositivi, tutto manuale (pesca, scry, sorveglia, tap, segnalini, punti vita, cimitero, esilio).
7. Altre espansioni.

Per il multiplayer il motore del draft (`DraftEngine`) non sa chi siede ai posti: riceve "il posto N sceglie la carta K" e passa le bustine. Bastera' sostituire i bot con giocatori remoti che inviano le loro scelte; con lo stesso seed tutti i telefoni generano le stesse bustine. Nel multiplayer un giocatore vede la bustina solo dopo che il vicino ha scelto: il motore lo gestisce gia' (ogni posto ha la sua coda di bustine) e la schermata del draft mostra "In attesa della prossima bustina" quando la coda e' vuota.

Dati e immagini delle carte: [Scryfall](https://scryfall.com). La foto della bustina e' l'immagine ufficiale del prodotto pubblicata da Wizards of the Coast sul sito WPN: l'app la scarica al momento, non e' inclusa nel repository. Magic: The Gathering e' un marchio di Wizards of the Coast. App non ufficiale, per uso privato.
