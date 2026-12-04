# Kuželky

**version: 3** · engine `sport` · tahy `turns` (TF) · vektory `vectors/bowling.json` (v3), `vectors/gtt/bowling.json`
(v1 z GTT) · fyzika `specs/games/fyzika.gtt.md` v1

Převzatá pravidla GTT v1 (`specs/games/bowling.gtt.md`, `packages/tg_bowling/lib/src/rules.dart`) jsou pro jednoho
hráče na deset framů. Verze 2 (`packages/tg_bowling/lib/src/table_rules.dart`) z nich dělá hru pro dvě sedadla:
každé sedadlo má vlastní dráhu ve tvaru stavu v1 a vlastní `rng`; hod, rozptyl a fyzika jsou beze změny funkce GTT
(`rollVelocity`, `simulateRoll`), logika framu je GTT s posledním framem `frames` místo 10.

## Účel

Bowling pro dva u jednoho stolu: dráha se otočí k tomu, kdo hází, a ten táhne prstem od své hrany ke kuželkám.
Hráči se střídají po celých framech, každý jich hraje `frames` (5). Partie 4–6 minut, věk 5+.

## Config

`content/tuning.yaml` → `games.bowling`. Klíče v1 (`lane_w` … `max_steps`, `scatter`) beze změny; nové klíče v2:

| klíč | význam | default |
|---|---|---|
| `frames` | framů na sedadlo | 5 |
| `human_level` | úroveň rozptylu (index do `scatter`) pro hod člověka i průvodce | 2 |
| `ai_tries` | rozpočet AI: kolik hodů nasimuluje, úroveň 1–5 | [3, 6, 12, 30, 200] |
| `ai_powers` | síly hodů v `legalActions` | [55, 80, 100] |
| `round_star_scores` | skóre A pro 3★, 2★, 1★ po `frames` framech | [85, 65, 45] |
| `court_aspect`, `lane_share`, `near_share`, `drag_full`, `settle_ms` | jen UI | 0.62, 0.5, 0.3, 0.4, 700 |

Ve vektoru pole v1 bez `level` a navíc `{levelA, levelB, frames, aiTries, aiPowers}`; `starScores` jsou
`round_star_scores`. `levelA` / `levelB` je rozptyl hodu sedadla.

Verze 3: nepovinné `ballRA`, `ballRB` (default `ballR`) = poloměr koule v hodech sedadla (Fér hra, 8.4). Dráha
sedadla dostane vlastní `BowlingConfig` s tímto `ballR` (meze `x` hodu i simulace); `rules.dart` se nemění.
Telefon i tablet stejně; junior varianta je menší `human_level`.

## Stav

```
{ a: <dráha>, b: <dráha>, turn: "a"|"b", over }
dráha = { frame, roll, standing, rolls, score, lastKnocked, over, rng }   // přesně stav GTT v1
```

`over` dráhy = sedadlo dohrálo všechny framy; `over` hry = obě dráhy dohrály, nebo `timeout`. `score` dráhy je
`total(rolls)` přes `frames` framů. Nic není skryté; `view` vynechá jen `rng` drah.

## Akce

- `{"by": "a"|"b", "op": "roll", "x": int, "aim": int, "power": int}` – jen sedadlo `turn`; meze jako v1
  (`ballR ≤ x ≤ laneW − ballR`, síla 1–100, `aim` libovolné).
- `{"by": "timeout"}` – `over = true`, nic jiného se nemění.
- Po konci je každá akce nelegální. Ve vektoru `{"by": "a"|"b", "level": L}` = `aiAction`.

`legalActions(s, sedadlo)` je reprezentativní seznam (pro AI a soak), ne všechny legální hody: pro `dx` −2…2,
`j` −3…3, `p` z `aiPowers` (v tomto pořadí vnořeně) hod `x = laneW div 2 + dx × pinDx`, `aim = laneW div 2 + j × pinDx`,
`power = p`. Sedadlu, které není na tahu, prázdný.

## Průběh

- Start: obě dráhy jako v1 `start` (frame 1, hod 1, stojí všech 10). `rng` dráhy A = `Prng(seed).state` (jako GTT),
  dráhy B = `Prng(seed XOR 0x2545F491).state`. Začíná A.
- Hod sedadla: přesně v1 „Pravidla" nad jeho dráhou s jeho `level` (rozptyl `ex`, pak `ey` z `rng` dráhy, simulace,
  `k`, vyškrtnutí), kde framy 1 … `frames − 1` jsou v1 framy 1–9 a frame `frames` je v1 frame 10 (znovu postavení,
  třetí hod po strike nebo spare). `score = total(rolls)` přes `frames` framů: poslední frame je součet svých hodů.
