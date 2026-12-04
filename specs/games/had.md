# Hadi

**version: 3** · engine `arcade` · tahy `realtime` · vektory `vectors/had.json` (v2), `vectors/gtt/had.json` (v1 z GTT)

Převzatá pravidla GTT v1 (`specs/games/had.gtt.md`, `packages/tg_had/lib/src/rules.dart`) mají jednoho hada a hráče
samotného na skóre. Verze 2 (`packages/tg_had/lib/src/table_rules.dart`) dává na jedno pole dva hady, jednoho pro
každé sedadlo (NAPROTI_PLAN 6.3 bod 2). Každý had se řídí pravidly v1 (hodiny, posun, jídlo, zrychlení); nové jsou
jen srážky dvou hadů, cíl a výsledek. S `seats: 1` je partie přesně GTT v1, tak se přehrávají vektory GTT.
Verze 3 přidává `speedPct` pro Fér hru (8.4): pomalejší had silnějšího.

## Účel

Dva hadi na jednom poli: oba sbírají jídlo, rostou a zrychlují. Vyhraje, kdo první sní `goal` jídel, nebo komu soupeř
narazí. Partie 1–3 minuty, věk 7+. Sólo proti průvodci.

## Config

`content/tuning.yaml` → `games.had`; ve vektoru pole v1 (`level, w, h, startInterval, minInterval, speedupEvery,
foodPoints, starScores`) a navíc:

| klíč (tuning) | ve vektoru | význam | default |
|---|---|---|---|
| `speed_level` | `level` | index `start_interval` a `min_interval` pro oba hady | 2 |
| `goal` | `goal` | jídel k výhře; 0 = bez cíle (v1) | 10 |
| `star_eaten` | `starEaten` | jídel sedadla A pro 3★ a 2★ po výhře | [8, 4] |
| `ai_fill` | `aiFill` | rozpočet AI v buňkách prohledávání, úroveň 1–5 | [0, 8, 20, 50, 120] |
| `ai_miss` | `aiMiss` | procento kroků, kdy AI nezareaguje, úroveň 1–5 | [30, 18, 10, 4, 0] |
| `swipe_dp` | – | jen UI: dráha prstu, která otočí hada | 18.0 |
| – | `seats` | 2 u stolu; 1 = had A sám (GTT v1) | 2 |
| – | `speedPct` | `[A, B]` rychlost hada v procentech (v3, Fér hra); UI z `handicap.realtime.speed_scale[e]` × 100 pro silnější sedadlo | `[100, 100]` |

`tick_hz` a `time_cap_s` jsou jen pro UI. Pole 15 × 21 na výšku platí pro telefon i tablet (tablet má jen větší buňky).
Junior varianta je `speed_level` 1. `starScores` v2 nepoužívá.

## Stav

```
{ a: had, b: had, food: [x, y], over, rng }
had = { body, dir, next, t, interval, score, eaten, crash }
```

- Souřadnice jako v1: `x` doprava, `y` nahoru, sedadlo A dole. `body` hlavou napřed. Směry 0 nahoru, 1 doprava,
  2 dolů, 3 doleva.
- Začátek: `x = w div 4`; had A `[(x, 2), (x, 1), (x, 0)]` se směrem 0, had B středově souměrně
  `[(w−1−x, h−3), (w−1−x, h−2), (w−1−x, h−1)]` se směrem 2. `t = 0`, `interval = startInterval[level − 1]`.
- `seats: 1`: jen had A, start jako v1 (`[w div 2, h div 2]` a dva články pod ním), pole `b` ve stavu chybí.
- `crash` značí hada, který narazil. Nic není skryté.

## Akce

- `{"by": "a"|"b", "op": "turn", "dir": 0–3}` – směr v souřadnicích A. Obrátka proti `dir` toho hada se ignoruje
  (stav se nemění), jinak `next = dir`. Sedadlo bez hada (`seats: 1`, `b`) je nelegální.
- `{"by": "clock", "op": "tick", "n": int ≥ 1}` – `n` tiků.
- `{"by": "timeout"}`.
- Ve vektoru `{"by": "a"|"b", "level": L}` = `aiAction` sedadla (vrací `turn`).

`legalActions` je prázdné, `toMove` vždy `null`. Po konci je každá akce nelegální.

## Průběh

Jeden tik, hadi v pořadí A, B:

1. Každý had: `t += 1`; při `t ≥ krok` je `t = 0`, kde `krok = ⌈interval × 100 / speedPct⌉` jeho sedadla
   (se 100 je to `interval`, v2), `dir = next` a had je **na řadě** (posune se v tomto tiku).
2. Pro hady na řadě se spočítá nová hlava (hlava + směr). Had **narazí**, když nová hlava:
   - je mimo pole,
   - leží ve vlastním těle (bez posledního článku, když nejí: ocas odjede, jako v1),
   - leží v těle druhého hada (celém, i s ocasem, i když ten se v tomto tiku pohne),
   - je stejná jako nová hlava druhého hada na řadě (srážka čelem: narazí oba).
