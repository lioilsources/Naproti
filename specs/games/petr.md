# Černý Petr

**version: 1** · engine `cards` · tahy `turns` · vektory `vectors/petr.json`

## Účel

Obrázkové páry a jeden Černý Petr. Na tahu si naslepo vytáhneš kartu z ruky soupeře; pár hned odložíš. Kdo na konci
drží Petra, prohrál. Partie 2–5 minut, věk 5+. Skrytá ruka přes kukátko a výběr naslepo (NAPROTI_PLAN 4.4).

**Varianta pravidel (OVĚŘ ve dvou zdrojích, 5.4):** česká „Černý Petr" (balíček párů a jedna karta Petra) a anglická
*Old Maid* se shodují: rozdá se vše, páry se odkládají, tahá se naslepo od souseda, prohrává držitel liché karty.
Liší se, kdo kartu do páru odkládá a zda smí držitel ruku přeskládat. Zvoleno pro děti: páry se odkládají **samy**
(hned po rozdání i po každém tahu) a ruku smí kdokoli **zamíchat** (jednou mezi dvěma taháními, pravidlo `shuffle`).

## Config

`content/tuning.yaml` → `games.petr`; ve vektoru `{pairs, aiAvoidPct, aiShuffleLevel}`.

- `pairs` 2–17 párů (default 12, tj. 25 karet; po rozdání asi 13 karet a 7 tahání, 8 párů jen 5 tahání). Junior varianta není potřeba (stačí méně párů).
- UI: `strip_share` (výška pásu ruky na kraji stolu), `time_cap_s`.

## Stav

```
{ pairs, hands: {a: [karta], b: [karta]}, discards: {a: [obrázek], b: [obrázek]}, turn, draws,
  shuffled: {a, b}, knows, over, winner, rng }
```

- Karta je id obrázku 0–17 (jako pexeso, `tilePicture`); **8 = Černý Petr** (`heavy` týmu B), páry ho nikdy nemají.
- `hands.x` je ruka sedadla x v jeho pořadí (index 0 vlevo z pohledu majitele). `discards.x` odložené páry (obrázek).
- `shuffled.x`: sedadlo x už zamíchalo od posledního tahání. `knows`: `""`, nebo sedadlo, které ví, kde v ruce soupeře
  je Petr (Petra soupeři samo dalo a soupeř od té doby nemíchal). Je to veřejné: oba vidí, kdo komu Petra dal.
- **Skryté:** identity karet v ruce soupeře. `view(s, x)` ukáže vlastní ruku, cizí jen jako `-1` v počtu karet,
  vynechá `rng` a přidá `peterAt` = index Petra v ruce soupeře, když `knows = x`, jinak `-1`. `view(s, null)` skryje obě.

## Akce

- `{"by": "a"|"b", "op": "draw", "card": i}` – sedadlo na tahu vytáhne kartu `i` z ruky soupeře.
- `{"by": "a"|"b", "op": "shuffle"}` – sedadlo zamíchá svou ruku; smí kdykoli za hry (i když není na tahu), když má
  aspoň 2 karty a `shuffled` ještě nemá.
- `{"by": "timeout"}` – konec, remíza. Ve vektoru `{"by": "a"|"b", "level": L}` = AI: na tahu tahá, jinak míchá.

Pořadí `legalActions`: tahání podle `i` vzestupně, pak míchání.

## Průběh

1. `init`: `r = Prng(seed)`. Obrázky 0–17 bez 8 → `r.shuffle`, prvních `pairs`. Balíček = každý obrázek dvakrát a 8,
   `r.shuffle`. Rozdává se po jedné od B: karta `k` sudá → B, lichá → A (B má o kartu víc). Pak se odloží páry
   v ruce A, potom B. `turn = a` (rozlosování dělá UI). `rng = r.state`.
2. **Odložení párů** v ruce: od indexu 0; když karta `i` (ne Petr) má dvojče na `j > i`, obě se odeberou (nejdřív `j`)
   a obrázek jde na konec `discards`; jinak `i++`. Ruka pak nemá žádný pár.
3. **Tahání:** karta `i` z ruky soupeře jde na konec ruky tahajícího. Je-li to Petr, `knows = soupeř`. Jinak má-li
   tahající dvojče, obě karty se odloží. Pak `shuffled = {a: false, b: false}`, `draws += 1`, tah přechází.