- Tah přejde na druhé sedadlo, když hodem skončil frame (dráha přešla na další frame nebo dohrála), a druhé sedadlo
  ještě nedohrálo. Jinak hází dál totéž sedadlo.
- Při `frames = 10` je dráha A krok po kroku stav GTT v1 (pojistka vektorů GTT).

## Konec a výsledek

Konec, když dohrají obě dráhy, nebo po `timeout`. `{winner, score: {a, b}, stars, rolls: {a, b}}`: víc bodů vyhrává,
shoda `draw`. `stars` pro A: 0, když A nevyhrálo, jinak podle `starScores` (≥ první → 3★, …, pod třetí 0).

## AI

`aiAction(s, sedadlo, L, ai)`: rozpočet `n = aiTries[L − 1]` simulací. Když `n ≥` počet `legalActions`, zkusí všechny
v pořadí (a skončí u prvního, který srazí všechny stojící); jinak `n`krát vybere index `ai.nextInt(počet)`. Odhad
hodu = počet sražených kuželek ze simulace v1 **bez rozptylu** (normované míření, rychlost podle síly). Vybere
nejvyšší odhad, při shodě nižší index. `rng` dráhy AI nečte. Skutečný hod pak dostane rozptyl jako u člověka.

## Události

Po hodu sedadla v pořadí:

1. `missed` (sedadlo), když `k = 0`; jinak `scored` (sedadlo, `pieces` = indexy sražených kuželek 0–9, když jsou ze
   stavů známé: všechny stojící při sražení všech, jinak jen uvnitř framu), `detail` `strike` (sražených všech 10
   z plného postavení), `spare` (zbytek), jinak prázdný.
2. `streak` (sedadlo, `detail` = počet strike za sebou), když strike následuje po strike téhož sedadla.
3. `comeback` (sedadlo), když sedadlo před hodem prohrávalo a teď vede (soupeř už házel).
4. `won` / `draw` při konci, jinak `turnPassed` (nové sedadlo), když tah přešel.

Po `timeout` jen `won` / `draw`.

## Naproti

- Dráha je směrové hřiště (4.2): v `naproti` se otočí k sedadlu na tahu (`rotate_court_ms`) a nakloní (4.8) až po
  dojetí hodu a `settle_ms`. V `solo` a `loutky` zůstává k dolní hraně.
- Dotyk `TurnTouch`: hráč na tahu položí prst v náběhu (svůj konec dráhy) a táhne ke kuželkám. Start `x` = prst,
  míření = kde přímka tahu protne řadu první kuželky, síla = délka tahu (`drag_full` výšky stolu = 100). Během tahu
  se kreslí koule a mířicí čára.
- Kreslení: plato kuželek v měřítku, dlouhý náběh stlačený do pásu u hráče. Hod se přehraje ze simulace (náběh
  zhruba 40 snímků, pak `steps_per_frame` kroků na snímek). Sražené kuželky se po hodu uklidí.
- Každá zástěra: skóre, zápis framů svého sedadla (značky X, /, −, průběžný součet), kolo, strike a spare nápisem.

## Sloty

Koule a kuželky ze slotu `props` (9.2), koule s okrajem v barvě týmu, dráha v materiálu světa. Bez nich kreslí kód (L0).

## Průvodce

Bobr (kategorie fyzika). Nápověda: `aiAction` na `hint_level`, kreslí zelenou mířicí čáru; důvod `score`, když
odhad srazí všechny stojící, jinak `generic`.

- **Tutoriál** (`content/games/bowling/tutorial.yaml`, `BowlingTutorial`): bez rozptylu (`bowlingTutorialConfig`),
  ukázky dopadnou, jak Bobr říká. 1. Bobr hodí od své hrany (srazí 9); 2. dítě hodí (platí jakýkoli hod A);
  3. zbyla kuželka 4, Bobr ji dorazí; 4. stojí 6 a 10, dítě hází. `setup.standing` = druhý hod framu 1. Hod je
  spojitý: `legal` vrací vzorek `legalActions`, jehož `contains` přijme každý hod sedadla na tahu v mezích pravidel.
- **Věty** (`comments.yaml`): `scored.strike`, `scored.spare`, `missed`, `streak`, `comeback`. Hra volá
  `shellEvents` po každém hodu.
- **Fér hra** (`handicap.sport`): zvýhodněné sedadlo s rozdílem `e` hází koulí `ball_r × target_scale[e]`
  (`ballRA`/`ballRB`, širší stopa mezi kuželkami, koule se tak i kreslí) a jeho mířicí čára pokračuje za první
  kuželku až k lůžku (`head_y × aim_scale[e]`, nejdál `deck_y1`). Rozptyl (`levelA`/`levelB`) se nemění.

## Změny

- 3: `ballRA`, `ballRB` (Fér hra), vektory `handicap-*`; engine v hlavičce opraven na `sport` (katalog).
