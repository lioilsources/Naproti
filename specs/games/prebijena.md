# Přebíjená

**version: 1** · engine `cards` · tahy `simultaneous` · vektory `vectors/prebijena.json`

## Účel

Karetní „válka" pro dva: oba naráz otočí vrchní kartu své hromádky, vyšší číslo bere obě, stejná čísla = válka.
Vyhrává, kdo získá všechny karty, nebo kdo má po časovém stropu víc karet. Partie do 5 minut, věk 5+, čistá náhoda.

**Varianta pravidel (OVĚŘ ve dvou zdrojích, 5.4):** česká „Válka" (Přebíjená) a anglická *War* se shodují: balíček
se rozdá napůl, oba otočí vrchní kartu, vyšší bere obě pod svou hromádku, shoda = válka (každý položí karty rubem
a jednu lícem, rozhodne ta lícem). Liší se počet karet rubem (1 až 3) a co když hráči ve válce karty dojdou.
Zvoleno (otevřená otázka 4, default): **1 karta rubem + 1 lícem** (`warHidden`), kdo má málo karet, položí rubem
méně a poslední otočí lícem; kdo nemá ani jednu, prohrává. Pořadí sebraných karet pod hromádkou se zamíchá `rng`
(u stolu je hráč sbírá „jak padnou"), aby se partie nezacyklila. Varianta s trumfy (16) není ve v1.

## Config

`content/tuning.yaml` → `games.prebijena`; ve vektoru `{ranks, suits, warHidden}`.

- Balíček `ranks × suits` karet, hodnoty 1–`ranks` v každé barvě. Default 8 × 4 = 32 karet (velikost českého
  balíčku), každý 16. Junior `ranks_junior` 5 (20 karet). `ranks × suits` je sudé, aspoň 2.
- Čísla 1–8 místo 7–A: pětileté dítě porovná čísla a spočítá symboly, figury a eso by musel někdo vysvětlit.
- Telefon i tablet stejně; stůl má poměr `table_aspect`.

## Stav

```
{ ranks, suits, warHidden, piles: {a: [karta], b: [karta]}, table: {a: [[karta]], b: [[karta]]},
  last: {a: [[karta]], b: [[karta]], winner}, run: {a, b}, battles, flips, over, winner, byCap, rng }
```

- Karta je id `barva × ranks + (hodnota − 1)`; hodnota = `id mod ranks + 1`, barva = `id div ranks`.
- `piles[s]` je hromádka rubem nahoru, index 0 = vrchní karta.
- `table[s]` jsou otočení sedadla v rozehrané bitvě; každé otočení je pole karet, poslední je lícem, ostatní rubem
  (válka). Sedadlo smí otočit, když má v `table` nejvýš tolik otočení jako soupeř.
- `last` je poslední rozhodnutá bitva (pro UI: chvíli ukázat, pak odjet k vítězi); `winner` `""` dokud žádná.
- `run[s]` = bitvy vyhrané v řadě. `battles` = rozhodnuté bitvy, `flips` = všechna otočení.
- `winner`: `""` za hry, pak `"a"`, `"b"` nebo `"draw"`. `byCap` = konec časovým stropem.
- Skryté: pořadí hromádek a karty rubem. Neví je ani jeden hráč, `view` je vynechá oběma (`-1`, hromádka jen počtem).

## Akce

`{"by": "a"|"b", "op": "flip"}` otočí (smí, kdo ještě v tomto kole neotočil, pořadí obou je jedno).
`{"by": "timeout"}` ukončí partii po stropu. Ve vektoru `{"by": "a"|"b", "level": L}` = otočení AI.

## Průběh

1. `init`: `rng = Prng(seed)`, balíček `0 … ranks × suits − 1`, `rng.shuffle`, rozdá se střídavě: karta 0 sedadlu
   A, 1 sedadlu B, … (`piles[a]` = sudé pozice, `piles[b]` = liché).
2. Otočení: když sedadlo už v bitvě něco otočilo (válka), položí `min(warHidden, hromádka − 1)` karet rubem a jednu
   lícem; jinak jen jednu lícem. Karty se berou z vrchu hromádky.
3. Když mají oba stejně otočení, porovnají se poslední karty lícem:
   - **vyšší bere:** všechny karty bitvy (napřed vítězova otočení po řadě, pak poraženého) se zamíchají
     `rng.shuffle` a přidají na spodek vítězovy hromádky. `last` = bitva, `table` se vyprázdní, `battles++`,
     `run[vítěz]++`, `run[poražený] = 0`. Má-li poražený prázdnou hromádku, konec, vyhrál vítěz.
   - **shoda = válka:** bitva pokračuje, oba otočí znovu (bod 2). Má-li některé sedadlo prázdnou hromádku, konec:
     druhé sedadlo vyhrává a bere celou bitvu (bez míchání, napřed jeho otočení, pak soupeřova); `last`, `battles` a `run`
     jako u výhry.
     Prázdné obě = remíza, karty zůstanou na stole.
4. `timeout`: konec, `byCap = true`; karty = hromádka + vlastní karty na stole, víc karet vyhrává, stejně = remíza.

## Konec a výsledek

`{winner, score: {a, b}, stars, cards, byCap}`: `score` = karty sedadla (hromádka + vlastní na stole), `cards` =
velikost balíčku. `stars` pro A: prohra 0, remíza 1, výhra po stropu 2, výhra se všemi kartami 3.

## AI

Není co rozhodovat: `aiAction` vrátí otočení, úroveň ani proud AI nepoužije. V sólu průvodce čeká na dítě:
otočí `ai_flip_ms` poté, co v kole otočil hráč (tempo tak určuje dítě). Nápověda žádná (tlačítko průvodce se v zástěře nezobrazí), `explain` = `generic`.

## Události

Pořadí v jednom otočení:

1. `moved` – sedadlo, `pieces` = karta lícem, `detail` = `war`, když otočení bylo ve válce
2. po druhém otočení kola: shoda `matched` (bez sedadla) s `pieces` = obě karty lícem, `detail` = `war`;
   rozhodnutí `captured` – sedadlo vítěze, `pieces` = všechny karty bitvy, `detail` = `war`, když bitva měla válku
   (i shoda, po které někomu došly karty: ta se počítá jako rozhodnutí, ne `matched`);
   při `run ≥ 3` navíc `streak` s `detail` = `run`
3. `won` / `draw` po konci (i po `timeout`)

## Naproti

- Stůl leží rovně (simultánní hra, 4.8). Hromádka každého leží u jeho hrany, jeho karty bitvy před ní, válka se
  skládá doprava (z pohledu sedadla). Vedle hromádky stojí figurka sedadla.
- Hrací karty jsou středově souměrné (4.2): číslo v protilehlých rozích, uprostřed tolik symbolů barvy, kolik je
  hodnota, rozestavených souměrně. Neotáčejí se.
- Dotyk: prst patří polovině stolu, kde začal (`HalfTouch`); ťuknutí kamkoli do své poloviny otočí. Hromádka leží
  na stole, ne v zástěře, aby dotyk šel přes `SeatPointerRouter`.
- Rozhodnutá bitva zůstane vidět `reveal_ms`, pak karty odjedou k vítězi (`collect_ms`); mezitím se neotáčí,
  ťuknutí ukázání zkrátí. Vítězova figurka zahraje `captured` (7.3), poražená `sad`.
- Skóre (počet karet) v obou zástěrách. Skrytá informace žádná: rub skrývá před oběma.

## Sloty

Barvy (srdce, list, žalud, kule) a čísla kreslí kód; rub ze slotu `cards` (9.2), jinak z kódu (`TilePainter.back`).
Později může číslo doplnit živý obrázek světa (7.5); v1 ho nemá. Figurky sedadel: `king` týmu A a B.

## Průvodce

Lišák (karty). Důvody nápovědy: žádné (nápověda se nezobrazuje).

- **Tutoriál (8.1)** `content/games/prebijena/tutorial.yaml`, `PrebijenaTutorial`: pevné hromádky (`a, b`, vrchní
  karta první; id pro 8 hodnot, `ranks` jde změnit v kroku, i v junior hře). Hra je simultánní: hráč je sedadlo A,
  průvodce otočí svou kartu jako ukázku (`demo: {by: b}`) a čeká. Kroky: průvodce otočí, hráč otočí a vyšší bere;
  shoda = válka; válka jedna karta rubem a jedna lícem, vyšší bere všechno. Během tutoriálu není rozlosování, hodiny, AI ani komentáře; zástěra B ukazuje průvodce (`GuideSay`), špatný pokus nic nezmění, krok s `highlight: legal` rozsvítí tahy, které krok čeká.
- **Komentáře (8.3)** `comments.yaml`: `matched` (válka), `captured.war`, `captured`, `streak`.
- **Fér hra (8.4)**: druh `postreh` (`turns: S`), ale v Přebíjené se nic nehledá ani nerozhoduje, je to čistá náhoda;
  zpoždění by nic nezměnilo. Handicap proto nedělá nic navíc (ani nápovědy, hra je nemá). Výsledek se nemění.
