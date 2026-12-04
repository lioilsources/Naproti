# Tečky a čtverečky

**version: 1** · engine `board` · tahy `turns` · vektory `vectors/tecky.json`

## Účel

Hráči střídavě spojují dvě sousední tečky čárou. Kdo dokreslí čtvrtou stranu čtverečku, získá ho, nastěhuje se do něj
jeho figurka a táhne znovu. Kdo má na konci víc čtverečků, vyhrává. Partie 3–6 minut, věk 6+.

**Varianta pravidel (OVĚŘ ve dvou zdrojích, 5.4):** česká „Tečky a čtverečky" (hra na čtverečkovaném papíře)
a anglická *Dots and Boxes* (Berlekamp, *The Dots and Boxes Game*) se shodují: čáry jen vodorovně nebo svisle mezi
sousedními tečkami, uzavření čtverečku = tah navíc, tah navíc je povinný (hráč musí táhnout znovu, i když tím
soupeři něco otevře). Zvoleno: čtvercová mříž n × n čtverečků, začíná sedadlo A (rozlosování dělá UI), remíza
je možná při sudém počtu čtverečků.

## Config

`content/tuning.yaml` → `games.tecky`; ve vektoru `{size, aiErrorPct, aiSearchEdges, aiNodes, star3Margin}`.

- `size` = počet čtverečků na straně, 2–5 (stav AI je bitová maska čar, nejvýš 60 bitů). UI volí podle zařízení: telefon `size_phone` (4), tablet (kratší strana
  aspoň 600 dp) `size_tablet` (5), junior varianta `size_junior` (3). Mříž je souměrná pro obě sedadla.
- Telefon 360 dp, 4 × 4: čtvereček asi 80 dp, zásahová plocha čáry je kosočtverec s úhlopříčkou čtverečku, takže
  dotyk je velkorysý (4.1). Když je čtvereček menší než `table.button_dp`, první ťuknutí čáru vybere a druhé ji
  nakreslí (jako piškvorky).
- `time_cap_s` (420): po vypršení vyhrává, kdo má víc čtverečků (UI pošle `timeout`).
- Jen UI: `tablet_dp`, `line_ms` (čára doroste, pak figurka přiskočí), `figure_box` (výška figurky v čtverečcích),
  `margin_box` (volný okraj kolem teček v čtverečcích).

## Stav

```
{ size, lines, boxes, turn, plies, over, winner, rng }
```

- `lines`: řetězec délky `2·n·(n+1)`, znak `.` nenakreslená, `a`/`b` kdo ji nakreslil.
  - vodorovné čáry `h(r, c) = r·n + c`, `r` 0…n (řada teček shora, řada 0 = strana B), `c` 0…n−1; spojuje tečky
    `(r, c)` a `(r, c+1)`;
  - svislé čáry `v(r, c) = n·(n+1) + r·(n+1) + c`, `r` 0…n−1, `c` 0…n; spojuje tečky `(r, c)` a `(r+1, c)`.
- `boxes`: řetězec délky `n²` (po řádcích shora), `.` volný, `a`/`b` čí je. Čtvereček `(r, c)` má strany
  `h(r, c)`, `h(r+1, c)`, `v(r, c)`, `v(r, c+1)`.
- `turn`, `plies` (počet nakreslených čar), `over`, `winner` (`""` za hry, pak `a`, `b`, `draw`).
- `rng` = `Prng(seed).state`; pravidla náhodu nepotřebují a nevolají ji. Nic není skryté.

## Akce

`{"by": "a"|"b", "edge": e}` a `{"by": "timeout"}`. Ve vektoru `{"by": "a"|"b", "level": L}` = tah AI.
Táhnout smí jen sedadlo na tahu a jen nenakreslenou čáru. Pořadí `legalActions`: `edge` vzestupně.

## Průběh

Nakreslená čára dostane znak sedadla, `plies += 1`. Každý čtvereček, který má teď všechny čtyři strany
(jedna čára uzavře nejvýš dva), připadne tomu, kdo táhl. Uzavřel aspoň jeden → `turn` zůstává, jinak přejde.
Bez náhody.

## Konec a výsledek

Konec po nakreslení poslední čáry (všechny čtverečky jsou rozdané) nebo po `timeout`. Vyhrává, kdo má víc
čtverečků, stejně = `draw`.

`{winner, score: {a, b}, stars, size}`: `score` = počet čtverečků. `stars` pro sedadlo A: výhra aspoň
o `star3Margin` čtverečků 3, jiná výhra 2, remíza 1, prohra 0.

## AI

