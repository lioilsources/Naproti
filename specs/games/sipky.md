# Šipky

**version: 2** · engine `sport` · tahy `turns` (TF) · vektory `vectors/sipky.json` (v2), `vectors/gtt/sipky.json` (v1 z GTT)

Terč, body a cíl AI jsou převzaté z GTT beze změny (`specs/games/sipky.gtt.md`, `packages/tg_sipky/lib/src/rules.dart`).
Verze 2 je kontrakt v2 (`specs/README.md`): dvě rovnocenná sedadla, hra na 101 místo 301, rozptyl pro každé sedadlo,
události, pohled, důvod nápovědy, AI pro obě sedadla.

## Účel

Každý začíná na 101 a odečítá body svých šipek; vyhraje, kdo první srazí skóre přesně na nulu. Tři šipky na tah,
terč se otáčí k házejícímu, součet tahu počítá průvodce. Partie 3–6 minut, věk 7+.

## Config

`content/tuning.yaml` → `games.sipky`. Převzaté klíče GTT (`start` 301, `max_rounds`, `player_scatter`, `ai_scatter`,
`star_darts`, `player_wobble`, `wobble_hz`, `time_cap_s`) zůstávají; Naproti přidává nové:

| klíč | význam | default |
|---|---|---|
| `table_start` | počáteční skóre u stolu | 101 |
| `table_star_darts` | výhra A nejvýš po tolika šipkách = 3★, 2★ (jen solo) | [6, 12] |
| `flick_reach_pct` | délka švihu (v % poloměru terče) mířící přesně na střed | 110 |
| `flick_min_pct` | kratší švih nahoru (v % poloměru) nehází | 25 |
| `throw_zone` | podíl hřiště u hrany házejícího, kde švih začíná | 0.3 |
| `flight_ms` | let šipky (jen UI) | 320 |
| `sum_ms` | jak dlouho průvodce ukazuje součet tahu, než se terč otočí | 1600 |

Ve vektoru `{start, maxRounds, scatterA, scatterB, starDarts}`. Rozptyl je vlastnost sedadla: člověk má
`player_scatter`, průvodce v sólu `ai_scatter[úroveň − 1]`. Handicap (8.4) později jen změní rozptyl sedadla.
Junior varianta: zatím žádná (101 je už sama zkrácená hra). Telefon i tablet stejně, terč se jen zvětší.

## Stav

```
{ a, b, turn, dart, turnStart, darts: {a, b}, round, lastHit: {x, y, points, mult}, hits: [Hit], over, rng }
```

`a`, `b` zbývající skóre; `turn` `"a"`|`"b"`; `dart` 0–2; `turnStart` skóre sedadla na tahu na začátku tahu;
`darts` hozené šipky sedadel; `hits` šipky rozehraného tahu (po konci tahu prázdné). Nic není skryté; `view` vynechá `rng`.

## Akce

`{"by": "a"|"b", "x": int, "y": int}` – bod míření v jednotkách terče (0,1 mm, střed (0, 0), osa y nahoru,
v souřadnicích terče, ne sedadla: terč se otáčí s házejícím); `{"by": "timeout"}`.
Ve vektoru `{"by": "a"|"b", "level": L}` = akce AI. `legalActions` vrací reprezentativní sadu (střed a jednoduchá,
trojitá a dvojitá každé výseče, 61 bodů v pořadí výsečí); `apply` přijme libovolný bod sedadla na tahu.

## Průběh

