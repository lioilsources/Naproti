# Trefa

**version: 2** · engine `dice` · tahy `turns` · vektory `vectors/trefa.json`

## Účel

Vlastní hra, která předvádí všechny kostky d4–d20. Na stole svítí cílové číslo; každý si vybere 1–3 různé kostky,
hodí a kdo je součtem blíž k cíli, bere bod, přesný zásah dává 2 body. Kdo má první 5 bodů, vyhrává. Věk 6+, partie
3–5 minut; učí odhad (malé kostky na malý cíl, velké na velký) a sčítání.

**Varianta pravidel:** vlastní hra, nemá vzor k ověření (5.4). Výchozí návrh z plánu (5.2 #29, otázka 10) je
zachovaný; specifikace doplňuje, kdo hází první, shodu a konec. Čísla schvaluje Ol1n.

## Config

`content/tuning.yaml` → `games.trefa`; ve vektoru `{goal, maxDice, targetMin, targetMax, pool, maxRounds,
aiErrorPct, aiAwareLevel, extraRolls}`.

- `extraRolls` `[a, b]` (v2, default `[0, 0]`): hody navíc pro Fér hru, viz „Průvodce“. UI je plní z handicapu.

- `goal` 5: body k výhře. `maxDice` 3: nejvýš tolik kostek na hod (aspoň 1).
- `targetMin` 2, `targetMax` 30: rozsah cíle. 2 jde trefit jednou d4, 30 třemi kostkami (d20 + d12 + d10 dá až 42).
- `pool` `[4, 6, 8, 10, 12, 20]`: kostky v nabídce, vzestupně, každá jednou.
- `maxRounds` 20: strop kol (partie je jinak konečná jen pravděpodobnostně).
- `aiErrorPct` po úrovních 1–5 `[100, 45, 20, 8, 0]`, `aiAwareLevel` 3 (viz AI).
- Jen v ladění, pravidla je neznají: `round_pause_ms` (oba hody zůstanou na stole), `aspect` stolu.
- Junior varianta: `goal` 3. Telefon i tablet stejné, jen větší.

## Stav

```
{ target, round, turn, dice: [[…], […]], faces: [[…], […]], score: [a, b],
  last: {target, dice, faces, points}, over, winner, rng }
```

- `target`: cíl tohoto kola. `round`: číslo kola od 0. `turn`: kdo teď hází.
- `dice[s]`: strany kostek, které sedadlo `s` hodilo v tomto kole (vzestupně), `[]` dokud nehodilo; `faces[s]` padlé
  stěny ve stejném pořadí.
- `last`: dohrané předchozí kolo (UI ho ukáže, než položí nový cíl); před prvním koncem kola `target 0`, prázdné
  seznamy a `points [0, 0]`.
- `winner`: `""` za hry, pak `"a"`, `"b"` nebo `"draw"`. Nic není skryté; `view` vrací stav bez `rng` a přidá
  `goal`, `pool` a `maxDice`.

## Akce

`{"by": "a"|"b", "dice": [d, …]}`: hod vybranými kostkami. Ve vektoru `{"by": "a"|"b", "level": L}` = tah AI.

- Smí jen sedadlo na tahu. `dice` má 1 až `maxDice` stran z `pool`, **ostře vzestupně** (tedy každá kostka nejvýš
  jednou: pravidlo různých kostek). Jinak `IllegalAction`.
- Pořadí `legalActions`: podle počtu kostek, pak lexikograficky (`[4]`, `[6]`, …, `[20]`, `[4, 6]`, …, `[12, 20]`,
  `[4, 6, 8]`, …). Při plné nabídce a `maxDice` 3 je to 6 + 15 + 20 = 41 akcí.

## Průběh

Start: `r = Prng(seed)`, dvakrát `r.nextU32()` naprázdno (malé seedy dávají malá první čísla), `target = targetMin +
r.nextInt(targetMax − targetMin + 1)`, `rng = r.state`, `round 0`, `turn "a"`, skóre 0 : 0.

Kolo: **hází se střídavě, oba na stejný cíl.** Začíná hráč kola (sudé kolo A, liché B), druhý hází se znalostí
prvního součtu. Druhý hod je výhoda, proto se začínající střídá.

Hod (`r = Prng(rng)`): pro každou kostku v pořadí akce `stěna = 1 + r.nextInt(strana)`. Pak (v2) ještě
`extraRolls[sedadlo]`krát totéž (všechny kostky znovu, týž `r`); platí hod nejblíž cíli, při shodě dřívější. `rng =
r.state`. Když
hodilo první sedadlo kola, tah přejde na druhé. Když druhé, kolo se vyhodnotí (`v` = |součet − cíl|):

1. `v = 0` → 2 body (oba přesně = oba po 2 bodech).
2. Jinak menší `v` → 1 bod. Stejné `v` (a nikdo přesně) → nikdo nic.
3. `last` = toto kolo; `dice` a `faces` se vyprázdní, `round += 1`.
4. Konec (níže)? Jinak nový cíl `targetMin + r.nextInt(rozsah)` (týž `r`, po hodu) a `turn` = hráč nového kola.

## Konec a výsledek

Kontroluje se jen po vyhodnocení kola:

- Aspoň jeden má ≥ `goal`: vyhrává ten s víc body. Oba stejně (≥ `goal`) → hraje se dál, další kolo rozhodne.
- `round == maxRounds`: víc bodů vyhrává, stejně = `draw`.

`{winner, score: {a, b}, stars, rounds}`: `score` = body. `stars` pro sedadlo A: výhra 3, remíza 2, prohra 1
(hodně náhody, nikdo neodchází s prázdnou).

## AI

Volí kombinaci kostek přesným výpočtem rozdělení součtu (konvoluce, nejvýš 20 × 12 × 10 = 2400 výsledků).
Úroveň `L`: nejdřív `ai.nextInt(100) < aiErrorPct[L-1]` → náhodná legální akce `ai.nextInt(n)` (`n` = počet legálních akcí); úroveň 1 je tak
vždy náhodná. Jinak nejlepší akce podle hodnoty `Σ počet(s) · u(s) / N` (`N` = počet výsledků; porovnává se
křížovým násobením celých čísel, ne desetinně):

- Začíná-li kolo, nebo je `L < aiAwareLevel`: `u(s) = −|s − cíl|` (nejmenší očekávaná vzdálenost).
- Hází-li druhý a `L ≥ aiAwareLevel`: `u(s)` = moje body − soupeřovy body v tomto kole při znalosti prvního součtu.

Shoda → první v pořadí `legalActions`. Nápověda: úroveň `ai.hint_level` s proudem `seatAiPrng(seed XOR (round × 2
+ hozeno), sedadlo)`; vybere kostky za hráče. Důvod `score`, když součet kombinace může cíl trefit přesně
(`počet ≤ cíl ≤ součet stran`), jinak `generic`.

## Události

Pořadí v jednom hodu:

1. `rolled` – sedadlo, `pieces` = strany kostek, `cells` = padlé stěny, `detail` `high` (všechny na nejvyšší
   stěně), `low` (všechny na jedničce), jinak prázdný
2. `matched` – sedadlo, `detail: "exact"`, když součet = cíl

Po druhém hodu kola navíc:

3. `scored` – za každé sedadlo s body (A před B), `pieces: [body]`, `detail` `exact` nebo `closer`;
   `missed` bez sedadla s `detail: "tie"`, když nikdo nic
4. `nearWin` – sedadlo, které má teď `goal − 1` bodů a předtím mělo méně
5. `won` (sedadlo) nebo `draw` po konci; jinak `turnPassed` (hráč dalšího hodu)

Po prvním hodu kola za `matched` přijde `turnPassed`.

## Naproti

- Stůl obdélník (`aspect`) shora, naklání se k hráči na tahu (4.8). Uprostřed terč s cílovým číslem **dvakrát**:
  dolní kopie čelem k A, horní otočená k B (číslo je herní prvek, ne text). Cíl a součty jsou navíc v obou zástěrách.
- Každé fyzické sedadlo má u své hrany řadu šesti kostek d4–d20 (nabídka). Ťuknutí na kostku ji vybere nebo vrátí
  (nejvýš `maxDice`); vybrané svítí a stojí v tácku mezi řadou a terčem. Ťuknutí do tácku hodí. Vše přes
  `SeatPointerRouter` (`TurnTouch`). Zástěra je na šest kostek o velikosti 40+ dp úzká, proto nabídka leží na stole
  u hrany svého hráče.
- Kostky s číslem (d4, d8–d20) se natočí k házejícímu, d6 má tečky a neotáčí se (4.2, 10). Hodnota je z pravidel,
  animace jen dojede na stěnu (`dice.roll_ms`). Součet a výsledek kola velkou číslicí v obou zástěrách, každému jeho kopie.
- Po vyhodnocení zůstanou oba hody `round_pause_ms` na stole, pak se objeví nový cíl a stůl se přehoupne.
- Rozlosování (4.7) určí, kdo je sedadlo A; odveta prohodí. Skrytá informace žádná.

## Sloty

Kostky z balíčku světa (`dice`, kap. 10), jinak L0 z `dice_kit`. Terč, tácky a nabídka jsou kresba kódem
(barvy `design/tokens.json` → `color.trefa`, `color.dice`). Figurky na stole nejsou; avatary v zástěře.

## Průvodce

Zajíc (engine `dice`, `Guide.forGame`). V sólu hraje sedadlo B: po `ai.think_ms` vybere kostky a hodí. Nápověda
vybere kostky za hráče a řekne důvod (`score` / `generic`).

**Tutoriál** (`content/games/trefa/tutorial.yaml`, adaptér `TrefaTutorial`): 1. Zajíc ukáže hod `[4, 6]` na cíl 7,
2. cíl 25: hráč vybere kostky, které ho můžou trefit přesně (`reach`), 3. cíl 3: jednou kostkou (`reach`, `count: 1`),
4. ukázka vyhodnocení: A má 3 + 4, B hodí `[4, 6]` na cíl 10 (pevný `rng` 11 dá přesný zásah). Hod v tutoriálu je ťuknutí
do tácku jako ve hře; jiný výběr se vrátí do řady.

**Komentáře** (`comments.yaml`): `matched.exact`, `rolled.high`, `rolled.low`, `scored.closer`, `missed.tie`,
`nearWin`.

**Fér hra** (8.4, `dice`): zvýhodněné sedadlo hází každý svůj hod `1 + handicap.dice.extra_rolls[e]`krát a platí hod
nejblíž cíli (config `extraRolls`, „Průběh“). Hod navíc je tichý: na stole je jen platný hod, události se nemění.
Kolo má pro sedadlo jen jeden hod, takže „hod navíc za kolo“ je tady druhý pokus téže volby kostek.
