# Čára

**version: 2** · engine `flick` · tahy `turns` (TF) · vektory `vectors/cara.json` · kontrakt `specs/README.md` ·
převzato z GTT (`specs/games/cara.gtt.md` v1, `vectors/gtt/cara.json`)

## Účel

Přes střed stolu vede čára, každý hází minci od své hrany. Kdo dohodí blíž k čáře a nepřehodí ji, bere kolo;
mince přesně na čáře je „čára!“ a bere víc. 7 kol, partie 2–3 minuty, věk 5+.

## Config

`content/tuning.yaml` → `games.cara`; ve vektoru
`{rounds, linePoints, roundPoints, scatterA, scatterB, aiAim, aimMin, aimMax, starMargins}`.

| klíč | význam | default |
|---|---|---|
| `rounds` | kol (hází A, pak B) | 7 |
| `line_points` | body za minci přesně na čáře | 3 |
| `round_points` | body za bližší minci | 1 |
| `scatter` | rozptyl člověka v sólu podle úrovně 1–5 (mm) | [20, 28, 36, 44, 52] |
| `ai_scatter` | rozptyl průvodce v sólu podle úrovně (mm) | [90, 70, 55, 40, 28] |
| `seat_scatter` | rozptyl obou lidí v `naproti` a `loutky` (mm) | 28 |
| `ai_aim` | kolik mm před čáru míří AI, úroveň 1–5 | [90, 70, 55, 40, 28] |
| `aim_min`, `aim_max` | rozsah míření (mm od čáry) | −240, 60 |
| `star_margins` | náskok pro 3★, 2★, 1★ | [5, 3, 1] |
| `half_mm`, `width_mm`, `coin_mm` | hřiště a mince (jen UI) | 250, 300, 26 |
| `throw_ms`, `rest_ms`, `min_drag_dp` | dojezd mince, klid před přehoupnutím, nejkratší tah (UI) | 900, 500, 14 |
| `time_cap_s` | časový strop | 240 |

`scatterA`, `scatterB` jsou rozptyly sedadel v mm; UI je dosadí podle režimu (sólo: člověk `scatter`, průvodce
`ai_scatter` podle úrovně; jinak oba `seat_scatter`). Tady se později zapojí handicap (8.4). Telefon i tablet
stejně, hřiště se roztáhne. Junior varianta není potřeba; mladším pomůže větší `seat_scatter` soupeři.

## Stav

```
{ round, turn: "a" | "b", a, b, coinA: {y, burnt}, coinB: {y, burnt}, over, rng }
```

`a`, `b` jsou body; `coinX` poslední mince sedadla (`y` mm od čáry z pohledu házejícího, záporné před čárou,
`burnt = y > 0`). Nic skrytého; `view` vynechá jen `rng`.

## Akce

`{by: "a" | "b", y}` – míření v mm od čáry z pohledu házejícího, `aimMin ≤ y ≤ aimMax`, jen sedadlo na tahu;
`{by: "timeout"}`. `legalActions` vrací každý celý milimetr rozsahu.

## Průběh

Adaptér nad GTT pravidly (`player` = A, `ai` = B): vnitřní config má `scatter = [scatterA]`,
`aiScatter = [scatterB]` a akce jdou s úrovní 1. Tedy beze změny GTT:

- dopad `y' = y + nextInt(2s + 1) − s` z `rng`, `s` podle sedadla; `burnt = y' > 0`;
- hod A uloží `coinA`, tah má B; hod B uloží `coinB` a vyhodnotí kolo: mince s `y' = 0` dá `linePoints`
  (obě mohou) a bod za bližší se pak nedává; jinak bližší nepřehozená mince (větší `y'`) dá `roundPoints`, obě
  přehozené nebo shoda = nikdo; `round += 1`, tah má A; po kole `rounds` `over`.
- `timeout`: `over`.

Rozlosování: začíná-li horní hráč, sedí na sedadle A pravidel a hřiště se kreslí otočené (`flip`).

## Konec a výsledek

`{winner, score: {a, b}, stars}`; hvězdy pro A podle náskoku a `starMargins` (jako GTT `DuelResult`), v sólu.

## AI

`aiAction(seat, level)` = `{by: seat, y: −aiAim[level − 1]}` (oříznuto do rozsahu); stav ani proud AI nečte,
slouží proto oběma sedadlům. Rozpočet 1 iterace.

## Události

Pořadí v tahu: `moved` (`seat`, `pieces: [y']`, `detail: line` pro minci na čáře), `missed` při přehozené minci;
na konci kola `scored` za každé sedadlo, které získalo body (`pieces: [body]`, `detail: line` za čáru); pak
`won` / `draw` při konci, jinak `turnPassed` (`seat` = kdo je na tahu). `timeout` dá jen `won` / `draw`.

## Naproti

Hřiště je souměrné kolem čáry, neotáčí se; každý hází od své hrany (pás v barvě týmu). Mince jsou žetony třídy C
a leží na desce, proto se promítají s ní. Deska se nakloní k házejícímu až poté, co mince dojela a `rest_ms`
ležela (5.3); během dojezdu stůl dotyk nebere. Náklon fyziku ani dopad neovlivní. Skóre a kolo jsou v zástěrách.

Míření: prst položený ve vlastní polovině a tažený k čáře; kroužek a čárkovaná čára ukazují cíl (rozptyl
neukazuje). Puštění po tahu aspoň `min_drag_dp` hodí; ťuknutí ani dotyk za čarou nehází. Boční poloha mince je
jen pohled.

## Sloty

`coin` (žeton týmu A a B, L0 kód), `field` (materiál hřiště), `line` (čára). Zvuky `flip` (hod), `place` (dopad).

## Průvodce

Bobr (fyzikální). Tutoriál (M5): 1) ukáže hod k čáře, 2) „zkus to“ (`expect` hod), 3) přehozená mince se
nepočítá, 4) mince na čáře = 3 body. Nápověda ukáže cíl `aiAction` úrovně `ai.hint_level`; důvod `safe`, když
`y + rozptyl ≤ 0` (nepřehodí), jinak `risk`. Handicap `flick`: menší rozptyl slabšímu přes `scatterA/B`.
