# Minigolf

**version: 3** · engine `sport` · tahy `turns` (TF) · vektory `vectors/minigolf.json` (v3), `vectors/gtt/minigolf.json`
(v1 z GTT) · fyzika `specs/games/fyzika.gtt.md` v1

Převzatá pravidla GTT v1 (`specs/games/minigolf.gtt.md`, `packages/tg_minigolf/lib/src/rules.dart`) hraje jeden
hráč proti paru. Verze 2 (`packages/tg_minigolf/lib/src/table_rules.dart`) dává na dráhu dva míčky, sedadla A a B
se v úderech střídají. Úder sám (míření s rozptylem, simulace, šplouchnutí, jamka, strop úderů) je beze změny úder GTT.

## Účel

Šest jamek minigolfu pro dva u jednoho stolu: dráha shora, každý tahem prstu odpálí svůj míček, méně ran vyhrává.
Sólo proti Bobrovi. Partie 3–6 minut, věk 6+.

## Config

`content/tuning.yaml` → `games.minigolf` (převzato z GTT, jamky `h1`…`h6` ve formátu GTT). Ve vektoru pole GTT
(`holes, ballR, cupR, cupSpeed, maxSpeed, dec, sandDec, eWall, eBumper, maxSteps, maxStrokes, starOver`; `level`
a `scatter` se nepoužívají) a navíc:

| klíč (vektor) | tuning | význam | default |
|---|---|---|---|
| `scatterA`, `scatterB` | `human_scatter`, `guide_scatter` | rozptyl míření sedadla (u) | 500; průvodce [2100, 1700, 1300, 900, 500] podle úrovně |
| `players` | – | 2 = oba hrají; 1 = jen A (sólo kolo GTT, jen pro přehrání `vectors/gtt`) | 2 |
| `aiBudget` | `ai_budget` | kolik kandidátů AI nasimuluje, úroveň 1–5 | [5, 9, 17, 33, 81] |
| `aiCupOffsets` | `ai_cup_offsets` | přídavky k síle dokutálení na jamku | [0, 3, 6, 10, 15] |
| `aiSides` | `ai_sides` | míření vedle jamky (u, napříč) | [3000, 8000, 15000] |
| `aiPowers` | `ai_powers` | síly úderů do 16 směrů | [30, 50, 70, 90] |
| `aiPick` | `ai_pick` | AI losuje z tolika nejlepších, úroveň 1–5 | [6, 4, 3, 2, 1] |
| `cupRA`, `cupRB` | `cup_r` × `handicap.sport.target_scale` | poloměr jamky pro údery sedadla (u), v3 | `cupR` |

Jen UI: `table_aspect` (poměr stolu), `grab_dp` (tah začne tak blízko míčku), `drag_full_share` (tah této části výšky
stolu = síla 100), `toast_ms`, `steps_per_frame` (rychlost přehrávání), `time_cap_s`. Junior varianta není: dráhy
jsou krátké a míření bez rozptylu by bylo jen snazší; rodič může dítěti pomoci handicapem (M5). Telefon i tablet
stejně, dráha se vejde do stolu (`WorldView.fit`).

## Stav

```
{ hole, turn, a: {x, y, strokes, done, scores}, b: {…}, last, over, rng }
```

`hole` 1–6 (po konci 7), `turn` sedadlo na tahu. Míček sedadla: poloha (u, souřadnice jamky, odpaliště dole),
`strokes` rány na rozehrané jamce (s trestnými), `done` = v jamce nebo zvednutý, `scores` výsledky dohraných jamek.
`last` = jak skončil poslední úder: `rest`, `water`, `cup`, `cap` (zvednut po stropu), na začátku prázdné. Nic není
skryté; `view` vynechá `rng`.

## Akce

- `{"by": "a"|"b", "op": "putt", "x": int, "y": int, "power": int}` – bod míření (u), síla 1–100. Nelegální: po konci,
  sedadlo není na tahu, jeho míček je `done`, síla mimo rozsah, bod míření ve středu míčku.
- `{"by": "timeout"}` – vypršel `time_cap_s`.
- Ve vektoru `{"by": "a"|"b", "level": L}` = `aiAction`.

`legalActions` (kvůli soaku a AI) je pevný seznam kandidátů v tomto pořadí: na jamku se silou
`p0 + aiCupOffsets[i]` (`p0` = síla dokutálení, viz AI); vedle jamky `(cx ∓ aiSides[j], cy)` s prvními dvěma přídavky;
16 směrů kompasu (bod míření míček + `aimR` · směr) se silami `aiPowers`. Síla se ořízne do 1–100, duplicity
a míření do středu míčku vypadnou. Člověk smí i jakýkoli jiný legální úder.

## Průběh

- `init`: jamka 1, oba míčky na odpališti, začíná A (`rng` = `Prng(seed)`).
- Úder sedadla S: rychlost jako GTT (normované míření z míčku S, rozptyl `ex`, pak `ey` z `rng` se
  `s = scatterS`, `sp = trunc(power × maxSpeed / 100)`), simulace `simulatePutt` jen s míčkem S a s configem GTT,
  ve kterém je `cupR` = `cupRS` (v3; `rules.dart` se nemění, adaptér mu dá jiný config). **Míčky se
  navzájem nesrazí** (druhý míček je pro fyziku průhledný): úder je tak bit po bitu úder GTT a dítě nemůže soupeři
  míček odpálit.
- Pak `settle` GTT pro míček S: `strokes += 1`; šplouchnutí `strokes += 1` a zpět na polohu před úderem; v jamce
  `done`, `scores += strokes`; jinak při `strokes ≥ maxStrokes` zvednutí: `done`, `scores += maxStrokes + 1`.
