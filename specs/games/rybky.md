# Rybičky

**version: 2** · engine `arcade` · tahy `simultaneous` · vektory `vectors/rybky.json`

## Účel

Uprostřed stolu je rybník, každý hráč loví od svého břehu. Rybky plavou sem a tam; kdo ťukne na rybku ve své
polovině rybníka, chytí ji. Větší ryba = víc bodů, po 60 s vyhrává víc bodů. Věk 5+.

**Varianta pravidel (OVĚŘ ve dvou zdrojích, 5.4; v této session neověřeno):** dětské rybaření (magnetické rybky
na točícím se rybníčku, pouťové chytání kačenek) má podle obecné znalosti společné jádro: každý chytá, co mu
připluje k udici, a kdo nachytá víc, vyhrává; některé verze dávají rybám různé body. Navrženo pro Naproti: místo
udice ťuk na rybku (pro 5 let nejjednodušší), rybník rozdělený středovou čarou, aby každý chytal jen „u svého
břehu“, a body 1/2/3 podle velikosti. Ťuk vedle stáhne udici na chvíli z vody, aby se nevyplatilo ťukat naslepo.
Žádné jméno komerční hry (R13).

## Config

`content/tuning.yaml` → `games.rybky`; ve vektoru
`{gameTicks, width, height, bank, out, maxFish, startPairs, spawnEvery, sizePct, points, fishR, speed, maxVy, reach,
reelTicks, missTicks, aiMissPct, aiBigPct, starLead, delay}`.

- Rybník `width × height` jednotek (1000 × 1400) v souřadnicích sedadla A: `x` doprava, `y` dolů, břeh A dole
  (`y = height`). Polovina A je `y ≥ half` (`half = height ÷ 2`), polovina B `y < half`.
- `gameTicks` 1800 = 60 s při `tick_hz` 30. `bank` pás u břehu, kam ryby nepluou; `out` jak daleko za boční okraj
  ryby připlouvají a odplouvají.
- `sizePct` šance malé a střední ryby v %, velká je zbytek (55/30/15). `points` 1/2/3, `fishR` poloměr, `speed`
  rychlost v jednotkách za tik podle velikosti (větší je rychlejší), `maxVy` boční unášení.
- `reach` jak daleko od okraje ryby ťuk ještě chytá (dětský prst je široký). `reelTicks` pauza po úlovku,
  `missTicks` po ťuku vedle.
- `delay` `[A, B]` tiky navíc, než sedadlo smí nahodit, na začátku i po každém nahození (v2, Fér hra); chybí =
  `[0, 0]`. UI ho počítá z `handicap.postreh.delay_ms[e]` × `tick_hz` ÷ 1000 pro silnější sedadlo.
- Jen UI: `tick_hz`, `ai_react_ms`, `ai_jitter_ms`, `time_cap_s`, `catch_ms` (rybka letí k břehu), `splash_ms`
  (vlnky po ťuku vedle). Poměr stolu = `width / height`.
- Telefon i tablet stejně, junior varianta není (pomalé tempo stačí od 5 let).

## Stav

```
{ tick, fish: [{id, size, x, y, vx, vy}], nextId, nextSpawn, score: {a, b}, caught: {a, b}, ready: {a, b},
  over, rng }
```

- `fish` ryby v rybníku, vzestupně podle `id`; `size` 0 malá, 1 střední, 2 velká.
- `ready.x` tik, od kterého smí sedadlo znovu nahodit; `caught` počet úlovků.
- Nic není skryté před soupeřem; `view` vynechá jen `rng` (ryby, které teprve připlují).

## Akce

- `{"by": "a"|"b", "op": "cast", "x", "y"}` – ťuk do bodu vlastní poloviny. Smí, když hra běží, `tick ≥ ready`
  a bod leží v rybníku (`0 ≤ x ≤ width`) ve vlastní polovině. Ťuk do prázdné vody je legální.
  `legalActions` vrací jen vzorek (ťuk na střed každé ryby ve vlastní polovině), legalitu určuje `isLegal`.
- `{"by": "clock", "op": "tick", "n": k}` – `k ≥ 1` tiků.
- `{"by": "timeout"}` – vypršel strop `time_cap_s` (měří UI).
- Ve vektoru `{"by": "a"|"b", "level": L}` = ťuk AI. Po konci je každá akce nelegální.

## Průběh

- **Dvojice ryb** (pořadí volání `rng`): `roll = nextInt(100)` → velikost (`< sizePct[0]` malá,
  `< sizePct[0] + sizePct[1]` střední, jinak velká); `y = bank + nextInt(height − 2·bank + 1)`; `side = nextInt(2)`;
  `vy = nextInt(2·maxVy + 1) − maxVy`; jen při rozdání navíc `x = nextInt(width + 1)`, jinak `x = −out` (side 0)
  nebo `width + out` (side 1). `vx = +speed` pro side 0, jinak `−speed`. Ryba dostane `id = nextId`, její dvojče
  `id + 1` je otočené kolem středu rybníka: `(width − x, height − y, −vx, −vy)`, stejná velikost. Tak má každý
  stejnou úlohu (5.3).
