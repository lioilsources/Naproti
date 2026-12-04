# Cvrnkací fotbal

**version: 2** · engine `flick` · tahy `turns` (TF) · vektory `vectors/knofliky.json`

## Účel

Stolní fotbal s knoflíky: každý má tři knoflíky a jeden společný míček. Na tahu cvrnkneš jedním svým knoflíkem;
když trefí míček do soupeřovy branky, je gól. Kdo dá první 3 góly, vyhrál. Partie 4–8 minut, věk 6+.

**Varianta pravidel (OVĚŘ ve dvou zdrojích, 5.4):** česká „kapsa / knoflíková kopaná“ (stolní fotbal s knoflíky,
cvrnká se hřebenem nebo prstem) a anglický *penny football* / *button football* se shodují v jádru: střídavé cvrnky
vlastních kamenů, míček se nesmí cvrnkat přímo, gól po přejetí brankové čáry. Liší se počtem kamenů (3 u penny
football, 11 u knoflíkové kopané), počtem dotyků za tah a fauly. Zvoleno pro děti: 3 knoflíky, jeden cvrnk za tah,
bez faulů a bez brankáře; hraje se do 3 gólů.

## Config

`content/tuning.yaml` → `games.knofliky`. Ve vektoru `{w, h, buttonR, ballR, buttonM, ballM, goalHalf, goalDepth,
maxSpeed, buttonDec, ballDec, eBody, eWall, maxSteps, goals, maxFlicks, start, aiBudget, aiPowers, aiScatter,
aiPowerScatter, samplePowers, starMargins, targetScale}` (u = 0,01 mm, rychlost v u za krok).

- Hřiště `w × h` (60 000 × 96 000), branka A na čáře `y = 0` (u hrany A), branka B na `y = h`. Ústí branky
  `|x − w/2| ≤ goalHalf`, za čárou síť hloubky `goalDepth` (víc než poloměr míčku, míň než průměr knoflíku:
  knoflík do sítě nevjede celý).
- `targetScale` `{a, b}` (promile, chybí = 1000; Fér hra 8.4): branka, na kterou útočí sedadlo X, má ústí
  `goalHalf · targetScale[X] / 1000` (trunc). Branka u čáry `y = h` (brání B) podle `a`, branka u `y = 0` podle `b`.
  Stěny ze „Cvrnk“ se staví podle šířky každého ústí zvlášť.
- `start`: tři knoflíky A při výkopu `(x, y)`; knoflíky B jsou otočené o 180° kolem středu `(w − x, h − y)`.
  Míček při výkopu ve středu `(w/2, h/2)`.
- Jen pro UI: `steps_per_frame` (2 kroky na snímek při 60 snímcích/s), `time_cap_s`, `drag_full_share`,
  `drag_min_dp`, `grab_dp`, `aim_len`, `toast_ms`.

Junior varianta není (pravidla jsou už dětská); telefon i tablet stejné hřiště, jen větší.

## Stav

```
{ a: [[x, y] ×3], b: [[x, y] ×3], ball: [x, y], turn, goals: {a, b}, flicks, goal, over, winner }
```

- Tělesa mají pevné pořadí: knoflíky A 0–2, knoflíky B 3–5, míček 6 (to jsou `pieces` v událostech).
- `flicks` = počet cvrnků obou stran, `goal` = kdo dal gól posledním cvrnkem (`""`, `"a"`, `"b"`).
- `winner`: `""` za hry, pak `"a"`, `"b"` nebo `"draw"`. Nic není skryté, `view` = celý stav. Žádné `rng`.

## Akce

`{"by": "a"|"b", "piece": 0–2, "angle": 0–3599, "power": 1–100}` a `{"by": "timeout"}`. Ve vektoru
`{"by": "a"|"b", "level": L}` = akce AI.

- `piece` je vlastní knoflík sedadla na tahu, `angle` v desetinách stupně v souřadnicích A (0 = doprava, 900 = k B),
  `power` síla. Cvrnká jen sedadlo na tahu (`isLegal`); `legalActions` je jen vzorek: pro každý knoflík směr
  na míček a osm směrů po 450, každý se všemi `samplePowers`.

## Průběh

**Úhel.** `sin10k(a)`: tabulka `round(sin(k°) · 10000)` pro k = 0..90 (v `pitch.dart`), mezi celými stupni
lineárně `T[k] + trunc((T[k+1] − T[k]) · f, 10)`, ostatní kvadranty zrcadlením; `cos10k(a) = sin10k(a + 900)`.
`angleOf(dx, dy)` (AI, vzorek): v prvním kvadrantu nejmenší `q` s `|dx|·sin(q) − |dy|·cos(q) ≥ 0` (půlením
0..900), `q − 1`, když je ostře blíž nule; pak kvadrant podle znamének; nulový vektor = 0.

**Cvrnk.** Fyzika `specs/games/fyzika.gtt.md` (`mg_physics`): tělesa v pořadí stavu, knoflík `buttonR`, `buttonM`,
míček `ballR`, `ballM`. Rychlost `sp = trunc(maxSpeed · power, 100)`, `vx = trunc(sp · cos10k(angle), 10000)`,
`vy` se `sin10k`. Statiky (obdélníky, `eWall`, tloušťka `w`) v pořadí: levá a pravá stěna, čára A vlevo a vpravo
od ústí, zadní stěna sítě A, čára B vlevo a vpravo, zadní stěna sítě B. Srážky těles `eBody`; po každé srážce
dvojice se rychlost obou ořízne na `maxSpeed` (`v · max / |v|`, trunc), takže nic nepřeskočí stěnu. Tření
`buttonDec`, míček `ballDec`. Zachycení (krok 2): `ball.y + ballR < 0` = míček celý za čarou A, `ball.y − ballR > h`
= za čarou B; simulace tím končí. Jinak do zastavení všech těles, nejvýš `maxSteps` kroků.

