# Postřeh

**version: 1** · engine `cards` · tahy `simultaneous` · vektory `vectors/postreh.json`

## Účel

Kulaté karty se symboly; každé dvě karty mají právě jeden společný symbol. Oba hráči naráz hledají symbol, který má
jejich karta společný s kartou uprostřed; kdo ho dřív ťukne na své kartě, bere prostřední kartu. Partie 2–4 minuty
(junior 1–2), věk 5+.

**Varianta pravidel (OVĚŘ ve dvou zdrojích, 5.4):** oficiální pravidla vydavatele komerční hry se stejným principem
(varianta „věž“) a encyklopedický popis téže hry se shodují: každý má jednu kartu lícem nahoru, uprostřed je otevřený
balíček, kdo první najde shodu mezi svou kartou a vrchní kartou balíčku, vezme si ji navrch své hromádky (je to
jeho nová karta), vyhrává víc karet. Zvoleno takto; navíc podle plánu 5.2 špatný ťuk = 1 s stop (v originále se
netrestá). Názvy originálu se nikde v produktu nepoužívají (R13).

## Config

`content/tuning.yaml` → `games.postreh`; ve vektoru `{order, freezeTicks, showTicks, aiErrorPct, starPct, streak}`.

- `order` řád projektivní roviny *n*, jen prvočíslo 2, 3, 5, 7. Default 5 (31 karet a symbolů, 6 na kartě),
  junior `order_junior` 3 (13 karet a symbolů, 4 na kartě).
- `freezeTicks` délka stopu po špatném ťuku v ticích (`tick_hz` 10 → 10 tiků = 1 s); `showTicks` jak dlouho se ukazuje
  vyhraná karta, než se otočí další.
- Telefon i tablet stejně; vlastní karta v zástěře má průměr podle `card_share` výšky obrazovky.

## Balíček

Projektivní rovina řádu *n* (prvočíslo): body jsou symboly, přímky karty. Symboly: `x·n + y` pro bod `(x, y)`,
`x, y ∈ 0..n−1`; `n² + m` pro nevlastní bod směru `m ∈ 0..n−1`; `n² + n` pro svislý směr. Karty v tomto pořadí:

1. pro `m = 0..n−1`, `b = 0..n−1`: `{x·n + (m·x + b) mod n | x = 0..n−1} ∪ {n² + m}`
2. pro `c = 0..n−1`: `{c·n + y | y = 0..n−1} ∪ {n² + n}`
3. `{n² + m | m = 0..n}`

Číslo karty = pořadí v tomto výčtu, symboly na kartě vzestupně. Každé dvě různé karty mají právě jeden společný symbol
(test pro řády 2, 3, 5 a vektor).

## Stav

```
{ order, deck, middle, cards: {a, b}, score: {a, b}, tick, frozen: {a, b}, pause,
  last: {seat, symbol}, streak: {seat, n}, over, look, rng }
```

- `deck` čísla karet, které se ještě otočí doprostřed (pořadí tahání); `middle` prostřední karta, po konci `-1`.
- `cards` vlastní karta sedadla (vrchní karta jeho hromádky), `score` počet vyhraných prostředních karet.
- `tick` čas v ticích; `frozen.x` tik, do kterého je sedadlo zastavené (`tick < frozen.x`).
- `pause` zbývající tiky ukázání vyhrané karty; nová prostřední karta je do té doby rubem.
- `last` poslední správný ťuk (`seat` `""` na začátku, `symbol` −1); `streak` kdo bral naposledy a kolikrát za sebou.
- `look` číslo vzhledu (natočení a velikost symbolů na kartách), `rng` stav PRNG po rozdání.
- Skryté pro oba: pořadí `deck` a `rng`. `view` místo nich dává `left` = počet karet v `deck`.

## Akce

- `{"by": "a"|"b", "op": "tap", "symbol": s}` – ťuk na symbol `s` vlastní karty. Smí, když hra běží, `pause == 0`,
  sedadlo není zastavené a `s` je na jeho kartě. `legalActions` = symboly vlastní karty vzestupně.
- `{"by": "clock", "op": "tick", "n": k}` – `k ≥ 1` tiků.
- `{"by": "timeout"}` – vypršel strop `time_cap_s` (měří UI).
- Ve vektoru `{"by": "a"|"b", "level": L}` = ťuk AI.

## Průběh

- `init`: `rng = Prng(seed)`, `deck = rng.shuffle([0..N−1])` (N = n² + n + 1), pak `look = rng.nextU32()`.
  Prostřední karta = `deck[0]`, A dostane `deck[1]`, B `deck[2]`; zbytek zůstane v `deck`. `pause = 0`.
- Tik: `tick += 1`, a když `pause > 0`, `pause −= 1`.
- Správný ťuk (symbol je i na prostřední kartě): prostřední karta je nová vlastní karta sedadla, `score += 1`,
  `last = {seat, symbol}`, `streak` + 1 pro stejné sedadlo, jinak 1. Když `deck` je prázdný, konec (`middle = −1`);
  jinak `middle = deck[0]` (odebere se) a `pause = showTicks`.
