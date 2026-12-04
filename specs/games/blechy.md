# Blechy

**version: 1** · engine `flick` · tahy `turns` (TF) · vektory `vectors/blechy.json` · kontrakt `specs/README.md`

## Účel

Uprostřed stolu stojí miska, každý má 6 žetonů („blech“) a střídavě je cvrnká, aby do misky skočily. Kdo má po
10 cvrncích víc žetonů v misce, vyhrává; kdo tam má všech 6 na konci kola, vyhrává hned. Partie 3–4 minuty, věk 5+.

Varianta ověřená ve dvou zdrojích: pravidla anglické asociace tiddlywinks (ETwA: cvrká se z místa, kde žeton leží,
„squop“ = žeton na cizím žetonu ho blokuje, za trefu do misky cvrk navíc) a dětská krabicová hra „blechy“ (každý
cvrká své blechy do kalíšku uprostřed, kdo je tam má dřív). Zvolili jsme dětskou kostru s cvrkem z místa dopadu
z ETwA; squop ani cvrk navíc nejsou (viz Průběh).

## Config

`content/tuning.yaml` → `games.blechy`; ve vektoru `{widthMm, lengthMm, counterR, bowlR, startMm, counters, flicks,
refMm, scatterA, scatterB, aiAimErr, approachMm, starMargins}`.

| klíč | význam | default |
|---|---|---|
| `width_mm`, `length_mm` | hřiště (mm); A cvrká od `y = 0`, B od `y = length_mm` | 300, 500 |
| `counter_r` | poloměr žetonu | 11 |
| `bowl_r` | střed žetonu do této vzdálenosti od středu = v misce | 40 |
| `start_mm` | startovní místo (žetony v ruce) od vlastní hrany, uprostřed šířky | 30 |
| `counters` | žetonů na sedadlo | 6 |
| `flicks` | cvrnků na sedadlo | 10 |
| `ref_mm` | délka cvrnku, ke které patří rozptyl | 250 |
| `seat_scatter` | rozptyl obou lidí v `naproti` a `loutky` (mm na `ref_mm`) | 70 |
| `scatter` | rozptyl člověka v sólu podle úrovně 1–5 | [55, 62, 70, 78, 86] |
| `ai_scatter` | rozptyl průvodce v sólu podle úrovně | [130, 105, 85, 70, 58] |
| `ai_aim_err` | chyba míření AI podle úrovně (mm) | [50, 35, 22, 10, 0] |
| `approach_mm` | vzorek `legalActions` míří i takhle daleko od středu | 70 |
| `star_margins` | náskok pro 3★, 2★, 1★ | [3, 2, 1] |
| `hop_ms`, `nudge_ms`, `rest_ms` | skok, odstrčení, klid před přehoupnutím (UI) | 700, 200, 500 |
| `pick_mm`, `min_drag_dp` | jak blízko žetonu se prst chytí, nejkratší tah (UI) | 30, 14 |
| `time_cap_s` | časový strop | 300 |

`scatterA`, `scatterB` dosadí UI podle režimu (sólo: člověk `scatter`, průvodce `ai_scatter` podle úrovně; jinak
oba `seat_scatter`). Tady se zapojí handicap `flick` (8.4). Junior varianta není potřeba, mladšímu pomůže menší
rozptyl. Telefon i tablet stejně, hřiště se roztáhne.

## Stav

```
{ turn: "a" | "b", a: [{at, x, y} × counters], b: [...], usedA, usedB, over, rng }
```

Souřadnice v mm v pohledu sedadla A (`x` zleva, `y` od hrany A). `at`: `hand` (ještě v ruce, leží na startovním
místě sedadla), `field` (leží na hřišti), `bowl` (v misce, `x, y` = kde dopadl). `usedX` = odehrané cvrnky. Nic
skrytého; `view` vynechá jen `rng`.

## Akce

