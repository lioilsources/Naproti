# Kdo dřív

**version: 2** · engine `arcade` · tahy `simultaneous` · vektory `vectors/kdodriv.json`

## Účel

Souboj v rychlosti reakce: 7 kol krátkých výzev (probuď figurku, najdi zvíře, kolik je kuliček). Kdo první ťukne
správně, má bod; kdo ťukne moc brzy nebo špatně, dá bod soupeři. Partie 2–3 minuty, věk 5+.

**Varianta pravidel:** hra je nová (plán 5.2 #48), originál, který by šlo ověřit ve dvou zdrojích, nemá. Princip
„předčasný start = trest“ odpovídá pravidlu chybného startu ve sprintu (pravidla atletiky) a běžným dětským reakčním
hrám typu „kdo dřív plácne“; z nich je převzato jen to, že trest je bod pro soupeře (ne vyloučení), aby hra pro
5leté zůstala vlídná. Rozhodnutí o remíze (prodloužení) je vlastní, viz „Konec a výsledek“.

## Config

`content/tuning.yaml` → `games.kdodriv`; ve vektoru
`{rounds, extraRounds, kinds, waitMin, waitMax, goTicks, showTicks, cells, animals, countMin, countMax, choices,
aiErrorPct, starLead, delay}`.

- `rounds` 7 kol; `extraRounds` nejvýš 3 kola prodloužení při rovnosti.
- `kinds` druhy výzev, ze kterých se losuje: 0 = probuzení, 1 = najdi zvíře, 2 = kuličky (default všechny).
- `waitMin`..`waitMax` tiky čekání před výzvou (`tick_hz` 10 → 1,5–4,5 s); `goTicks` jak dlouho výzva čeká na ťuk;
  `showTicks` ukázání výsledku kola.
- `cells` počet zvířat v mřížce (9 = 3 × 3, junior `cells_junior` 6 = 3 × 2), `animals` počet druhů zvířat (8).
- `countMin`..`countMax` počet kuliček (junior `count_max_junior`), `choices` tlačítek s čísly (junior
  `choices_junior` 3).
- `delay` `[A, B]` tiky fáze `go`, než sedadlo výzvu uvidí (v2, Fér hra); chybí = `[0, 0]`. UI ho počítá
  z `handicap.postreh.delay_ms[e]` × `tick_hz` ÷ 1000 pro silnější sedadlo (soupeř zvýhodněného), slabší má 0.
- Telefon i tablet stejně; stůl obdélník s poměrem `table_aspect`, každá polovina patří jednomu hráči.

## Stav

```
{ round, extra, kind, phase, left, grid, target, count, options, look, score: {a, b},
  last: {seat, pick, outcome}, tick, over, rng }
```

- `round` číslo běžícího kola od 1; `extra` kolik kol prodloužení už začalo.
- `kind` `"wake"`, `"find"` nebo `"count"`; `phase` `"ready"` (čeká se), `"go"` (výzva platí), `"done"` (ukazuje se
  výsledek); `left` tiky do konce fáze.
- `grid` zvířata mřížky (čísla druhů, index = políčko), `target` hledaný druh; u jiných druhů `[]` a −1.
- `count` počet kuliček (jinak −1), `options` čísla na tlačítkách vzestupně (jinak `[]`); `look` rozmístění kuliček.
- `last` výsledek posledního kola: `seat` kdo ťukl (`""`, když nikdo), `pick` co, `outcome` `"win"`, `"wrong"`,
  `"early"` nebo `"none"` (nikdo nestihl); na začátku `{"", -1, "none"}`.
- Skryté pro oba: `rng`; ve fázi `ready` navíc `grid`, `target` a `count` (výzva ještě není vidět).

## Akce

- `{"by": "a"|"b", "op": "tap", "pick": p}` – ťuk na vlastní polovině. `pick`: u `wake` 0 (figurka), u `find` index
  políčka mřížky, u `count` index tlačítka. Smí ve fázi `ready` i `go` (v `ready` je to předčasný ťuk), ne v `done`
  a po konci. `legalActions` = všechny `pick` vzestupně.
- `{"by": "clock", "op": "tick", "n": k}` – `k ≥ 1` tiků; každý tik se vyhodnotí zvlášť.
- `{"by": "timeout"}` – vypršel strop `time_cap_s` (měří UI).
- Ve vektoru `{"by": "a"|"b", "level": L}` = ťuk AI.

## Průběh

- `init`: `rng = Prng(seed)`, skóre 0:0, `round = 1`, pak **rozdání kola**.
- **Rozdání kola** (pořadí volání rng): `kind = kinds[nextInt(|kinds|)]`; `left = waitMin + nextInt(waitMax − waitMin
  + 1)`; `phase = ready`. Pak podle druhu:
  - `find`: `target = nextInt(animals)`, `spot = nextInt(cells)`; pro každé políčko `i ≠ spot` vzestupně
    `v = nextInt(animals − 1)`, `v ≥ target` → `v + 1`; `grid[spot] = target`. Hledané zvíře je v mřížce právě jednou.
  - `count`: `count = countMin + nextInt(countMax − countMin + 1)`, `lo = max(1, count − nextInt(choices))`,
    `options = lo .. lo + choices − 1`.
  - nakonec u všech druhů `look = nextU32()`.
- Tik (`tick += 1`, `left −= 1`); když `left` dojde na 0:
  - `ready` → `go`, `left = goTicks` (figurka se probudí, ukáže se mřížka nebo kuličky);
  - `go` → nikdo nestihl: `done`, `left = showTicks`, `last = {"", −1, "none"}`, bod nikdo;
  - `done` → konec partie (viz níže), jinak `round += 1` (v prodloužení i `extra += 1`) a rozdání kola.
- Sedadlo **vidí výzvu** ve fázi `go`, když `goTicks − left ≥ delay` sedadla (v2); s `delay` 0 hned.
- Ťuk ve `ready` nebo v `go`, kdy sedadlo výzvu ještě nevidí: **předčasný**, bod soupeři, `outcome = early`. Ťuk v `go`: správný (`wake` vždy; `find`
  `grid[pick] == target`; `count` `options[pick] == count`) = bod sobě, `win`; jinak bod soupeři, `wrong`.
  Po každém ťuku `phase = done`, `left = showTicks`, `last = {seat, pick, outcome}`. Ťuky obou ve stejném tiku
  rozhodne pořadí akcí; druhý už je nelegální (UI ho zahodí).

## Konec a výsledek

Na konci fáze `done`: když `round ≥ rounds` a skóre se liší → konec. Když je rovnost a `extra < extraRounds` →
kolo prodloužení (první bod rozhodne). Rovnost po všech prodlouženích → konec, remíza. `timeout` končí hned.
`{winner, score: {a, b}, stars, rounds}` (`rounds` = odehraná kola). Hvězdy pro A: náskok `d = a − b`;
`d ≥ starLead[0]` → 3, `d ≥ starLead[1]` → 2, jiná výhra 1, remíza 1, prohra 0.

## AI

Úroveň L, bez hledání (rozpočet 0). UI čeká od začátku `go` reakční dobu: u `wake` `ai_react_ms[L−1]`, u `find`
a `count` `ai_find_ms[L−1]`, obojí `± ai_jitter_ms`; pak zavolá `aiAction`. U `wake` může UI s pravděpodobností
`ai_early_pct[L−1]` (z proudu reakcí UI) zavolat `aiAction` už ve `ready` v náhodném tiku čekání. `aiAction`:
ve `ready` (a v `go`, dokud sedadlo výzvu nevidí) vrátí ťuk 0 (předčasný); v `go` u `wake` ťuk 0; u `find` a `count` vezme `ai.nextInt(100)`, a když je menší
než `aiErrorPct[L−1]`, ťukne na `others[ai.nextInt(|others|)]` (špatné indexy vzestupně), jinak na správný index.
Nápověda (jen `find` a `count` v `go`): rozsvítí správné políčko nebo tlačítko na `hint_ms`; `explain` dává `score`
za správný ťuk, `risk` za špatný nebo předčasný.

## Události

1. Správný ťuk: `scored` (sedadlo, `cells: [pick]`, `detail` = druh výzvy).
2. Špatný nebo předčasný ťuk: `mismatched` (kdo ťukl, `cells: [pick]`, `detail` `wrong` | `early`), pak `scored`
   (soupeř, `detail` `gift`).
3. Výzva vypršela: `missed` (bez sedadla).
4. Konec partie: `won` (sedadlo) nebo `draw` – u tiku, který ukončí `done` posledního kola, nebo u `timeout`.

## Naproti

- Stůl rovně (hra S), rozdělený čárou na dvě poloviny. Každý hráč má vlastní kopii téže výzvy (stejný seed)
  ve své polovině, otočenou k sobě (`SeatTransform`; v `solo` a `loutky` se horní polovina jen posune, nic se neotáčí).
- `wake`: uprostřed poloviny spí figurka (klip `sleep`, bublina spánku), po `go` poskočí (`hop`) a kouká. Ťuk na ni.
- `find`: u středové čáry rámeček s hledaným zvířetem, pod ním mřížka; ve `ready` jsou políčka zakrytá.
- `count`: kuličky (pohled shora) v misce v horní části poloviny, u hrany hráče řada tlačítek s číslicí a tečkami
  pod ní. Ve `ready` je miska prázdná. Rozmístění (`kdodrivMarbles`, čisté, stejné pro oba): `r = Prng(look)`,
  `shuffle` míst mřížky 4 × 3, prvních `count` míst, pro každé `jx = nextInt(41) − 20`, `jy = nextInt(41) − 20`
  (posun v procentech místa).
- Dotyk `HalfTouch`: prst patří polovině, kde začal; ťuk mimo cíl nic nedělá. Text jen v zástěře.
- Po kole se v obou polovinách ukáže, kdo bral (správné políčko svítí, předčasný ťuk zčervená).
- Nic skrytého před soupeřem; `view` skrývá `rng` a ve `ready` obsah výzvy (pro sedadlo i v `go`, dokud ji
  nevidí). Polovina, které `delay` výzvu ještě drží, se kreslí jako ve `ready`.

## Sloty

Figurka k probuzení: `pawn` týmu A ze světa (na Farmě ovečka); bez obrázku L0 kresba z kódu. Zvířata v mřížce
a kuličky kreslí kód (8 hlav zvířat, barvy z `design/tokens.json` → `kdodriv`); světové sady později.

## Průvodce

Veverka (postřeh). Nápovědy `hints_per_game` na sedadlo.

- **Tutoriál** (8.1, `content/games/kdodriv/tutorial.yaml`, `KdodrivTutorial`): 5 kroků, každý jedno zmrazené
  kolo (tiky neběží): Veverka ťukne na probuzenou figurku, hráč ťukne na figurku, najde zvíře, spočítá kuličky,
  nakonec „dokud spí, neťukej“ nad spící figurkou. Špatný ťuk nic nezmění. Hráč je sedadlo A dole, bez
  rozlosování; průvodce mluví v zástěře B.
- **Komentáře** (8.3, `content/games/kdodriv/comments.yaml`): `mismatched.early`, `mismatched.wrong`,
  `scored.find`, `scored.count`, `missed`, `draw`; hra volá `shellEvents` po každé akci pravidel.
- **Fér hra** (8.4, `postreh`): silnějšímu se každá výzva ukáže o `delay_ms[e]` později (pravidla v2 `delay`),
  průvodce jako silnější reaguje až od té chvíle. Zvýhodněný ji vidí hned.
