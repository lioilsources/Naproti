# Čtyři v řadě

**version: 2** · engine `board` · tahy `turns` · vektory `vectors/ctyri.json` (v2), `vectors/gtt/ctyri.json` (v1 z GTT)

Pravidla jsou převzatá z GTT beze změny (`specs/games/ctyri.gtt.md`, `packages/tg_ctyri/lib/src/rules.dart`).
Verze 2 je jen kontrakt v2 (`specs/README.md`): sedadla místo hráče a AI, události, pohled, důvod nápovědy.

## Účel

Mříž 7 sloupců × 6 řad pro dva u jednoho stolu, nebo sólo proti průvodci. Žeton dopadne na dno sloupce;
kdo první spojí čtyři (vodorovně, svisle, šikmo), vyhrává. Partie 3–5 minut, věk 5+.

## Config

`content/tuning.yaml` → `games.ctyri` (převzato z GTT `minigames.ctyri`); ve vektoru `{aiDepth, aiErrorPct, fastMoves}`.
Časový strop `time_cap_s` (300) měří UI a pak pošle `timeout`. Jen pro UI: `slide_s` (0,4) je doba, za kterou žeton
dojede na místo. Junior varianta není; mříž 7 × 6 je stejná na telefonu i tabletu.

Telefon: stůl 360 dp má 7 sloupců po 51 dp; po náklonu 16° má vzdálený sloupec aspoň 36 dp (`TableProjection.safeDeg`).

## Stav

```
{ board, turn, moves, over, winner, rng }
```

Jako v1, jen se jmény sedadel: `board` je 42 znaků, `a` žeton sedadla A, `b` sedadla B, `.` prázdná díra;
díra `i = r × 7 + c`, řádek 0 je otevřený konec, řádek 5 dno. `turn` je `"a"`|`"b"`; `moves` počítá tahy A;
`winner` je `""` za hry, pak `"a"`|`"b"`|`"draw"`. Nic není skryté.

## Akce

`{"by": "a"|"b", "col": c}` a `{"by": "timeout"}`. Ve vektoru `{"by": "a"|"b", "level": L}` = tah AI sedadla.
Táhne jen sedadlo na tahu, do sloupce s volnou dírou v řádku 0. A začíná vždy (v1); kdo fyzicky sedí na A, určí
rozlosování (4.7).

## Průběh

Pravidla v1 beze změny (`ctyri.gtt.md`): `a` ↔ `player`, `b` ↔ `ai`. Pravidla nepoužívají `rng` ze stavu.

## Konec a výsledek

`{winner, score: {a, b}, stars, moves}`. Vítěz dostane `(42 − počet žetonů) × 20` (vzorec v1 pro obě sedadla),
poražený i remíza 0. `stars` (0–3) počítá v1 pro sedadlo A; UI je ukáže jen v `solo`, když člověk sedí na A.
Vzdání (pauza → vlajka) zná jen UI.

## AI

Úrovně 1–5 jako v1 (negamax do `aiDepth`, chyba `aiErrorPct`). Hledání v1 je souměrné, takže
`aiAction(s, seat, …)` hraje za kterékoli sedadlo na tahu; mimo tah je to chyba. Proud: B `seed XOR 0x5BD1E995`
(shodný s GTT), A `seed XOR 0x9E3779B9`. Nápověda volá úroveň `ai.hint_level` s čerstvým proudem
`seatAiPrng(seed XOR počet žetonů, seat)`, takže nemění tahy průvodce.

## Události

Pořadí v jednom tahu:

1. `moved` – sedadlo, `pieces: [sloupec]`, `cells: [díra, kam žeton dopadl]`
2. `blocked` – žeton zabral díru, kde by soupeř hned spojil čtyři; `cells: [díra]`
3. `threatened` – hra běží a sedadlo má po tahu novou díru, kde příště spojí čtyři (dosažitelnou hned,
   tj. dopadovou); `cells` = všechny takové díry vzestupně
4. `won` (sedadlo vítěze, `cells` = vítězná řada vzestupně) nebo `draw` po konci; jinak `turnPassed`
   se sedadlem, které je teď na tahu

`timeout` dává jen `draw`.

## Naproti

- Mříž leží napříč stolem: dno je u pravé hrany (z pohledu A), otevřený konec u levé, sloupec pravidel je
  vodorovný pruh (sloupec 0 nahoře). Oba hráči tak vidí mříž z boku; žeton při tahu vklouzne zleva a zrychluje
  ke dnu (t²). Když rozlosování posadí A nahoru (`flip`), otočí se celá mříž o 180° (dno vlevo).
- Tah: dotyk kdekoli v pruhu sloupce (zvedne se prst). Stůl bere dotyk jen od sedadla na tahu, ne během
  dojezdu žetonu a přehoupnutí.
- Stůl se naklání k hráči na tahu (4.8). Žetony leží v mříži, promítají se s deskou.
- Vítězná čtveřice dostane kroužek, poslední dopad tečku. Skrytá informace žádná. Pauza a výsledek ve dvou kopiích.

## Sloty

Žeton s portrétem `pawn` obou týmů (9.2). L0: kruh v barvě týmu (`color.team.*`) s tmavším okrajem z kódu.
Mříž: `board` (tmavé pole = rám, okraj = dno).

## Průvodce

Sova (`specs/guides.md`). Pravidla ani verze se kvůli průvodci nemění.

- **Tutoriál** (`content/games/ctyri/tutorial.yaml`, `CtyriTutorial`): 5 kroků nad skutečnými pravidly. 1 ukázka
  dopadu žetonu, 2 hráč pustí žeton, 3 ukázka čtyř v řadě, 4 hráč dokončí čtyřku, 5 hráč zablokuje soupeřovu trojici.
  `setup {cols, turn}` (sedm řetězců, žetony sloupce ode dna), `demo {by, col}`, `expect {by, col, wins}`.
  V tutoriálu `CtyriSession.accept` pustí jen tah, který krok čeká.
- **Nápověda**: `score` (tah hned vyhrává), `block` (zabere soupeři vítěznou díru), `risk` (soupeř může hned potom
  vyhrát), `threat` (otevře vlastní vítěznou díru), jinak `safe`. Nápověda zvýrazní pruh sloupce.
- **Komentáře** (`content/games/ctyri/comments.yaml`): `blocked`, `threatened`, `won`, `draw`.
- **Fér hra** (`specs/table.md` 4.9): nápovědy bez limitu a vrácení bez potvrzení dělá shell. Méně kamenů soupeře
  **nedává smysl**: hra začíná prázdnou mříží a žetonů má každý dost (21), takže od rozdílu 2 se nic navíc nemění.
