# Zajíc a psi

**version: 1** · engine `board` · tahy `turns` · vektory `vectors/zajic.json`

## Účel

Tři psi proti zajíci na malé desce s 11 body. Psi nesmí couvat a snaží se zajíce zahnat do kouta; zajíc chodí
všemi směry a chce proklouznout za psy. Partie 2–4 minuty, věk 5+. Hraje se dvakrát s výměnou rolí.

**Varianta pravidel (OVĚŘ ve dvou zdrojích, 5.4):** francouzská „vojenská hra" (*Hare and Hounds*, Lucas 1893;
rozbor v *Winning Ways*, Berlekamp–Conway–Guy) a česká „Zajíc a psi" se shodují v desce o 11 bodech, v tom, že psi
necouvají, a ve výhře psů zavřením zajíce. Liší se pravidlem proti zdržování a tím, kdo začíná; zvoleno:
začínají psi (sedadlo A, rozlosování dělá UI), zajíc vyhraje po 10 tazích psů do strany za sebou (`stallLimit`,
klasická hodnota). Zajíc začíná na bodu 0–3 podle `rng` (klasicky na protějším konci; tady pestřejší začátky).
Při dokonalé hře vyhrávají psi (ověřeno úplným prohledáním ze všech čtyř startů).

## Config

`content/tuning.yaml` → `games.zajic`; ve vektoru `{aiDepth, aiErrorPct, aiNodes, stallLimit, fastPlies}`.
Body na mřížce 5 × 5 přes celý stůl: na telefonu 360 dp je rozestup 72 dp, i po náklonu daleko nad 36 dp.
Junior varianta není potřeba: deska je malá, pravidla krátká; slabšímu pomáhají úrovně AI a nápovědy (8.4).
Časový strop `time_cap_s` (300 s) → remíza.

## Stav

```
{ board, turn, plies, stall, over, winner, rng }
```

- `board`: 11 znaků, bod 0–10, `p` pes (sedadlo A), `z` zajíc (sedadlo B), `.` prázdný.
- Deska (řádek 0 = strana B, řádek 4 = strana A; souměrná středově, bod p naproti 10 − p):

```
        0
    1   2   3
    4   5   6
    7   8   9
        10
```

- Spoje: řádky 1–2–3, 4–5–6, 7–8–9; sloupce 1–4–7, 2–5–8, 3–6–9; konce 0–1, 0–2, 0–3 a 10–7, 10–8, 10–9;
  úhlopříčky středem 5–1, 5–3, 5–7, 5–9. Řádek bodu: 0 → 0, 1–3 → 1, 4–6 → 2, 7–9 → 3, 10 → 4.
- Start: psi na 7, 9, 10 (konec u A), zajíc na `[0, 1, 2, 3][rng.nextInt(4)]`. `turn = "a"`, `stall = 0`.
- `stall`: kolik tahů psů do strany (ve stejném řádku) bylo za sebou; tah psa dopředu ho nuluje, tah zajíce nemění.
- `winner`: `""` za hry, pak `"a"`, `"b"` nebo `"draw"`. Nic není skryté.

## Akce

`{"by": "a"|"b", "from": i, "to": j}` a `{"by": "timeout"}`. Ve vektoru `{"by": "a"|"b", "level": L}` = tah AI.

- Pes (A): po spoji na sousední prázdný bod ve stejném nebo nižším řádku (dopředu nebo do strany), nikdy zpět.
- Zajíc (B): po spoji na kterýkoli sousední prázdný bod.
- Nebere se a nepřeskakuje. Pořadí `legalActions`: podle `from` vzestupně, pak podle pořadí spojů v tabulce výše
  (sousedé vzestupně).

## Průběh a konec

Po tahu `plies += 1`, upraví se `stall`, tah přejde. `rng` se po startu už nevolá. Konec po tahu, v tomto pořadí:

1. Zajíc stojí za všemi psy (jeho řádek je větší než řádek každého psa; psi se pro něj nevrátí) → vyhrává `b`.
2. `stall ≥ stallLimit` → vyhrává `b` (psi zdržují).
3. Hráč na tahu nemá žádný tah: když je to zajíc, vyhrávají psi (`a`); když psi, vyhrává zajíc (`b`).
4. `timeout` → `draw`.

