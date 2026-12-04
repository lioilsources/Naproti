# Krtek

**version: 3** · engine `arcade` · tahy `simultaneous` · vektory `vectors/krtek.json` (+ `vectors/gtt/krtek.json`)

Převzato z GTT (`specs/games/krtek.gtt.md`, v1, needitovat): tik, úder, body a hvězdy beze změny. Verze 2 přidává
druhé sedadlo podle plánu 5.2 a 5.3 (arcade: každý svou kopii se stejným seedem, otočenou k sobě). Verze 3 přidává
`delay` pro Fér hru (8.4): krtek silnějšího vyleze později.

## Účel

Pouťová klasika (bouchni krtka): z děr vylézají krtci, hráč je klepnutím praští. Zlatý krtek dá víc, bomba bere body.
Každý hráč má svou polovinu děr a krtci v obou polovinách vylézají naráz ve stejných dírách, takže oba mají stejnou
úlohu. Minuta hry, věk 5+.

## Config

`content/tuning.yaml` → `games.krtek`; ve vektoru
`{level, holes, gameTicks, firstSpawn, spawnEvery, upTicks, goldPct, bombPct, points, goldPoints, bombPenalty,
starScores, aiMissPct, delay}`.

- Klíče GTT (tabulka v `krtek.gtt.md`): `holes` 9 (mřížka 3 × 3 v každé polovině), `game_ticks` 3600 při
  `tick_hz` 60, `spawn_every`, `up_ticks`, `bomb_pct` podle tempa 1–5, body, `star_scores`, `time_cap_s`.
- `level` = tempo 1–5. Naproti a loutky: `games.krtek.level` (2). Sólo: úroveň průvodce.
- `ai_miss_pct` šance průvodce praštit náhodnou díru; `ai_react_ms`, `ai_jitter_ms` jen UI.
- `delay` `[A, B]` tiky, o které krtek sedadla zůstane pod zemí (v3, Fér hra); chybí = `[0, 0]`. UI ho počítá
  z `handicap.postreh.delay_ms[e]` × `tick_hz` ÷ 1000 pro silnější sedadlo (soupeř zvýhodněného), slabší má 0.
- Jen UI: `table_aspect` (poměr stolu), `rise_ticks` (vyjetí a zajetí krtka), `hit_ms` (záblesk úderu).
- Telefon i tablet stejně; junior varianta není (tempo 1 je pro nejmenší).

## Stav

```
{ tick, holes: {a: [...], b: [...]}, nextSpawn, score: {a, b}, hits: {a, b}, misses: {a, b}, over, rng }
```

- `holes.x` díry sedadla, každá `{kind, left}` jako v GTT: `kind` `""`, `"mole"`, `"gold"`, `"bomb"`; `left` tiky
  do schování. Index po řádcích mřížky z pohledu majitele, řádek 0 u středové čáry.
- `nextSpawn` tiky do dalšího krtka (společné), `misses` utečení krtci sedadla (ne bomby).
- `rng` jeden společný proud pro vylézání. Nic není skryté před soupeřem; `view` vynechá jen `rng` (budoucí krtky).

## Akce

- `{"by": "a"|"b", "op": "hit", "hole": 0…holes−1}` – úder do vlastní díry. `legalActions` = všechny díry sedadla;
  úder do prázdné díry je legální a nic nemění.
- `{"by": "clock", "op": "tick", "n": k}` – `k ≥ 1` tiků.
- `{"by": "timeout"}` – vypršel strop `time_cap_s` (měří UI).
- Ve vektoru `{"by": "a"|"b", "level": L}` = úder AI. Po konci je každá akce nelegální.

## Průběh

- `init`: `rng = Prng(seed)`, obě poloviny prázdné, `nextSpawn = firstSpawn`.
- **Tik** (v tomto pořadí): `tick += 1`.
  1. Díry A, pak díry B (pořadí indexů): `left > 0` → `left −= 1`; při 0 se schová (`kind = ""`); utekl-li krtek nebo
     zlatý, `misses` toho sedadla `+= 1`.
  2. `nextSpawn −= 1`; při 0: `nextSpawn = spawnEvery[level − 1]`; **volné díry** = indexy prázdné v obou
     polovinách, vzestupně. Je-li aspoň jedna: `díra = volné[rng.nextInt(počet)]`, `roll = rng.nextInt(100)`, druh
     jako v GTT (`roll < bombPct` bomba, `< bombPct + goldPct` zlatý, jinak krtek), `left = upTicks[level − 1]`,
     a krtek vyleze v té díře **v obou polovinách**, v polovině sedadla `x` s `left = upTicks[level − 1] + delay.x`.
     Bez volné díry se `rng` nevolá.
  3. `tick ≥ gameTicks` → `over = true` (zbylé tiky akce se zahodí).
