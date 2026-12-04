# Dáma

**version: 3** · engine `board` · tahy `turns` · vektory `vectors/dama.json` (v3), `vectors/gtt/dama.json` (v1 z GTT)

Pravidla jsou převzatá z GTT beze změny (`specs/games/dama.gtt.md`, `packages/tg_dama/lib/src/rules.dart`).
Verze 2 je jen kontrakt v2 (`specs/README.md`): sedadla místo hráče a AI, události, pohled, důvod nápovědy.
Verze 3 přidává Fér hru: volitelný klíč `fewer` v configu (méně kamenů na začátku, viz Config a Průvodce).

## Účel

Česká dáma 8×8 pro dva u jednoho stolu, nebo sólo proti Sově. Povinné braní, dálková dáma. Partie 5–8 minut,
věk 6+.

## Config

`content/tuning.yaml` → `games.dama` (převzato z GTT `minigames.dama`); ve vektoru `{aiDepth, aiErrorPct, quietLimit, fastPlies}`
a volitelně `fewer: {a, b}` (v3): kolik kamenů sedadlo na začátku nemá, 0–4 (`maxFewer`). Sedadlo přijde o kameny ze své
zadní řady zleva, jak ji samo vidí: B o pole 0, 1, 2, 3, A o pole 31, 30, 29, 28 (`boardWithout`). Bez klíče jako v2.
Stav pak má navíc `fewer: {a, b}` (jen když není nulový).
Časový strop `time_cap_s` (480) měří UI a pak pošle `timeout`. Junior 6×6 (5.2) zatím není: pravidla GTT mají pevnou desku 8×8;
přijde jako verze 3 v M2.

Telefon: deska 8×8 na šířce 360 dp má pole 45 dp, po náklonu 16° má vzdálené pole aspoň 36 dp (`TableProjection.farCellMin`).

## Stav

```
{ board, turn, plies, quiet, over, winner, byMaterial, rng }
```

Jako v1, jen se jmény sedadel: `board` má `a`/`A` kámen a dámu sedadla A, `b`/`B` sedadla B, `.` prázdné;
`turn` je `"a"`|`"b"`; `winner` je `""` za hry, pak `"a"`|`"b"`|`"draw"`. Nic není skryté.

Pole 0–31 jsou tmavá pole po řádcích shora (řádek 0 = strana B). A je dole a táhne nahoru.

## Akce

`{"by": "a"|"b", "path": [z, na, …]}` a `{"by": "timeout"}`. Ve vektoru `{"by": "a"|"b", "level": L}` = tah AI sedadla.

## Průběh

Pravidla v1 beze změny (`dama.gtt.md`): `a` ↔ `player`, `b` ↔ `ai`. Pravidla nepoužívají `rng` ze stavu.

## Konec a výsledek

`{winner, score: {a, b}, stars, byMaterial, plies}`. `score.a = 100 × (12 − fewer.b − kusů B na desce)`, `score.b`
obráceně (vynechané kameny se nepočítají jako sebrané).
`stars` (0–3) počítá v1 pro sedadlo A; UI je ukáže jen v `solo`, když člověk sedí na sedadle A.
Vzdání (pauza → vlajka) zná jen UI; pravidla ho nevidí.

## AI

Úrovně 1–5 jako v1. Hledání v1 je souměrné, takže `aiAction(s, seat, …)` hraje za kterékoli sedadlo na tahu;
mimo tah je to chyba. Proud: B `seed XOR 0x5BD1E995` (shodný s GTT), A `seed XOR 0x9E3779B9`.
Nápověda volá úroveň `ai.hint_level` (5) s čerstvým proudem `seatAiPrng(seed XOR plies, seat)`, takže nemění tahy průvodce.

## Události

Pořadí v jednom tahu:

1. `moved` – sedadlo, `pieces: [z]`, `cells: path`
2. `captured` – za každý sebraný kus, `cells: [pole]`, rostoucí podle pole
3. `promoted` – kámen skončil na poslední řadě
4. `nearWin` – soupeři klesl počet kusů na 2 nebo méně (`nearWinPieces`) a hra běží
5. `won` (sedadlo vítěze) nebo `draw` po konci; jinak `turnPassed` se sedadlem, které je teď na tahu

`timeout` dává jen `won`/`draw`.

## Naproti

- Deska a pole bez textu, shora. Stůl se naklání k hráči na tahu (4.8), přehoupne se po dojezdu tahu.
- Figurky stojí čelem k majiteli (B otočené o 180°); varianta `turn` je otočí k hráči na tahu.
- Rozlosování šipkou (seed): když začíná horní hráč, sedí na sedadle A pravidel (pohled se otočí, `flip`).
  Odveta prohodí, kdo začíná.
- Skrytá informace žádná. Pauza a výsledek ve dvou kopiích.

## Sloty

`pawn` obou týmů, po proměně `king` (9.2). L0 je zástupná figurka z kódu.

## Průvodce

Sova (`specs/guides.md`).

- **Tutoriál** (`content/games/dama/tutorial.yaml`, `DamaTutorial`): 6 kroků nad skutečnými pravidly. 1 ukázka tahu
  kamenem, 2 hráč táhne, 3 ukázka povinného braní, 4 hráč skočí dvakrát za sebou, 5 hráč dojde na poslední řadu
  (proměna), 6 ukázka dálkové dámy. `setup {a, A, b, B, turn}`, `demo {by, path}`, `expect {by, from, to, capture}`.
  V tutoriálu `DamaSession.accept` pustí jen tah, který krok čeká.
- **Nápověda**: důvody `capture` (tah bere), `risk` (soupeř může kus hned sebrat), `develop` (proměna), `safe`, `generic`.
- **Komentáře** (`content/games/dama/comments.yaml`): `captured`, `promoted`, `nearWin`, `won`, `draw`; věty Režiséra jdou
  přes `guideCommentLine`.
- **Fér hra** (`specs/table.md` 4.9): nápovědy bez limitu a vrácení bez potvrzení dělá shell. Od rozdílu 2 začne
  silnější sedadlo bez `handicap.board.fewer_pieces[e]` kamenů (`fewer` v configu, v3). Dáma to snese: hraje se dál
  podle stejných pravidel, jen s menší armádou.
