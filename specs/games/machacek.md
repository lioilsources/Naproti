# Macháček

**version: 2** · engine `dice` · tahy `turns` · vektory `vectors/machacek.json`

## Účel

Blafovací hra se dvěma kostkami pod kelímkem. Hráč pod kelímek kukne, ohlásí hod (smí lhát, ale musí ohlásit víc
než soupeř před ním) a soupeř buď věří a hází dál, nebo nevěří a kelímek se zvedne. Kdo prohraje odhalení, ztratí
život; kdo přijde o všech 5, prohrál. Partie 4–8 minut, věk 7+.

**Varianta pravidel (OVĚŘ ve dvou zdrojích, 5.4):** česká „Macháček" a německá *Mäxchen* / anglická *Mia* se
shodují v pořadí hodů (vyšší kostka první; 31 nejnižší … 65, pak dvojice 11 … 66, nejvýš 21 = Macháček), v tom, že
ohlášení musí být vyšší než předchozí, a že při nevěře prohraje lhář, jinak ten, kdo nevěřil. Liší se v tom, zda
věřící smí kelímek poslat dál bez hodu, a v trestu za Macháčka. Zvoleno pro děti: věřící **musí** hodit znovu;
ohlášený Macháček se nedá přebít, soupeř buď věří (ztratí 1 život bez zvednutí kelímku), nebo nevěří (pravdivý
Macháček stojí nevěřícího `machacek_loss` = 2 životy, lživý stojí lháře 1). Zdroje v této session nešly ověřit
na webu; Ol1n potvrdí.

## Config

`content/tuning.yaml` → `games.machacek`; ve vektoru `{lives, machacekLoss, starLives, aiErrorPct, aiBluffPct,
aiDoubtPermille, extraRollsA, extraRollsB}`. `extraRollsA|B` (default 0, nové ve v2): hody navíc pod kelímkem za
jedno držení kelímku (Fér hra, UI z `handicap.dice.extra_rolls[e]`). UI navíc čte `time_cap_s` a `reveal_ms`. Junior varianta není (5 životů stačí); telefon i tablet
stejně, nabídka se zvětší s plochou stolu.

## Stav

```
{ livesA, livesB, holder, phase, roll, claim, outcome, loser, turns, winner, rng[, rerolls] }
```

- Hod `roll` a ohlášení `claim` jsou kódy `10 × vyšší + nižší` (21, 31 … 66); `0` = žádný.
- **Pořadí** (index 0–20): `31 32 41 42 43 51 52 53 54 61 62 63 64 65`, pak `11 22 33 44 55 66`, nejvýš `21`.
- `holder`: kdo má kelímek. `phase`: `roll` (držitel musí hodit), `claim` (držitel ohlásí), `answer` (soupeř
  odpoví), `over`.
- `outcome`: jak skončilo poslední kolo, `""` dokud běží, jinak `true` (ohlášení platilo), `lie` (lež), `gave`
  (soupeř uvěřil Macháčkovi); `loser` je sedadlo, které ztratilo život, jinak `""`. Smaže je další hod.
- Start: oba `lives` životů, `holder = "a"`, `phase = "roll"`, ostatní prázdné. `winner`: `""`, pak `a|b|draw`.
- `rerolls` (v2): kolik hodů navíc držitel na tomto kelímku už použil. Ve stavu jen s hody navíc v configu
  (některé `extraRolls > 0`), jinak chybí a hry v1 vypadají stejně.
- **Skryté:** `roll` patří jen držiteli ve fázích `claim` a `answer`. `view(s, seat)` vynechá `rng` a `roll`
  nahradí `0`, ledaže `seat == holder` a fáze je `claim|answer`, nebo `outcome` je `true|lie` (kelímek se zvedl,
  hod vidí oba). Veřejný pohled (`null`) vidí `roll` jen po zvednutí.

## Akce

`{"by": s, "op": "roll"}`, `{"by": s, "op": "claim", "v": kód}`, `{"by": s, "op": "believe"}`,
`{"by": s, "op": "doubt"}`, `{"by": "timeout"}`. Ve vektoru `{"by": "a"|"b", "level": L}` = tah AI.

