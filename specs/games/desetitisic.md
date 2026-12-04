# Desetitisíc

**version: 3** · engine `dice` · tahy `turns` · vektory `vectors/desetitisic.json` (v3), `vectors/gtt/desetitisic.json` (v1 z GTT)

Pravidla jsou převzatá z GTT beze změny (`specs/games/desetitisic.gtt.md`, `packages/tg_desetitisic/lib/src/rules.dart`).
Verze 2 je kontrakt v2 (`specs/README.md`): sedadla, události, pohled, důvod nápovědy, AI pro obě sedadla.
Verze 3 přidává v adaptéru (`table_rules.dart`) Fér hru: náhradní hody (`extraRolls`, viz „Průvodce“).

## Účel

Šest kostek d6. Hráč na tahu hází, odkládá bodující kostky a sám se rozhoduje, jestli házet dál, nebo body uložit;
hod bez bodující kostky smaže celý zisk tahu. Kdo první uloží 5000, vyhrál (nejvýš 10 kol). Partie 6–10 minut, věk 8+.

## Config

`content/tuning.yaml` → `games.desetitisic` (převzato z GTT); ve vektoru `{target, maxRounds, aiBankAt, aiErrorPct,
starMargins}` a od v3 volitelně `extraRolls: [a, b]` (default `[0, 0]`, čte jen adaptér; UI ho plní z Fér hry).

- **Junior** (5.2): hraje se do `target_junior` (2000) s prahy hvězd `star_margins_junior` ([600, 200]). Pravidla v1
  cíl berou z configu, takže junior je jen jiný config, verze ani pravidla se nemění. Widget `DesetitisicGame(junior: true)`.
- Jen pro UI: `bust_ms` (jak dlouho zůstane propadlý hod na stole), `dice.roll_ms`, `dice.tray_share`.
- Telefon i tablet stejně; kostky se vejdou do jedné řady.

## Stav

```
{ a, b, turn, phase, roll, dice, turnScore, round, lastBust, over, rng, spare }
```

Jako v1, jen se jmény sedadel: `a` = body `player`, `b` = body `ai`, `turn` `"a"`|`"b"`. Začíná `a`; kolo končí tahem
`b`. `spare: [a, b]` (v3) = náhradní hody, které sedadlu v jeho tahu zbývají; na začátku a při každém předání tahu
dostane sedadlo na tahu zpět `extraRolls[sedadlo]`. Nic není skryté; `view` vrací stav bez `rng` pro obě sedadla.

## Akce

`{"by": "a"|"b", "op": "roll"}`, `{"by": "a"|"b", "op": "keep", "dice": [indexy do roll, vzestupně]}`,
`{"by": "a"|"b", "op": "bank"}`, `{"by": "timeout"}`. Ve vektoru `{"by": "a"|"b", "level": L}` = akce AI.

## Průběh

Pravidla v1 beze změny (`desetitisic.gtt.md`): `a` ↔ `player`, `b` ↔ `ai`. Hod bere `dice` čísel `nextInt(6) + 1`
z `rng` stavu. Ztráta nastaví `roll = []`; hozené hodnoty dopočítá `thrownBy(prev)` = `rollDice(prev.rng, prev.dice)`.

## Konec a výsledek

`{winner, score: {a, b}, stars}`; `score` = uložené body. `stars` (0–3) pro sedadlo A podle v1 (náskok proti
`starMargins`).

## AI

Úrovně 1–5 jako v1 (`ai_bank_at`, `ai_error_pct`; rozpočet: jeden průchod přes nejvýš 63 výběrů). AI v1 rozhoduje za
stranu na tahu (`by = turn`, vlastní uložené body), takže adaptér ji volá pro obě sedadla beze zrcadlení.
Proud: B `seed XOR 0x5BD1E995` (shodný s GTT), A `seed XOR 0x9E3779B9`; čte se jen ve fázi `keep`.
Nápověda (jen ve fázi `keep`): úroveň `ai.hint_level` (5) s čerstvým proudem
`seatAiPrng(seed XOR (round × 64 + turnScore / 50), sedadlo)`; ukáže kostky, které odložit.

## Události

