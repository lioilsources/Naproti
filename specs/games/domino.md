# Domino

**version: 1** · engine `cards` · tahy `turns` · vektory `vectors/domino.json`

## Účel

Kostkové domino pro dva: přikládáš kameny ke dvěma volným koncům hada, kdo se první zbaví kamenů, vyhrává kolo.
Hraje se na kola do `target` vyhraných kol, partie 4–8 minut, věk 6+. Pro malé obrázkové domino a otevřené kameny.

**Varianta pravidel (OVĚŘ ve dvou zdrojích, 5.4):** lízací domino (*Draw game*) se sadou dvojitá šestka (28 kamenů)
podle pagat.com (Domino → Draw game) a en.wikipedia.org (Dominoes → Draw game). Zdroje se shodují: 7 kamenů pro dva
hráče, zbytek je zásoba, kdo nemůže přiložit, lízá, dokud nemůže, a při prázdné zásobě stojí; zavřená hra končí
nejmenším součtem ok. Liší se v začínajícím (nejvyšší dublet) a v bodování (oka soupeře do 100). Zvoleno pro děti:
začínající se střídá po kolech (první kolo A, rozlosování dělá UI), první kámen libovolný, počítají se **vyhraná kola**
(oka se nesčítají); zavřené kolo vyhrává méně kamenů v ruce, pak menší součet ok. Dublety leží podélně jako ostatní.

## Config

`content/tuning.yaml` → `games.domino`; ve vektoru `{hand, target, open, aiErrorPct}`.

- `hand` 7 kamenů na hráče; `target` = `target_rounds` (3), junior `target_rounds_junior` (2).
- `open` (bool): junior varianta s otevřenými kameny (4.4 bod 3), `view` ukáže obě ruce oběma.
- Obrázky místo ok (`pictures`, UI): 7 symbolů kreslených kódem (kruh, srdce, hvězda, trojúhelník, měsíc, kosočtverec,
  květ) v barvách `color.domino.sym0–6`; junior je má zapnuté. Pravidla o obrázcích nevědí.
- UI: `time_cap_s`, `move_ms`, `auto_ms`, `round_pause_ms`, `line_cols`. Telefon i tablet stejně, stůl čtverec.

## Stav

```
{ hands: {a: [id], b: [id]}, boneyard: [id], line: [[l, r]], origin, turn, round, wins: {a, b},
  lacks: {a, b}, plays, lastRound, over, winner, rng }
```

- Kámen `id` 0–27: pro `hi` 0..6 a `lo` 0..`hi` postupně (`0 = [0,0]`, `1 = [0,1]`, `2 = [1,1]`, `3 = [0,2]` …).
- `hands` vzestupně podle `id`; `boneyard` v pořadí lízání (bere se první).
- `line`: kameny hada zleva doprava natočené tak, že sousední půlky se shodují; volné konce `line[0][0]` (`l`)
  a `line[last][1]` (`r`). `origin` = index prvního položeného kamene.
- `lacks`: bitová maska čísel, která hráč prokazatelně nemá (lízal nebo stál na nich); veřejné, nuluje se s kolem.
- `lastRound`: `null`, po konci kola `{line, origin, hands, winner: a|b|draw, end: out|blocked}` (veřejné).
- **Skryté:** ruka soupeře a pořadí zásoby. `view(s, seat)` dá vlastní ruku, cizí jako `-1` × počet, zásobu jen jako
  počet (`boneyard: n`); `open` ukáže obě ruce. `view(s, null)` skryje obě (kromě `open`). Bez `rng`.

## Akce

`{"by": "a"|"b", "op": "play", "tile": id, "end": "l"|"r"}`, `{"by", "op": "draw"}`, `{"by", "op": "pass"}`,
`{"by": "timeout"}`. Ve vektoru `{"by", "level"}` = tah AI.

- `play`: kámen z ruky, jehož jedna půlka se rovná konci `end`. Prázdný had: jen `end: "r"`.
- `draw`: jen když nejde přiložit a zásoba není prázdná. `pass`: nejde přiložit a zásoba je prázdná.
- Pořadí `legalActions`: kameny podle `id`, u každého `l` před `r`; jinak jediná akce `draw` nebo `pass`.

## Průběh

1. Rozdání (`init` a každé další kolo): `deck = [0..27]`, `rng.shuffle(deck)`; A dostane `deck[0..hand)`,
   B `deck[hand..2·hand)`, zbytek je zásoba. Kolo `round` začíná A, když je sudé, jinak B.
2. `play`: kámen se natočí ke konci (`l`: jeho pravá půlka = `l`, přidá se na začátek a `origin += 1`;
   `r`: levá půlka = `r`, přidá se na konec; první kámen `[lo, hi]`). `plays += 1`. Tah přejde na soupeře.
3. `draw`: první kámen zásoby do ruky, `lacks[hráč] |= bity l a r`; hráč je dál na tahu.
4. `pass`: `lacks[hráč] |= bity l a r`; tah přejde.
5. Konec kola po akci: ruka hráče je prázdná (`end: out`, vyhrává on), nebo je zásoba prázdná a nikdo nemůže
   přiložit (`end: blocked`: méně kamenů, pak menší součet ok, jinak kolo bez vítěze). Vítěz `wins += 1`.
   Když `wins ≥ target`, konec partie, jinak `round += 1` a nové rozdání (bod 1).

