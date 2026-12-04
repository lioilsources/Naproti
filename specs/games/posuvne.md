# Posuvné puzzle

**version: 2** · engine `puzzle` · tahy `simultaneous` · vektory `vectors/posuvne.json` (+ `vectors/gtt/posuvne.json`)

## Účel

Závod ve skládání posuvného obrázku. Každý hráč má ve své polovině stolu vlastní kopii desky 3×3 se stejným
zamícháním (NAPROTI_PLAN 5.2: puzzle = vlastní kopie, stejný seed, otočená k majiteli). Kdo první srovná obrázek,
vyhrává. Partie 1–4 minuty, věk 7+.

**Převzetí z GTT:** pravidla v1 (`specs/games/posuvne.gtt.md`, `rules.dart`) jsou patnáctka 4×4 pro jednoho hráče.
Verze 2 je adaptér `table_rules.dart` se stejným zamícháním a stejnými posuny na desce n×n (`size`); závod hraje 3×3
(plán 5.3, hra 46). S `size = 4` a jedním hrajícím sedadlem A přehraje vektory GTT beze změny (test
`vectors_test.dart`). Pravidla posuvné hry jsou obecně známá (jeden zdroj stačí: GTT spec v1); variantu „závod dvou
kopií“ určuje plán.

## Config

`content/tuning.yaml` → `games.posuvne`; ve vektoru `{size, shuffle, aiErrorPct, aiBudget, nearDist}`.

| klíč (tuning) | ve vektoru | význam | default |
|---|---|---|---|
| `size` | `size` | strana desky | 3 |
| `race_shuffle` | `shuffle` | počet posunů zamíchání pro úroveň 1–5 | [8, 12, 18, 26, 40] |
| `naproti_level` | – | úroveň zamíchání ve hře dvou lidí (v sólu úroveň průvodce) | 2 |
| `ai_error_pct` | `aiErrorPct` | šance náhodného tahu AI pro úroveň 1–5 | [45, 30, 18, 8, 0] |
| `ai_budget` | `aiBudget` | uzly řešiče na jeden tah | 200000 |
| `near_dist` | `nearDist` | vzdálenost od složení pro `nearWin` | 3 |
| `ai_move_ms` | – | tempo průvodce na úroveň (UI) | [1800, 1400, 1100, 850, 650] |
| `time_cap_s` | – | časový strop (UI) | 300 |

Jen UI: `aspect`, `board_share`, `tile_gap`, `beat_ms`, `slide_dp`, `hint_ms`. `shuffle_moves` je klíč GTT (4×4).

## Stav

```
{ size, tiles: {a, b}, moves: {a, b}, par, winner, over, rng }
```

`tiles.x` pole n² čísel po řádcích shora (v souřadnicích desky majitele), 0 = prázdné; složeno = `[1 … n²−1, 0]`.
`par` = počet posunů zamíchání, `winner` = `"a"`, `"b"` nebo `""`, `rng` stav PRNG po zamíchání (dál se nepoužije).

## Akce

- `{"by": "a"|"b", "tile": t}` – dílek `t` sousedící s prázdným polem vlastní desky se do něj přesune.
  `legalActions(s, seat)`: dílky u prázdného pole vlastní desky vzestupně; po konci prázdné.
- `{"by": "timeout"}` – vypršel `time_cap_s` (měří UI).
- Ve vektoru `{"by": "a"|"b", "level": L}` = tah AI.

## Průběh

- `init`: zamíchání GTT na desce n×n: `rng = Prng(seed)`, ze složeného stavu `shuffle`krát posun prázdného pole na
  souseda (nahoru, dolů, vlevo, vpravo – v tomto pořadí, jen na desce) kromě pole, odkud právě přišlo,
  `sousedé[rng.nextInt(len)]`. Je-li výsledek složený, ještě jeden posun a `par += 1`. Obě sedadla dostanou
  tutéž desku.
- Tah sedadla mění jen jeho desku, `moves.x += 1`. Sedadla se nestřídají (`toMove` je vždy `null`).