- **Schovaný krtek** (v3): díra sedadla s `left > upTicks[level − 1]` je pro něj zatím prázdná (krtek ještě
  nevylezl): úder do ní nic nemění, `aiAction`, události a `explain` ji berou jako prázdnou, UI ji kreslí prázdnou.
  Krtek tak silnějšímu vyleze o `delay` tiků později a je venku stejně dlouho. S `delay = [0, 0]` je to v2.
- **Úder** sedadla jen do jeho poloviny, jako v GTT: krtek `+points`, zlatý `+goldPoints` (oba `hits += 1`), bomba
  `score = max(0, score − bombPenalty)`; díra se vyprázdní.
- Pořadí vylézání je tak pro oba stejné. Díra, kde jeden hráč ještě nepraštil, je pro nové krtky zavřená pro oba.
- **Převzetí:** když B praští vždy hned po A do stejné díry, jsou poloviny stejné, volné díry = prázdné díry A a
  hra je přesně GTT v1. Tak se přehrávají `vectors/gtt/krtek.json` (test `vectors_test.dart`).

## Konec a výsledek

Konec po `gameTicks` tikách nebo `timeout`. `{winner, score: {a, b}, stars, hits: {a, b}, misses: {a, b}}`:
víc bodů vyhrává, rovnost = `draw`. Hvězdy pro A podle GTT z vlastního skóre: `≥ starScores[0]` 3, `[1]` 2,
`[2]` 1, jinak 0.

## AI

Úroveň L. UI čeká od chvíle, kdy se v polovině průvodce objeví krtek (nebo od jeho posledního úderu, je-li tam
další), reakční dobu `ai_react_ms[L−1] ± ai_jitter_ms` (vlastní `Prng(seed XOR 0x4B27)` v UI), pak zavolá
`aiAction`. Ta vezme `ai.nextInt(100)`; je-li menší než `aiMissPct[L−1]`, praští díru `ai.nextInt(holes)` (může být
prázdná i bomba), jinak krtka, který zajede nejdřív (nejmenší `left`, při shodě nižší index). Bez krtka v polovině
je volání nelegální. Rozpočet 0 iterací. Nápověda se nedává (není co radit); `explain`: krtek `score`, bomba `risk`.

## Události

1. Úder: krtek nebo zlatý → `scored` (sedadlo, `cells: [díra]`, `detail` `gold` u zlatého); bomba → `mismatched`
   (sedadlo, `cells: [díra]`, `detail: bomb`); prázdná díra nic. Pak `comeback` sedadla, které tím šlo z prohry do
   vedení.
2. Tik: `missed` pro A, pak B, když mu utekl krtek (`detail` = počet za akci).
3. Po konci `won` (sedadlo) nebo `draw`.

## Naproti

- Stůl rovně (hra S), rozdělený středovou čarou. Spodní polovina patří spodnímu hráči, horní hornímu; v `naproti`
  je horní polovina celá otočená o 180° (`SeatTransform`), krtci v ní hledí k jejímu majiteli. V `solo` a `loutky`
  se nic neotáčí, horní mřížka je jen posunutá nahoru.
- Dotyk `HalfTouch`: prst patří polovině, kde začal; ťuk se počítá do nejbližší díry do půl buňky.
- Skóre a zbývající čas v zástěře každého (na začátku výzva „bouchni krtka“). Úder bliká hvězdičkou.
- Krtek vyjede a zajede podle `left` (`rise_ticks`), zlatý má zlatý kruh kolem díry, bomba je koule s doutnákem.

## Sloty

Krtek je neutrální postava světa `critter` (9.2, Farma), L1/L2 ze skinu pro obě poloviny; jinak L0 kresba z kódu
v barvě týmu majitele poloviny. Bomba, díry a tráva z kódu (barvy `design/tokens.json` → `krtek`).

## Průvodce

Veverka (postřeh). Nápovědy se nedávají.

- **Tutoriál** (8.1, `content/games/krtek/tutorial.yaml`, `KrtekTutorial`): 4 kroky na zmrazené desce (tiky
  neběží, `TickLoop` stojí): Veverka praští krtka, hráč praští krtka, zlatého krtka, a krtka vedle bomby (úder do
  bomby nic nezmění). Hráč je sedadlo A dole, bez rozlosování; průvodce mluví v zástěře B.
- **Komentáře** (8.3, `content/games/krtek/comments.yaml`): `scored.gold`, `mismatched.bomb`, `missed`, `comeback`,
  `draw`; hra volá `shellEvents` po každé akci pravidel (úder i tik).
- **Fér hra** (8.4, `postreh`): silnějšímu vylézají krtci o `delay_ms[e]` později (pravidla v3 `delay`), venku
  jsou stejně dlouho. Zvýhodněný je vidí hned.