`{by: "a" | "b", piece, x, y}`: sedadlo na tahu cvrkne svůj žeton `piece` (0..counters−1) a míří na bod `(x, y)`;
`{by: "timeout"}`. Cvrknout smí žeton `field` nebo první žeton `hand` (nejnižší index). Cíl musí ležet na hřišti:
`r ≤ x ≤ width − r`, `r ≤ y ≤ length − r` (`r = counterR`). Akce je spojitá: `legalActions` vrací jen vzorek
(pro každý cvrnkatelný žeton střed misky a body `approachMm` od středu směrem k vlastní hraně, doleva a doprava),
o legalitě rozhoduje `isLegal`.

## Průběh

Začíná A (rozlosování: začíná-li horní hráč, sedí na sedadle A pravidel a hřiště se kreslí otočené `flip`).
Cvrnk žetonu z bodu `F` (jeho poloha; v ruce startovní místo `(width/2, startMm)` pro A, `(width/2, length −
startMm)` pro B) na cíl `T`:

1. `d = isqrt(|T − F|²)`, `s = scatterX · d ~/ refMm` (celá čísla, `~/` dělí k nule).
2. Z `rng`: `x' = Tx + nextInt(2s + 1) − s`, pak `y' = Ty + nextInt(2s + 1) − s`; obojí oříznout na hřiště.
3. Dosednutí bodu `P`: je-li `|P − M|² ≤ bowlR²` (`M` = střed hřiště), je žeton `bowl`. Leží-li na okraji misky
   (`bowlR < |P − M| < bowlR + r`), sklouzne ven na `|P − M| = bowlR + r` (`M + (P − M) · (bowlR + r) ~/ |P − M|`,
   `|·|` = isqrt). Jinak leží, kde dopadl.
4. Žádný squop: dopadne-li žeton na hřiště a některý jiný žeton `field` (pořadí A0..A5, B0..B5, jen jeden
   průchod podle poloh před cvrnkem) má střed blíž než `2r`, odstrčí ho po přímce od dopadu na vzdálenost `2r`
   (`P + D · 2r ~/ |D|`; při `D = 0` je `D = (0, 1)` pro cvrnk A, `(0, −1)` pro B), oříznout na hřiště a dosednout
   podle bodu 3. Odstrčený žeton tak může spadnout do misky a počítá se svému majiteli.
5. `usedX += 1`, tah má druhé sedadlo (vždy se střídá, ani trefa nedává cvrk navíc).
6. Konec (`over`): po cvrnku B (kolo je celé, `usedA = usedB`), když má některé sedadlo všech `counters` v
   misce nebo B odehrálo `flicks` cvrnků; a hned, když sedadlo na tahu nemá co cvrknout (všechno v misce, třeba
   po odstrčení soupeřem). Obě sedadla tak mají stejně cvrnků, výhoda začínajícího mizí.

`timeout`: `over`. Rozptyl se zvětšuje s délkou cvrnku, proto se vyplatí žeton nejdřív přiblížit a pak trefit.

## Konec a výsledek

`{winner, score: {a, b}, stars}`; skóre = žetony v misce, vyhrává víc, shoda = remíza. Hvězdy pro A (sólo) podle
náskoku a `starMargins` (náskok ≥ 3 → 3★, ≥ 2 → 2★, ≥ 1 → 1★, jinak 0).

## AI

`aiAction(seat, level)`: vybere cvrnkatelný žeton nejblíž středu misky (shoda: nižší index) a míří na střed `M`.
Chyba míření `e = aiAimErr[level − 1]`: je-li `e > 0`, z proudu AI `x += nextInt(2e + 1) − e`, pak totéž pro `y`;
oříznout na hřiště. Rozpočet 1 iterace. Popojít nejdřív blíž se nevyplatí (minutý žeton leží u misky sám), proto
to AI nedělá; úrovně dělí chyba míření a v sólu `ai_scatter`. Simulace 400 partií se stejným rozptylem 70:
úroveň 5 proti 1 vyhraje 84 %, rovné úrovně jsou vyrovnané (každé sedadlo 34–38 %, zbytek remízy).

