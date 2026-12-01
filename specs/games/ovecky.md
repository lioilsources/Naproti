# Ovečky a vlk

**version: 1** · engine `board` · tahy `turns` · vektory `vectors/ovecky.json`

## Účel

Čtyři ovečky proti vlkovi na šachovnici. Ovečky chodí jen šikmo dopředu a snaží se vlka obklíčit; vlk chodí šikmo
všemi směry a chce proklouznout na druhou stranu. Partie 3–5 minut, věk 5+. Hraje se dvakrát s výměnou rolí.

**Varianta pravidel (OVĚŘ ve dvou zdrojích, 5.4):** česká „Vlk a ovce" a anglická *Fox and Hounds* (varianta
s jedním vlkem a čtyřmi ovcemi na tmavých polích 8×8) se shodují v pohybu, cíli vlka a v tom, že se nebere. Liší se,
kdo začíná; zvoleno: začínají ovečky (sedadlo A, rozlosování dělá UI). Vlk stojí na začátku na jednom ze čtyř
tmavých polí horní řady podle `rng`.

## Config

`content/tuning.yaml` → `games.ovecky`; ve vektoru `{aiDepth, aiErrorPct, aiNodes, fastPlies}`.
Deska 8×8 na telefonu 360 dp: pole 45 dp, po náklonu aspoň 36 dp (jako dáma). Junior varianta není potřeba.

## Stav

```
{ board, turn, plies, over, winner, rng }
```

- `board`: 64 znaků po řádcích shora (řádek 0 = strana B), `s` ovečka (sedadlo A), `w` vlk (sedadlo B), `.` prázdné.
  Hraje se jen na tmavých polích (`(řádek + sloupec)` liché).
- Start: ovečky na 56, 58, 60, 62 (dolní řada), vlk na `[1, 3, 5, 7][rng.nextInt(4)]`. `turn = "a"`.
- `winner`: `""` za hry, pak `"a"`, `"b"` nebo `"draw"`. Nic není skryté.

## Akce

`{"by": "a"|"b", "from": i, "to": j}` a `{"by": "timeout"}`. Ve vektoru `{"by": "a"|"b", "level": L}` = tah AI.

- Ovečka (A): o jedno pole šikmo nahoru (řádek − 1) na prázdné pole.
- Vlk (B): o jedno pole šikmo libovolným směrem na prázdné pole.
- Nebere se a nepřeskakuje. Pořadí `legalActions`: podle `from` vzestupně, pak `to` vzestupně.

## Průběh a konec

Po tahu `plies += 1`, tah přejde. Konec po tahu:

1. Vlk stojí v dolní řadě (řádek 7), nebo za všemi ovečkami (jeho řádek je větší než řádek každé ovečky; ovečky
   už couvnout nemohou) → vyhrává `b`.
2. Hráč na tahu nemá žádný tah: když je to vlk, vyhrávají ovečky (`a`); když ovečky, vyhrává vlk (`b`).
3. `timeout` → `draw`.

Partie je konečná: ovečky mají nejvýš 28 tahů (každá 7 řad), pak nemohou táhnout.

## Konec a výsledek

`{winner, score: {a, b}, stars, plies}`: `score` = 1 vítězi, 0 poraženému, remíza 0 : 0.
`stars` pro sedadlo A (ovečky): výhra do `fastPlies` půltahů 3, jinak výhra 2, remíza 1, prohra 0.

## AI

Minimax s ořezáváním alfa-beta a postupným prohlubováním do hloubky `aiDepth[L-1]` (1, 2, 4, 6, 8 půltahů);
rozpočet `aiNodes` uzlů (default 20 000) na tah. Platí nejlepší tah poslední hloubky, která se prohledala celá; další
hloubka začíná tímto tahem. Hodnocení z pohledu vlka:

- konec: výhra vlka `+1000 − plies`, výhra oveček `−1000 + plies`;
- jinak cesta vlka po prázdných polích (šikmé kroky, ovečky stojí) k únikovému poli (řádek 7 nebo za všemi ovečkami):
  `d` = délka nejkratší cesty, `r` = počet polí, kam vlk dojde. Základ `100 − 10 × d + r`, když cesta je, jinak
  `−150 + 2 × r`. K tomu `+ 3 × (počet tahů vlka) − 4 × (rozdíl řádků nejnižší a nejvyšší ovečky)`.

Hodnocení je souměrné (ovečky minimalizují), takže `aiAction` hraje za kterékoli sedadlo na tahu. Před hledáním
`ai.nextInt(100) < aiErrorPct[L-1]` → náhodný legální tah `ai.nextInt(n)`. Shodné hodnoty → první v pořadí
prohledávání (nejlepší tah předchozí hloubky, pak `legalActions`). Nápověda: úroveň `ai.hint_level` s čerstvým proudem `seatAiPrng(seed XOR plies, sedadlo)`.

## Události

1. `moved` – sedadlo, `pieces: [from]`, `cells: [from, to]`
2. `blocked` – po tahu oveček, když vlk má teď méně tahů než předtím, `cells` = zbylé cíle vlka
3. `nearWin` – vlkovi: má volnou cestu k únikovému poli dlouhou nejvýš 2; ovečkám: vlk má právě jeden tah
4. `won` (sedadlo) nebo `draw` po konci; jinak `turnPassed`

## Naproti

- Deska a pole bez textu, shora; naklání se k hráči na tahu (4.8). Ovečky stojí čelem k majiteli, vlk k němu.
- Rozlosování a odveta jako u dámy: odveta prohodí sedadla, takže kdo byl ovečky, je vlk (výměna rolí).
- Skrytá informace žádná.

## Sloty

Lovení: `pawn` týmu A (ovečky), lovec: `heavy` týmu B (vlk), 9.2. L0 je zástupná figurka.

## Průvodce

Sova. Tutoriál `content/games/ovecky/tutorial.yaml` (S8): pohyb ovečky, pohyb vlka, obklíčení. Důvody nápovědy:
`block` (ovečky ubraly vlkovi tah), `threat` (vlk má volnou cestu), `safe` (ovečka drží řadu), `generic`.
