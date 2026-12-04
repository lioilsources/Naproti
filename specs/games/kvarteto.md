# Kvarteto

**version: 1** · engine `cards` · tahy `turns` · vektory `vectors/kvarteto.json`

## Účel

Sbíráš čtveřice: na tahu si řekneš soupeři o kartu z čtveřice, kterou už máš. Má-li ji, musí ji dát a ptáš se znovu;
nemá-li, lízneš si a tah přechází. Hotová čtveřice se sama vyloží, víc čtveřic vyhrává. Partie 4–8 minut, věk 6+.
O kartu se žádá ťuknutím na její obrázek, bez čtení.

**Varianta pravidel (OVĚŘ ve dvou zdrojích, 5.4):** české Kvarteto a anglické *Happy Families* (pagat.com) se shodují
v jádru: ptáš se na konkrétní kartu rodiny, ze které aspoň jednu držíš; úspěch = ptáš se znovu, neúspěch = tah přechází.
Pro více hráčů rozdávají celý balíček. Pro dva hráče přebíráme z *Go Fish* (pagat.com) rozdání 7 karet a líznutí
z balíčku po neúspěchu, jinak by oba po pár tazích znali celé ruce. Líznutá karta tah nevrací (i když je to ta, o kterou
ses ptal): jednodušší pravidlo pro malé. Hotové čtveřice se vykládají hned a samy. Zvoleno tak.

## Config

`content/tuning.yaml` → `games.kvarteto`; ve vektoru `{quartets, hand, aiErrorPct, aiMemory, star3Margin}`.

- `quartets` 8 (32 karet, default), junior `quartets_junior` 6 (24 karet). Rozsah 2–8.
- `hand` 7 karet každému, junior `hand_junior` 5; zbytek je balíček na líznutí. `2 × hand < 4 × quartets`.
- Telefon i tablet stejně; výběr karet na stole má nejvýš 8 čtveřic po 4 kartách (2 sloupce × 4 řádky skupin).

## Stav

```
{ quartets, hand, hands: {a: [karta], b: [karta]}, stock: [karta], laid: {a: [čtveřice], b: [čtveřice]},
  turn, run, asks: [{by, card, got}], over, winner, rng }
```

- Karta `c` = `4 × čtveřice + člen`, čtveřice 0…quartets−1, člen 0–3. Ruce jsou seřazené vzestupně.
- `stock` je balíček rubem, vrchní karta je poslední prvek. `laid` jsou vyložené čtveřice v pořadí vyložení.
- `asks` je veřejný záznam všech žádostí (`got` = soupeř kartu měl). `run` = úspěšné žádosti v řadě hráče na tahu.
- **Skryté:** cizí ruka a pořadí balíčku. `view(s, seat)` nahradí každou cizí kartu i každou kartu balíčku hodnotou
  `-1` (počet zůstává vidět) a vynechá `rng`; `view(s, null)` skryje obě ruce.

## Akce

`{"by": "a"|"b", "card": c}` = žádost o kartu `c`: smí jen sedadlo na tahu, čtveřice karty není vyložená, sedadlo drží
aspoň jednu kartu té čtveřice a nedrží `c`. Pořadí `legalActions` vzestupně podle `c`. `{"by": "timeout"}` ukončí
partii. Ve vektoru `{"by": "a"|"b", "level": L}` = žádost AI.

## Průběh

1. `init`: balíček `0 … 4×quartets−1` zamíchá `rng.shuffle` (jediné volání `rng` v partii). Rozdává se střídavě A, B
   z předních karet, každému `hand`; zbytek je `stock` v pořadí balíčku. Začíná `a` (rozlosování dělá UI přes `flip`).
   Pak srovnání (bod 4).
2. Žádost: záznam do `asks`. Má-li soupeř `c`, přejde k žadateli, `run++`, žadatel hraje dál.
   Nemá-li ji: `run = 0`, žadatel si lízne vrchní kartu `stock` (je-li nějaká) a tah přechází.
3. Hotová čtveřice (všechny 4 karty v jedné ruce) se vyloží: karty z ruky pryč, čtveřice na konec `laid` sedadla.
4. Srovnání po `init` a po každé žádosti: nejdřív vyloží čtveřice žadatele (po `init` A), pak soupeře, vzestupně podle
   čtveřice. Pak dokola: jsou-li vyložené všechny čtveřice, konec. Má-li hráč na tahu prázdnou ruku, lízne si
   (a zkusí vyložit); je-li i balíček prázdný, tah přechází.

## Konec a výsledek

Konec, když jsou vyložené všechny čtveřice, nebo po `timeout`. `{winner, score: {a, b}, stars, quartets}`: `score` =
počet vyložených čtveřic, víc vyhrává, stejně = `draw`. `stars` pro A: prohra 0, remíza 1, výhra 2, výhra o aspoň
`star3Margin` (2) čtveřice 3.

## AI

AI vidí jen `view(s, seat)`: svou ruku, počty, vyložené čtveřice a veřejný záznam `asks`. Z posledních
`aiMemory[L-1]` žádostí (1–5: 0, 0, 6, 10, 12; delší paměť škodí, staré údaje už neplatí) si odvodí:

- **má**: karta, kterou soupeř dostal ode mě (a ještě ji nemá zpět ani nevyložil);
- **nemá**: karta, o kterou jsem se marně ptal já (soupeř od té doby ji nedostal ode mě);
- **zájem**: čtveřice, na kterou se ptal soupeř (nějakou její kartu drží).