## Konec a výsledek

Konec, když některé sedadlo složí desku (`winner` = to sedadlo), nebo `timeout` (bez vítěze).
`{winner, score: {a, b}, stars, moves: {a, b}, par}`: `winner` vítěz, po `timeout` `draw`.
Body vítěze jako GTT: `max(100, 1000 − 10 × max(0, moves − par))`, poražený 0.
Hvězdy pro A jako GTT: A složil první a `moves ≤ par` → 3, `≤ 2 × par` → 2, jinak 1; jinak 0.

## AI

Úroveň L: `ai.nextInt(100) < aiErrorPct[L−1]` → náhodný legální tah `legal[ai.nextInt(len)]`, jinak tah řešiče:
IDA* s manhattanskou vzdáleností, dílky zkoušené vzestupně (při shodě první), první tah nejkratšího řešení.
Překročí-li hledání `aiBudget` uzlů, hladový tah (nejmenší vzdálenost po tahu, při shodě první vzestupně).
Tempo dává UI: průvodce táhne každých `ai_move_ms[L−1]`. Nápověda ukáže tah řešiče (bez náhody); `explain` dává
`score` za tah, který složí desku, jinak `develop`.

## Události

1. Tah: `moved` (sedadlo, `pieces: [dílek]`, `cells: [odkud, kam]` v souřadnicích jeho desky).
2. `nearWin` (sedadlo), když manhattanská vzdálenost jeho desky klesla z více než `nearDist` na `1 … nearDist`.
3. Složení: `won` (sedadlo). `timeout`: `draw`.

## Naproti

- Stůl rovně (hra S), rozdělený napůl. Deska fyzického hráče A v dolní půlce, B v horní; v režimu `naproti` je
  deska B otočená o 180° (`SeatTransform`), takže obrázek má každý „nahoře“ od sebe. V `solo` a `loutky` se nic
  neotáčí.
- Dotyk `HalfTouch`: prst patří půlce, kde začal. Ťuk na dílek v řadě nebo sloupci s prázdným polem posune celou
  řadu (akce jednotlivě od prázdného pole, `slideLine`). Tah prstem delší než `slide_dp` posune totéž, jen když
  míří k prázdnému poli. Polovina průvodce nebere dotyk.
- Zástěra: skóre = počet tahů, na začátku „Slož obrázek dřív než soupeř!“, vítězi „Hotovo!“. Nápověda rozsvítí
  dílek řešiče na `hint_ms`.
- Nic skrytého; `view` = celý stav.

## Sloty

Obrázek kreslí kód (krajina s domkem, stromem a sluncem, barvy `design/tokens.json` → `posuvne`), dílky mají malé
číslo v rohu. Slot obrázku světa (`puzzle.picture`) přijde s balíčky světů (16); složená deska ukáže celý obrázek.

## Průvodce

Veverka (postřeh a puzzle). Nápovědy `hints_per_game` na sedadlo.

- **Tutoriál** (8.1, `content/games/posuvne/tutorial.yaml`, `PosuvneTutorial`): 4 kroky nad skutečnými pravidly,
  hodiny stojí: Veverka posune dílek k mezeře, hráč posune libovolný dílek u mezery, hráč posune poslední dílek
  a obrázek je složený, nakonec „kdo složí první, vyhrává“. V tutoriálu se bere jen ťuk na jeden dílek u mezery
  (ne celá řada). Hráč je sedadlo A dole, bez rozlosování; průvodce mluví v zástěře B.
- **Komentáře** (8.3, `content/games/posuvne/comments.yaml`): `nearWin`, `won`, `draw`; hra volá `shellEvents`
  po každé akci pravidel.
- **Fér hra** (8.4, `postreh`, jen UI): pravidla hodiny nemají, proto se verze nemění. Deska silnějšího
  (soupeře zvýhodněného) je od rozlosování ztlumená a nebere dotyk, dokud od začátku hry neuplyne
  `handicap.postreh.delay_ms[e]`; průvodce jako silnější do té doby netáhne. Zvýhodněný začíná hned.