Partie je konečná: každý tah psa sníží součet řádků psů, nebo zvýší `stall`, který se nuluje jen tahem dopředu.

## Konec a výsledek

`{winner, score: {a, b}, stars, plies}`: `score` = 1 vítězi, 0 poraženému, remíza 0 : 0.
`stars` pro sedadlo A (psi): výhra do `fastPlies` půltahů 3, jinak výhra 2, remíza 1, prohra 0.

## AI

Před hledáním `ai.nextInt(100) < aiErrorPct[L-1]` (40, 25, 15, 10, 0) → náhodný legální tah `ai.nextInt(n)`.
Hloubka `aiDepth[L-1]` (1, 2, 6, 0, 0); rozpočet `aiNodes` (40 000) na tah.

- **Hloubka 0 = přesně:** prohledá hru do konce s pamětí pozic (deska, kdo táhne, `stall`); každá nová pozice je
  jeden uzel. Hodnota z pohledu zajíce: konec `±1000`, o půltah dál o 1 blíž k nule. Vybere nejrychlejší výhru,
  nebo nejpomalejší prohru. Celá hra má pod 27 000 pozic, takže rozpočet stačí; když nestačí, platí hledání níže
  až do hloubky 40.
- **Hloubka d > 0:** minimax s alfa-beta a postupným prohlubováním do `d`; platí nejlepší tah poslední hloubky
  prohledané celé, další hloubka začíná tímto tahem. Hodnocení z pohledu zajíce: konec výhra zajíce
  `+1000 − plies`, psů `−1000 + plies`; jinak cesta zajíce po prázdných bodech (psi stojí) k bodu za všemi psy,
  `d` = délka nejkratší, `r` = počet dosažitelných bodů. Základ `100 − 10 × d + r`, když cesta je, jinak
  `−150 + 2 × r`; k tomu `+ 3 × (tahy zajíce) + 5 × stall − 4 × (rozdíl řádků nejzadnějšího a nejpřednějšího psa)`.

Shodné hodnoty → první v pořadí `legalActions` (u hloubky d > 0 nejdřív nejlepší tah předchozí hloubky).
Úroveň 4 a 5 hraje jako psi bez chyby (5) nebo skoro (4); zajíc proti nim prohraje, pokud psi nechybují.
Nápověda: úroveň `ai.hint_level` s čerstvým proudem `seatAiPrng(seed XOR plies, sedadlo)`.

## Události

1. `moved` – sedadlo, `pieces: [from]`, `cells: [from, to]`
2. `blocked` – po tahu psů, když zajíc má teď méně tahů než předtím, `cells` = zbylé cíle zajíce
3. `nearWin` – zajíci: má volnou cestu za psy dlouhou nejvýš 2; psům: zajíc má právě jeden tah
4. `won` (sedadlo) nebo `draw` po konci; jinak `turnPassed`

## Naproti

- Deska a body bez textu, shora; deska je středově souměrná, takže oba hráči vidí totéž. Naklání se k hráči
  na tahu (4.8). Psi stojí čelem k majiteli, zajíc k němu.
- Počítadlo zdržování: `stallLimit` teček podél obou dlouhých okrajů desky (dvakrát, otočené o 180°), plné
  = `stall`. Nic se nečte.
- Rozlosování a odveta jako u oveček: odveta prohodí sedadla, takže kdo byl psi, je zajíc (dvě partie s výměnou rolí);
  zástěra ukazuje vyhrané partie každého hráče v zápase.
- Skrytá informace žádná.

## Sloty

Psi: `pawn` týmu A; zajíc: `runner` týmu B (skokan; chybí-li, platí náhrada podle 9.2). Odchylka od tabulky 9.2
(„lovec `heavy` týmu B"): tady loví tři psi a jediný zajíc je lovený i rychlý, proto `runner`. L0 je zástupná figurka.

## Průvodce

Sova. Tutoriál `content/games/zajic/tutorial.yaml` (S11): pohyb psa (jen dopředu a do strany), pohyb zajíce,
zavření zajíce. Důvody nápovědy: `block` (psi ubrali zajíci tah), `safe` (zajíc nemá cestu za psy),
`threat` (zajíc má volnou cestu za psy), `generic`. Vrácení tahu jako u mlýna (`table.undo`).
