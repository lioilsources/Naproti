# Šoupaná

**version: 2** · engine `flick` · tahy `turns` (TF) · vektory `vectors/soupana.json`

## Účel

Stolní curling pro dva: terč leží uprostřed, každý šoupe od své hrany 4 kameny a snaží se dostat blíž ke středu než
soupeř; cizí kameny smí vyrazit. Tři kola (konce), partie asi 5 minut, věk 6+.

**Varianta pravidel (OVĚŘ ve dvou zdrojích, 5.4; zatím jen ze znalosti pravidel, ne z dohledaných textů):**
pravidla curlingu (World Curling, *The Rules of Curling*, bodování) a stolní „mini curling" se shodují v bodování:
bodují jen kameny jednoho hráče, a to každý, který je v terči blíž než nejlepší soupeřův.
Zvoleno: bodování podle curlingu, kámen se počítá, když se terče dotýká; vyrážení dovoleno. Kdo začíná: jako
v curlingu po bodovaném kole začíná ten, kdo bodoval (soupeř má poslední kámen); po kole bez bodu se začátek
střídá. Zjednodušeno proti curlingu: žádné zametání, žádná ochranná zóna, žádná točivost (kámen jede rovně).

## Config

`content/tuning.yaml` → `games.soupana`; ve vektoru `{rounds, stones, extraEnds, fieldW, fieldH, zoneY, startY,
stoneR, houseR, maxSpeed, dec, eStone, maxSteps, angleMax, starMargin, aiCandidates, aiScatterAngle,
aiScatterPower, aiHitPower, sampleAngles, samplePowers, targetScale}` (default = tuning). Jednotka `u` = 0,01 mm.

- Hřiště `fieldW × fieldH` (36 000 × 64 000 u) souměrné kolem terče v (0, 0); A sedí dole (záporné y).
- Hrací pás `|y| ≤ zoneY` (20 000); kámen, který skončí mimo pás nebo vyjede z hřiště, jde pryč.
- Kámen sedadla startuje v `(0, −startY)` u A a `(0, +startY)` u B (27 000), poloměr `stoneR` 1 500.
- Terč `houseR` 9 000; kroužky `rings` kreslí jen UI.
- `targetScale: {a, b}` (Fér hra, 8.4): terč pro kameny sedadla v promile `houseR` (chybí = 1000). Dosadí ho UI
  z `handicap.flick.target_scale`; ve vektorech default 1000.
- Pouze UI: `rings`, `steps_per_frame`, `time_cap_s`, `drag_full_share`, `drag_min_dp`, `end_show_ms`.

Telefon i tablet stejné hřiště (poměr 9 : 16). Junior varianta není potřeba.

## Stav

```
{ round, thrown, starter, turn, stones: [{id, seat, x, y}], pts: {a, b}, ends: [[a, b], …], over, winner, rng }
```

- `round` kolo od 1 (nad `rounds` jsou kola navíc), `thrown` kamenů hozených v kole, `starter` kdo kolo začal.
- `turn` = `starter`, když je `thrown` sudé, jinak druhé sedadlo.
- `stones` kameny na hřišti seřazené podle `id` (= pořadí hodu v kole, 0 … 2 × stones − 1).
- `ends` body každého skončeného kola. `rng` = `Prng(seed).state`; pravidla náhodu nepoužívají.
- `winner`: `""` za hry, pak `"a"`, `"b"` nebo `"draw"`. Nic není skryté.

## Akce

`{"by": "a"|"b", "angle": α, "power": p}` a `{"by": "timeout"}`. Ve vektoru `{"by", "level"}` = hod AI.

- `angle` je sklon směru v promile v pohledu házejícího (`dx/dy × 1000`, kladný = doprava od něj), `|α| ≤ angleMax`.
- `power` 1–100. Hází jen sedadlo na tahu.
- `legalActions` vrací jen vzorek `sampleAngles × samplePowers`; legalitu určuje `isLegal` (rozsahy výše).

## Průběh

**Hod** (fyzika `mg_physics`, `specs/games/fyzika.gtt.md`): tělesa = kameny na hřišti podle `id`, pak nový kámen
s `id = thrown` na startu házejícího. `fwd` = +1 u A, −1 u B. Rychlost
`shotVelocity(sx, sy, sx + fwd × α × 100, sy + fwd × 100000, trunc(power × maxSpeed, 100))`. Svět: bez statik,
`eBody = eStone`, `dec` pro všechny, `capture` vypne těleso se středem `|x| > fieldW/2` nebo `|y| > fieldH/2`.
`simulate(world, maxSteps)`. Po zastavení zůstanou kameny zapnuté s `|y| ≤ zoneY`, ostatní jdou pryč.

Po hodu `thrown += 1`. Po hodu číslo `2 × stones` se kolo boduje:

**Bodování:** kámen je v terči, když `x² + y² ≤ (h + stoneR)²`, `h = trunc(houseR × targetScale[sedadlo kamene], 1000)`. Sedadlo s nejbližším kamenem v terči získá
bod za každý svůj kámen v terči bližší než nejbližší soupeřův v terči (nemá-li soupeř v terči nic, za všechny své
v terči). Nikdo v terči nebo shodná nejmenší vzdálenost obou → 0 : 0.

Pak se body přičtou, `ends` se prodlouží, hřiště se vyklidí, `round += 1`, `thrown = 0`, `starter` = kdo bodoval,
po kole bez bodu druhé sedadlo. Konec: po kole `round ≥ rounds` s rozdílnými body, nebo po kole
`round ≥ rounds + extraEnds` (pak i remíza). Při konci zůstanou kameny posledního kola ve stavu.

