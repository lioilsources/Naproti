# Šachy

**version: 1** · engine `board` · tahy `turns` · vektory `vectors/sachy.json`

## Účel

Klasické šachy pro dva naproti sobě, pro začátečníky s junior variantou na malé desce 5×6. Partie 5–10 minut
(strop `timeCapS`), věk 7+.

**Varianta pravidel (OVĚŘ ve dvou zdrojích, 5.4):** plná pravidla podle FIDE *Laws of Chess* (čl. 3 a 5) a českých
Pravidel šachu ŠSČR se shodují: rošáda, braní mimochodem, proměna, mat, pat, opakování pozice, pravidlo 50 tahů.
Zjednodušení pro děti (vědomé odchylky od FIDE):

- **Proměna vždy na dámu** (žádná volba figury; dáma je skoro vždy nejlepší a dítě nemusí nic vybírat).
- Remízu nikdo nenabízí ani nereklamuje: trojí opakování, 50 tahů a nedostatek materiálu ukončí hru **samy**.
- Časový strop místo šachových hodin; po něm rozhoduje materiál (viz Konec).

Junior: malé šachy podle *Gardner minichess* (5×5, Martin Gardner 1969, výchozí FEN `rnbqk/ppppp/5/PPPPP/RNBQK`),
podle plánu rozšířené o jednu prázdnou řadu na 5 sloupců × 6 řad. Bez dvojkroku pěšce (a tedy bez braní mimochodem)
a bez rošády, jako Gardner.

## Config

`content/tuning.yaml` → `games.sachy`; ve vektoru `{junior, aiDepth, aiErrorPct, aiNodes, drawHalfmoves}`
a volitelně `start` (jen testy a vektory).

- `junior` (bool): deska 5×6 místo 8×8. Appka ho bere z parametru `junior` widgetu (jako piškvorky).
- `drawHalfmoves` (100): tolik půltahů bez braní a bez tahu pěšcem = remíza (pravidlo 50 tahů).
- `start`: řetězec desky (tvar jako `board`) místo výchozí pozice; tah má A. Práva rošády dostane jen král a věž,
  které stojí na výchozích polích plné desky. Pro testy a vektory (mat, pat, proměna), tutoriál a Fér hru
  (`oddsStart`, viz Průvodce).
- Telefon 360 dp: pole 45 dp (8×8), po náklonu aspoň 36 dp jako dáma; tablet totéž, jen větší.

## Stav

```
{ board, turn, castle, ep, half, plies, seen, over, winner, reason, rng }
```

- `board`: `W × H` znaků po řádcích shora (řádek 0 = strana B). Sedadlo A (bílé): `P N B R Q K`, sedadlo B
  (černé): `p n b r q k`, prázdné `.`. Pole `i` = řádek `i ÷ W`, sloupec `i mod W`.
  Plná deska 8×8: A má krále na 60 (e1), B na 4 (e8). Junior 5×6: řádky `rnbqk / ppppp / . / . / PPPPP / RNBQK`.
- `turn`: `"a"` nebo `"b"`; začíná vždy A (bílé), kdo sedí na A, rozhodne rozlosování v UI (4.7).
- `castle`: práva rošády `K Q k q` (A krátká, A dlouhá, B krátká, B dlouhá), `"-"` když žádná.
- `ep`: pole, kam smí pěšec brát mimochodem (pole přeskočené dvojkrokem v minulém tahu), jinak −1.
- `half`: půltahy od posledního braní nebo tahu pěšcem. `plies`: všechny půltahy.
- `seen`: otisky pozic od posledního braní nebo tahu pěšcem včetně současné (FNV-1a 32 bitů z UTF-16 jednotek textu
  `board|turn|castle|ep`, např. `…|a|KQkq|-1`; kód `positionKey`). Slouží jen opakování.
- `winner`: `""` za hry, pak `"a"`, `"b"` nebo `"draw"`; `reason`: `""`, `mate`, `stalemate`, `repetition`,
  `fifty`, `material` (nedostatek materiálu), `timeout`.
- `rng`: `Prng(seed).state`; pravidla náhodu nepoužívají. Nic není skryté.

## Akce

`{"by": "a"|"b", "from": i, "to": j}` a `{"by": "timeout"}`. Ve vektoru `{"by": "a"|"b", "level": L}` = tah AI.

- Pohyb figur podle FIDE. Rošáda = král o dvě pole k věži (`from` 60, `to` 62 nebo 58; u B 4 → 6 nebo 2), věž
  přeskočí na druhou stranu krále. Braní mimochodem = pěšec na pole `ep`. Proměna se nepíše: pěšec, který dojde na
  poslední řadu soupeře, je dáma.
- Legální jsou jen tahy, po kterých vlastní král není v šachu. Rošáda navíc: práva, prázdná pole mezi králem a věží,
  král není v šachu a nepřechází přes napadené pole.
- Pořadí `legalActions`: podle `from` vzestupně, pak `to` vzestupně.

## Průběh

Po tahu: braní nebo tah pěšcem → `half = 0` a `seen = []`, jinak `half += 1`. Práva rošády zmizí tahem krále, tahem
věže z rohu a braním na rohu. `ep` = přeskočené pole po dvojkroku, jinak −1. `plies += 1`, tah přejde, do `seen` se
přidá otisk nové pozice. Pak se v tomto pořadí zkontroluje konec:

