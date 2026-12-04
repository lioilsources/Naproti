# Piškvorky

**version: 3** · engine `board` · tahy `turns` · vektory `vectors/piskvorky.json` (v3), `vectors/gtt/piskvorky.json` (v2 z GTT)

Pravidla jsou převzatá z GTT beze změny (`specs/games/piskvorky.gtt.md` verze 2, `packages/tg_piskvorky/lib/src/rules.dart`).
Verze 3 je kontrakt v2 (`specs/README.md`): sedadla, události, pohled, důvod nápovědy, AI pro obě sedadla. Navíc
umí kratší vítěznou řadu pro junior variantu (`line`); s `line = 5` je to přesně GTT v2.

## Účel

Kdo první postaví pět svých kamenů v řadě (vodorovně, svisle, šikmo), vyhrává. Dva u jednoho stolu, nebo sólo proti
Sově. Partie 3–8 minut, věk 5+; junior 3 × 3 a tři v řadě (1–2 minuty).

## Config

`content/tuning.yaml` → `games.piskvorky` (převzato z GTT, klíče GTT beze změny významu); ve vektoru
`{size, line?, aiErrorPct, defensePct, fastMoves}`, `line` chybí = 5.

| klíč | význam | default |
|---|---|---|
| `size` | strana desky, když se pole vejdou (tablet) | 15 |
| `size_phone` | strana desky, když by pole `size` byla menší než `table.cell_min_dp` (4.1) | 9 |
| `size_junior`, `line_junior` | junior: deska a délka vítězné řady | 3, 3 |
| `ai_error_pct`, `defense_pct`, `fast_moves` | jako GTT | |
| `time_cap_s` | časový strop (UI pak pošle `timeout`) | 480 |

**Telefon / tablet:** stůl má stranu `min(W, H − 2 × apronMin)`. Když `strana ÷ size ≥ cell_min_dp`, hraje se `size`,
jinak `size_phone`. Telefon 360–400 dp tak dostane 9 × 9 (pole 40–44 dp), tablet 15 × 15 (pole ≥ 50 dp). Náklon hlídá
`TableProjection.safeDeg` (vzdálené pole aspoň `cell_min_tilted_dp`). Junior volí rodič (parametr hry), ne zařízení.

## Stav

```
{ board, turn, moves, over, winner, rng }
```

Jako v2, jen se jmény sedadel: `board` má `a` (kámen A, GTT `x`), `b` (kámen B, GTT `o`), `.` prázdné; pole
`i = r × size + c`, řádek 0 u sedadla B. `turn` `"a"`|`"b"`; `moves` = tahy sedadla A; `winner` `""` za hry, pak
`"a"`|`"b"`|`"draw"`. Začíná A. Nic není skryté.

## Akce

`{"by": "a"|"b", "cell": i}` – kámen na prázdné pole sedadlem na tahu. `{"by": "timeout"}`.
Ve vektoru `{"by": "a"|"b", "level": L}` = tah AI sedadla.

## Průběh

Pravidla v2 beze změny (`piskvorky.gtt.md`): `a` ↔ `player`, `b` ↔ `ai`. Pravidla nepoužívají `rng` ze stavu.
Při `line < 5` po tahu GTT: když položený kámen tvoří řadu délky ≥ `line` (4 směry přes položené pole), táhnoucí
vyhrává (`over`, `winner`, `turn` zůstane), i když tím zaplnil poslední pole (výhra má přednost před remízou).

## Konec a výsledek

`{winner, score: {a, b}, stars, moves}`. Vítěz má `score = (size² − počet kamenů) × 10` (vzorec GTT pro obě
sedadla), poražený 0, remíza 0 : 0. `stars` (0–3) počítá v2 pro sedadlo A; UI je ukáže jen v `solo`.
Vzdání (pauza → vlajka) zná jen UI.

## AI

Úrovně 1–5 jako v2. AI GTT hraje značkou sedadla na tahu, takže `aiAction(s, seat, …)` hraje za kterékoli sedadlo;
mimo tah je to chyba. Proud: B `seed XOR 0x5BD1E995` (shodný s GTT), A `seed XOR 0x9E3779B9`.
Při `line < 5` stejné kroky 1–4 jako v2 (stejná losování proudu), jen kroky 2 a 3 hledají řadu délky ≥ `line`.
Nápověda: úroveň `ai.hint_level` (5) s čerstvým proudem `seatAiPrng(seed XOR počet tahů, sedadlo)`.

## Události

Pořadí v jednom tahu (7.3):

1. `moved` – sedadlo, `cells: [pole]` (položení kamene)
2. `blocked` – kámen obsadil pole, kterým by soupeř dokončil řadu
3. `nearWin` – táhnoucí teď má pole, kterým by řadu dokončil, a před tahem žádné neměl; `cells` = ta pole vzestupně
   (jen když hra běží)
4. `won` (sedadlo vítěze, `cells` = vítězná řada vzestupně) nebo `draw` po konci; jinak `turnPassed` se sedadlem na tahu

`timeout` dává jen `draw`.

## Naproti

- Čtverečkovaný papír shora, bez textu; stůl se naklání k hráči na tahu (4.8), přehoupne se po dopadu kamene.
- Kameny jsou žetony (třída C, 7.2) v barvách týmů, středově souměrné (A křížek, B kroužek v kotouči), takže se
  neotáčejí a čtou se stejně z obou stran i bez barvy.
- Dotyk: když je pole menší než `table.button_dp`, první ťuk pole vybere (průsvitný kámen, v zástěře „Ťukni ještě
  jednou“) a druhý ťuk na totéž pole kámen položí (GTT UI, velké prsty); jiné pole výběr přesune. Větší pole
  (junior) stačí ťuknout jednou.
- Poslední kámen podbarvený, vítězná řada podbarvená a přeškrtnutá.
- Rozlosování šipkou (seed), odveta prohodí, kdo začíná. Pauza a výsledek ve dvou kopiích. Vrácení tahu jako dáma.

## Sloty

Žádné povinné: kameny kreslí kód (L0) z `design/tokens.json` (`team.*`, `board.*`). Později žeton s portrétem `pawn`
(9.2). Avatar v zástěře: `king`.

## Průvodce

Sova (`specs/guides.md`). Pravidla ani verze se kvůli průvodci nemění.

- **Tutoriál** (`content/games/piskvorky/tutorial.yaml`, `PiskvorkyTutorial`): 5 kroků nad skutečnými pravidly
  (pět v řadě). 1 ukázka položení kamene, 2 hráč položí kámen, 3 ukázka pětice, 4 hráč dokončí pětici, 5 hráč
  zablokuje soupeřovu čtveřici. Pole jsou `[řádek, sloupec]` prostředních 9 × 9 polí desky (řádek 0 u B), takže
  stejný skript platí pro `size_phone` (9) i `size` (15). `setup {a, b, turn}`, `demo {by, at}`, `expect {by, at,
  wins}`. Junior (3 × 3, tři v řadě) tutoriál nemá. V tutoriálu `PiskvorkySession.accept` pustí jen tah, který krok čeká.
- **Nápověda**: `block` (soupeř by tím polem vyhrál), `threat` (po tahu máš vítězné pole), `generic` (vítězný tah
  a ostatní).
- **Komentáře** (`content/games/piskvorky/comments.yaml`): `blocked`, `nearWin`, `won`, `draw`.
- **Fér hra** (`specs/table.md` 4.9): nápovědy bez limitu a vrácení bez potvrzení dělá shell. Méně kamenů soupeře
  **nedává smysl**: hra začíná prázdnou deskou, kamenů je neomezeně, takže od rozdílu 2 se nic navíc nemění.
