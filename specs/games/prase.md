# Prase

**version: 3** · engine `dice` · tahy `turns` · vektory `vectors/prase.json` (v3), `vectors/gtt/prase.json` (v1 z GTT)

Pravidla jsou převzatá z GTT beze změny (`specs/games/prase.gtt.md`, `packages/tg_prase/lib/src/rules.dart`).
Verze 2 je kontrakt v2 (`specs/README.md`): sedadla, události, pohled, důvod nápovědy, AI pro obě sedadla.
Verze 3 přidává hody navíc pro Fér hru (`extraRollsA`, `extraRollsB`), celé v adaptéru `table_rules.dart`.

## Účel

Jedna kostka a nervy: házíš, dokud chceš, a pak si zisk tahu zapíšeš. Padne-li jednička, zisk tahu propadne a hraje
soupeř. Kdo první zapíše 100, vyhrál. Partie 3–6 minut, věk 6+.

## Config

`content/tuning.yaml` → `games.prase` (převzato z GTT, navíc `near_win`); ve vektoru
`{target, maxRounds, aiHoldAt, aiErrorPct, starMargins, nearWin, extraRollsA, extraRollsB}`.

| klíč | význam | default |
|---|---|---|
| `target` | kdo zapíše celkem aspoň tolik, vyhrál | 100 |
| `max_rounds` | nejvýš kol (kolo = tah A + tah B) | 15 |
| `ai_hold_at`, `ai_error_pct` | AI úrovně 1–5 jako v1 | |
| `star_margins` | náskok A pro 3★ a 2★ | [40, 15] |
| `time_cap_s` | časový strop (UI pošle `timeout`) | 300 |
| `near_win` | zápis, který poprvé dosáhne tohoto součtu, hlásí `nearWin` (nové ve v2) | 80 |
| `extraRollsA`, `extraRollsB` | jen ve vektoru / z handicapu: hody navíc za tah sedadla (nové ve v3) | 0 |

`nearWin` ve vektoru chybí u konfigurací z GTT: pak se `nearWin` nehlásí. Junior varianta není potřeba (hra je
jednoduchá už takhle); telefon i tablet stejně.

## Stav

```
{ a, b, turn, turnScore, die, bust, round, over, rng[, saved] }
```

Jako v1, jen se jmény sedadel: `a` = body `player`, `b` = body `ai`, `turn` `"a"`|`"b"`. Začíná `a`; kolo končí
tahem `b`. Nic není skryté; `view` vrací stav bez `rng`. S hody navíc (některé `extraRolls > 0`) má stav navíc
`saved`: kolik jedniček v tomto tahu už hod navíc vzal zpět. Bez nich `saved` chybí, hry v2 vypadají stejně.

## Akce

`{"by": "a"|"b", "op": "roll"}`, `{"by": "a"|"b", "op": "hold"}`, `{"by": "timeout"}`.
Smí jen sedadlo na tahu; `hold` jen při `turnScore > 0`. Ve vektoru `{"by": "a"|"b", "level": L}` = akce AI.

## Průběh

Pravidla v1 beze změny (`prase.gtt.md`): `a` ↔ `player`, `b` ↔ `ai`. Každý `roll` bere jedno číslo z `rng` stavu
(`nextInt(6) + 1`); `hold` ani `timeout` `rng` nevolají.

**Hod navíc (v3):** padne-li jednička a sedadlo na tahu má `saved < extraRolls` svého sedadla, jednička stojí jen
ten hod: `die = 1`, `bust = false`, `turnScore` i tah zůstávají, `rng` jako po hodu, `saved += 1`. Další jednička
nad počet ukončí tah jako v1. Předání tahu (`hold`, propadlý tah) `saved` vynuluje. AI o hodech navíc neví.

## Konec a výsledek

`{winner, score: {a, b}, stars}`; `score` = zapsané body. Konec zápisem aspoň `target`, po `max_rounds` kolech
(rozhoduje vyšší součet, shoda = `draw`) nebo `timeout`. `stars` (0–3) pro sedadlo A podle v1.

## AI

