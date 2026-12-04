# Rychlík

**version: 1** · engine `cards` · tahy `simultaneous` · vektory `vectors/rychlik.json`

## Účel

Oba hrají naráz: z otevřené řady karet přikládáš na jednu ze dvou hromádek uprostřed kartu o 1 vyšší nebo nižší.
Kdo se první zbaví všech karet, vyhrává. Partie 2–5 minut, věk 7+.

**Varianta pravidel (OVĚŘ ve dvou zdrojích, 5.4):** anglická *Speed* (Wikipedia „Speed (card game)") a *Spit* (pagat.com)
se shodují v jádru: dvě středové hromádky, přikládá se ±1 s přechodem K↔A, oba hrají současně, ruka se doplňuje
z vlastní dobírací hromádky, a když nikdo nemůže, oba naráz otočí kartu z bočních hromádek; když dojdou, středové
hromádky se zamíchají do nových bočních. Zvolena Speed s úpravami pro děti: karty jen s čísly 1–10 ve 4 barvách,
přechod 10↔1, otevřená řada 4 karet místo ruky (4.4 bod 3, nic skrytého) a otáčení při zaseknutí dělá stůl sám.

## Config

`content/tuning.yaml` → `games.rychlik`; ve vektoru `{ranks, colors, hand, row, wrap, maxStalls, nearWin, streak,
aiMissPct, aiSmartFrom, starMargin}`.

- Balíček `ranks × colors` karet (default 10 × 4 = 40). Hráč dostane `hand` karet (15), uprostřed 2, zbytek
  do dvou bočních hromádek (default 2 × 4). Musí platit `2 × hand + 2 ≤ ranks × colors`.
- `row` (4) míst v otevřené řadě; `wrap` (true) = 10 a 1 jsou sousedé.
- Junior: `ranks_junior` 6, `hand_junior` 8 (24 karet, boční 2 × 3). Telefon i tablet stejné; karta je na telefonu
  asi 60 dp široká (5 sloupců).
- Čas: `time_cap_s` (300), `stall_ms` (zaseknutí trvá, než stůl otočí), `ai_react_ms` (úrovně 1–5).

## Stav

```
{ rows: {a: [karta | -1], b: [...]}, stocks: {a: [karta], b: [...]}, piles: [[karta], [karta]],
  side: [[karta], [karta]], plays: {a, b}, run, runSeat, stalls, over, winner, rng }
```

- Karta je číslo `0 … ranks × colors − 1`: hodnota `id % ranks + 1`, barva `id ~/ ranks`.
- `rows[s][i]` je karta na místě `i` otevřené řady, `-1` = prázdné místo. Místa se neposouvají.
- `stocks[s]` je dobírací hromádka rubem nahoru, vrch = index 0. `piles[p]` středová hromádka zdola nahoru (vrch = poslední).
  Hromádka 0 leží vlevo z pohledu A, 1 vpravo. `side[p]` boční hromádka u středové `p`, rubem, vrch = poslední.
- `plays` počet vyložených karet, `run`/`runSeat` kolik karet v řadě vyložilo totéž sedadlo, `stalls` otočení
  od posledního vyložení.
- Skryté před oběma (rub): pořadí `stocks` a `side`. `view` je nahradí počty `stockCount`, `sideCount`; řady
  a vrchy hromádek jsou veřejné. Nic není skryté jen před jedním sedadlem.

## Akce

- `{"by": "a"|"b", "op": "play", "slot": i, "pile": p}` – kdykoli během hry, když na místě `i` leží karta, která
  sedí na vrch `piles[p]` (hodnoty se liší o 1, s `wrap` i 1 a `ranks`).
- `{"by": "a"|"b", "op": "wait"}` – nic se nestane (AI, která nic nenašla nebo „přehlédla"); vždy legální během hry.
- `{"by": "clock", "op": "flip"}` – jen když je stůl zaseklý (žádné sedadlo nemá legální `play`).
- `{"by": "timeout"}` – vypršel `time_cap_s`.
- Ve vektoru `{"by": "a"|"b", "level": L}` = akce AI.

**Souběh:** akce se uplatňují jedna po druhé v pořadí, v jakém dorazily (UI je zpracuje ve stejném snímku podle
pořadí událostí prstů). Když dva hráči míří na stejnou hromádku ve stejném okamžiku, platí první uplatněná akce;
druhá už nesedí na nový vrch, `apply` ji odmítne (`IllegalAction`) a UI vrátí kartu na její místo v řadě (zatřese
s ní). Stav se odmítnutou akcí nemění. Karta, která po prvním vyložení náhodou sedí i na nový vrch, se vyloží.

## Průběh

1. `init`: balíček `0 … n−1` se zamíchá `rng.shuffle` (jediné volání při rozdání). Z indexů po pořadí: `stocks.a`
   = `hand` karet, `stocks.b` = `hand` karet, `piles[0]` = 1, `piles[1]` = 1, zbytek střídavě do `side[0]`, `side[1]`
   (první do 0). Pak každé sedadlo přesune z vrchu `stocks` prvních `row` karet do `rows` na místa 0, 1, …
2. `play`: karta jde na vrch `piles[p]`; místo se hned doplní vrchem vlastní `stocks` (když je prázdná, zůstane `-1`).
   `plays[s]++`, `run` = `run + 1`, když `runSeat == s`, jinak 1, `runSeat = s`; `stalls = 0`. Když sedadlu nezbyla
   žádná karta (řada i `stocks` prázdné), konec: vyhrává.
3. `flip`: když jsou obě `side` prázdné, nejdřív se zamíchají: všechny karty pod vrchy (`piles[0]` bez vrchu zdola,
   pak `piles[1]` bez vrchu) se zamíchají `rng.shuffle` a rozdají střídavě do `side[0]`, `side[1]`; na středu zůstanou
   jen vrchy. Pak z každé neprázdné `side[p]` jde vrch na `piles[p]`. `stalls++`, `run = 0`, `runSeat = ""`.
   Když není co otočit ani zamíchat, nebo `stalls` dosáhne `maxStalls` (20), konec podle počtu karet.
4. `timeout`: konec podle počtu karet.

`rng` se volá jen v `init` a při zamíchání ve `flip`.

## Konec a výsledek

`{winner, score: {a, b}, stars, left: {a, b}}`: `left` = karty sedadla (řada + `stocks`). Vítěz je, kdo se zbavil všech
karet; po `timeout` nebo konci ve `flip` ten s méně kartami, stejně = `draw`. `score` = vyložené karty (`plays`).
`stars` pro A: prohra 0, remíza 1, výhra 2, výhra se soupeřem s aspoň `starMargin` (6) kartami 3.

## AI

Rozpočet: jeden průchod přes `legalActions` (nejvýš `row × 2` akcí), žádné hledání.

1. Bez legálního `play` → `wait`.
2. `ai.nextInt(100) < aiMissPct[L−1]` (30, 20, 12, 6, 2) → `wait` („přehlédla").
3. Úroveň `< aiSmartFrom` (3): náhodná legální akce `ai.nextInt(počet)`.
4. Jinak první akce s nejvyšším hodnocením: +2, když po ní jiná karta vlastní řady sedí na některý nový vrch
   (řetěz), +1, když po ní žádná karta soupeřovy řady nesedí na hromádku `p`. Bez dalšího volání `ai`.

Rychlost reakce je čas, ne pravidlo: UI zavolá `aiAction` až `ai_react_ms[L−1]` (2600, 1900, 1400, 1000, 700) po
poslední změně vrchů. Nápověda: úroveň `ai.hint_level` s proudem `seatAiPrng(seed XOR plays.a+plays.b, sedadlo)`;
když nápověda vrátí `wait`, zástěra řekne, že teď nic nesedí.

## Události

- `play`: `moved` (sedadlo, `pieces: [karta]`, `cells: [p]`); při `run ≥ streak` (4) `streak` s `detail` = `run`;
  když sedadlu zbývá `1 … nearWin` (3) karet, `nearWin`; po konci `won`.
- `flip`: `blocked` bez sedadla, `cells` = hromádky, na které se otáčelo, `detail` = `shuffle` po zamíchání, jinak `stall`;
  po konci `won` / `draw`.
- `timeout`: `won` / `draw`. `wait`: žádná.

## Naproti

- Stůl je rovně (simultánní hra, 4.8). Dole řada A a její dobírací hromádka, nahoře řada B otočená o 180° kolem
  středu stolu (`SeatTransform`), uprostřed v řadě: boční 0, hromádka 0, hromádka 1, boční 1.
- Karty jsou středově souměrné (4.2): číslo ve dvou protilehlých rozích, uprostřed tečky v souměrném rozložení,
  barva z `design/tokens.json` (`rychlik.suit1…4`). Neotáčejí se.
- Dotyk `HalfTouch`: prst patří sedadlu, v jehož polovině začal. Táhni kartu na hromádku, nebo ťukni na kartu:
  sedí-li na jedinou hromádku, vyloží se sama; sedí-li na obě, vybere se a další ťuk na hromádku ji vyloží; nesedí-li
  nikam, zatřese se. Hromádky leží přes středovou čáru, takže každý sahá na svou půlku hromádky.
- Zaseknutí: obě zástěry ukážou „Nikdo nemůže“ a po `stall_ms` stůl otočí boční karty sám.
- Skrytá informace žádná (4.4 bod 3, otevřená varianta). V zástěře počet zbývajících karet.

## Sloty

Karty s čísly kreslí kód (rámeček a rub z `card_kit`, barvy `rychlik.suit1…4`). Rub ze slotu `cards` (9.2), jinak z kódu.
Figurky nejsou; živé obrázky nemají číselné karty (7.5).

## Průvodce

Lišák (karty, `specs/guides.md`).

- **Tutoriál** (`content/games/rychlik/tutorial.yaml`, `RychlikTutorial`): 5 kroků nad skutečnými pravidly; hráč je
  sedadlo A, Lišák mluví v zástěře B. 1) ukázka: o jedna víc nebo míň, 2) přilož sám, 3) 10 a 1 jsou sousedé,
  4) zaseknutý stůl otočí boční karty (ukázka `flip`), 5) zase můžeš, kdo se první zbaví karet, vyhrává. Karty
  v `setup` jsou hodnoty 1–10 (barva podle místa). Během tutoriálu neběží AI, zaseknutí ani časový strop.
- **Komentáře** (`comments.yaml`): `streak`, `nearWin`, `blocked.shuffle`, `blocked`, `won`; UI po každém kroku
  pravidel volá `shellEvents`.
- Důvody nápovědy: `develop` (řetěz), `block` (soupeř pak na hromádku nemá), `generic`.
- **Fér hra** (8.4): simultánní karetní hra je druh `postreh` (`handicapKindOf`), ne `cards`. **Silnější** sedadlo
  vidí každou novou vrchní kartu o `handicap.postreh.delay_ms[e]` později: jeho vyložení do té doby od poslední
  změny vrchů UI podrží a uplatní až po prodlevě (sedí-li karta pak ještě, jinak zatřese); průvodce jako silnější
  reaguje o tutéž dobu později. Pravidla ani vektory se nemění (rozhoduje jen pořadí akcí, „Souběh“).
