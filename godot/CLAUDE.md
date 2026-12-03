# Sensible Beach Volley — porting Godot

Porting in **Godot 4.7 (GDScript, 3D, Forward+)** del prototipo browser che sta nella radice del repo (`../js/`, `../*.html`). La versione JS è il **riferimento**: finché un modulo non è portato e testato, il comportamento giusto è quello del JS.

## Comandi

Godot è in `C:\Tools\Godot` (nel PATH utente come `godot`, che punta all'eseguibile console). Dalla radice del repo:

```bash
godot --headless --path godot --import                    # dopo aver aggiunto/rinominato class_name
godot --headless --path godot -s res://tests/run_tests.gd  # tutti i test (exit code 1 se ne fallisce uno)
godot --headless --path godot -s res://tests/run_tests.gd -- flight   # solo i test che contengono "flight"
godot --path godot                                         # avvia il gioco (finestra)
godot --path godot --write-movie <scratchpad>/f.png --fixed-fps 60 --quit-after 150   # fotogrammi PNG da guardare
```

Se `godot` non è nel PATH della shell corrente: `/c/Tools/Godot/godot` (Git Bash) o `C:\Tools\Godot\godot.cmd`.
Il disco C: ha poco spazio: i fotogrammi vanno nello scratchpad e vanno cancellati dopo averli guardati.

## Struttura

- `logic/` — regole e fisica pure, `class_name` + `extends RefCounted`. Nessun nodo, nessun rendering. Un file per modulo JS (`js/logic/ball.js` → `logic/ball.gd`).
- `view/` — nodi e grafica: leggono lo stato della logica e lo disegnano.
- `scenes/` — scene `.tscn`.
- `tests/` — `test_*.gd` estendono `TestCase`; ogni metodo `test_*` è un test. `tests/golden/*.json` sono i dati di riferimento.

## Regole del porting

- **Stato della logica in float scalari** (`x, y, z, vx…`), non `Vector3`: i vettori Godot sono a 32 bit, i float GDScript a 64 come i numeri JS. Così i test confrontano i numeri al miliardesimo. I risultati a più valori sono `Dictionary` (`{"x", "z", "t"}`). `Vector3` si usa nella view.
- Nomi in snake_case; costanti e commenti come nel JS (i commenti restano in inglese, come nel codice JS).
- Casualità: niente `randf()` globale nella logica, ogni oggetto ha un `RandomNumberGenerator` (`ball.rng`) così i test possono fissare il seed.
- `null` del JS: nei campi evento si usa `""` (es. `ev["net"]`), nelle funzioni che possono non restituire nulla `null` con tipo `Variant`.
- Per ogni modulo portato: script in `../tools/golden/<modulo>.mjs` che salva i casi dalla versione JS, e `tests/test_<modulo>.gd` che li confronta. I comportamenti casuali si testano sui limiti, non sui numeri.
  ```bash
  node --experimental-detect-module tools/golden/ball.mjs > godot/tests/golden/ball.json
  ```
- Evitare nei dati di riferimento valori al confine di un fotogramma (es. timer multipli esatti di 1/60): l'ultima cifra del parsing JSON può far cadere il confine dall'altra parte.

## Scene

Le scene semplici si possono scrivere a mano; per ora la grafica è costruita in codice (`view/main.gd`). Le scene complesse (rig dei giocatori, animazioni) si montano nell'editor: non riscrivere a mano `.tscn` salvati dall'editor, e non toccare gli `uid`. I file `.gd.uid` vanno committati.

## Stato

Portati e testati: `constants`, `court` (senza la griglia), `ball`.
Da portare, in ordine: `grid`, `venue`, `players`, `cellMove`/`cellApproach`, `aim`, `anchor`, `shots`, `serve`, `humanControl`, `match`, `sandWear`; poi la view (campo, giocatori con rig del braccio, palla, mirino).
Da decidere: lo stile della camera (il JS usa una camera ortogonale dall'alto con la palla come sprite; in Godot la scena è 3D vera).