## Události

Pořadí v tahu: `moved` (`seat`, `pieces: [id]`; id žetonu A = index, B = `counters` + index), `moved` s
`detail: nudge` a `pieces` odstrčených žetonů (jen když nějaký), `scored` za cvrknutý žeton v misce (`seat`, `pieces`),
`scored` s `detail: nudge` za každý odstrčený žeton, který spadl do misky (`seat` = majitel), `missed` (`seat`,
`pieces`), když cvrknutý žeton do misky nepadl, `nearWin` za sedadlo, kterému právě začal chybět poslední žeton,
pak `won` / `draw` při konci, jinak `turnPassed` (`seat` = kdo je na tahu). `timeout` dá jen `won` / `draw`.

## Naproti

Hřiště je souměrné kolem misky a neotáčí se; každý cvrká od své hrany (pás v barvě týmu, startovní místo s
hromádkou žetonů v ruce). Žetony jsou třídy C a leží na desce, promítají se s ní. Deska se nakloní k cvrnkajícímu
až poté, co žeton doskočil, odstrčené dojely a vše `rest_ms` leželo (5.3); během toho stůl dotyk nebere. Náklon
dopad neovlivní. Skóre (žetony v misce) a zbylé cvrnky jsou v zástěrách.

Míření: prst položený na vlastní žeton (do `pick_mm`; v ruce na startovním místě) a tažený tam, kam má skočit;
čárkovaná čára a kroužek ukazují cíl (rozptyl ne). Puštění po tahu aspoň `min_drag_dp` cvrkne, ťuknutí ne. Skok je
oblouk: žeton se po cestě zvětší a stín zůstane na desce; žetony v misce leží v hloučku.

## Sloty

`counter` (žeton s portrétem `pawn` týmu A a B, zatím L0 kód), `field` (materiál hřiště), `bowl` (miska).
Zvuky `flip` (cvrnk), `place` (dopad), `goal` (v misce).

## Průvodce

Bobr (fyzikální). Nápověda ukáže cíl `aiAction` úrovně `ai.hint_level`; důvod `score`, když cíl je v misce
a `s ≤ bowlR`, `risk`, když je v misce a `s > bowlR`, jinak `develop` (popojití).

**Tutoriál** (`content/games/blechy/tutorial.yaml`, `BlechyTutorial`, 8.1): rozptyl obou `seat_scatter` (jinak by
ukázky v sólu dopadly jinak), `setup {a, b, turn, seed}`: vypsané žetony leží na hřišti, ostatní v ruce, `seed`
určí rozptyl, takže ukázka dopadne vždy stejně. 1) ukázka cvrnku z ruky do misky, 2) „zkus to“ (`expect {by: a}`,
platí každý legální cvrnk), 3) z dálky blecha často mine, ukázka popojití blíž, 4) zblízka do misky
(`expect {by: a, bowl: true}`), 5) ukázka odstrčení: soupeřův žeton na okraji spadne do misky svému majiteli.
Legalitu pokusu rozhoduje `isLegal` (akce je spojitá, `legal` vrací vzorek, jehož `contains` se ptá pravidel).

**Komentáře** (`content/games/blechy/comments.yaml`, 8.3): `scored`, `scored.nudge`, `moved.nudge`, `missed`,
`nearWin`, `draw`; klíče `blechy_comment_<štítek>_<n>`. Hra volá `shellEvents` po každém cvrnku.

**Fér hra** (8.4, `handicap.flick`): pravidla se nemění. Zvýhodněné sedadlo (`e = handicapEdge`) má rozptyl
`scatterX / target_scale[e]` (zaokrouhleno): menší rozptyl je totéž jako větší miska pro jeho cvrnky.
`aim_scale` se nepoužije: čára vede přímo do zamířeného bodu, delší čára by nic nepřidala.
