# Mlýn

**version: 3** · engine `board` · tahy `turns` · vektory `vectors/mlyn.json` (v3), `vectors/gtt/mlyn.json` (v1 z GTT)

Pravidla jsou převzatá z GTT beze změny (`specs/games/mlyn.gtt.md`, `packages/tg_mlyn/lib/src/rules.dart`).
Verze 2 je jen kontrakt v2 (`specs/README.md`): sedadla místo hráče a AI, události, pohled, důvod nápovědy.
Verze 3 přidává Fér hru: volitelný klíč `fewer` v configu (méně kamenů v ruce, viz Config a Průvodce).

## Účel

Mlýn s devíti kameny pro dva u jednoho stolu, nebo sólo proti Sově. Kladení, posun, se třemi kameny skákání;
uzavřený mlýn bere soupeři kámen. Partie kolem 6 minut, věk 6+.

## Config

`content/tuning.yaml` → `games.mlyn` (převzato z GTT `minigames.mlyn`); ve vektoru
`{aiDepth, aiErrorPct, quietLimit, flying, star3Pieces}` a volitelně `fewer: {a, b}` (v3): o kolik kamenů má sedadlo
v ruce méně než 9, 0–3 (`maxFewer`; šest kamenů stačí na mlýny i na běžný konec). Bez klíče jako v2. Stav pak má
navíc `fewer: {a, b}` (jen když není nulový). Kladení končí pro každé sedadlo, až mu dojde ruka; kdo už nemá co
klást, posouvá (pravidla v1 to tak dělají vždy). Časový strop `time_cap_s` (480) měří UI a pak pošle `timeout`.

Deska: 24 bodů na mřížce 7 × 7. Telefon: na šířce 360 dp je krok mřížky 51 dp, takže i po náklonu
zůstává vzdálený bod nad `cell_min_tilted_dp` (`TableProjection.safeDeg` s krokem `side / 7`).

## Stav

```
{ board, hand: {a, b}, turn, plies, quiet, over, winner, byPieces, rng }
```

Jako v1, jen se jmény sedadel: `board` má `a` kámen sedadla A, `b` sedadla B, `.` prázdný bod; `hand` = kameny ke
kladení; `turn` je `"a"`|`"b"`; `winner` je `""` za hry, pak `"a"`|`"b"`|`"draw"`. Nic není skryté.

Body 0–23 jako v1 (`mlyn.gtt.md`, „Deska“): řada 0 mřížky je strana B, A sedí dole. Bod `p` a `23 − p` leží
naproti sobě přes střed, takže deska vypadá z obou stran stejně.

## Akce

`{"by": "a"|"b", "from": f, "to": t, "remove": r}` (`from = −1` kladení, `remove = −1` nic nebere) a `{"by": "timeout"}`.
Ve vektoru `{"by": "a"|"b", "level": L}` = tah AI sedadla.

## Průběh

Pravidla v1 beze změny: `a` ↔ `player`, `b` ↔ `ai`. Začíná vždy sedadlo A; kdo z lidí sedí na A, určí rozlosování.
Pravidla nepoužívají `rng` ze stavu.

UI skládá jednu akci z ťuknutí: kladení = ťuknutí na prázdný bod; posun = ťuknutí na vlastní kámen a na cíl
(nebo tah prstem z kamene na cíl); když tah uzavře mlýn a je víc kamenů k odebrání, kámen zůstane stát na cíli,
soupeřovy kameny k odebrání se orámují a další ťuknutí vybere jeden. Jediná možnost se zahraje hned.

## Konec a výsledek

`{winner, score: {a, b}, stars, byPieces, plies}`. `score.a = 100 × (9 − fewer.b − kamenů B na desce a v ruce)`,
`score.b` obráceně (vynechané kameny se nepočítají jako sebrané).
`stars` (0–3) počítá v1 pro sedadlo A; UI je ukáže jen v `solo`, když člověk sedí na sedadle A.
Vzdání (pauza → vlajka) zná jen UI; pravidla ho nevidí.

