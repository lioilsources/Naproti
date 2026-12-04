# Pexeso

**version: 1** · engine `cards` · tahy `turns` · vektory `vectors/pexeso.json`

## Účel

Pexeso pro dva: kartičky leží rubem nahoru, na tahu otočíš dvě, pár si bereš a hraješ znovu. Vyhrává víc párů.
Partie 3–8 minut podle velikosti, věk 5+. Kartičky jsou živé obrázky postav světa (NAPROTI_PLAN 7.5).

**Varianta pravidel (OVĚŘ ve dvou zdrojích, 5.4):** klasické Pexeso a anglické *Concentration* se shodují: pár = tah
navíc, nepár = kartičky zpět rubem a tah má soupeř; víc párů vyhrává, stejně = remíza. Zvoleno tak.

## Config

`content/tuning.yaml` → `games.pexeso`; ve vektoru `{cols, rows, aiMemory, aiRecallPct, timeCapS}`.

- Velikosti 4×4 (8 párů, junior), 4×6 (12), 6×6 (18). Default telefon 4×6, tablet 6×6 (`size_phone`, `size_tablet`).
  Kartička na telefonu 360 dp při 4 sloupcích: 80 dp; při 6 sloupcích 53 dp.
- `cols × rows` je sudé a nejvýš 36 (18 obrázků).

## Stav

```
{ cols, rows, cards: [obrázek], taken: ["" | "a" | "b"], open: [pozice], turn, pairs: {a, b}, run, flips,
  seen: [pozice], over, winner, rng }
```

- `cards[i]` je id obrázku 0–17 na pozici `i` (po řádcích, řádek 0 = strana B). Ids 0–13 = postavy světa, 14–17 = předměty
  (mapování dělá UI, viz Sloty).
- `open` jsou lícem nahoru otočené kartičky, které ještě nikdo nevzal: po prvním otočení jedna; po nepáru obě, dokud
  nepřijde další tah (pak se vrátí rubem).
- `seen` je pořadí všech otočení (pozice), z něj si „pamatuje" AI. Je veřejné: viděli ho oba.
- `run` je počet párů v řadě hráče na tahu. `rng` je stav PRNG po rozdání.
- Nic není skryté před jedním sedadlem; rub skrývá před oběma, a to řeší UI (líc se nekreslí).

## Akce

`{"by": "a"|"b", "card": i}` otočí kartičku `i` (rubem nahoru, nevzatou, ne už otevřenou v tomto tahu).
`{"by": "timeout"}` ukončí partii. Ve vektoru `{"by": "a"|"b", "level": L}` = tah AI (jedno otočení).

## Průběh

1. `init`: `pairs = cols × rows / 2`. Ze 18 obrázků se vybere `pairs` (`rng.shuffle` seznamu 0–17, prvních `pairs`),
   každý dvakrát, a celý balíček se zamíchá `rng.shuffle`. Začíná `a` (rozlosování dělá UI přes `flip`, 4.7).
2. První otočení tahu: když jsou v `open` dvě kartičky (po nepáru), nejdřív se vrátí rubem. Kartička jde do `open`
   a na konec `seen`.
3. Druhé otočení: kartička jde do `open` a `seen`. Shodný obrázek = pár: obě dostanou `taken = sedadlo`, `open = []`,
   `pairs[sedadlo]++`, `run++`, hraje znovu. Jiný obrázek = nepár: `open` zůstane se dvěma kartičkami, `run = 0`, tah
   přechází. `flips` počítá všechna otočení.
4. Konec, když jsou všechny kartičky vzaté, nebo po `timeout`.

## Konec a výsledek

`{winner, score: {a, b}, stars, pairs}`: `score` = počet párů, `winner` = víc párů, stejně = `draw`.
`stars` pro sedadlo A: prohra 0, remíza 1, výhra 2, výhra s aspoň 2/3 párů 3.

## AI