**Gól.** Míček za čarou A = gól sedadla B a naopak (i vlastní gól). Po gólu se tělesa vrátí na výkop a začíná
sedadlo, které gól dostalo. Bez gólu jde tah na druhé sedadlo. Fauly nejsou. `rng` se nepoužívá; první výkop má A
(kdo sedí jako A, rozhodne rozlosování v UI).

## Konec a výsledek

Konec po cvrnku, když má někdo `goals` (3) gólů, nebo po `maxFlicks` (80) cvrncích celkem; `timeout` (UI po
`time_cap_s`) končí hned. `winner` podle gólů, shoda = `"draw"`. Výsledek `{winner, score: {a, b}, stars, flicks}`,
`score` = góly. Hvězdy pro A: výhra o `starMargins[0]` (3) a víc = 3, o `starMargins[1]` (2) = 2, jinak výhra 1,
remíza a prohra 0.

## AI

Rozpočet `aiBudget[L−1]` simulovaných cvrnků (6, 12, 18, 30, 42). Kandidáti v pořadí: cíl (1) „duch“ = bod
za míčkem na přímce od středu soupeřovy branky ve vzdálenosti `ballR + buttonR`, (2) střed míčku; pro každou sílu
`aiPowers`, pro knoflík 0–2 úhel `angleOf` od knoflíku k cíli. Vezme se prvních `min(budget, 18)`, zbytek do rozpočtu
jsou náhodní kandidáti z proudu AI: `piece = nextInt(3)`, `angle = nextInt(3600)`, `power = 20 + nextInt(81)`.

Každý kandidát se odsimuluje. Hodnota pro sedadlo: gól pro něj `+10⁹`, gól proti `−10⁹`, jinak
`−|míček − střed soupeřovy branky| + min(|míček − střed vlastní branky|, h/2)` (isqrt). Vyhrává první nejvyšší.
Pak rozptyl z proudu AI: `angle += nextInt(2s + 1) − s` (`s = aiScatter[L−1]`, desetiny stupně, mod 3600)
a `power += nextInt(2p + 1) − p` (`p = aiPowerScatter[L−1]`, ořez 1–100). Nápověda: úroveň `ai.hint_level`
s proudem `seatAiPrng(seed XOR flicks, sedadlo)`.

## Události

1. `moved` – sedadlo, `pieces: [těleso knoflíku]`
2. po gólu `scored` – sedadlo, které gól dalo, `pieces: [6]`, `detail: "own"` u vlastního gólu; když střelec
   není u konce a má `goals − 1`, ještě `nearWin` jemu
3. bez gólu, když se míček nepohnul: `missed` – sedadlo, `pieces: [těleso knoflíku]`
4. `won` (sedadlo) nebo `draw` po konci; jinak `turnPassed`, když tah přešel na druhé sedadlo (po vlastním gólu
   cvrnká znovu tentýž)
5. `timeout`: jen `won`/`draw`

## Naproti

- Hřiště shora, bez textu, souměrné: každý brání branku u své hrany, nic se neotáčí. Když rozlosování posadí A
  nahoru, otočí se celé hřiště o 180° (jako kulečník).
- Stůl se naklání k hráči na tahu, během cvrnku je rovně a přehoupne se až po zastavení těles (4.8).
- Dotyk: hráč na tahu položí prst na svůj knoflík (do `grab_dp` od okraje), táhne dozadu a pustí; směr je
  opačný k tahu, délka tahu je síla (`drag_full_share` výšky stolu = 100). Míří čára délky `aim_len · power/100`.
- Skóre a hlášky (gól, vlastní gól, nápověda) v obou zástěrách. Skrytá informace žádná.

## Sloty

Knoflíky kreslí kód v barvách týmů (lem, tvář, čtyři dírky). Později tvář figurky světa na knoflíku: `pawn`
týmu A a B (9.2). Míček a tráva jsou tokeny `knofliky.*`.

## Průvodce

Bobr (flick). Důvody nápovědy: `score` (cvrnk dá gól), `threat` (míček skončí blízko soupeřovy branky, do h/3),
`safe` (míček odejde z vlastní poloviny), jinak `generic`.

**Tutoriál** (`content/games/knofliky/tutorial.yaml`, `KnoflikyTutorial`, 4 kroky nad skutečnými pravidly; setup
`{a, b, ball, turn}`, co chybí, stojí jako při výkopu): 1) Bobr cvrnkne z výkopu knoflíkem 0 rovně na míček;
2) „zkus to“ – jakýkoli cvrnk A; 3) míček u soupeřovy branky, Bobr dá gól; 4) totéž hráč: `expect {by: a, hit: ball}`
= cvrnk musí míčkem pohnout. Cvrnk je spojitý: `legal` vrací vzorek pravidel, ale `contains` se ptá `isLegal`, takže
platí každý skutečný cvrnk dítěte.

**Komentáře** (`content/games/knofliky/comments.yaml`): `scored`, `scored.own`, `nearWin`, `missed`, `won`, `draw`;
hra po každém cvrnku volá `shellEvents(events)`.

**Fér hra** (8.4, `handicap.flick`, `e = handicapEdge` fyzického sedadla): branka, na kterou útočí zvýhodněný,
je širší (`targetScale` = `target_scale[e]` × 1000, kreslí se tak široká, jak ji hrají pravidla) a jeho mířicí
čára (tah i nápověda) je delší × `aim_scale[e]`.

## Změny

- 2: config `targetScale` (širší branka pro zvýhodněného, Fér hra), tutoriál a komentáře průvodce.