Šance v ‰, že soupeř kartu drží (celá čísla): `má` = 1000; jinak základ `1000 × (soupeřova ruka − |má|) ÷
(neznámé karty − |má|)`, kde neznámé = ne moje a ne vyložené; u čtveřice se `zájmem` (a bez karty `má` v ní) aspoň
`1000 ÷ počet neznámých karet té čtveřice mimo „nemá"`; `nemá` vydělí šanci 4. Hodnocení = šance × (4 + mých karet
té čtveřice) ÷ 4. Postup:
hod `ai.nextInt(100)`; pod `aiErrorPct[L-1]` (50, 30, 15, 5, 0) náhodná legální žádost (`ai.nextInt(n)`), jinak
nejlepší hodnocení a při shodě náhodně mezi nejlepšími (`ai.nextInt(počet)`). Rozpočet: jedno projití záznamu.
Nápověda: úroveň `ai.hint_level` s proudem `seatAiPrng(seed XOR počet žádostí, sedadlo)`.

## Události

Pořadí v jedné žádosti:

1. `moved` – žadatel, `pieces: [c]`
2. `captured` – žadatel, `pieces: [c]`, když soupeř kartu měl; při `run ≥ 2` navíc `streak` s `detail` = `run`.
   Jinak `missed` – žadatel, `pieces: [c]`.
3. `scored` – za každou nově vyloženou čtveřici, sedadlo vlastníka, `pieces: [čtveřice]`, v pořadí vyložení; když
   sedadlu teď stačí jedna další čtveřice k jisté výhře (a předtím ne), `nearWin`.
4. `won` / `draw` po konci; jinak `turnPassed`, když tah přešel.

Líznutá karta v událostech není (je skrytá). `timeout` dá jen `won` / `draw`.

## Naproti

- **Kukátko (4.4):** ruka každého leží rubem v pásu u jeho hrany stolu, hned vedle jeho zástěry (samostatný
  `PeekHand`, `turned: peekTurned`; pás má `hand_share` výšky stolu, nenaklání se). V řádku zástěry by na 7–20 karet
  nebylo místo. Přidržením prstu se ukáže malá u hrany. Líc kreslí hra jen z `view(state, majitel)`. Ruka průvodce
  v sólu se neodkryje nikdy.
- **Výběr žádosti** leží na stole v polovině hráče na tahu a je otočený k němu: všechny 4 karty každé čtveřice, ze
  které něco drží, lícem nahoru a všechny stejně. Ťuknutí na kartu = žádost; ťuknutí na kartu, kterou sám drží, nic
  neudělá. Výběr tak soupeři prozradí jen to, na které čtveřice se lze ptát (to by prozradila i žádost), ne které karty
  hráč drží. Průvodce v sólu výběr nemá.
- Uprostřed stolu balíček (hromádka rubů, výška podle počtu) a poslední žádost: obrázek karty a `Glyph.yes` / `Glyph.no`,
  `ask_ms`. Vyložené čtveřice každého leží u středu na jeho straně jako malé hromádky.
- Karty na stole se kreslí otočené k hráči na tahu (4.2), v sólu a loutkách k A. Stůl se naklání k hráči na tahu (4.8).
- Skóre (počet čtveřic) v obou zástěrách.

## Sloty

L0 z kódu: čtveřice = barva `color.kvarteto.q1…q8` a tvar (kruh, čtverec, trojúhelník, kosočtverec, hvězda, srdce,
šestiúhelník, kříž), člen = počet tvarů 1–4 a vyplněný puntík ve řadě čtyř puntíků dole. Později `tiles`: 8 postav
světa × 4 barvy rámečku (9.2). Rub ze slotu `cards`, jinak z kódu (`TilePainter.back`).

## Průvodce

Lišák (karty). Důvody nápovědy: `score` (AI ví, že soupeř kartu má), `generic`.

- **Tutoriál (8.1)** `content/games/kvarteto/tutorial.yaml`, `KvartetoTutorial`: tři čtveřice, pevné ruce a balíček
  (`quartets, a, b, stock, turn`). Kroky: kukátko (podrž ruku a podívej se), ťukni na chybějící kartu čtveřice, kterou
  máš (`expect: {quartet: 0}`), hotová čtveřice se vyloží a ptáš se dál, průvodce se zeptá marně a lízne si.
  Během tutoriálu není rozlosování, hodiny, AI ani komentáře; zástěra B ukazuje průvodce (`GuideSay`), špatný pokus nic nezmění, krok s `highlight: legal` rozsvítí tahy, které krok čeká.
- **Komentáře (8.3)** `comments.yaml`: `captured`, `missed`, `scored`, `streak`, `nearWin`.
- **Fér hra (8.4, `handicap.cards`)**: zvýhodněnému na tahu (`e ≥ highlight_from`) se ve výběru žádosti jemně rozsvítí
  karty, o kterých z veřejného záznamu `asks` ví, že je soupeř má (`KvartetoKnowledge.has`, paměť `aiMemory[4]`),
  průhlednost `highlight_alpha[e]`, barva `color.board.highlight`. Záznam je veřejný, výběr tedy nic skrytého
  neprozradí. Jen UI; verze a vektory beze změny.