Paměť podle úrovně: `aiMemory[L-1]` různých pozic z konce `seen` (1–5: 2, 4, 6, 10, 36). Na každou z nich, od
nejnovější, padne jeden hod `ai.nextInt(100)`; pod `aiRecallPct[L-1]` (50, 65, 80, 90, 100) si ji AI vybaví, pokud
ještě leží na stole. Pak:

1. První otočení: zná-li obě kartičky páru (vybavené, nevzaté), otočí tu s nižší pozicí. Jinak otočí náhodnou
   nevybavenou nevzatou kartičku (`ai.nextInt`), a když žádná není, náhodnou nevzatou.
2. Druhé otočení: vybaví-li si druhou kartičku k otevřené, otočí ji. Jinak náhodnou nevybavenou (ne tu otevřenou),
   a když žádná není, náhodnou nevzatou neotevřenou.

Nápověda: úroveň `ai.hint_level` (5) s čerstvým proudem `seatAiPrng(seed XOR flips, sedadlo)`.

## Události

Pořadí v jednom otočení:

1. `moved` – sedadlo, `cells: [i]`, `pieces: [obrázek]`
2. po druhém otočení páru `matched` – `cells: [první, druhá]`, `pieces: [obrázek]`; při `run ≥ 2` navíc `streak`
   s `detail` = `run`; když sedadlu teď stačí jeden další pár k jisté výhře (a ještě ji nemělo), `nearWin`
3. po nepáru `mismatched` – `cells: [první, druhá]`
4. `won` / `draw` po konci; jinak `turnPassed`, když tah přešel

## Naproti

- Kartičky leží v mřížce na stole, každá se kreslí otočená k hráči na tahu (4.2: kartičky s jedním obrázkem se
  otáčejí). Stůl se naklání k hráči na tahu (4.8).
- Otočená dvojice zůstane vidět `reveal_ms`, pak se vrátí rubem (UI pošle další tah až po té době, nebo hned ťuknutím).
- Skrytá informace žádná; skóre (počet párů) v obou zástěrách, sebrané páry na hromádce v zástěře sedadla.

## Sloty

Pexeso 18 obrázků: 14 živých obrázků postav (ids 0–5 tým A `pawn, runner, heavy, sage, queen, king`, 6–11 tým B
totéž, 12 `critter`, 13 `racer`) a 4 předměty (14 míč, 15 puk, 16 kulička, 17 ryba). Chybějící obrázek: L0 kresba z kódu
(figurka L0 v rámečku, předmět jako tvar). Rub karty a rámeček ze slotu `cards` (9.2), jinak z kódu.

## Průvodce

Lišák (karty). Důvody nápovědy: `score` (zná pár), `generic`.

- **Tutoriál (8.1)** `content/games/pexeso/tutorial.yaml`, `PexesoTutorial`: malý stůl 4 × 2 s pevným rozdáním (krok smí
  dát `cols, rows, cards, taken, open, seen, turn`; UI kreslí mřížku podle `config` stavu). Kroky: průvodce otočí druhou kartu páru
  (pár patří tobě), nepár (otočí se zpět, hraje druhý, zapamatuj si), hráč najde zapamatovanou dvojici
  (`expect: {pair: true}`), za pár hraje znovu. Během tutoriálu není rozlosování, hodiny, AI ani komentáře; zástěra B ukazuje průvodce (`GuideSay`), špatný pokus nic nezmění, krok s `highlight: legal` rozsvítí tahy, které krok čeká.
- **Komentáře (8.3)** `comments.yaml`: `matched`, `mismatched`, `streak`, `nearWin`.
- **Fér hra (8.4, `handicap.cards`)**: otočit jde každá kartička, „hratelné“ karty tu nejsou. Zvýhodněnému na tahu
  (`e = handicapEdge ≥ highlight_from`) proto jemně svítí kartičky, které už někdo otočil a ještě leží na stole
  (`seen`, veřejné), průhlednost `highlight_alpha[e]`, barva `color.board.highlight`. Jen UI; pravidla a vektory beze
  změny. (Delší `reveal_ms` pro slabšího zamítnuto: odkrytí vidí oba.)