1. Hráč na tahu nemá legální tah: je v šachu → `mate`, vyhrává soupeř; jinak `stalemate`, remíza.
2. Na desce jsou jen králové, nebo králové a jediný jezdec či střelec → `material`, remíza.
3. Otisk nové pozice je v `seen` potřetí → `repetition`, remíza.
4. `half >= drawHalfmoves` → `fifty`, remíza.

`timeout` (UI po `timeCapS` sekundách) ukončí hru hned: vyšší součet materiálu (pěšec 1, jezdec 3, střelec 3, věž
5, dáma 9) vyhrává, shoda = remíza.

## Konec a výsledek

`{winner, score: {a, b}, stars, plies, reason}`: `score` = 1 vítězi, 0 poraženému, remíza 0 : 0.
`stars` pro sedadlo A: výhra matem 3, výhra po časovém stropu 2, remíza 1, prohra 0.

## AI

Negamax s ořezáváním alfa-beta, postupné prohlubování do `aiDepth[L-1]` půltahů (1, 1, 2, 3, 4), na listech klidové
hledání jen braní (stand-pat). Rozpočet `aiNodes` uzlů (30 000) na tah včetně klidového hledání; platí nejlepší tah
poslední hloubky prohledané celé, další hloubka začíná tímto tahem. Když se nedokončí ani hloubka 1, platí první
legální tah. Řazení: braní podle nejcennější oběti a nejlevnějšího útočníka (MVV-LVA), jinak pořadí `legalActions`
(stabilní řazení). Mat `±100000 ∓ ply`, pat 0; opakování ani 50 tahů hledání nezná.

Hodnocení z pohledu A (B se odčítá), celá čísla: materiál pěšec 100, jezdec 300, střelec 310, věž 500, dáma 900;
`cent = (W − 1 + H − 1) − |2c − (W − 1)| − |2r − (H − 1)|`; jezdec `+3·cent`, střelec `+2·cent`, dáma `+cent`,
král `−2·cent`; pěšec `+8 ×` řady od své výchozí řady `+ (W − 1 − |2c − (W − 1)|)`.

Před hledáním `ai.nextInt(100) < aiErrorPct[L-1]` (40, 20, 10, 4, 0) → náhodný legální tah `ai.nextInt(n)`. Shodné
hodnoty → první v pořadí prohledávání. Nápověda: úroveň `ai.hint_level` s čerstvým proudem `seatAiPrng(seed XOR
plies, sedadlo)`.

## Události

1. `moved` – sedadlo, `pieces: [from]`, `cells: [from, to]`; u rošády navíc `[věž from, věž to]`
2. `captured` – sedadlo, které bralo, `pieces` a `cells` = pole sebrané figury (mimochodem pole pěšce)
3. `promoted` – sedadlo, `pieces: [to]`, `cells: [to]`
4. `threatened` – šach: sedadlo, které dalo šach, `cells: [pole krále soupeře]` (i při matu)
5. `won` (sedadlo) nebo `draw` po konci; jinak `turnPassed` (sedadlo na tahu)

`timeout` dá jen událost konce.

## Naproti

- Deska bez textu a bez souřadnic, shora; naklání se k hráči na tahu (4.8). Každá figurka stojí čelem
  k majiteli (nebo k hráči na tahu podle `tiltFigures`). A má bílé dole, deska se otočí o 180° pro B (`SeatTransform`).
- Rozlosování určí, kdo hraje bílými; odveta prohodí barvy. Skrytá informace žádná.
- Junior deska 5×6 se kreslí v čtverci 6×6 vycentrovaná na šířku (`GridBoardView.cols`).

## Sloty

Role Farmy (9.2): pěšec `pawn`, jezdec `runner`, střelec `sage`, věž `heavy`, dáma `queen`, král `king`; tým 0 =
sedadlo A, tým 1 = sedadlo B. L0 je zástupná figurka.

## Průvodce

Sova (`specs/guides.md`). Pravidla se nemění (verze 1): tutoriál i Fér hra jen volí výchozí desku přes `start`.

- **Tutoriál** (`content/games/sachy/tutorial.yaml`, `SachyTutorial`): 5 kroků nad skutečnými pravidly, jen plná
  deska (junior tutoriál nemá). 1 ukázka věže, 2 hráč táhne střelcem, 3 ukázka jezdce z výchozí pozice, 4 hráč bere
  pěšcem šikmo, 5 hráč dá mat věží na zadní řadě. `setup {fen}` (deskové pole FEN, táhne A), `demo {by, from, to}`,
  `expect {by, from, to, piece}`; pole šachově (`e2`). Pohyby dámy a krále a rošáda zůstávají na kartu pravidel.
- **Nápověda**: tah AI úrovně `ai.hint_level`; důvody `capture` (tah bere), `threat` (tah dává šach), `safe`
  (rošáda, nebo napadená figura uteče na nenapadené pole), `develop` (jezdec nebo střelec opouští výchozí řadu),
  `generic`.
- **Komentáře** (`content/games/sachy/comments.yaml`): `threatened` (šach), `captured`, `promoted`, `won`, `draw`.
- **Fér hra** (`specs/table.md` 4.9): nápovědy bez limitu dělá shell (vrácení tahu šachy nemají). Od rozdílu 2 začne
  silnější sedadlo bez `handicap.board.fewer_pieces[e]` figur zadní řady v pořadí `oddsColumns`: nejdřív jezdec ze
  sloupce b, pak věž ze sloupce a (klasický „jezdec a věž náskoku“, na junior desce stejné sloupce). UI pošle
  `start = oddsStart(junior, fewerA, fewerB)`; chybějící věž prostě nemá právo rošády. Pořád začíná bílý (A).