- `init`: `rng = Prng(seed)`, `startPairs` dvojic rovnou v rybníku, `nextSpawn = spawnEvery`, `ready.x = delay.x`.
- **Tik** (v tomto pořadí): `tick += 1`.
  1. Každá ryba (pořadí seznamu): `x += vx`, `y += vy`; `y < bank` → `y = 2·bank − y`, `vy = −vy`;
     `y > height − bank` → `y = 2·(height − bank) − y`, `vy = −vy`. Ryba s `x < −out` nebo `x > width + out`
     odplula (zmizí, bez události).
  2. `nextSpawn −= 1`; při 0: `nextSpawn = spawnEvery`, a když `počet ryb + 2 ≤ maxFish`, připluje nová dvojice
     od bočních okrajů a `nextId += 2`. Bez místa se `rng` nevolá.
  3. `tick ≥ gameTicks` → `over = true` (zbylé tiky akce se zahodí).
- **Ťuk:** kandidáti jsou ryby ve vlastní polovině (`0 ≤ x ≤ width`, `y` v polovině sedadla). Chytí se ta
  nejbližší, jejíž `dx² + dy² ≤ (fishR[size] + reach)²`; při shodě nižší `id`. Úlovek: ryba zmizí,
  `score += points[size]`, `caught += 1`, `ready = tick + reelTicks + delay.x`. Vedle:
  `ready = tick + missTicks + delay.x` (v2; s `delay` 0 je to v1).
- Ryba patří vždy jen jedné polovině, a co je chycené, je pryč: kdo ťukne dřív, ten ji má (pořadí akcí).

## Konec a výsledek

Konec po `gameTicks` tikách (60 s) nebo `timeout`. `{winner, score: {a, b}, stars, caught: {a, b}}`: víc bodů
vyhrává, rovnost = `draw`. Hvězdy pro A podle náskoku `d = a − b`: `d ≥ starLead[0]` 3, `≥ starLead[1]` 2, jiná
výhra 1, remíza 1, prohra 0.

## AI

Úroveň L. UI čeká od chvíle, kdy průvodce smí nahodit a ve své polovině má rybu, reakční dobu
`ai_react_ms[L−1] ± ai_jitter_ms` (vlastní `Prng(seed XOR 0x5F15)` v UI), pak zavolá `aiAction`.
Ta vezme `ai.nextInt(100)`; je-li menší než `aiMissPct[L−1]`, ťukne do náhodného bodu své poloviny
(`x = ai.nextInt(width + 1)`, A: `y = half + ai.nextInt(height − half + 1)`, B: `y = ai.nextInt(half)`; může i chytit).
Jinak `ai.nextInt(100) < aiBigPct[L−1]` → největší ryba (při shodě první v seznamu), jinak
`ryby[ai.nextInt(počet)]`; ťukne na její střed. Bez ryby v polovině nebo s udicí mimo vodu je volání nelegální.
Rozpočet 0 iterací. `explain`: ťuk, který chytí, `score`, jinak `generic`.

## Události

1. Ťuk: úlovek → `scored` (sedadlo, `pieces: [id]`, `detail` `s|m|l`), pak `comeback` sedadla, které tím šlo
   z prohry do vedení; vedle → `missed` (sedadlo).
2. Tik nemá události kromě konce.
3. Po konci `won` (sedadlo) nebo `draw`.

## Naproti

- Stůl rovně (hra S), rybník shora a bez „nahoře“ (4.2): ryby jsou neutrální a v simultánní hře se kreslí shora.
  Uprostřed čárkovaná čára, u obou hran břeh s rákosím. Když rozlosování posadí sedadlo A nahoru, celý rybník se
  otočí kolem středu (pravidla jsou souměrná), takže každý má svou polovinu u sebe.
- Dotyk `HalfTouch`: prst patří polovině, kde začal; bod se převede do rybníka a drží se ve vlastní polovině.
  Ťuk vedle udělá vlnky a vlasec od břehu; úlovek letí po vlasci k břehu toho, kdo ho chytil.
- Skóre a zbývající sekundy v zástěře každého (na začátku výzva „chytej rybky“).

## Sloty

`props.fish_s`, `props.fish_m`, `props.fish_l` ze světa (9.2, statické obrázky hledící doprava; doleva se zrcadlí).
Bez nich L0 kresba z kódu (barvy `design/tokens.json` → `rybky`), stejně voda, břeh a rákosí.

## Průvodce

Veverka (postřeh). Nápovědy se nedávají (není co radit).

- **Tutoriál** (8.1, `content/games/rybky/tutorial.yaml`, `RybkyTutorial`): 4 kroky nad stojícím rybníkem (tiky
  neběží, ryby stojí): Veverka chytí rybku, hráč chytí rybku, hráč chytí velkou rybu (malá nestačí), nakonec
  „ťuk vedle stáhne udici“. Ťuk, který rybu zahákne, se v tutoriálu bere jako nahození na její střed; ťuk vedle
  nic nezmění. Hráč je sedadlo A dole, bez rozlosování; průvodce mluví v zástěře B.
- **Komentáře** (8.3, `content/games/rybky/comments.yaml`): `scored.l`, `missed`, `comeback`, `won`, `draw`; hra
  volá `shellEvents` po každé akci pravidel.
- **Fér hra** (8.4, `postreh`): rybník je společný, ryby nejdou zpozdit jen pro jednoho; místo toho je udice
  silnějšího zpátky ve vodě o `delay_ms[e]` později na začátku i po každém nahození (pravidla v2 `delay`), takže
  na další rybu dosáhne později. Zvýhodněný nahazuje bez čekání navíc.