Úrovně 1–5 jako v1 (`ai_hold_at`, `ai_error_pct`, pravidla 1–5 v `prase.gtt.md`), rozpočet nula iterací.
V1 hraje jen za `ai`; adaptér pro sedadlo A zrcadlí stav (prohodí body a `turn`), zeptá se v1 a akci vrátí se
sedadlem A. Pravidlo 3 („poslední tah AI“) platí pro A v jeho tahu kola `max_rounds`, i když B ještě hraje.
Proud: B `seed XOR 0x5BD1E995` (shodný s GTT), A `seed XOR 0x9E3779B9`.
Nápověda: úroveň `ai.hint_level` s čerstvým proudem `seatAiPrng(seed XOR (round × 64 + počet hodů v partii), sedadlo)`.

## Události

1. `roll`: `rolled` – sedadlo, `pieces: [hozené číslo]`; `detail` = `low` při jedničce, `high` při šestce, `saved`
   při jedničce vzaté zpět hodem navíc (v3), jinak prázdné. Po propadlé jedničce `missed` – sedadlo,
   `pieces: [propadlý zisk tahu]`.
2. `hold`: `scored` – sedadlo, `pieces: [zapsaný zisk]`; když nová suma poprvé dosáhne `nearWin` a hra
   nekončí, `nearWin` – sedadlo.
3. Pak `won` / `draw`, když je konec; jinak `turnPassed` se sedadlem, které je nově na tahu (jen když se tah
   předal, tedy po jedničce nebo zápisu).
4. `timeout` dává jen `won` / `draw`.

## Naproti

- Uprostřed stolu tácek s jednou velkou d6. d6 má tečky a neotáčí se (4.2); výsledek je čitelný z obou stran.
  Hod dojede na stěnu, kterou určila pravidla (`dice.roll_ms`).
- U každé hrany dráha toho hráče: plná část v barvě týmu = zapsané body, světlejší pokračování = zisk tahu,
  zářez po 10 bodech, konec dráhy = `target`. Bez čísel; čísla jsou jen v zástěře („37 z 100“, „V tahu: +12“).
- Stůl se naklání k hráči na tahu (4.8); nic dalšího se neotáčí.
- Ovládání: v zástěře hráče na tahu tlačítka „Hodit“ (kostka) a „Zapsat“ (fajfka). Navíc ťuknutí na tácek = hod,
  ťuknutí na vlastní dráhu = zápis (dotyk přes `SeatPointerRouter`).
- Jednička: okraj tácku změní barvu (`board.takeable`) a zástěra toho, kdo přišel o zisk, ukáže `praseBust`, dokud soupeř nehodí.
- Skrytá informace žádná.

## Sloty

`dice.d6` ze světa (materiál podle světa, kap. 10); bez něj kreslí kostku kód (L0). Avatar v zástěře: `king`.

## Průvodce

Zajíc (kostky, `specs/guides.md`).

- **Tutoriál** (`content/games/prase/tutorial.yaml`, `PraseTutorial` nad adaptérem, převzatá pravidla beze změny):
  4 kroky; hráč je sedadlo A, Zajíc mluví v zástěře B. 1) hoď (seed 1 hodí 4), 2) zapiš zisk tahu, 3) ukázka:
  Zajícovi padne jednička a zisk propadne (seed 2), 4) zápisem dojeď na konec dráhy a vyhraj. `setup` dává body,
  zisk tahu, kostku na tácku a `seed` dalších hodů; animace dojede na stěnu z pravidel. Během tutoriálu nehraje AI.
- **Komentáře** (`comments.yaml`): `rolled.saved`, `rolled.low`, `scored`, `nearWin`, `won`; UI po každém kroku
  pravidel volá `shellEvents`.
- Důvody nápovědy: `risk` (hodit při zisku tahu: „Máš málo, ještě jednou hoď.“), `safe` (zapsat), `score` (zápis,
  který vyhrává), `generic` (první hod tahu). Text nápovědy je herní (`praseHint*`), důvod podle kontraktu.
- **Fér hra** (8.4 dice): zvýhodněné sedadlo má za tah `handicap.dice.extra_rolls[e]` hodů navíc: tolik jedniček za
  tah se mu neodečte (config `extraRollsA|B` podle pravidlového sedadla, viz Průběh). Zástěra pak ukáže
  `praseSaved`.