- `roll`: držitel ve fázi `roll`; ve fázi `claim` jen s hodem navíc (`rerolls < extraRolls` držitele, v2).
- `claim`: jen držitel ve fázi `claim`, kód s vyšším pořadím než `claim` (první ohlášení kola libovolné).
  Pořadí `legalActions`: podle pořadí vzestupně, pak případný `roll` (hod navíc).
- `believe`, `doubt`: jen soupeř držitele ve fázi `answer`, v tomto pořadí.

## Průběh

1. `roll`: `d1 = 1 + rng.nextInt(6)`, pak `d2 = 1 + rng.nextInt(6)` (jediné volání `rng` ve hře); `roll` =
   kód z `d1, d2`. Když `outcome` není prázdné, začíná nové kolo: `claim = 0`, `outcome = loser = ""`.
   `phase = claim`.
2. `claim v`: `claim = v`, `phase = answer`.
   **Hod navíc (v2):** `roll` ve fázi `claim` hodí znovu stejně jako bod 1 (`d1`, `d2` z `rng`), `claim` k přebití
   zůstává, `phase` zůstává `claim`, `rerolls += 1`. Kelímek, který přejde (bod 3), i nové kolo (bod 6) `rerolls`
   vynulují.
3. `believe`, když `claim ≠ 21`: kelímek přejde, `holder` = věřící, `roll = 0`, `phase = roll`. Věřící musí hodit
   a ohlásit víc než `claim`.
4. `believe`, když `claim = 21`: věřící ztratí 1 život, kelímek se nezvedá, `outcome = gave`.
5. `doubt`: kelímek se zvedne. Ohlášení platí, když pořadí `roll ≥` pořadí `claim` (hod stejný nebo lepší). Platí →
   nevěřící ztratí 1 (u `claim = 21` `machacekLoss`), `outcome = true`; neplatí → držitel ztratí 1, `outcome = lie`.
6. Po ztrátě života (body 4, 5): `loser` = kdo ztratil, životy nejméně 0. Má-li někdo 0, konec; jinak `holder =
   loser`, `phase = roll` (prohraný začíná nové kolo).

Každá akce zvýší `turns`. Hra je konečná: v kole jde nejvýš 21 ohlášení, každé kolo ubere život.

## Konec a výsledek

Konec, když někdo nemá život (vyhrává soupeř), nebo `timeout` (víc životů vyhrává, rovnost `draw`).
`{winner, score: {a: livesA, b: livesB}, stars, turns}`. `stars` pro sedadlo A: výhra s aspoň `starLives` životy 3,
jiná výhra 2, remíza 1, prohra 0.

## AI

AI čte jen `view(state, seat)`, takže nevidí cizí kostky. `p(k)` = počet ze 36 hodů s pořadím `≥ k` (exaktně: dvojice
1/36, ostatní 2/36), v promile `p × 1000 ~/ 36`. Úroveň L:

- `roll`: hodí.
- `claim` s hodem navíc (v2): když vlastní hod nepřebije `claim`, hodí znovu (bez volání `ai`).
- `claim`: `ai.nextInt(100) < aiErrorPct[L-1]` → náhodné legální ohlášení `ai.nextInt(n)`. Jinak když vlastní hod
  přebije `claim`: `ai.nextInt(100) < aiBluffPct[L-1]` a hod není 21 → lež o jeden stupeň výš než hod; jinak pravda
  (ohlásí svůj hod). Když hod nepřebije: lež o jeden stupeň výš než `claim` (nejvěrohodnější).
- `answer`: `ai.nextInt(100) < aiErrorPct[L-1]` → `ai.nextInt(2)` (věří / nevěří). Jinak nevěří, když
  `p(pořadí claim)` v promile `< aiDoubtPermille[L-1]`, jinak věří. Ohlášený Macháček (55 ‰) tak AI vždy prověří.

Nápověda: úroveň `ai.hint_level` s proudem `seatAiPrng(seed XOR turns, sedadlo)`, **jen ve fázi `answer`** (při
ohlášení by zvýrazněná hodnota prozradila soupeři kostky; hod je jediný tah). Důvody: `believe` → `safe`, `doubt`
→ `threat`, ostatní `generic`.

## Události

