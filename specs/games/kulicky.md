# Kuličky

**version: 3** · engine `flick` · tahy `turns` (TF) · vektory `vectors/kulicky.json` (v3), `vectors/gtt/kulicky.json` (v1 z GTT)

Pravidla jsou převzatá z GTT beze změny (`specs/games/kulicky.gtt.md`, `packages/tg_kulicky/lib/src/rules.dart`).
Verze 2 je kontrakt v2 (`specs/README.md`): sedadla, vlastní řada rozptylu pro každé sedadlo, události, pohled,
důvod nápovědy, AI pro obě sedadla. Verze 3 přidává poloměr důlku pro každé sedadlo (Fér hra, 8.4).

## Účel

Důlek uprostřed stolu, každý cvrnká kuličku od své hrany. Kulička v důlku dá body, jinak bod bere bližší. 5 kol,
partie 2–3 minuty, věk 5+.

## Config

`content/tuning.yaml` → `games.kulicky`. Ve vektoru `{rounds, holeR, holePoints, closerPoints, scatterA, scatterB,
starMargins}`; `scatterA` a `scatterB` jsou řady rozptylu sedadel (mm pro úroveň 1–5). Adaptér přijme i klíče GTT
`scatter` (= A) a `aiScatter` (= B), takže vektory GTT procházejí beze změny.

Verze 3: nepovinné `holeRA`, `holeRB` (mm, default `holeR`) = důlek, který platí pro výstřely sedadla. Adaptér má
dvě instance převzatých pravidel (důlek A a důlek B) a výstřel vyhodnotí ta střelcova; `rules.dart` se nemění.

UI sestaví config takto:

- `naproti`, `loutky`: obě sedadla `scatter`, úroveň `naproti_level` (dva lidé mají stejné podmínky);
- `solo`: sedadlo průvodce `ai_scatter`, hráč `scatter`, obě strany úroveň zvolenou v Galerii (jako v GTT).

Jen pro UI (nová čísla v `games.kulicky`): `field_w`, `field_h` (hřiště v mm kolem důlku), `start_y` (vzdálenost
kuličky u hrany od důlku), `marble_r`, `roll_ms` (dojezd kuličky), `min_flick_px` (kratší tah není cvrnk),
`flick_mm_per_px` (z GTT: délka tahu → vzdálenost míření). Junior varianta: větší `hole_r` (zatím není).

## Stav

```
{ round, turn, pts: {a, b}, shots: {a: {x, y, inHole}, b: {x, y, inHole}}, over, rng }
```

Jako v1, jen se jmény sedadel: `a` = `player`, `b` = `ai`, `turn` `"a"`|`"b"`. Souřadnice v mm, důlek v (0, 0),
osa y míří od A k B. Nic není skryté; `view` vynechá jen `rng`.

## Akce

`{"by": "a"|"b", "x": int, "y": int, "level": int}` (bod míření a úroveň rozptylu), `{"by": "timeout"}`.
Ve vektoru `{"by": "a"|"b", "level": L}` = akce AI. `legalActions` je konečný vzorek (do důlku a o dvě šířky
důlku vedle, pro každou úroveň řady); `apply` přijme jakýkoli bod míření.

## Průběh

Jako v1 (`kulicky.gtt.md`, „Pravidla“), s řadou rozptylu podle sedadla: `s = scatterA[level − 1]` pro A,
`scatterB[level − 1]` pro B; dopad `x' = x + nextInt(2s + 1) − s`, pak `y'` stejně (z `rng`). Začíná A, kolo
vyhodnotí výstřel B. Fyzika se nesimuluje: GTT počítá jen dopad s rozptylem a stejně tak v2. Dojezd kuličky
k dopadu je jen animace v UI (`roll_ms`, zpomalování).

## Konec a výsledek

Po `rounds` kolech nebo `timeout` (rozehrané kolo se nepočítá). `{winner, score: {a, b}, stars}`: `winner` podle
bodů, `"draw"` při shodě; hvězdy pro A podle náskoku `starMargins` (3, 2, 1), jen v `solo`.

## AI

Obě sedadla jako AI GTT: míří přímo do důlku `{x: 0, y: 0, level}`, přesnost dělá řada rozptylu sedadla. Proud AI
nepoužívá. Úrovně 1–5 = řádek řady (průvodce v `solo` má `ai_scatter`: úroveň 1 rozptyl 110 mm, 5 jen 40 mm).

## Události

Po výstřelu v tomto pořadí:

1. `scored` (`seat` střelce, `cells` = `[x', y']`, `detail: "hole"`), když kulička skončila v důlku, jinak `missed`
   (`seat`, `cells`);
2. jen po výstřelu B: `scored` (`seat` bližšího, `pieces: [closerPoints]`, `detail: "closer"`), když není v důlku
   žádná a vzdálenosti se liší;
3. `turnPassed` (`seat` dalšího střelce), nebo na konci `won` (`seat`) / `draw`.

`timeout`: jen `won` / `draw`.

## Naproti

- Hřiště je souměrné kolem důlku (5.3), takže se neotáčí; když rozlosování posadí A nahoru, otočí se celé o 180°.
  Každý cvrnká od své hrany (značka v barvě týmu) směrem k důlku.
- Míření: tah prstem kdekoli na stole (jen hráč na tahu, `SeatPointerRouter`), kulička se objeví u značky,
  přerušovaná čára ukazuje bod míření; puštění = cvrnk. Kratší tah než `min_flick_px` se nepočítá.
- Kulička dojede `roll_ms`, teprve pak se stůl přehoupne k dalšímu (4.8: TF až po zastavení těles). Náklon je jen
  pohled, pravidla o něm nevědí.
- Na hřišti zůstává poslední kulička každého sedadla, dokud nevystřelí znovu; tečky u důlku ukazují odehraná kola.
- Skrytá informace žádná.

## Sloty

Zatím L0 z kódu: hřiště, důlek a kuličky v barvách týmů (`design/tokens.json` → `color.kulicky`). Ze světa později
`props.kulicka` (9.2) a materiál hřiště.

## Změny

- 3: `holeRA`, `holeRB` (Fér hra), nové vektory `handicap-*`.

## Průvodce

Průvodce Bobr. Důvod nápovědy `score` (mířit do důlku); nápověda ukáže čáru od značky k důlku.

- **Tutoriál** (`content/games/kulicky/tutorial.yaml`, `KulickyTutorial`): bez rozptylu (`kulickyTutorialConfig`),
  takže ukázka dopadne, kam Bobr řekne. 1. Bobr cvrnkne do důlku; 2. dítě cvrnkne (platí jakýkoli výstřel A);
  3. B cvrnkne blíž než kulička A, bližší bere bod; 4. dítě ještě jednou. Míření je spojité: `legal` vrací vzorek
  pravidel, jehož `contains` přijme každý výstřel sedadla na tahu.
- **Věty** (`comments.yaml`): `scored.hole`, `scored.closer`, `missed`, `won`. Hra volá `shellEvents` po každém kroku.
- **Fér hra** (`handicap.flick`): zvýhodněné sedadlo s rozdílem `e` má důlek `holeR × target_scale[e]` (config
  `holeRA`/`holeRB`, kreslí se důlek střelce na tahu) a mířicí čáru prodlouženou za bod míření `× aim_scale[e]`.
  Řada rozptylu se handicapem nemění.