- Tah: když druhý míček není `done`, hraje druhý; jinak hraje S dál.
- Když jsou oba míčky `done`: po jamce 6 konec (`hole = 7`, `strokes = 0`, polohy zůstanou); jinak další jamka, oba
  míčky na odpaliště, `strokes = 0`, `done = false`. Lichou jamku začíná A, sudou B (střídavě).
- `timeout`: jen `over = true`.
- `players = 1`: míček B je od začátku každé jamky `done`, hraje jen A, jamky začíná A. Stav míčku A je pak přesně
  stav GTT (`hole, strokes, scores, x, y, over, rng`), přehrání `vectors/gtt/minigolf.json` to hlídá.

## Konec a výsledek

`{winner, score: {a, b}, stars, scores: {a, b}, par}`. `score` = součet ran na jamkách, které dohráli **oba** (po
`timeout` se nedohraná jamka nepočítá). Méně ran vyhrává, shoda `draw`. `par` = součet parů jamek, které dohrál A.
`stars` pro A jako GTT: jen celé kolo, `score − par ≤ starOver[0]` → 3★, `≤ [1]` → 2★, `≤ [2]` → 1★. Při `players = 1`
vyhrává A s aspoň 1★, jinak B (GTT).

## AI

Úroveň L: z kandidátů (`legalActions`) vezme prvních `aiBudget[L−1]`, každého nasimuluje **bez rozptylu**, cena:
jamka 0, voda nejhorší, jinak `((x − cx) div 100)² + ((y − cy) div 100)² + 1`. Seřadí podle ceny (shoda: pořadí
kandidátů) a vlastním proudem `ai` vylosuje jeden z `aiPick[L−1]` nejlepších (`ai.nextInt(k)`, i při `k = 1`).
Síla dokutálení: `v = isqrt(2 · dec · d)` pro vzdálenost `d` míčku od jamky, `p0 = ⌈v · 100 / maxSpeed⌉`. Rozpočet je
v počtu simulací (`aiBudget`). Rozptyl úderu průvodce dává `scatterB` (u A `scatterA`) podle úrovně.

## Události

Po úderu S v tomto pořadí:

1. podle `last`: `scored` (S, `pieces: [rány na jamce]`, `detail: ace` při jedné ráně), `missed` (S, `detail:
   water|cap`), jinak `moved` (S, `cells: [x, y]` míčku);
2. při konci `won` (vítěz) / `draw`; jinak když se změnil `turn`, `turnPassed` (nové sedadlo na tahu).

`timeout` dá jen `won` / `draw`.

## Naproti

- Dráha je **směrová** (odpaliště u jedné hrany, jamka u druhé), proto se podle 4.2 a 5.3 celá otočí k hráči na tahu
  (`rotate_court_ms`): odpaliště je vždy u toho, kdo hraje. Souměrná dráha by jednomu z hráčů dala jamku pod ruku.
  V `solo` a `loutky` se neotáčí (dráha stojí k člověku).
- Stůl se nakloní k hráči na tahu až po zastavení míčku (4.8, TF); během úderu je rovně a nebere dotyk.
- Dotyk `TurnTouch`: prst položený do `grab_dp` od vlastního míčku a tažený dozadu; směr úderu je opačný, délka tahu
  dává sílu (`dragPower`). Kreslí se čára tahu a šipka úderu.
- Míček má kroužek v barvě týmu hráče. Rány na jamce, jamka a par jsou v obou zástěrách (`minigolfHole`), skóre
  zástěry = rány na dohraných jamkách. Šplouchnutí / jamka / zvednutí ohlásí obě zástěry (`minigolfWater`,
  `minigolfHoled`, `minigolfPicked`).

## Sloty

Míček a vlajka ze slotu `props` (9.2), tráva a překážky z materiálu světa; bez nich kreslí kód (L0) barvami
`color.minigolf.*`.

## Průvodce

Bobr. Nápověda: `aiAction` na úrovni `ai.hint_level`, ukáže šipku úderu; důvod `score` (úder bez rozptylu skončí
v jamce), `risk` (ve vodě), jinak `generic`.

- **Tutoriál** (`content/games/minigolf/tutorial.yaml`, `MinigolfTutorial`): bez rozptylu (`minigolfTutorialConfig`),
  takže ukázky dopadnou, jak Bobr řekne. 1. Bobr odpálí na jamce 1 do jamky; 2. dítě odpálí (platí jakýkoli legální
  úder A); 3. Bobr na jamce 6 šplouchne do vody (rána navíc, míček zpět); 4. dítě dopálí míček kousek před jamkou.
  Úder je spojitý: `legal` vrací kandidáty pravidel, jejichž `contains` přijme každý legální úder (`MinigolfTable.legal`).
- **Věty** (`comments.yaml`): `scored.ace`, `scored`, `missed.water`, `missed.cap`, `won`. Hra volá `shellEvents`
  po každém kroku (i po `timeout`).
- **Fér hra** (`handicap.sport`, hra je v katalogu `sport`): zvýhodněné sedadlo s rozdílem `e` má jamku
  `cup_r × target_scale[e]` (config `cupRA`/`cupRB`, kreslí se jamka sedadla na tahu) a šipku úderu prodlouženou
  tenkou čarou `× aim_scale[e]`. Rozptyl `scatterA`/`scatterB` se handicapem nemění.

## Změny

- 2: dvě sedadla, dva míčky, střídání úderů, AI z kandidátů, události. Úder GTT v1 beze změny.
- 3: `cupRA`, `cupRB` (Fér hra, 8.4); AI i nápověda simulují s jamkou svého sedadla; vektory `handicap-bigger-cup-*`.