- `roll`: `rolled` (držitel; hod je skrytý, `detail` jen `again` u hodu navíc).
- `claim`: `moved` (držitel, `detail` = kód), `turnPassed` (soupeř).
- `believe` (ne 21): `turnPassed` (věřící, `detail: believe`).
- `believe` 21: `missed` (věřící, `detail: gave`), pak konec kola.
- `doubt`: `bluffCalled` (nevěřící, `detail: true|lie`), `missed` (kdo ztratil, `detail` = počet životů), pak konec
  kola.
- Konec kola: `won` (vítěz) po konci; jinak `nearWin` (soupeř ztrácejícího), když ztrácejícímu zbyl 1 život, a
  `turnPassed` (ztrácející, nový držitel).
- `timeout`: `won` (vítěz) nebo `draw`.

## Naproti

- Stůl se nenaklání (žádná deska) a neotáčí. Každý hráč má u své hrany polovinu stolu otočenou k sobě (v `naproti`
  horní o 180°, v `solo` a `loutky` jen zrcadlenou): životy (srdíčka) podél hrany a jeho ovládání. Uprostřed
  ohlášení jako dvojice kostek; po zvednutí vedle něj skutečný hod a fajfka (pravda) nebo křížek (lež).
- **Kelímek** (`PeekCup`, 2 kostky) stojí v zástěře držitele (`ApronData.hand`, `turned: false`); kreslí jen z
  `view(state, držitel)`. Druhá zástěra kelímek nemá. Když soupeř uvěří, kelímek přejde do jeho zástěry.
- **Hod:** ťuknutí na kelímek ve vlastní polovině stolu; kelímek se `dice.roll_ms` třese, pak lze kukat.
- **Nabídka ohlášení:** 21 dvojic kostek (bez čtení) v mřížce 7 × 3 v polovině držitele, pořadí zleva doprava a
  od středu stolu ke hraně; poslední řada jsou dvojice a Macháček. Aktivní jen vyšší než `claim`, nižší jsou
  zašedlé. Hrací plocha nabídky je stůl (ne zástěra): do zástěry se vedle kelímku a tlačítek 21 políček nevejde.
  Dotyk přes `SeatPointerRouter`.
- **Odpověď:** dvě velká tlačítka v polovině soupeře: fajfka (věřím), křížek (nevěřím).
- Po zvednutí stůl ukazuje výsledek `reveal_ms`, pak hraje dál.
- Skrytá informace: jen hod pod kelímkem, technika kukátko (4.4); nápověda při ohlášení vypnutá.

## Sloty

`dice.d6` ze světa (kap. 10); bez něj kreslí kostky kód (L0). Kelímek kreslí `PeekCup` (`color.peek`). Avatar v
zástěře: `king`. Barvy `color.machacek` (srdíčko, ztracené srdíčko, pravda, lež, políčko nabídky).

## Průvodce

Zajíc (kostky, `specs/guides.md`).

- **Tutoriál** (`content/games/machacek/tutorial.yaml`, `MachacekTutorial`): 5 kroků nad skutečnými pravidly; hráč
  je sedadlo A, Zajíc mluví v zástěře B. 1) ťukni na kelímek a hoď, 2) kukni a ohlas (pevný hod 42; smíš lhát),
  3) Zajíc ohlásí víc, než má (ukázka `claim 63` nad hodem 31), a hráč nevěří, 4) uvěř a kelímek je tvůj,
  5) 21 je Macháček. `setup` dává držitele, fázi, hod pod kelímkem, ohlášení a `seed` dalšího hodu. Během
  tutoriálu nehraje AI.
- **Komentáře** (`comments.yaml`): `bluffCalled.lie`, `bluffCalled.true`, `missed.gave`, `rolled.again`, `won`;
  UI po každém kroku pravidel volá `shellEvents`.
- Důvody nápovědy viz AI.
- **Fér hra** (8.4 dice, místo dřívějšího „o život víc“): zvýhodněný má pod každým svým kelímkem
  `handicap.dice.extra_rolls[e]` hodů navíc (config `extraRollsA|B` podle pravidlového sedadla, viz Průběh). Ve fázi
  ohlášení se mu u pravého rohu jeho poloviny stolu (vedle srdíček) ukáže malý kelímek; ťuknutí hodí znovu.
