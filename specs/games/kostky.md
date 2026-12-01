# Kostkový poker

**version: 2** · engine `dice` · tahy `turns` · vektory `vectors/kostky.json` (v2), `vectors/gtt/kostky.json` (v1 z GTT)

Pravidla jsou převzatá z GTT beze změny (`specs/games/kostky.gtt.md`, `packages/tg_kostky/lib/src/rules.dart`).
Verze 2 je kontrakt v2 (`specs/README.md`): sedadla, události, pohled, důvod nápovědy, AI pro obě sedadla.

## Účel

Pět kostek a tabulka 13 kolonek. Na tahu až tři hody, pak zápis jedné kolonky; po 13 kolech vyhrává vyšší součet.
Partie 8–12 minut, věk 7+.

## Config

`content/tuning.yaml` → `games.kostky` (převzato z GTT); ve vektoru `{bonusAt, bonus, aiErrorPct, starMargins}`.
Junior (jen horních 6 kolonek, 5.2) zatím není: přijde jako verze 3.

## Stav

```
{ a, b, turn, round, dice, rolls, over, rng }
```

Jako v1, jen se jmény sedadel: `a` = tabulka `player`, `b` = tabulka `ai`, `turn` `"a"`|`"b"`. Začíná `a`; kolo
končí zápisem `b`. Nic není skryté.

## Akce

`{"by": "a"|"b", "op": "roll", "keep": [indexy]}`, `{"by": "a"|"b", "op": "score", "cat": i}`, `{"by": "timeout"}`.
Ve vektoru `{"by": "a"|"b", "level": L}` = akce AI.

## Průběh

Pravidla v1 beze změny (`kostky.gtt.md`): `a` ↔ `player`, `b` ↔ `ai`. Hody berou čísla z `rng` stavu.

## Konec a výsledek

`{winner, score: {a, b}, stars}`; `score` = celkový součet tabulky včetně bonusu. `stars` (0–3) pro sedadlo A podle v1.

## AI

Úrovně 1–5 jako v1. V1 hraje jen za `ai`; adaptér pro sedadlo A zrcadlí stav (prohodí tabulky a `turn`), zeptá se v1
a akci vrátí se sedadlem A. Proud: B `seed XOR 0x5BD1E995` (shodný s GTT), A `seed XOR 0x9E3779B9`.
Nápověda: úroveň `ai.hint_level` (5) s čerstvým proudem `seatAiPrng(seed XOR (round × 4 + rolls), sedadlo)`.

## Události

1. Hod: `rolled` – sedadlo, `pieces` = 5 hodnot po hodu, `cells` = indexy hozených kostek; `detail` = `special`,
   když padl poker (5 stejných) nebo velká postupka, jinak prázdné.
2. Zápis: `scored` – sedadlo, `cells: [kolonka]`, `pieces: [body]`, `detail` = `zero` při škrtu; po zápisu
   `won` / `draw`, když je konec, jinak `turnPassed`.
3. `timeout` dává jen `won` / `draw`.

## Naproti

- Stůl patří hráči na tahu: tácek s kostkami a tabulka se k němu otočí (`table.rotate_court_ms`, 4.2) a stůl se
  k němu nakloní (4.8). d6 má tečky, výsledek je čitelný z obou stran.
- Tabulka má dva sloupce: vlevo hráč na tahu, vpravo soupeř. Volné kolonky hráče na tahu ukazují náhled bodů.
- Ťuknutí na kostku přepne držení. Hod: tlačítko kostky v zástěře hráče na tahu (gesto tahem z zástěry přijde s
  `dice_kit` v2).
- Skrytá informace žádná.

## Sloty

`dice.d6` ze světa (materiál podle světa, kap. 10); bez něj kreslí kostky kód (L0). Avatar v zástěře: `king`.

## Průvodce

Zajíc (kostky). Důvody nápovědy: `score` (zápis s body), `generic` (hod, škrt). Handicap (M5): hod navíc za kolo.