Pravidla v1 (`sipky.gtt.md`, „Pravidla"), `a` ↔ `player`, `b` ↔ `ai`, s rozdíly:

- `init`: obě sedadla `start`, začíná `a`, `round = 1`, `hits = []`.
- Hod: `s = scatterA` nebo `scatterB` podle sedadla na tahu (v1 bral rozptyl podle úrovně v akci AI).
  Dopad `x' = x + nextInt(2s + 1) − s`, pak `y'` stejně (nejdřív x, pak y, z `rng`). Body podle terče v1.
- `darts[sedadlo] += 1` u obou sedadel.
- Přehoz (`nové < 0`): skóre = `turnStart`, konec tahu. Nula: výhra, `over`. Jinak po třetí šipce konec tahu.
- Konec tahu: `dart = 0`, `hits = []`, tah přejde; končí-li `b`, `round += 1`, `round > maxRounds` → `over`.
- `timeout`: `over`.

## Konec a výsledek

`{winner, score: {a, b}, stars, left: {a, b}, darts: {a, b}}`. Vítěz: kdo má nulu, po `timeout` nebo `maxRounds`
nižší zbývající skóre, shoda `"draw"`. `score` = `start − zbývá`. Hvězdy pro A, když vyhrál: `darts.a ≤ starDarts[0]`
→ 3★, `≤ starDarts[1]` → 2★, jinak 1★.

## AI

Cíl v1 podle zbývajícího skóre (bez náhody, proud `ai` se nevolá) pro kterékoli sedadlo; terč je pro obě sedadla
stejný, takže se nic nezrcadlí. Úroveň 1–5 se projeví jen rozptylem sedadla (`ai_scatter` 420…100), který dá hra do
configu, jako v1. Nápověda: tentýž cíl, ukáže se jako zaměřovač na terči.

## Události

Po každé šipce v tomto pořadí:

1. `scored` – sedadlo, `pieces: [body]`, `detail` `bull` (50), `triple`, `double`, jinak prázdné; mimo terč místo toho
   `missed` s `detail: out`.
2. Přehoz: `missed` s `detail: bust`.
3. `nearWin` – sedadlo, `pieces: [zbývá]`, když zbytek jde nově zavřít jednou šipkou (1–20, 25, 50, sudé ≤ 40,
   dělitelné 3 ≤ 60) a hra pokračuje.
4. Konec: `won` / `draw`; jinak při změně tahu `turnPassed` se sedadlem, které je na tahu.

`timeout` dává jen `won` / `draw`.

## Naproti

- Směrové hřiště (4.2): terč u vzdálené hrany, pás pro švih u hrany házejícího. V `naproti` se celé hřiště otočí
  k házejícímu (`table.rotate_court_ms`) a stůl se k němu nakloní (4.8), až když šipka dopadne a průvodce dopočítá.
  `solo` a `loutky` se neotáčí.
- Hod: prst položený v pásu u své hrany (`throw_zone`) táhne zaměřovač, který se kolébá (`player_wobble`,
  `wobble_hz`); puštění švihu dost dlouhého nahoru (`flick_min_pct`) hodí. Švih délky `flick_reach_pct` přímo
  nahoru míří na střed. Dotyk přes `SeatPointerRouter`, jen pro sedadlo na tahu.
- Zbývající skóre velkou číslicí v obou zástěrách; tři kolečka v zástěře ukazují body šipek tahu. Průvodce „počítá":
  v obou zástěrách řekne `sipkySum` (`20 + 60 + 5 = 85. Zbývá 16.`), `sipkyBust`, nebo `sipkyFinish`, když jde
  zavřít jednou šipkou. Terč nemá čísla (4.2: deska bez textu); hrát jde bez čtení podle barev a koleček.
- Skrytá informace žádná.

## Sloty

Zatím L0 z kódu: terč, stěna a šipky v barvách týmů (`color.sipky`, `color.team`). Ze světa později materiál stěny
a letky šipek. Avatar v zástěře: `king`.

## Průvodce

Bobr (fyzikální hry). Důvody nápovědy: `score` (cíl dá body nebo zavře), `risk` (nominální hodnota cíle by přehodila).

- **Tutoriál** (`content/games/sipky/tutorial.yaml`, `SipkyTutorial`): bez rozptylu (`sipkyTutorialConfig`) a bez
  kolébání zaměřovače, takže ukázka dopadne, kam Bobr řekne. 1. Bobr hodí do středu (50); 2. dítě hodí (platí
  jakákoli šipka A); 3. ze 20 dvojitá 10 → přesně nula, výhra; 4. z 10 jednoduchá 20 → přehoz, číslo se vrátí;
  5. dítě hodí ze 40. Hod je spojitý: `legal` vrací vzorek pravidel, jehož `contains` přijme každou šipku sedadla
  na tahu. Ukázka v kroku je `{by, value, ring}` (bod na ose výseče) nebo `{by, x, y}`.
- **Věty** (`comments.yaml`): `scored.bull`, `scored.triple`, `missed.out`, `missed.bust`, `nearWin`. Hra volá
  `shellEvents` po každém kroku pravidel.
- **Fér hra** (`handicap.sport`): rozptyl je už v configu pro každé sedadlo (`scatterA`, `scatterB`), takže
  pravidla, config ani vektory se nemění. Zvýhodněné sedadlo s rozdílem `e` má rozptyl `÷ target_scale[e]` (terč je
  pro jeho šipky jako by větší) a zaměřovač se kolébá `÷ aim_scale[e]` (klidnější míření; jen UI).
