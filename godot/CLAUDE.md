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
godot --path godot -s res://tests/tour_venue.gd --write-movie <scratchpad>/f.png --fixed-fps 60   # giro guidato (griglia, campi laterali)
godot --path godot -s res://tests/tour_wind.gd --write-movie <scratchpad>/f.png --fixed-fps 60    # vento e indicatore
godot --path godot -s res://tests/tour_net.gd --write-movie <scratchpad>/f.png --fixed-fps 60     # rete da vicino con vento forte
godot --path godot -s res://tests/tour_lines.gd --write-movie <scratchpad>/f.png --fixed-fps 60   # linea laterale da vicino con vento trasversale
godot --path godot -s res://tests/tour_camera.gd --write-movie <scratchpad>/f.png --fixed-fps 60  # tutte le inquadrature, una ogni 120 fotogrammi
godot --path godot -s res://tests/tour_ball.gd --write-movie <scratchpad>/f.png --fixed-fps 60    # i tipi di servizio (topspin, effetto, float), rimbalzo, gravità reale
```

I giri guidati (`tests/tour_*.gd`) avviano la scena e simulano i tasti con `InputEventAction` a fotogrammi fissi: servono a guardare una funzione senza mani sulla tastiera. Ogni giro elenca in testa quali fotogrammi guardare.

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
- Le funzioni nuove solo in Godot (es. il vento) non hanno riferimento JS: si testano sul comportamento, e con la funzione spenta il risultato deve restare identico al JS (es. vento calmo = palla del JS al miliardesimo).
  ```bash
  node --experimental-detect-module tools/golden/ball.mjs > godot/tests/golden/ball.json
  ```
- Evitare nei dati di riferimento valori al confine di un fotogramma (es. timer multipli esatti di 1/60): l'ultima cifra del parsing JSON può far cadere il confine dall'altra parte.

## Scene

- `scenes/main.tscn` — nodi veri: `WorldEnvironment`, `Sun`, `Camera`, `Venue` (istanza di `venue.tscn`), `Grid`, `Ball`, `HUD/Toast`. `view/main.gd` fa solo il ciclo di gioco: tasti, servizio automatico, passa alla camera la palla e il centro del campo attivo.
- Camera (`view/camera_rig.gd`, `CameraRig`): porta i due sistemi del prototipo `../../Sideout`, cioè le inquadrature di `Camera3D.js` come risorse `CameraPreset` (`view/camera_preset.gd`: posizione e punto guardato relativi al centro del campo, fov, `follow`, nota) nell'array `presets` del nodo `Camera`, e il seguire l'azione di `camera.js` (si sposta verso la palla e stringe sulle palle alte; parametri nel gruppo "Follow the action"). Scivola sul campo attivo quando cambia. Le inquadrature si modificano nell'Inspector. Tasti: `camera_next` (C), `camera_follow` (F), `camera_print` (K, scrive in console l'inquadratura attuale da incollare in un preset); rotella = distanza, trascinamento col tasto destro = orbita. `manual = true` la lascia ferma per le inquadrature scriptate dei giri. Predefinita: 5, 3/4 bilanciata (`preset_index` 4; `current` non si può usare, è già una proprietà di Camera3D).
- `scenes/venue.tscn` + `view/venue_view.gd` (`@tool`) — tre istanze di `court.tscn` (`MainCourt`, `SideLeft`, `SideRight`); al caricamento dà a ciascuna il suo `Court` della logica (`bind()`, abbinato per `court_id`), che ne fissa anche la posizione, e stende la sabbia sotto tutto. Emette `active_changed` al cambio di campo.
- `view/grid_view.gd` — griglia di 1 m sul campo attivo (tasto G), con `highlight()` per cella attuale, cella obiettivo e area di movimento.
- Comandi nell'Input Map (`project.godot`, sezione `[input]`): `court_main`/`court_left`/`court_right` (1/2/3), `toggle_grid` (G), `cycle_difficulty` (V), `camera_next`/`camera_follow`/`camera_print` (C/F/K), `cycle_ball`/`cycle_gravity`/`cycle_serve` (B/P/T). Nuovi comandi vanno aggiunti lì, non letti come tasti nel codice.
- `scenes/court.tscn` + `view/court_view.gd` (`@tool`) — disegna il campo dalla logica anche nell'editor. Le mesh sono figli *interni* (`INTERNAL_MODE_FRONT`), ricostruiti a ogni modifica e mai salvati nella scena; colori e misure sono `@export` regolabili dall'Inspector. Il centro del campo è la posizione del nodo.
- `scenes/ball.tscn` + `view/ball_view.gd` — mesh della palla e segno di atterraggio come nodi della scena; lo script li muove leggendo `Ball`.

Regole: ciò che è aspetto (colori, luci, camera, mesh) sta nei nodi e si regola nell'editor; ciò che deriva dalle misure della logica si genera da script `@tool`. Il ciclo di gioco non è mai `@tool`. Le scene complesse (rig dei giocatori, animazioni) si montano nell'editor: non riscrivere a mano `.tscn` salvati dall'editor, modificarli con cautela e non toccare gli `uid`. Se l'editor è aperto mentre modifico un `.tscn`, l'utente deve ricaricare la scena senza salvare la sua copia. I file `.gd.uid` vanno committati.

## Stato

Il porting procede a tappe giocabili:

1. ✅ Basi del campo: `constants`, `court`, `grid`, `venue`, `ball` (logica testata) + campi, griglia, cambio campo.
1b. ✅ Vento (nuovo, non nel JS):
   - ✅ `logic/wind.gd`: vento per campo (`Consts.WIND_PROFILES`) × difficoltà (`Consts.DIFFICULTY`), raffiche e cambi di direzione deterministici (funzione di posizione e tempo, seed per partita). Indicatore nell'HUD.
   - ✅ Palla: la resistenza dell'aria agisce sulla velocità relativa all'aria (`Ball.step(..., wind_x, wind_z)`); `landing_point(wind)` simula il volo fotogramma per fotogramma ed è esatto (rete, wobble e aftertouch esclusi); `launch(..., wind, compensation)` corregge la mira in parte: 0 = il vento porta via la palla, 1 = atterra dove atterrerebbe in aria ferma. I colpi (tappa 3) daranno la correzione dalla qualità del tocco.
   - ✅ Rete (`logic/net_cloth.gd` + `view/net_view.gd`): concetti dal Net.js del prototipo `../../Sideout` (tiraggio dei nastri, catenaria se lenta, vento, urti, antenne sui nastri), ma con un modello a molle (membrana) invece del Verlet con vincoli: ~0,2 ms per passo invece di 5 ms, e stabile per le regole. I campi della venue hanno la rete in tessuto (`court.net`); `Court.net_cross_event` usa la superficie deformata (`net_plane_z`) e l'altezza reale del nastro (`net_top_y`); la palla che entra in rete la spinge (`NetCloth.impact`). Un `Court` senza tessuto resta la rete rigida del JS. Si simula solo la rete del campo attivo.
   - ✅ Linee (`logic/court_lines.gd` + `view/lines_view.gd`): nastri ancorati agli angoli, una catena di nodi per metro. Sotto ~7 m/s costanti la sabbia le tiene ferme; con raffiche più forti si sollevano, vibrano e scivolano, curvandosi di più a metà; quando il vento cala l'attrito le lascia dove sono (nel corso della partita le linee si spostano davvero). `kick()` pronto per i piedi dei giocatori (tappa 2). Regola: `Court.contains_local` (quindi `in_court`) sposta ogni confine dell'offset della sua linea in quel punto. Un `Court` senza `lines` resta con le linee fisse del JS.
   Decisioni dell'utente: correzione parziale della mira secondo la qualità del tocco; previsione esatta con il vento; rete e linee contano nelle regole; vento legato al campo e scalato dalla difficoltà.
1c. ✅ Fisica della palla dal prototipo Sideout (`../../Sideout/Ball.js`), in `logic/ball.gd` (test in `tests/test_ball_physics.gd`):
   - Gravità regolabile: `ball.gravity`, modi in `Consts.GRAVITY` (ARCADE 16 del JS, REALE 9,81), tasto P.
   - Tre palloni (`Consts.BALLS`, 260/270/280 g, `use_ball`, tasto B): la massa scala resistenza dell'aria, vento, Magnus e flottante rispetto a `Consts.BALL_REF_MASS` (270 g, quello su cui è tarato il JS); la morbidezza riduce il rimbalzo.
   - Magnus: rotazione vettoriale `omega_x/y/z` (rad/s) data dai colpi con `launch(..., topspin, sidespin)`; topspin fa scendere prima, backspin porta più lontano, sidespin curva (positivo = a destra del volo). Si smorza con `SPIN_DECAY`.
   - Flottante Sideout (`launch(..., floater)`): scarti improvvisi a intervalli casuali, più forti con la velocità, spenti dalla rotazione; sostituisce il wobble del JS. Le direzioni vengono da `float_rng`, con seed al colpo: la previsione le rifà uguali.
   - Sabbia: dopo il primo contatto (che decide il punto, `landed` una volta sola) la palla è morta ma `rolling`: rimbalza poco (~20 cm) e rotola 1,5–2 m.
   - Un solo passo di volo (`_air_step`) per gioco e previsioni: `landing_point` è esatta (1e-9) con vento, rotazione, flottante, massa e gravità; la correzione della mira (`compensation`) copre tutte queste deviazioni; `height_crossing` dice a che altezza la palla passa un piano (il servizio automatico la usa per passare la rete con margine).
   - Con i valori di default (gravità 16, pallone da 270 g, senza rotazione né flottante) la palla è quella del JS al miliardesimo (`test_ball.gd`).
   - Servizio automatico: tasto T per scegliere il tipo (casuale, normale, in salto con topspin, float, a effetto); riga in basso nell'HUD con pallone, gravità e servizio. La palla ha due cuciture per vedere la rotazione.
2. Un giocatore che si muove: `players`, `cellMove`, `cellApproach`; comandi nell'Input Map (tastiera + gamepad); giocatore provvisorio (capsula).
3. I tocchi, ricostruendo lo shot lab: `aim`, `anchor`, `shots`, `humanControl`, mirino e ancora.
4. La partita: `serve`, `match`, AI (oggi dentro `sensible-beach-volley.html`, da estrarre in un modulo), punteggio e HUD.
5. L'aspetto: rig e animazioni dei giocatori, `sandWear`, sbuffi, audio, spalti e arbitri, camera definitiva.
6. Il resto: rimappatura del gamepad, difficoltà, rifiniture.
Da decidere: quale inquadratura tenere. Ci sono le 6 di Sideout (broadcast dietro-squadra, laterale, tattica dall'alto, immersiva bassa, 3/4 bilanciata, dinamica), la classica dall'alto come nel JS e quella inclinata usata finora. Si provano con C, F e il mouse.