- Špatný ťuk: `frozen.seat = tick + freezeTicks`, nic jiného.
- Po rozdání se `rng` už nepoužije.

**Vzhled karty** (`postrehLook`, čisté a deterministické): `Prng(look XOR ((karta + 1) · 0x9E3779B1) mod 2³²)`;
`shuffle` symbolů do míst (místo 0 je střed, další na kruhu), pak pro každé místo `rot = nextInt(360)` stupňů
a `scale = minPct + nextInt(maxPct − minPct + 1)` procent, nakonec `phase = nextInt(360)` (natočení kruhu).

## Konec a výsledek

Konec, když se vezme poslední prostřední karta (N − 2 kol: 29, junior 11), nebo `timeout`.
`{winner, score: {a, b}, stars, total}`: vyhrává víc karet, rovnost (jen po `timeout`) = `draw`; `total` = N − 2.
Hvězdy pro A: náskok `d = a − b`; `d · 100 ≥ starPct[0] · total` → 3, `≥ starPct[1] · total` → 2, jiná výhra 1,
remíza 1, prohra 0.

## AI

Úroveň L: UI čeká reakční dobu `ai_react_ms[L−1] ± ai_jitter_ms` od otočení karty (nebo od konce stopu), pak zavolá
`aiAction`. Ta vezme `ai.nextInt(100)`; když je menší než `aiErrorPct[L−1]`, ťukne na jiný symbol své karty
`others[ai.nextInt(n)]` (others = symboly karty kromě správného, vzestupně), jinak na správný. Bez hledání, rozpočet 0.
Nápověda: rozsvítí správný symbol na kartě hráče na `hint_ms`; `explain` dává `score` za správný ťuk, `risk` za špatný.

## Události

1. Správný ťuk: `matched` (sedadlo, `pieces: [vzatá karta]`, `cells: [symbol]`); `streak` (sedadlo, `detail` = počet)
   když bere `streak`-krát za sebou přesně; `nearWin` vedoucímu sedadlu, když se otočila poslední karta.
2. Špatný ťuk: `mismatched` (sedadlo, `cells: [symbol]`).
3. Po konci `won` (sedadlo) nebo `draw`. Tik nemá události.

## Naproti

- Stůl rovně (hra S), uprostřed prostřední karta shora a pod ní hromádka zbylých karet; symboly jsou natočené náhodně,
  takže karta nemá „nahoře“. Během `pause` je prostřední karta rubem.
- Vlastní karta leží v zástěře hráče (nad řádkem s avatarem a tlačítky) a otáčí se s ní, B o 180°. Ťuká se jen na ni
  (`SeatPointerRouter` v ploše karty, prst patří sedadlu zástěry). Ťuk na stůl nic nedělá.
- Zastavené sedadlo má kartu ztlumenou a v zástěře „počkej“. Vyhraná karta svítí shodným symbolem.
- Nic skrytého před soupeřem; `view` skrývá jen pořadí balíčku.

## Sloty

Symboly jsou společná sada kreslená kódem (31 jednoduchých tvarů, barvy z `design/tokens.json` → `postreh`),
světové sady později (16, otázka 12). Rub karty `card.back` jako ostatní karty.

## Průvodce

Lišák (engine `cards`, `Guide.forGame`). Nápovědy `hints_per_game` na sedadlo, nápověda rozsvítí shodu.

- **Tutoriál (8.1)** `content/games/postreh/tutorial.yaml`, `PostrehTutorial`: malé karty řádu 3, pevné karty z kroku
  (`order, middle, a, b, deck`). Hra je simultánní: hráč je sedadlo A, průvodce čeká, `legal` dává jen ťuky A
  (`expect: {by: a, tap: match}`). Kroky: průvodce ukáže shodu, hráč ji najde, průvodce ukáže špatný ťuk (stop), hráč
  ještě jednou. Tik se v tutoriálu nespouští (`TickLoop` stojí), takže ukázání vyhrané karty ani stop nedobíhá.
  Během tutoriálu není rozlosování, hodiny, AI ani komentáře; zástěra B ukazuje průvodce (`GuideSay`), špatný pokus nic nezmění, krok s `highlight: legal` rozsvítí tahy, které krok čeká.
- **Komentáře (8.3)** `comments.yaml`: `matched`, `mismatched`, `streak`, `nearWin`.
- **Fér hra (8.4, `handicap.postreh`)**: prostřední karta leží uprostřed pro oba, nejde ji skrýt jen jednomu. Silnější
  sedadlo (soupeř zvýhodněného, `e = handicapEdge(zvýhodněný) > 0`) má proto po každém otočení nové prostřední karty
  (konec `pause`, nebo nová karta při `pause = 0`) svou kartu ještě `delay_ms[e]` rubem (zaokrouhleno nahoru na tiky)
  a jeho ťuky se neberou; průvodce v sólu reaguje až po té době. Jen UI, pravidla
  a vektory beze změny.