Před vším `ai.nextInt(100) < aiErrorPct[L-1]` → náhodný legální tah `legal[ai.nextInt(n)]`. Pojmy: **braní** = čára,
která uzavře čtvereček; **bezpečná** = čára, která nic neuzavře a žádnému čtverečku nedá třetí stranu;
**dar(m)** = kolik čtverečků soupeř po tahu `m` hltavě sebere (opakovaně dokresluje čtvrté strany).

**Volné braní** = braní, po kterém žádný čtvereček nemá právě tři strany (osamělý čtvereček nebo konec řetězu);
vzít ho hned nikdy neuškodí.

1. Počet nenakreslených čar ≤ `aiSearchEdges[L-1]` (default L4 10, L5 20): přesné hledání (negamax nad čistým
   ziskem čtverečků hráče na tahu, paměť pozic podle nakreslených čar, rozpočet `aiNodes` nových pozic). Při braní
   zkouší jen první volné braní, a když žádné není, první braní v pořadí a všechna odmítnutí (čára `f` z bodu 3
   pro každý čtvereček se třemi stranami, bez podmínek); jinak všechny čáry. Vítězí první nejlepší ve vzestupném
   pořadí čar. Došel-li rozpočet, pokračuje bod 2. Hledání tak zvládá počítání řetězů na konci partie.
2. Je braní: všechny úrovně vezmou první volné braní; jinak L4+ zkusí dvojitý obchod (3), jinak první braní v pořadí.
3. **Dvojitý obchod** (L4+): na desce není bezpečná čára, je právě jeden čtvereček A se třemi stranami, jeho chybějící
   strana `e` vede do čtverečku B se dvěma stranami, druhá volná strana `f` čtverečku B nevede do čtverečku se dvěma
   a více stranami. Když po sebrání A i B (čáry `e`, `f`) má soupeř nejmenší dar aspoň 3, AI nechá dva čtverečky
   soupeři a nakreslí `f` (udrží si kontrolu). Jinak bere.
4. Bez braní: L1 náhodná čára; L2+ náhodná bezpečná čára (`ai.nextInt`), když žádná není: L2 náhodná čára,
   L3+ čára s nejmenším darem (shoda → první v pořadí).

Nápověda: úroveň `ai.hint_level` s čerstvým proudem `seatAiPrng(seed XOR plies, sedadlo)`.

## Události

1. `moved` – sedadlo, `cells: [edge]`
2. `scored` – za každý uzavřený čtvereček vzestupně: sedadlo, `pieces: [box]`, `cells: [box]`
3. `nearWin` – sedadlo, které tímto tahem poprvé získalo víc než polovinu všech čtverečků
4. `won` (sedadlo) nebo `draw` po konci; jinak `turnPassed` (sedadlo na tahu), jen když se tah změnil

`timeout` vydá jen `won`/`draw`.

## Naproti

- Mříž teček shora, bez textu, souměrná; naklání se k hráči na tahu (4.8). Čára má barvu týmu.
- Figurka v získaném čtverečku stojí čelem k majiteli; nastěhuje se poskokem.
- Odveta prohodí, kdo začíná. Skrytá informace žádná.

## Sloty

`pawn` týmu A a B (Farma), malá (výška asi 0,7 čtverečku). Bez obrázku ve světě kreslí kód (L0).

## Průvodce

Sova. Důvody nápovědy: `score` (čára uzavře čtvereček), `safe` (bezpečná čára), `generic` (dvojitý obchod, nejmenší dar).

- **Tutoriál** (`content/games/tecky/tutorial.yaml`, adaptér `TeckyTutorial`) na mřížce 3 × 3: setup
  `{size, a, b, turn}` (`a`/`b` čáry nakreslené sedadlem, setup žádný čtvereček neuzavírá), demo `{by, edge}`, expect
  `{by, edge, safe}` (`safe: true` = čára nedá žádnému čtverečku třetí stranu a nic neuzavře). Kroky: čára (ukázka),
  tvoje čára (zkus), čtvrtá čára zavře čtvereček a hraješ znovu (zkus), bezpečná čára (zkus).
- **Komentáře** (`comments.yaml`): `scored`, `nearWin`, `won`, `draw`; hra volá `shellEvents(rules.events(…))` po
  každém tahu.
- **Fér hra** (table.md 4.9, druh `board`): hra nemá kameny, které by šlo soupeři ubrat (čáry i čtverečky jsou
  společné), takže nic navíc; platí jen obecné nápovědy bez omezení a vrácení tahu bez potvrzení z `TableShell`.
  Pravidla beze změny (verze 1).