## Konec a výsledek

`{winner, score: {a, b}, stars, rounds}`: `score` = vyhraná kola. `timeout` ukončí partii: víc kol, pak méně kamenů
v ruce, pak menší součet ok, jinak `draw`. `stars` pro A: výhra bez prohraného kola 3, výhra 2, remíza 1, prohra 0.

## AI

Jen z `view(s, seat)` (vlastní ruka, had, počty, `lacks` soupeře), žádné prohledávání. Jediná legální akce `draw`
nebo `pass` → ta. Jinak `ai.nextInt(100) < aiErrorPct[L-1]` → náhodný legální tah `ai.nextInt(n)`. Jinak nejvyšší
hodnota (shoda → první v `legalActions`):

- L1–L2: `10 × oka kamene` (nejtěžší kámen).
- L3 navíc: dublet `+15`, `+6 ×` počet různých čísel ve zbylé ruce, `+8 ×` počet zbylých kamenů, které jdou přiložit
  na nové konce (pestrost, ať mám kam hrát).
- L4 navíc: `+25` za každý nový konec, jehož číslo soupeř nemá (`lacks`).
- L5 navíc: `−4 ×` počet neviděných kamenů s číslem nového konce (nejsou v mé ruce ani v hadovi).

Nápověda: úroveň `ai.hint_level`, proud `seatAiPrng(seed XOR plays, sedadlo)`. `explain`: poslední kámen `score`,
konec, který soupeř nemá, `block`, jinak `generic`.

## Události

1. `matched` (sedadlo, `pieces: [id]`, `detail: l|r`) po `play`; `missed` (sedadlo, `detail: draw|pass`).
2. Konec kola: `blocked` (bez sedadla) u zavřeného kola, `scored` (vítěz kola, `detail: round`).
3. Konec partie `won` (sedadlo) nebo `draw`; jinak po konci kola `turnPassed` (kdo začíná nové).
4. Kolo běží: `nearWin` hráči s posledním kamenem, `blocked` (hrající), když soupeř teď nemůže přiložit,
   `turnPassed`, když se tah změnil.

## Naproti

- Had se vine kolem středu stolu: první kámen uprostřed, pravé rameno doprava a v zatáčkách dolů, levé rameno
  středově souměrně doleva a nahoru (`line_cols` půlek na šířku, při přetečení se zmenší). Kameny leží napříč
  ke čtenáři, obrázky i oka jsou čitelné z obou stran. Stůl se naklání k hráči na tahu.
- Ruka: kukátko `PeekHand` v pásu zástěry u hrany majitele (líc jen z `view` majitele); kámen kreslí hra uvnitř
  obdélníku karty (poměr 1 : 2, `card_aspect` se nemění). Junior `open`: ruka leží lícem nahoru, ťuknutí hraje.
- Hraní: ťuknutí jiným prstem nebo vytažení kamene při kukání. Sedí-li kámen na oba konce, zvýrazní se oba a hráč
  ťukne na stole na ten, kam ho chce (bližší konec). Nemá-li kam hrát, po `auto_ms` sám lízne nebo stojí.
- Zásoba leží jako hromádka rubů v rohu stolu (jen počet z `view`). Zástěra: nahoře pruh se skóre (vyhraná kola)
  a tlačítky, u hrany majitele pás s rukou.
- Po konci kola zůstane had a obě ruce lícem `round_pause_ms`, pak nové rozdání.
- Sólo: ruka průvodce se nikdy neodkryje (kromě `open`). Loutky: obě zástěry dole.

## Sloty

`tiles` (7 postav ze sady živých obrázků, 9.2) pro obrázkové domino; zatím L0 symboly z kódu. Rub kamene je rub
kartičky (`card_kit`). Barvy `color.domino`.

## Průvodce

Lišák (karty, `specs/guides.md`).

- **Tutoriál** (`content/games/domino/tutorial.yaml`, `DominoTutorial`): 5 kroků nad skutečnými pravidly; hráč je
  sedadlo A, Lišák mluví v zástěře B. 1) ukázka: Lišák přiloží ke konci hada, 2) přidrž ruku a přilož kámen se
  stejným číslem, 3) nic nesedí: lízneš si (jako ve hře sám po `auto_ms`), 4) líznutý kámen přilož, 5) kdo se první
  zbaví kamenů, vyhrává kolo. Kameny v `setup` jsou dvojice ok `[x, y]`. Během tutoriálu nehraje AI.
- **Komentáře** (`comments.yaml`): `matched`, `missed.draw`, `blocked`, `nearWin`, `won`; UI po každém kroku
  pravidel volá `shellEvents`.
- Nápověda zvýrazní kámen v ruce a konec hada.
- **Fér hra** (8.4 cards): od `e ≥ handicap.cards.highlight_from` se zvýhodněnému na tahu hratelné kameny v ruce
  jemně podsvítí (`color.board.highlight`, průhlednost `highlight_alpha[e]`): v kukátku jen během odkrytí (líc
  kreslí hra), v otevřené ruce juniora pořád. Jen UI; pravidla ani vektory se nemění.