4. **Míchání:** `r = Prng(rng)`, `r.shuffle` ruky, `rng = r.state`, `shuffled.x = true`; bylo-li `knows` soupeř x,
   `knows = ""`. Tah se nemění.
5. Konec, když je některá ruka prázdná (druhá pak drží jen Petra), nebo po `timeout`.

## Konec a výsledek

`{winner, score: {a, b}, stars, pairs: {a, b}, draws}`: vítěz je sedadlo bez Petra; `score` = 1 vítězi, 0 poraženému;
po `timeout` remíza 0 : 0. `pairs` = počet odložených párů. `stars` pro A: výhra 3, remíza 1, prohra 0.

## AI

Rozhoduje jen z `view(s, sedadlo)`:

- **Tahání** (na tahu): když zná `peterAt ≥ 0`, soupeř má aspoň 2 karty a `ai.nextInt(100) < aiAvoidPct[L-1]`
  (0, 0, 60, 85, 100), vybere `k = ai.nextInt(n − 1)` mezi ostatními (`k ≥ peterAt` → `k + 1`). Jinak
  `ai.nextInt(n)`. Úrovně 1–2 tedy tahají čistě naslepo, od 3 si pamatují, kam Petr odešel.
- **Míchání** (není na tahu): UI se ptá `aiWantsShuffle`: úroveň `≥ aiShuffleLevel` (2), míchat smí a soupeř ví,
  kde je Petr (`knows` = soupeř). `aiAction` sedadla mimo tah vrací míchání.
- Nápověda: úroveň `ai.hint_level` s proudem `seatAiPrng(seed XOR draws, sedadlo)`.

## Události

1. `moved` – sedadlo, `cells: [i]` (pozice v ruce soupeře); u míchání `detail: "shuffle"` bez `cells`
2. `missed` – tahající vytáhl Petra, `detail: "peter"`
3. `matched` – sedadlo odložilo pár, `pieces: [obrázek]`
4. `won` (vítěz) nebo `draw` po konci; jinak po tahání `turnPassed`

## Naproti

- Ruka každého leží rubem v pásu na jeho kraji stolu (`PeekHand`, `strip_share` výšky stolu; v zástěře je na ni
  málo místa) a otáčí se s ním (`RotatedBox` u B v `naproti`). Přidržením si ji prohlédne; průvodce v sólu nikdy.
- Výběr naslepo: uprostřed stolu leží rubem velké karty ruky, ze které se tahá, ve stejném pořadí jako v pásu
  majitele. Ťukne jen hráč na tahu (`SeatPointerRouter`). Majitel mezitím smí kukat i míchat (tlačítko v jeho pásu).
- Odložené páry: poslední pár každého sedadla lícem u jeho strany středu, počet párů v zástěře. Stůl se naklání
  k hráči na tahu (4.8), karty uprostřed se kreslí natočené k němu.

## Sloty

Kartičky `tiles` jako pexeso (17 obrázků bez 8); Černý Petr = `heavy` týmu B (9.2) v tmavém rámečku
`color.petr.*`. Rub a rámeček z kódu (`card_kit`), později ze slotu `cards`.

## Průvodce

Lišák (karty). Důvody nápovědy: `safe` (vyhne se známému Petrovi), `risk` (tam je Petr), `generic`.

- **Tutoriál (8.1)** `content/games/petr/tutorial.yaml`, `PetrTutorial`: pevné ruce (`a, b, turn, knows`). Kroky:
  kukátko (podívej se do ruky), vytáhni kartu (pár se odloží sám), průvodce si vytáhne Černého Petra, hráč ví, kde
  Petr je, a vytáhne jinou kartu (`expect: {peter: false}`), průvodce ví, kde je hráčův Petr, hráč zamíchá. `legal`
  dává tahy obou sedadel (míchat smí i ten, kdo není na tahu). Během tutoriálu není rozlosování, hodiny, AI ani komentáře; zástěra B ukazuje průvodce (`GuideSay`), špatný pokus nic nezmění, krok s `highlight: legal` rozsvítí tahy, které krok čeká.
- **Komentáře (8.3)** `comments.yaml`: `missed.peter`, `matched`, `moved.shuffle`, `won`.
- **Fér hra (8.4)**: druh `cards`, ale tahá se naslepo: hratelná je každá karta soupeře a zvýraznit „dobrou“ by
  prozradilo skrytou ruku. Handicap proto nedělá nic navíc kromě obecného (nápovědy bez omezení; nápověda `safe`
  zvýhodněnému říká, kde Petr je, když to ví).
