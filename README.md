# Sensible Beach Volley

Gioco arcade di beach volley 2 contro 2 (USA vs Svezia) con visuale dall'alto in stile retrò, ispirato a Sensible Soccer. Gira nel browser con [Three.js](https://threejs.org/) r128 e grafica pixel art generata via codice: non ci sono immagini o file audio esterni.

> Stato: prototipo giocabile, refactoring in moduli in corso.

## Avvio

Il gioco usa moduli ES, quindi **non si apre con doppio clic** sul file HTML: va servito da un server locale.

```bash
# dalla cartella del progetto, uno dei due:
python -m http.server 8000
npx serve .
```

Poi apri `http://localhost:8000/sensible-beach-volley.html` (con `npx serve` usa la porta indicata nel terminale).

Per provare i colpi uno per uno c'è il **laboratorio colpi**: `http://localhost:8000/shot-lab.html` (un giocatore, un lanciatore nella metà avversaria, lista dei colpi provati, modalità AI).

Per vedere tutte le animazioni del giocatore c'è la **galleria animazioni**: `http://localhost:8000/anim-lab.html` (ogni animazione in loop, vista di schiena e di fronte, con rallentatore, pausa, avanzamento a fotogrammi e play di una sola animazione alla volta).

Serve la connessione a internet: Three.js viene caricato da CDN (cdnjs).

### Con Docker

Il progetto è un sito statico: l'immagine contiene nginx e i file così come sono, senza passaggi di build.

```bash
docker compose up --build -d      # avvia su http://localhost:8080
PORT=9000 docker compose up -d    # per usare un'altra porta
docker compose down               # ferma
```

Il gioco è la pagina iniziale (`http://localhost:8080/`), il laboratorio colpi è su `/shot-lab.html`. Il container gira con utente non root, file system in sola lettura e un controllo di salute su `/healthz`. Anche nel container Three.js arriva dal CDN, quindi il browser deve avere accesso a internet.

## Comandi

| Tasto | Azione |
|---|---|
| Frecce / WASD | Corsa · da piantato: muovono il **mirino** · in rincorsa: la **traiettoria** · in aria: la direzione della schiacciata |
| `Z` (o `J`) | Bagher: il giocatore si pianta e compare il mirino; il colpo parte da solo quando la palla è in portata |
| `X` (o `K`) | Alzata (palleggio, o alzata in bagher su palla bassa), stesso schema del bagher |
| `Spazio` | Servizio · tasto "intelligente": il gioco sceglie il tocco |
| Tenere premuto `Z`/`X`/`Spazio` | Più a lungo lo tieni, più alta va la palla (barra sopra il giocatore) |
| Doppia pressione `Z`/`X`/`Spazio` | Tuffo verso il cerchio di caduta (entro ~3 m) |
| `C` (o `L`) | Rincorsa in 3 passi (sx · dx-sx + caricamento) e salto; `C` di nuovo in aria = schiacciata (premuto durante la rincorsa colpisce da solo) |
| `1` / `2` / `3` | Campo centrale / laterale sinistro / laterale destro |
| `P` | Configurazione gamepad (con pad collegato) |
| `Invio` | Nuova partita a fine match |

**Ancora del pallone.** Quando l'AI (compagno o avversario) tocca la palla e la manda verso di te, mentre la palla sale si accende il radar: un mirino sul punto in cui la palla sarà giocabile, con un anello che si stringe man mano che il volo procede. Il colore è **verde** nella prima parte del volo, **arancione** quando la palla scende, **rosso** quando sta per arrivare (o se il punto è troppo lontano per arrivarci in tempo). Il colore che c'è quando premi il tasto del tocco decide com'è il tocco: verde pulito, arancione meno preciso con qualche errore, rosso al limite con errori frequenti. `V` cambia difficoltà (facile, normale, difficile): sposta le soglie dei colori, gli errori e il tempo di reazione degli avversari, che usano la stessa ancora.

Supportato il gamepad tipo PlayStation (Gamepad API). Con `P` (o OPTIONS sul pad) si apre la **mappatura**: un pulsante a scelta per bagher, alzata, attacco, tasto intelligente/servizio e sprint, più la zona morta dello stick. La mappatura viene salvata nel browser e ritrovata alla riapertura; SHARE nel riepilogo ripristina i valori predefiniti. Il movimento resta su stick sinistro / croce direzionale. I pulsanti bagher, alzata e tasto intelligente tenuti premuti caricano l'altezza come da tastiera.

## Cosa c'è

- **Gioco**: 2 contro 2, un giocatore umano e tre controllati dal computer.
- **Fisica della palla**: spin, servizio flottante, palla sul nastro (resta in gioco), palla nella rete, aftertouch dopo il servizio.
- **Regole**: massimo 3 tocchi, doppio tocco, palla fuori, regola degli 8 secondi per servire, alternanza del battitore. Partita a 15 punti.
- **Comandi "mi pianto e miro"**: mirino nel proprio campo (ricezione, alzata) o in quello avversario (terzo tocco), carica dell'altezza, tuffo con doppia pressione, rincorsa d'attacco in tre passi.
- **Animazioni**: pose dei giocatori (ready, bagher, difesa, alzata, rincorsa, schiacciata) con busto dritto o in diagonale verso il mirino, sbuffi di sabbia, scia della palla, anello sul punto di caduta.
- **Arbitri**: primo arbitro sulla torretta con i segnali, secondo arbitro che segue il gioco lungo la rete.
- **Impianto**: campo centrale con tribune, folla e striscioni, più due campi laterali con recinzione di protezione.

