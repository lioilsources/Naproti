# Reversi

**version: 2** · engine `board` · tahy `turns` · vektory `vectors/reversi.json` (v2), `vectors/gtt/reversi.json` (v1 z GTT)

Pravidla jsou převzatá z GTT beze změny (`specs/games/reversi.gtt.md`, `packages/tg_reversi/lib/src/rules.dart`).
Verze 2 je jen kontrakt v2 (`specs/README.md`): sedadla místo hráče a AI, události, pohled, důvod nápovědy.

## Účel

Reversi 8×8 pro dva u jednoho stolu, nebo sólo proti průvodci. Položený žeton musí sevřít soupeřovy žetony
a ty se otočí na jeho barvu. Partie 4–8 minut, věk 7+.

## Config

`content/tuning.yaml` → `games.reversi` (převzato z GTT `minigames.reversi`); ve vektoru `{aiDepth, aiErrorPct, star3Margin}`.
Časový strop `time_cap_s` (480) měří UI a pak pošle `timeout`. Jen pro UI: `flip_ms` (otočení jednoho žetonu),
`flip_stagger_ms` (zpoždění na pole vzdálenosti od položeného žetonu), `pass_ms` (jak dlouho visí „nemáš tah“ před vynecháním).
Junior varianta není (deska GTT je pevně 8×8).

Telefon: deska 8×8 na šířce 360 dp má pole 45 dp; náklon houpačky omezí `TableProjection.safeDeg` tak, aby vzdálené
pole mělo aspoň `table.cell_min_tilted_dp`.

## Stav

```
{ board, turn, plies, passes, over, winner, byCount, rng }
```

Jako v1, jen se jmény sedadel: `board` je 64 znaků po řádcích shora, `a` žeton sedadla A, `b` sedadla B, `.` prázdné.
Start: 27 a 36 `b`, 28 a 35 `a`. `turn` je `"a"`|`"b"`; `winner` je `""` za hry, pak `"a"`|`"b"`|`"draw"`.
`passes` = po sobě jdoucí vynechání. Nic není skryté.

## Akce

`{"by": "a"|"b", "cell": i}` položení, `{"by": "a"|"b", "cell": -1}` vynechání (legální, jen když sedadlo nemá
jiný tah) a `{"by": "timeout"}`. `legalActions` vrací tahy vzestupně podle `cell`, nebo jen vynechání; sedadlo mimo
tah nemá žádnou akci. Ve vektoru `{"by": "a"|"b", "level": L}` = tah AI sedadla.

## Průběh

Pravidla v1 beze změny (`reversi.gtt.md`): `a` ↔ `player` (`x`), `b` ↔ `ai` (`o`). Začíná A (v UI ten, koho
vylosuje šipka). Po vynechání přechází tah na soupeře. Pravidla nepoužívají `rng` ze stavu.

## Konec a výsledek

Konec: plná deska, dvě vynechání po sobě, nebo sedadlo na tahu nemá žeton; víc žetonů vyhrává, shoda je remíza.

`{winner, score: {a, b}, stars, byCount, discs: {a, b}}`. `score.a = 10 × žetonů A` (v1 `score`), `score.b` obráceně.
`stars` (0–3) počítá v1 pro sedadlo A (výhra o `star3Margin` = 3★, jinak 2★, na `timeout` 1★); UI je ukáže jen
v `solo`, když člověk sedí na sedadle A. Vzdání (pauza → vlajka) zná jen UI.

## AI

Úrovně 1–5 jako v1 (negamax s alfa-beta do `aiDepth[level−1]`, náhodný tah s pravděpodobností `aiErrorPct`).
Hledání v1 je souměrné, takže `aiAction(s, seat, …)` hraje za kterékoli sedadlo na tahu; mimo tah je to chyba.
Proud: B `seed XOR 0x5BD1E995` (shodný s GTT), A `seed XOR 0x9E3779B9`. Nápověda volá úroveň `ai.hint_level`
s čerstvým proudem `seatAiPrng(seed XOR plies, seat)`, takže nemění tahy průvodce.

## Události

Pořadí v jednom tahu:

1. `moved` – sedadlo, `pieces: [cell]`, `cells: [cell]` (položený žeton)
2. `captured` – sedadlo, `pieces: [cell]`, `cells` = všechny otočené žetony vzestupně (jedna událost za tah)
3. `won` (sedadlo vítěze) nebo `draw` po konci; jinak `turnPassed` se sedadlem, které je teď na tahu

Vynechání dává jen `turnPassed` (sedadlo soupeře) s `detail: "pass"`, nebo `won`/`draw`, když jím hra skončí.
`timeout` dává jen `won`/`draw`.

## Naproti

- Deska bez textu, shora. Stůl se naklání k hráči na tahu (4.8), přehoupne se po dojezdu otáčení.
- Žetony leží na desce (třída C, 7.2), kreslí je kód: každá strana nese obličej jednoho týmu (barvy `color.team.*`).
  Obličej hledí k majiteli žetonu; varianta `turn` ho otočí k hráči na tahu.
- Otočení je animace: žeton se zúží podél osy, v půlce ukáže druhou stranu a zase se rozvine. Otáčí se postupně od
  položeného žetonu ven (`flip_stagger_ms` na pole). Položený žeton dopadne z mírného zvětšení.
- Legální pole hráče na tahu jsou malé tečky (ne u průvodce a během animace); poslední tah je podsvícený.
- Bez legálního tahu ukáže zástěra „nemáš kam táhnout“ a po `pass_ms` UI samo pošle vynechání. Průvodce vynechá sám.
- Rozlosování šipkou (seed): když začíná horní hráč, sedí na sedadle A pravidel (pohled se otočí, `flip`).
  Odveta prohodí, kdo začíná. Skrytá informace žádná. Pauza a výsledek ve dvou kopiích.

## Sloty

Žádné figurky: žetony jsou L0 z kódu v barvách týmů. Svět může později dodat obličeje týmů (role `token`, 9.2).

## Průvodce

Sova (`specs/guides.md`). Pravidla ani verze se kvůli průvodci nemění.

- **Tutoriál** (`content/games/reversi/tutorial.yaml`, `ReversiTutorial`): 5 kroků nad skutečnými pravidly.
  1 ukázka sevření a otočení, 2 hráč táhne na svítící pole, 3 ukázka otočení celé řady, 4 hráč otočí dvě řady
  jedním tahem, 5 hráč vezme roh. `setup {a, b, turn}`, `demo {by, at}`, `expect {by, at}`. Vynechání tahu
  tutoriál neukazuje (přijde samo a hra ho ohlásí).
- **Nápověda** (`explain`):
  - `safe` – tah do rohu (žeton v rohu už nikdo neotočí),
  - `block` – soupeř po tahu nemá kam táhnout,
  - `risk` – tah soupeři otevře roh, který předtím vzít nemohl,
  - `capture` – tah otočí aspoň 3 žetony,
  - `generic` – jinak (a u vynechání).
- **Komentáře** (`content/games/reversi/comments.yaml`): `captured`, `turnPassed.pass` (vynechání), `won`, `draw`;
  věty Režiséra jdou přes `guideCommentLine`.
- **Fér hra** (`specs/table.md` 4.9): nápovědy bez limitu a vrácení bez potvrzení dělá shell. Méně kamenů soupeře
  **nedává smysl**: začíná se pevnou čtveřicí uprostřed a kamenů se nedochází, takže od rozdílu 2 se nic navíc nemění.
