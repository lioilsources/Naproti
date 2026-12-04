# Halma

**version: 1** · engine `board` · tahy `turns` · vektory `vectors/halma.json`

## Účel

Dva týmy figurek se přes desku stěhují do protějšího rohu: krokem na sousední pole, nebo řetězem skoků přes cizí
i vlastní figurky. Kdo první zaplní cílový roh, vyhrává. Partie 6–10 minut, věk 7+.

**Varianta pravidel (OVĚŘ ve dvou zdrojích, 5.4):** anglická *Halma* (Wikipedia: původní deska 16 × 16, pro dva
menší varianta 8 × 8 s 10 kameny v rohu) a česká pravidla „Halma" se shodují v pohybu (krok do 8 směrů, skoky přes
jeden kámen bez braní, řetěz skoků) a v cíli. Zvoleno: 8 × 8, 10 figurek v trojúhelníku 4 + 3 + 2 + 1, A vlevo dole,
B vpravo nahoře, začíná sedadlo A (rozlosování dělá UI). Proti blokování převzato pravidlo turnajové čínské dámy:
cizí figurky v mém cíli se počítají jako obsazená pole, u dvou hráčů ale až od půltahu `squatPlies` (jinak by se
vyhrávalo hned, když soupeř vyjde z domu; viz Konec). Kámen, který už je v cíli, cíl neopouští (Halma).

## Config

`content/tuning.yaml` → `games.halma`; ve vektoru
`{size, corner, aiDepth, aiErrorPct, aiNodes, fastPlies, maxPlies, squatPlies}` a volitelně `board` (start pro test a tutoriál).

- `size` 8, `corner` 4 (řady trojúhelníku, 10 figurek), `squat_plies` 60, `fast_plies` 80.
- **Junior:** `size_junior` 6, `corner_junior` 3 (6 figurek), `squat_plies_junior` 36, `fast_plies_junior` 40.
- Telefon 360 dp: 8 × 8 po 45 dp jako dáma; tablet stejně, jen větší pole.
- `maxPlies` (240): pojistka proti nekonečné partii, konec jako `timeout`.

## Stav

```
{ board, turn, plies, over, winner, rng }
```

- `board`: `size²` znaků po řádcích shora (řádek 0 = strana B), `a` figurka sedadla A, `b` sedadla B, `.` prázdné.
- Vzdálenost k cíli: `dA(r, c) = r + (size − 1 − c)` (0 v pravém horním rohu), `dB(r, c) = (size − 1 − r) + c`.
- Cíl A = pole s `dA < corner` (start B), cíl B = pole s `dB < corner` (start A).
- Start: figurky A na cíli B, figurky B na cíli A; s `board` v configu tento řetězec. `turn = "a"`.
- `rng` = stav `Prng(seed)`; pravidla náhodu nepoužívají. `winner`: `""` za hry, pak `"a"`, `"b"`, `"draw"`.
  Nic není skryté.

## Akce

`{"by": "a"|"b", "from": i, "to": j}` a `{"by": "timeout"}`. Ve vektoru `{"by": "a"|"b", "level": L}` = tah AI.

- **Krok:** na sousední prázdné pole v 8 směrech.
- **Skok:** přes sousední obsazené pole (kterákoli figurka) na prázdné pole hned za ním, v 8 směrech. Skoky se
  řetězí, figurka se nevrací na pole, kde už v tahu stála. Krok a skok se nemíchají. Nic se nebere.
- Akce nese jen `from` a `to`: více řetězů do stejného cíle je jedna akce. Cesta (`path`) je nejkratší řetěz
  hledaný do šířky ze `from` se směry v pořadí `(−1,−1) (−1,0) (−1,1) (0,−1) (0,1) (1,−1) (1,0) (1,1)`; pro krok
  `[from, to]`. Cesta slouží animaci a událostem.
- Figurka, která stojí ve svém cíli, smí skončit jen v cíli (může v něm popojít, ne odejít).
- `to ≠ from`. Pořadí `legalActions`: podle `from` vzestupně, pak `to` vzestupně.

## Průběh

Po tahu `plies += 1`, tah přejde na soupeře. Když soupeř nemá žádný tah, hraje znovu tentýž hráč; nemá-li tah ani
on, konec jako `timeout`.

## Konec a výsledek

Cíl hráče je **zaplněný**, když je každé jeho pole obsazené jeho figurkou. Od `plies ≥ squatPlies` (počítá se
po provedeném tahu) stačí, že je každé pole obsazené kýmkoli a aspoň jedno vlastní figurkou. Po tahu se zkontroluje
nejdřív hráč, který táhl, pak soupeř; komu je cíl zaplněný, vyhrává. Blokování tak nepomáhá: kdo nechá figurky doma
déle než do půltahu `squatPlies`, plní soupeři cíl.

