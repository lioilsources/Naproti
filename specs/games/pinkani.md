# Pinkání

**version: 2** · engine `sport` · tahy `realtime` · vektory `vectors/pinkani.json` · kód `packages/tg_pinkani`

## Účel

Stolní tenis shora pro dva u jednoho stolu: každý vede prstem pálku podél své hrany a vrací míček, který se každým
odrazem od pálky zrychlí. Kdo první získá `points` bodů (7), vyhrál. Sólo proti Bobrovi. Partie 2–5 minut, věk 5+.

Varianta: klasický elektronický „tenis“ pro dva (arkáda ze 70. let a jeho pozdější kopie): pálka se pohybuje jen po
jedné ose, úhel odrazu určuje místo zásahu na pálce, míček během výměny zrychluje. Odchylky zvolené pro děti:
hraje se do 7 (ne do 11), podání se pravidelně střídá bez ohledu na to, kdo bod získal, a před podáním míček chvíli
leží uprostřed, aby se oba stihli připravit. Fyzika je jednoduchá celočíselná kinematika, `mg_physics` se nepoužívá.

## Config

`content/tuning.yaml` → `games.pinkani`; ve vektoru camelCase. Všechna čísla celá, délky v jednotkách pravidel, rychlosti
za tik.

| klíč | význam |
|---|---|
| `w`, `h` | šířka a délka hřiště (6000 × 10000) |
| `ballR` | poloměr míčku |
| `paddleHalf` | polovina šířky pálky |
| `paddleY` | čelo pálky od vlastní hrany; míček se pálky dotkne na čáře `line(A) = paddleY + ballR`, `line(B) = h − paddleY − ballR` |
| `speedStart`, `speedStep`, `speedMax` | rychlost míčku po podání, přírůstek za každý zásah pálkou, strop |
| `bend` | ‰ rychlosti, která jde do strany při zásahu úplnou špičkou pálky |
| `serveBend` | nejvýš ‰ rychlosti do strany při podání (z `rng`) |
| `aiError`, `aiAttack` | pro úroveň 1–5: největší chyba mířidla, posun zásahu mimo střed pálky (AI) |
| `points` | body k výhře |
| `pointPause` | tiky, kdy míček leží uprostřed před podáním |
| `rallyStreak` | zásahy v jedné výměně pro událost `streak` |
| `starMargins` | rozdíl bodů pro 3 a 2 hvězdy |
| `speedA`, `speedB` | nejvyšší rychlost pálky sedadla; jen ve vektoru, UI je plní: člověk `paddle_speed`, průvodce `ai_speed[L-1]`, obojí × `speed_scale` Fér hry |
| `halfA`, `halfB` | (v2) polovina šířky pálky sedadla, default `paddleHalf`; UI je plní z Fér hry |

Jen v UI: `paddle_speed`, `ai_speed`, `ai_react` (tiky mezi novými cíli průvodce), `tick_hz`, `time_cap_s`.
Telefon i tablet stejné hřiště (obdélník přes celou šířku, poměr `w : h`). Junior varianta není: úroveň 1 je pomalá.

## Stav

```
{ tick, ball: {x, y, vx, vy}, a: {x, tx}, b: {x, tx}, score: {a, b}, speed, hits, serves, pause, over, rng }
```

Souřadnice: `x` doprava, `y` nahoru, sedadlo A dole (`y = 0` je jeho hrana), B nahoře. `a.x` je střed pálky A, `a.tx` její
cíl. `speed` je rychlost míčku pro příští zásah nebo podání, `hits` počet zásahů pálkou ve výměně, `serves` pořadí
právě hraného podání od 0. Nic není skryté; `view` vynechá jen `rng`.

## Akce

- `{"by": "a"|"b", "op": "move", "x": int}` – nový cíl pálky sedadla, oříznutý na `[half, w − half]` (`half` =
  `halfA` / `halfB` sedadla).
  Pálka se k cíli posouvá v tiku nejvýš o `speedA` / `speedB`.
- `{"by": "clock", "op": "tick", "n": int ≥ 1}` – `n` tiků.
- `{"by": "timeout"}` – vypršel časový strop (UI, `time_cap_s`).
- Ve vektoru `{"by": "a"|"b", "level": L}` = `aiAction` sedadla (vrací `move`).

`legalActions` je prázdné (spojitý vstup); `isLegal`: hra běží a `move` posílá jen vlastní sedadlo, `tick` má `n ≥ 1`.
Po konci je každá akce nelegální (`IllegalAction`).

## Průběh

Start: míček v `(w div 2, h div 2)` stojí, pálky i cíle uprostřed, `speed = speedStart`, `pause = pointPause`,
`rng = Prng(seed).state`. Dělení `div` se ořezává k nule.

Jeden tik:

1. `tick += 1`. Obě pálky popojedou k cíli (nejvýš o svou rychlost), i během pauzy.
2. Pauza: když `pause > 0`, `pause −= 1`; když tím klesla na 0, podání: `side = rng.nextInt(2·serveBend + 1) − serveBend`,
   `vx = speed·side div 1000`, `vy = fwd(speed, vx)` směrem k sedadlu A, když je `serves` sudé, jinak k B. Tik končí.
   `fwd(s, vx) = max(1, isqrt(s² − vx²))`. Jiné volání `rng` v pravidlech není.