1. Hod bez ztráty: `rolled` – sedadlo, `pieces` = hozené hodnoty, `cells` = `[0 … n−1]`; `detail` = `special`,
   když nejlepší výběr hodu má aspoň 1000 (např. tři jedničky nebo postupka), jinak prázdné.
2. Ztráta: `rolled` s hozenými hodnotami a `detail: low`, pak `missed` – sedadlo, `pieces: [propadlý turnScore]`,
   pak `won` / `draw` při konci, jinak `turnPassed` (sedadlo, které je na tahu).
3. Odložení: `scored` – sedadlo, `cells` = odložené indexy, `pieces: [hodnota výběru]`; `detail` = `all`, když
   bodovaly všechny hozené kostky (hází se znovu šesti).
4. Uložení: `scored` – sedadlo, `pieces: [uložený zisk, nový součet]`, `detail: bank`; pak `won` / `draw` při konci,
   jinak `turnPassed`.
5. `timeout` dává jen `won` / `draw`.
6. Zachráněná ztráta (v3): `rolled` s hozenými hodnotami a `detail: low`, pak `blocked` – sedadlo,
   `pieces: [turnScore]`, `detail: again`. Tah nepřechází.

`explain`: `keep` → `score`, `bank` → `safe`, `roll` → `generic`.

## Naproti

- Stůl patří hráči na tahu: tácek s kostkami (u jeho hrany), řada odložených kostek a tabule se k němu otočí
  (`table.rotate_court_ms`, 4.2) a stůl se k němu nakloní (4.8). d6 má tečky, výsledek je čitelný z obou stran.
- Tabule: cíl a kolo, pak hráč na tahu a soupeř: barva týmu, pruh k cíli (uložené body, světlejší s rozehraným
  ziskem) a součet. Body obou stran jsou i v zástěrách.
- Řada odložených kostek ukazuje, co hráč v tahu odložil, a „V tahu N“ včetně vybraných kostek (zeleně, když výběr
  boduje, červeně, když ne).
- Ťuknutí na kostku v tácku ji vybere. V zástěře hráče na tahu jsou dvě tlačítka: **Hodit** a **Uložit**. Obě
  nejdřív odloží vybrané kostky (`keep`) a pak hodí zbytkem (`roll`), nebo uloží (`bank`); bez platného výběru jsou
  zhasnutá. Fáze `decide` tak člověk nevidí; AI ji hraje po krocích.
- Ztráta: kostky zůstanou `bust_ms` v tácku s červeným okrajem a zástěra napíše, že body propadly.
- Skrytá informace žádná.

## Sloty

`dice.d6` ze světa (materiál podle světa, kap. 10); bez něj kreslí kostky kód (L0). Avatar v zástěře: `king`.

## Průvodce

Zajíc (kostky). Důvody nápovědy: `score` (které kostky odložit), `safe` (uložit), `generic`.

**Tutoriál** (`content/games/desetitisic/tutorial.yaml`, adaptér `DesetitisicTutorial` nad `DesetitisicTable`):
1. Zajíc hodí šesti kostkami (pevný `rng` 24 dá 4 6 6 5 2 1), 2. hráč ťukne na jedničku a pětku a na tlačítko
(`keep` právě `[1, 5]`), 3. hráč uloží 150 bodů (`bank`), 4. ukázka ztráty (dvě kostky, `rng` 1 dá 4 2). Tlačítka
v tutoriálu dělají jen jeden krok pravidel (odložení bez hodu).

**Komentáře** (`comments.yaml`): `rolled.special`, `scored.all`, `scored.bank`, `missed`, `blocked.again`.

**Fér hra** (8.4, `dice`): zvýhodněné sedadlo má za tah `handicap.dice.extra_rolls[e]` náhradních hodů. Hod, který
by propadl, se zahodí: `rng` postoupí jako po hodu, `roll = []`, `lastBust = true`, `turnScore` i fáze zůstanou,
`spare` sedadla klesne o 1 a hraje dál totéž sedadlo (událost 6). Adaptér to rozhodne před voláním převzatých
pravidel (`rescues`), ta se nemění. UI plní `extraRolls` podle pravidlových sedadel (`handicapEdge(phys(sedadlo))`),
zástěra napíše „Nic nepropadlo, hoď znovu“ (`desetitisicAgain`) a odložené kostky zůstanou.