3. Had, který narazil, má `crash = true` a nehne se. Ostatní hadi na řadě se posunou: hlava na začátek; když nová
   hlava není `food`, poslední článek se odebere. Když je: `score += foodPoints`, `eaten += 1` a při
   `eaten mod speedupEvery = 0` `interval = max(interval − 1, minInterval[level − 1])` (v1, pro každého hada zvlášť).
4. Někdo narazil → `over = true`. Jinak když někdo jedl: dosáhl-li `goal > 0` jídel, `over = true` a `food` zůstane;
   jinak nové jídlo pravidlem v1 (volné buňky = mimo těla obou hadů, po řádcích od `y = 0`, jedno
   `rng.nextInt(počet)`); žádná volná buňka → `over = true`.
5. Po konci se zbylé tiky zahodí.

`init` položí první jídlo hned (jedno volání `rng`, volné = mimo oba hady).

## Konec a výsledek

Konec po srážce, po dosažení `goal`, při zaplněném poli nebo po `timeout`.
`{winner, score: {a, b}, stars, length: {a, b}}`, kde `score` je počet snědených jídel (`eaten`):

- narazil právě jeden had → vyhrává druhý,
- jinak (oba naráz, cíl, plné pole, timeout) víc jídel vyhrává, shoda `draw`.

Hvězdy pro sedadlo A: 0 bez výhry, jinak 3 při `eaten ≥ starEaten[0]`, 2 při `≥ starEaten[1]`, jinak 1.

## AI

`aiAction(s, sedadlo, L, ai)` vrátí `turn` (souměrně pro obě sedadla, bez zrcadlení):

1. Jedno `ai.nextInt(100)`; je-li menší než `aiMiss[L − 1]`, vrátí `next` (nezareaguje).
2. Jinak projde směry `next`, pak 0–3 (obrátku vynechá). Hodnota: mimo pole nebo do těla (vlastní bez ocasu, cizí
   celé) −10⁹; jinak `1000 × prostor − (|dx| + |dy|)` k jídlu, kde prostor je flood fill z nové hlavy, který skončí
   po `aiFill[L − 1]` buňkách (0 = neprohledává; to je rozpočet v iteracích). Od úrovně 3 buňka, kam může vjet
   hlava soupeře, −500.
3. Vyhrává první směr s nejvyšší hodnotou.

UI v sólu volá `aiAction` těsně před krokem hada průvodce (když `t + 1 ≥ krok`).

## Události

Po akci pro sedadla A, B: `scored` (sedadlo, `cells` = buňka hlavy `y·w + x`, `detail` = nový počet jídel), hned za ním
`nearWin`, když chybí jedno jídlo do `goal` a hra běží; `missed` s `detail: "crash"` a buňkou hlavy, když had narazil.
Na konci `won` (vítěz) nebo `draw`. Otočení a tiky bez posunu události nedávají.

## Naproti

- Pole je středově souměrné, neotáčí se a nenaklání (realtime, 4.8); A ho vidí ze spodu, B z horní hrany.
  Při `flip` (B rozlosován jako sedadlo A) se pole kreslí otočené o 180°.
- **Řízení:** tah prstem v ploše se šipkami ve vlastní zástěře, nebo ve vlastní polovině pole (`HalfTouch`). Směr je
  relativní k hráči: „ode mě" je pro B dolů po obrazovce. Bod tahu se převede do souřadnic A přes `SeatTransform`
  (zástěra B je otočená, pole se otáčí při `flip`), rozhoduje delší osa tahu. Otočí se po každých `swipe_dp` dráhy,
  takže jedním tahem jde zatočit víckrát. Prsty obou hráčů naráz, každý jen svého hada.
- Skóre (snědená jídla) v obou zástěrách.

## Sloty

Hlava, tělo a jídlo ze slotu `props` (9.2), hadi v barvě týmu. Bez nich kreslí kód (L0): zaoblené články, oči
ve směru pohybu, po nárazu zavřené.

## Průvodce

Veverka. Nápověda se v realtime nedává.

- **Tutoriál** (8.1, `content/games/had/tutorial.yaml`, `HadTutorial`): 4 kroky, hodiny stojí; každé zatočení
  se přehraje s tiky do dalšího kroku hada A, takže je vidět: Veverka zatočí, hráč zatočí k jídlu, Veverka sní
  jídlo (had vyroste), hráč uhne zdi (nahoru nebo dolů). Hráč je sedadlo A dole, bez rozlosování; průvodce mluví
  v zástěře B. Had B stojí na startu a udělá s A vždy svůj krok.
- **Komentáře** (8.3, `content/games/had/comments.yaml`): `nearWin`, `missed.crash`, `won`, `draw`; hra volá
  `shellEvents` po každé akci pravidel, která stav změnila.
- **Fér hra** (8.4, `realtime`): had silnějšího (soupeře zvýhodněného) jede rychlostí `speed_scale[e]`
  (pravidla v3 `speedPct`), zvýhodněný 100 %. Pálka v hadovi není.

## Ověření variant

Obvyklé varianty hada pro dva hráče na jednom poli: narazit do soupeře nebo zdi prohrává, srážka čelem obou je
remíza nebo rozhodne skóre. Zvoleno: náraz prohrává, při oboustranném nárazu rozhodne počet jídel.
Cíl `goal` drží partii krátkou pro děti.