3. Pohyb: `x += vx`, `y += vy` (původní hodnoty `x0, y0, vx0`).
4. Boční stěny: `x < ballR` → `x = 2·ballR − x`, `vx = −vx`; `x > w − ballR` obdobně.
5. Pálka sedadla, ke kterému míček letí (`vy < 0` → A): když míček v tomto tiku překročil jeho čáru
   (`y0 ≥ line > y` u A, `y0 ≤ line < y` u B), průsečík `xc = x0 + vx0·(line − y0) div (y − y0)`, oříznutý na
   `[ballR, w − ballR]`. Je-li `|xc − pálka.x| ≤ half + ballR` (`half` té pálky), je to zásah: `hits += 1`,
   `speed = min(speedMax, speed + speedStep)`, `off = xc − pálka.x`, `vx = speed·bend·off div (1000·(half + ballR))`,
   `vy = fwd(speed, vx)` od pálky, míček na `(xc, line)`. Jinak letí dál za pálku.
6. Bod: `y < 0` → bod B, `y > h` → bod A. Míček zpět doprostřed a stojí, `speed = speedStart`, `hits = 0`,
   `serves += 1`, `pause = pointPause`; pálky zůstanou, kde jsou. Dosáhne-li někdo `points`, `over = true` a zbylé tiky
   akce se nehrají.

Podání se střídá: první letí k A, druhé k B atd. Které fyzické sedadlo je A, určí rozlosování (`TableShell`).

## Konec a výsledek

Konec, když někdo dosáhne `points`, nebo po `timeout`. `{winner, score: {a, b}, stars}`: víc bodů vyhrává, shoda (jen po
`timeout`) `draw`. Hvězdy pro A: prohra nebo remíza 0, výhra o `starMargins[0]` a víc 3, o `starMargins[1]` a víc 2,
jinak 1.

## AI

`aiAction(s, sedadlo, L, ai)` vrátí `move`:

- Letí-li míček od sedadla nebo je pauza: cíl `w div 2`, proud `ai` se nevolá.
- Jinak předpověď dopadu na čáru sedadla: `t = max(0, (line − y) div vy)`, `x' = x + vx·t`, stěny se rozloží zrcadlením
  do `[ballR, w − ballR]` (perioda `2·(w − 2·ballR)`). Cíl `x' + útok + chyba`, oříznutý jako `move`:
  `útok = +aiAttack[L-1]`, stojí-li soupeřova pálka v pravé polovině (`x ≥ w div 2`), jinak `−aiAttack[L-1]` (míček se
  tak odrazí od soupeře); `chyba = ai.nextInt(2·e + 1) − e` pro `e = aiError[L-1]` (při `e = 0` se proud nevolá).

Obtížnost je dál v rychlosti pálky (`ai_speed` → `speedB`) a v tom, jak často UI `aiAction` volá (`ai_react`, reakční
doba). Úroveň 1 často netrefí (chyba větší než dosah pálky), úroveň 5 míří přesně a hraje do úhlů.
Ověřeno simulací průvodce proti průvodci (10 seedů): vyšší úroveň vyhrává nad nižší ve většině partií.

## Události

Pořadí v jedné akci: `streak` (bez sedadla, `detail` = počet zásahů), když výměna právě dosáhla `rallyStreak`;
`scored` (sedadlo, které bod získalo, `detail` = jeho nové skóre); `nearWin`, když tomu sedadlu chybí jeden bod;
při konci `won` (vítěz) nebo `draw`. Pohyb pálek a zásahy jiné události nedávají (zásah UI pozná ze změny `hits`).

## Naproti

- Hřiště je souměrné kolem středu, neotáčí se a nenaklání (realtime, 4.8). Každý má svou pálku u sebe.
- Dotyk po polovinách (`HalfTouch`): prst patří polovině, kde začal; pálka sleduje jeho `x`. Oba hrají naráz, víc prstů.
- Skóre v obou zástěrách, každému jeho kopie. Bod zazní (`goal`), zásah pálkou cvakne (`flip`).

## Sloty

Míček a pálky ze slotu `props` (9.2); pálky v barvě týmu. Bez nich kreslí kód (L0): obdélník s přerušovanou středovou čarou.

## Průvodce

Bobr. Nápověda se v realtime nedává.

**Tutoriál** (`content/games/pinkani/tutorial.yaml`, adaptér `PinkaniTutorial`): ukaž, zkus, pochval; mezi kroky hodiny
stojí. Zamrzlý stůl nemá spojitý vstup, proto má adaptér pro každé sedadlo jen pár cílů pálky: `ball` (kam míček
dopadne na čáru sedadla, `landing`), `left`, `middle`, `right`; tah je `move` na cíl a po něm `ticks` tiků ze `setup`.
Ťuknutí vybere nejbližší cíl, jen očekávaný se zahraje a UI pak tiky přehraje po jednom. 1. Bobr ukáže odpinknutí,
2. hráč ťukne tam, kam míček letí, 3. totéž s odrazem od stěny.

**Komentáře** (`comments.yaml`): `streak`, `scored`, `nearWin`, `won`; hra volá `shellEvents`, když krok dá událost.

**Fér hra** (8.4, `realtime`): **silnější** sedadlo (soupeř zvýhodněného, `e = handicapEdge(zvýhodněný)`) má pálku
`paddleHalf × handicap.realtime.paddle_scale[e]` (config `halfA`/`halfB`) a rychlost × `speed_scale[e]`
(`speedA`/`speedB`). Pálka se tak i kreslí.