## AI

Úrovně 1–5 jako v1. Hledání v1 hraje za stranu na tahu, takže `aiAction(s, seat, …)` hraje za kterékoli sedadlo na
tahu; mimo tah je to chyba. Proud: B `seed XOR 0x5BD1E995` (shodný s GTT), A `seed XOR 0x9E3779B9`.
Nápověda volá úroveň `ai.hint_level` (5) s čerstvým proudem `seatAiPrng(seed XOR plies, seat)`, takže nemění tahy průvodce.

## Události

Pořadí v jednom tahu:

1. `moved` – sedadlo, `pieces: [z]` (při kladení prázdné), `cells: [na]` při kladení, jinak `[z, na]`;
   `detail`: `place`, `slide` (sousední bod) nebo `fly` (skok)
2. `scored` – tah uzavřel mlýn: `pieces: [na]`, `cells` = body mlýna (první v pořadí mlýnů v1, který obsahuje `na`),
   `detail: mill`
3. `captured` – `remove ≥ 0`: `pieces: [na]`, `cells: [remove]`
4. `nearWin` – soupeři klesl počet kamenů (deska + ruka) na 3 nebo méně (`nearWinStones`) a hra běží
5. `won` (sedadlo vítěze) nebo `draw` po konci; jinak `turnPassed` se sedadlem, které je teď na tahu

`timeout` dává jen `won`/`draw`.

## Naproti

- Deska bez textu: tři čtverce se spojnicemi a 24 body, kreslí kód (L0, barvy z `design/tokens.json`).
- Stůl se naklání k hráči na tahu (4.8), přehoupne se po dojezdu tahu.
- Kameny jsou figurky čelem k majiteli (B otočené o 180°); varianta `turn` je otočí k hráči na tahu.
  Kladená figurka seskočí na bod, posunutá přejde, odebraná po dopadu zmizí.
- Kameny v ruce leží v zástěře každého hráče (u jeho okraje), skóre = kameny na desce.
- Rozlosování šipkou (seed): když začíná horní hráč, sedí na sedadle A pravidel (pohled se otočí, `flip`).
  Odveta prohodí, kdo začíná.
- Skrytá informace žádná. Pauza a výsledek ve dvou kopiích.

## Sloty

`pawn` obou týmů (9.2). L0 je zástupná figurka z kódu.

## Průvodce

Sova (`specs/guides.md`).

- **Tutoriál** (`content/games/mlyn/tutorial.yaml`, `MlynTutorial`): 6 kroků nad skutečnými pravidly. 1 ukázka
  kladení, 2 hráč položí kámen, 3 ukázka mlýna a braní, 4 hráč udělá mlýn, 5 ukázka posunu po čáře, 6 hráč se třemi
  kameny skočí do mlýna. `setup {a, b, handA, handB, turn}`, `demo {by, from, to, remove}`,
  `expect {by, from, to, place, mill}`. V tutoriálu `MlynSession.accept` pustí jen akci, kterou krok čeká.
- **Nápověda**: `capture` (tah uzavře mlýn), `block` (zaplní bod, kde soupeř má dva v mlýně), `risk` (soupeř hned
  může uzavřít mlýn), `threat` (tah vytvoří novou dvojici s volným třetím bodem), `safe`, `generic` (tah končí hru).
- **Komentáře** (`content/games/mlyn/comments.yaml`): `scored.mill`, `captured`, `nearWin`, `draw`; věty Režiséra jdou
  přes `guideCommentLine`.
- **Fér hra** (`specs/table.md` 4.9): nápovědy bez limitu a vrácení bez potvrzení dělá shell. Od rozdílu 2 má
  silnější sedadlo v ruce o `handicap.board.fewer_pieces[e]` kamenů méně (`fewer` v configu, v3).
