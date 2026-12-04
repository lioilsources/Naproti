# Kostkový poker

**version: 3** · engine `dice` · tahy `turns` · vektory `vectors/kostky.json` (v3), `vectors/gtt/kostky.json` (v1 z GTT)

Pravidla jsou převzatá z GTT beze změny (`specs/games/kostky.gtt.md`, `packages/tg_kostky/lib/src/rules.dart`).
Verze 2 je kontrakt v2 (`specs/README.md`): sedadla, události, pohled, důvod nápovědy, AI pro obě sedadla.
Verze 3 přidává hody navíc pro Fér hru (`extraRollsA`, `extraRollsB`), celé v adaptéru `table_rules.dart`.

## Účel

Pět kostek a tabulka 13 kolonek. Na tahu až tři hody, pak zápis jedné kolonky; po 13 kolech vyhrává vyšší součet.
Partie 8–12 minut, věk 7+.

## Config

`content/tuning.yaml` → `games.kostky` (převzato z GTT); ve vektoru `{bonusAt, bonus, aiErrorPct, starMargins,
extraRollsA, extraRollsB}`. `extraRollsA|B` (default 0, nové ve v3): hody navíc za tah sedadla, nad tři hody
pravidel. UI je bere z `handicap.dice.extra_rolls[e]` (Průvodce).
Junior (jen horních 6 kolonek, 5.2) zatím není: přijde jako další verze.

## Stav

```
{ a, b, turn, round, dice, rolls, over, rng[, extra] }
```

Jako v1, jen se jmény sedadel: `a` = tabulka `player`, `b` = tabulka `ai`, `turn` `"a"`|`"b"`. Začíná `a`; kolo
končí zápisem `b`. Nic není skryté. S hody navíc (některé `extraRolls > 0`) má stav navíc `extra`: kolik hodů navíc
sedadlo na tahu v tomto tahu už použilo; `rolls` zůstává počet hodů pravidel (nejvýš 3). Bez nich `extra` chybí,
takže hry v2 vypadají stejně.

## Akce

`{"by": "a"|"b", "op": "roll", "keep": [indexy]}`, `{"by": "a"|"b", "op": "score", "cat": i}`, `{"by": "timeout"}`.
Ve vektoru `{"by": "a"|"b", "level": L}` = akce AI.

## Průběh

Pravidla v1 beze změny (`kostky.gtt.md`): `a` ↔ `player`, `b` ↔ `ai`. Hody berou čísla z `rng` stavu.

**Hod navíc (v3):** když má sedadlo na tahu `rolls = 3` a `extra < extraRolls` svého sedadla, smí ještě hodit
(stejné `keep` jako jindy, nejvýš 4 držené). Adaptér nechá v1 hodit, jako by šlo o třetí hod (`rolls` 2 → 3, totéž
volání `rng`), a zvýší `extra`. Zápis `extra` vynuluje. `legalActions` pak nabízí i hody (napřed hody, pak zápisy).
AI s hodem navíc se ptá v1, jako by měla ještě třetí hod (sama ho tedy může využít).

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

Zajíc (kostky, `specs/guides.md`).

- **Tutoriál** (`content/games/kostky/tutorial.yaml`, `KostkyTutorial` nad adaptérem, převzatá pravidla beze
  změny): 5 kroků; hráč je sedadlo A, Zajíc mluví v zástěře B. 1) ukázka: Zajíc hodí všemi pěti, 2) hoď sám,
  3) nech si šestky (pevné kostky `[6, 6, 2, 6, 3]`, očekává `keep: [0, 1, 3]`) a hoď znovu, 4) zapiš tři šestky
  do šestek, 5) pět stejných je poker. Pevné kostky v `setup`, další hody určí `seed`; animace hodu dojede na
  stěny z pravidel. Během tutoriálu nehraje AI.
- **Komentáře** (`comments.yaml`): `rolled.special`, `scored.zero`, `scored`, `won`; UI po každém kroku pravidel
  volá `shellEvents`.
- Důvody nápovědy: `score` (zápis s body), `generic` (hod, škrt).
- **Fér hra** (8.4 dice): zvýhodněné sedadlo má za tah `handicap.dice.extra_rolls[e]` hodů navíc (config
  `extraRollsA|B` podle pravidlového sedadla, viz Průběh). Tlačítko hodu ukazuje zbývající hody včetně navíc.