`timeout` ukončí hru hned podle bodů.

## Konec a výsledek

`{winner, score: {a, b}, stars, ends}`: `score` = body. `stars` pro A: výhra o `starMargin` a víc 3, jiná výhra 2,
remíza 1, prohra 0.

## AI

Rozpočet v iteracích = počet simulovaných hodů. Kandidáti v pořadí:

1. rovně na střed: `(0, drawPower(startY))`;
2. pro každý kámen na hřišti před házejícím (podle `id`): směr na jeho střed a síla `drawPower(vzdálenost) +
   aiHitPower / 2` (postrčit), pak `+ aiHitPower` (vyrazit), síla nejvýš 100;
3. `aiCandidates[L-1]` náhodných: `angle = ai.nextInt(2 × angleMax + 1) − angleMax`, pak
   `power = lo + ai.nextInt(hi − lo + 1)`, `lo = drawPower(startY − zoneY)`, `hi = drawPower(startY + zoneY)`.

`drawPower(d)` = nejmenší síla, jejíž volná přímá jízda (součet `v, v − dec, …` dokud kladné, `v = trunc(p ×
maxSpeed, 100)`) dojede aspoň `d`, jinak 100. Každý kandidát se odsimuluje; hodnota pro sedadlo: `±1000 × body`
(kdyby kolo skončilo teď), `±50` za každý kámen v terči (svůj +, cizí −), `− isqrt(d²) / 100` nejbližšího vlastního
v terči. Vyhrává nejvyšší, při shodě první. Nakonec rozptyl úrovně: `angle += ai.nextInt(2 × sa + 1) − sa`
(`sa = aiScatterAngle[L-1]`), `power += ai.nextInt(2 × sp + 1) − sp` (`aiScatterPower[L-1]`), oříznout do mezí.
Nápověda: úroveň `ai.hint_level` s čerstvým proudem `seatAiPrng(seed XOR (round × 16 + thrown), sedadlo)`.

## Události

1. `moved` – házející, `pieces: [id]`, `cells: [x, y]` (kde kámen zůstal); nebo `missed` – `pieces: [id]`, když šel pryč
2. `captured` – házející, `pieces` = id soupeřových kamenů, které tento hod vyrazil
3. po posledním kameni kola `scored` – sedadlo, které bodovalo, `pieces` = bodující kameny, `detail: "end"`
4. `won` (sedadlo) nebo `draw` po konci; jinak `turnPassed` (kdo hází dál)

`timeout` dává jen `won` / `draw`.

## Naproti

- Hřiště shora, souměrné kolem terče (5.3): každý šoupe od své hrany ke středu. Otočí se o 180° jen podle
  rozlosování (pravidlo A nahoře), náklon jen `TableProjection`.
- Míření tahem prstu od své hrany ke středu (`SeatPointerRouter`): směr tahu = směr hodu, délka = síla
  (`drag_full_share` výšky stolu = 100). Tah dozadu nebo kratší než `drag_min_dp` nehází. Čárkovaná čára ukazuje
  směr a volnou dojezdovou vzdálenost (bez srážek).
- Hod se přehraje po krocích (`steps_per_frame`); stůl se přehoupne k dalšímu až po zastavení všech kamenů (4.8),
  po bodovaném kole až po ukázce `end_show_ms`. Náklon fyziku neovlivňuje.
- Zástěra: body, kolo, zbylé kameny; zbylé kameny i jako tečky u startu. Skrytá informace žádná.

## Sloty

L0 kreslí kód: led, kroužky terče, kameny v barvách týmů s úchytem. Svět zatím nic nenahrazuje.

## Průvodce

Bobr (flick). **Tutoriál** `content/games/soupana/tutorial.yaml` (`SoupanaTutorial`, skutečná pravidla): 1) Bobr
šoupne kámen doprostřed terče, 2) „zkus to“ (jakýkoli hod A), 3) kameny se strkají, bod má nejbližší (ukázka hodu B,
který postrčí kámen A), 4) soupeřův kámen je v terči: hod A musí skončit v terči (`house: true`). `setup`
`{a, b: [[x, y]], starter, thrown}` (id podle pořadí hodu, začínající má sudá), `demo {by, angle, power}`. Hod je spojitý:
`legal` vrací vzorek pravidel, ale `contains` se ptá `isLegal`, takže projde každý skutečný hod dítěte.

**Komentáře** `content/games/soupana/comments.yaml`: `captured`, `scored.end`, `missed`, `won`, `draw`.

Důvody nápovědy: `capture` (hod vyrazí soupeřův kámen), `score` (po hodu by sedadlo bodovalo), jinak `generic`;
nápověda ukáže zelenou čáru hodu. AI se liší rozptylem úrovně (`aiScatterAngle`, `aiScatterPower`).

**Fér hra** (8.4, `flick`, rozdíl `e = handicapEdge`): zvýhodněný má terč × `target_scale[e]` (`targetScale`, jen pro
jeho kameny; okraj jeho terče kreslí UI v barvě týmu) a mířicí čáru × `aim_scale[e]` (čára pokračuje za kroužkem
dojezdu, který zůstává na skutečném místě).

## Změny

- 2: `targetScale` (Fér hra): terč podle sedadla kamene. Nový vektor `fair-play-bigger-target`.