`timeout` (časový strop UI `time_cap_s`) a `plies ≥ maxPlies`: vyhrává, kdo má víc vlastních figurek ve svém
cíli; při shodě `draw`.

`{winner, score: {a, b}, stars, plies}`: `score` = vlastní figurky v cíli. `stars` pro A: výhra do `fastPlies`
půltahů 3, jinak výhra 2, remíza 1, prohra 0.

## AI

`ai.nextInt(100) < aiErrorPct[L−1]` → náhodný legální tah `ai.nextInt(n)`. Jinak alfa-beta s postupným prohlubováním
do `aiDepth[L−1]` (1, 1, 2, 2, 3 půltahy), rozpočet `aiNodes` (4000) uzlů na tah; uzel = každé ohodnocení nebo rozvinutí pozice pod kořenem. Platí nejlepší tah poslední celé hloubky;
další hloubka začíná tímto tahem, pak `legalActions`. Uvnitř stromu se tahy řadí podle zisku vzdálenosti
(sestupně, při shodě pořadí `legalActions`). Hodnocení z pohledu A:

- výhra po tahu ve stromu (stejné pravidlo zaplnění včetně `squatPlies`): A `100000 − plies`, B `−100000 + plies`;
- jinak `cost(B) − cost(A)`, kde `cost(X) = 10 × Σ dX(figurek X) + 3 × max dX(figurek X)`
  (součet táhne dopředu, maximum nenechá vzadu opozdilce). Strana bez tahu se ohodnotí staticky; limit
  `maxPlies` strom nehlídá.

B minimalizuje. Shodné hodnoty → první v pořadí prohledávání. Nápověda: úroveň `ai.hint_level` s proudem
`seatAiPrng(seed XOR plies, sedadlo)`.

## Události

1. `moved` – sedadlo, `pieces: [from]`, `cells: path`
2. `streak` – řetěz aspoň 2 skoků, `cells: path`, `detail` = počet skoků
3. `scored` – figurka vešla do cíle zvenku, `cells: [to]`
4. po konci `won` (sedadlo) nebo `draw`; jinak:
   - `nearWin` – hráči, který táhl, chybí do zaplnění cíle 1–2 pole (prázdná, nebo se soupeřem před `squatPlies`),
   - `blocked` – soupeř nemá tah (sedadlo hráče, který táhl),
   - `turnPassed` – sedadlo na tahu.

`timeout` dává jen `won`/`draw`.

## Naproti

- Deska bez textu shora; naklání se k hráči na tahu (4.8). Každý má svůj start vlevo u sebe, cíl vpravo naproti
  (deska je souměrná podle středu, B ji vidí stejně).
- Cílové trojúhelníky jsou podbarvené barvou týmu, který tam míří.
- Výběr: ťuk na vlastní figurku ukáže tečkou všechna dosažitelná pole; ťuk na pole provede tah (řetěz si UI
  dohledá, figurka po cestě skáče). Zpět jako u reversi (soupeř potvrzuje). Odveta prohodí, kdo začíná.

## Sloty

Figurky: `pawn` týmu A a týmu B ze světa (Farma), 9.2. L0 je zástupná figurka.

## Průvodce

Sova. Důvody nápovědy: `score` (tah do cíle), `develop` (řetěz aspoň 2 skoků), `generic`.

- **Tutoriál** (`content/games/halma/tutorial.yaml`, adaptér `HalmaTutorial`) vždy na 8 × 8 (i v junior variantě):
  setup `{size, corner, a, b, turn}` jde přes config `board`, demo `{by, from, to}`, expect `{by, from, to, goal}`
  (`goal: true` = tah končí v cíli tahajícího). Kroky: krok (ukázka), skok (zkus), řetěz skoků přes svou i cizí
  figurku (zkus), poslední figurka zaplní roh a vyhraje (zkus).
- **Komentáře** (`comments.yaml`): `streak`, `scored`, `nearWin`, `blocked`, `won`; hra volá
  `shellEvents(rules.events(…))` po každém tahu, věta Režiséra jde přes `guideCommentLine`.
- **Fér hra** (table.md 4.9, druh `board`): ubrat soupeři figurky pravidla nedovolí (cíl se plní **vlastními**
  figurkami, s méně figurkami než polí cíle by soupeř před `squatPlies` vyhrát nemohl a hra by se změnila). Proto nic
  navíc; platí obecné nápovědy bez omezení a vrácení tahu bez potvrzení z `TableShell`. Pravidla beze změny (verze 1).