## Struttura

```
sensible-beach-volley.html   pagina + servizio, movimento AI, lettura tasti/gamepad, HUD, audio
shot-lab.html                laboratorio colpi: un giocatore, lanciatore, tutti i colpi
anim-lab.html                galleria animazioni: tutte le animazioni del giocatore in loop
js/
  logic/                     simulazione pura: niente Three.js, niente DOM
    constants.js             misure del campo, zona libera, squadre, regole per tipo di campo
    court.js                 campo come dati + geometria: dentro/fuori, lato, passaggio rete
    venue.js                 impianto (centrale + 2 laterali), campo attivo, coordinate
    ball.js                  fisica della palla: lancio, caduta, spin, float, nastro/rete
                             (restituisce eventi, non segna punti)
    players.js               stato e fisica dei giocatori: corsa (con frenata), salto, tuffo,
                             recupero, rincorsa d'attacco in tre passi
    aim.js                   "mi pianto e miro": mirino, carica dell'altezza, contatto
                             automatico, doppia pressione = tuffo, punto d'attacco
    humanControl.js          cosa fanno i tasti del giocatore umano (condiviso da gioco e lab)
    match.js                 regole della partita: fasi, punteggio, ordine di servizio,
                             tempo di servizio (8 s), tocchi e falli, chi vince lo scambio
    shots.js                 colpi: bagher, alzata, alzata in bagher, palleggio su palla
                             forte, free ball, tuffo, schiacciata; colpi e attacchi dell'AI;
                             qualità del tocco e direzione della palla
  view/                      tutto ciò che si disegna (Three.js)
    textures.js              helper per texture pixel art e piani
    venueView.js             disegna l'impianto, inquadra la camera, posiziona gli arbitri
    court/
      mainCourtView.js       campo centrale (assembla gli elementi)
      sideCourtView.js       campi laterali
      presets.js             colori, altezze di disegno, ripetizione delle texture
      courtTextures.js       sabbia + pre-caricamento texture
      elements/              un file per elemento: lines, net, netPosts, refTower,
                             stands, banners, protectionNet
    playersView.js           maglie, pose e animazioni dei giocatori (dritte e a 3/4)
    aimView.js               mirino, linea tratteggiata e barra di carica
    ballView.js              sprite, ombra, anello di caduta, scia
    npcView.js               arbitri e folla
```

**Regola:** `logic/` non importa mai da `view/`. La grafica legge lo stato della logica e lo disegna (`createXView(scene, stato)` + `sync()`), quindi la logica si può far girare e testare senza browser.

## Versione Godot (in corso)

In `godot/` c'è il porting in **Godot 4.7** (GDScript, 3D). Per ora contiene la fisica della palla, i tre campi e la griglia, con una scena di prova in cui la palla viene servita da una metà all'altra: `1`/`2`/`3` cambiano campo, `G` mostra la griglia di 1 m, `V` cambia la difficoltà, `C` cambia inquadratura (8, tra cui le 6 del prototipo Sideout), `F` attiva o spegne la camera che segue l'azione, rotella e tasto destro del mouse regolano distanza e angolo, `K` scrive l'inquadratura attuale. Anche la **palla** ha una fisica nuova, presa dal prototipo Sideout: la rotazione la fa scendere prima (topspin) o curvare (effetto), la flottante fa scarti improvvisi, dopo il primo contatto rimbalza poco e rotola sulla sabbia. `B` cambia pallone (260, 270 o 280 g: il più leggero risente di più di aria e vento), `P` alterna la gravità arcade e quella reale, `T` sceglie il tipo di servizio (casuale, normale, in salto, float, a effetto). Novità rispetto alla versione browser: il **vento**, diverso per ogni campo e più forte con la difficoltà, che sposta la palla in volo; il segno di atterraggio ne tiene conto e un indicatore in alto a destra ne mostra direzione e velocità. La **rete** è simulata: si gonfia con il vento, si abbassa se il tiraggio è lento e cede quando la palla ci finisce dentro, e la palla in rete o sul nastro si valuta sulla rete come si trova in quel momento. Anche le **linee** sono nastri ancorati agli angoli: con raffiche forti si sollevano e scivolano, restano dove il vento le ha lasciate e il dentro/fuori si giudica sulla linea dove si trova.

```bash
godot --path godot                                         # avvia la scena
godot --headless --path godot --import                     # prima volta: importa il progetto
godot --headless --path godot -s res://tests/run_tests.gd  # test
```

I test confrontano la logica portata con questa versione JS: `tools/golden/*.mjs` esegue i moduli di `js/logic/` e salva i risultati in `godot/tests/golden/`. Regole e stato del porting sono in [godot/CLAUDE.md](godot/CLAUDE.md).

## Prossimi passi

- Focus sui colpi (direzione e qualità della schiacciata, mirino in aria).
- Rincorsa d'attacco anche per gli avversari (oggi saltano da fermi).
- Separare dall'HTML il movimento e le decisioni dell'AI e la lettura dei tasti in moduli dedicati.
- Punteggio regolamentare: set a 21 (terzo a 15), 2 punti di scarto, cambi campo.
- Modalità 2 giocatori in locale e livelli di difficoltà dell'AI.
- Aggiornare Three.js (oggi r128, caricato come variabile globale).
