# Magic Draft tra amici

App Android (Flutter) per fare **booster draft** e **sealed** di Magic: The Gathering con gli amici.

**Stato attuale (passo 1):** si sceglie l'espansione, si generano bustine virtuali con la composizione reale delle Play Booster, si apre la bustina con l'animazione di strappo e si scorrono le carte. Il draft tra giocatori, gli inviti e il multiplayer arriveranno nei prossimi passi.

Espansioni disponibili: **Reality Fracture** (codice `FRA`).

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
  data/
    scryfall/                 # client API Scryfall (tutte le pagine, User-Agent, pause tra richieste)
    cache/                    # salvataggio su disco in JSON, un file per set
    card_repository.dart      # cache prima, Scryfall se manca
  features/
    home/                     # scelta espansione, download dati, apertura bustine
    pack_opening/             # animazione di strappo + carosello delle carte
    update/                   # controllo aggiornamenti su GitHub Releases
    draft/                    # regole draft (passaggio sinistra/destra/sinistra) - base per il passo 2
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

1. Draft locale: scegli una carta, passa il resto (sinistra, destra, sinistra) con giocatori simulati.
2. Multiplayer con inviti tra amici (stesso seed per generare le stesse bustine su tutti i telefoni).
3. Costruzione del mazzo e altre espansioni.

Dati e immagini delle carte: [Scryfall](https://scryfall.com). La foto della bustina e' l'immagine ufficiale del prodotto pubblicata da Wizards of the Coast sul sito WPN: l'app la scarica al momento, non e' inclusa nel repository. Magic: The Gathering e' un marchio di Wizards of the Coast. App non ufficiale, per uso privato.
