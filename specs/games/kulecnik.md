# Kulečník

**version: 3** · engine `flick` · tahy `turns` (TF) · vektory `vectors/kulecnik.json` (v3), `vectors/gtt/kulecnik.json`
(v1 z GTT) · fyzika `specs/games/fyzika.gtt.md` v1

Převzatá pravidla GTT v1 (`specs/games/kulecnik.gtt.md`, `packages/tg_kulecnik/lib/src/rules.dart`) beze změny za
adaptérem kontraktu v2 (`packages/tg_kulecnik/lib/src/table_rules.dart`, NAPROTI_PLAN 6.3 bod 1): GTT `player` = sedadlo
A, `ai` = sedadlo B. Verze 2 přidává sedadla, junior variantu (méně koulí), události, nápovědu a výsledek `{a, b}`.
Verze 3 přidává velikost kapes pro každé sedadlo (Fér hra, 8.4).

## Účel

Zjednodušená osmička pro dva u jednoho stolu: stůl shora, kdo je na tahu, táhne prstem po stole (směr a síla).
Bez falše a bez „koule do ruky". Partie 5–10 minut, věk 8+, junior 6+.

## Config

`content/tuning.yaml` → `games.kulecnik`. Ve vektoru pole GTT v1 (`tableW` … `starLeft`) a navíc:

- `removed`: čísla koulí, které od začátku leží mimo stůl (`on = false`, poloha z trojúhelníku). Stejně plných jako
  půlených, ne osmička ani `rack[0]`; jinak `init` selže. Chybí = `[]`.
- `sampleAimR`, `samplePowers`: vzorek tahů pro `legalActions` (viz Akce).
- `pocketPmA`, `pocketPmB` (verze 3): poloměr záchytu kapes pro úder sedadla v promile `pockets` (celé číslo, chybí =
  1000). Adaptér zahraje úder převzatou funkcí `playShot` s configem střelce (`KulecnikV2Config.shotConfig`), legalitu
  zkontroluje sám (`isLegal`, stejné podmínky jako GTT `apply`); `timeout` jde dál přes `rules.apply`. S 1000 je
  výsledek totožný s GTT, `rules.dart` se nemění. AI míří podle společného configu.

**Junior:** `removed = junior_removed` (`[4, 5, 6, 12, 13, 15]`, zbudou plné 1, 2, 3, 7 a půlené 9, 10, 11, 14) a
`starLeft = star_left_junior`. Widget `KulecnikGame(junior: true)`. Pravidla jinak stejná.

UI klíče (pravidla je neznají): `steps_per_frame`, `time_cap_s`, `drag_full_share`, `drag_min_dp`, `guide_len`,
`foul_toast_ms`. Telefon i tablet stejně, stůl má poměr `(tableW + 4 ballR) : (tableH + 4 ballR)` (s mantinelem).

## Stav

```
{ balls: [{x, y, on}] × 16, turn: "a"|"b", groups: {a, b}, shots, last: {by, firstHit, pots, foul}, winner, over }
```

Jako GTT v1 s přejmenováním: `groups.a` = `playerGroup`, `groups.b` jeho doplněk (`""` při otevřeném stole);
`last.by` a `winner` jsou `""`, `"a"`, `"b"` (`winner` i `"draw"`). Nic není skryté, `view` = stav, `rng` není.

## Akce

- `{"by": "a"|"b", "op": "shot", "x": int, "y": int, "power": 1–100}` – bod míření v u a síla, jen sedadlo na tahu.
- `{"by": "timeout"}`. Ve vektoru `{"by": "a"|"b", "level": L}` = `aiAction`.

Akce je spojitá: `legalActions` vrací jen **vzorek** (pro soak): osm směrů kompasu (`(±1|0, ±1|0) × sampleAimR` od
bílé) s každou silou ze `samplePowers`, pak střed každé koule na stole se silou `samplePowers` poslední. Legalitu
rozhoduje `isLegal` (kontrakt v2): hra běží, `by` je na tahu, síla 1–100, bod míření není střed bílé.

## Průběh

Úder, fauly, přidělení skupin, kdo pokračuje, vracení bílé a osmičky: GTT v1 „Úder" body 1–8 a „Upřesnění v1".
A láme vždy (rozlosování jen rozhodne, kdo sedí jako A). Náhoda ve stavu není; simulace je celočíselná.

## Konec a výsledek

Konec osmičkou (GTT bod 4) nebo `timeout` (vyhrává strana s méně svými koulemi na stole, jinak `draw`).
`{winner, score: {a, b}, stars, left: {a, b}}`: `left` = koule skupiny sedadla na stole, otevřený stůl = velikost
skupiny `g = 7 − (plné v removed)`; `score` = `g − left`. Hvězdy pro A jen při výhře A: `left.b ≥ starLeft[0]` 3★,
`≥ starLeft[1]` 2★, jinak 1★. Bez junioru je to totéž co GTT (`score`, `playerLeft`, `aiLeft`).

## AI

GTT v1 „AI" (kandidáti přes ghost ball, `aiCandidates[L−1]` simulací, rozptyl `aiScatter[L−1]`, vždy dvě čísla z `ai`).
Sedadlo B volá GTT AI přímo. Pro sedadlo A se stav zrcadlí: skupiny se prohodí (`playerGroup → doplněk`) a `turn`
se prohodí, takže A hraje jako GTT `ai`; geometrie se nemění (AI zkouší všech šest kapes). Rozpočet = počet simulací.

## Události

Po úderu sedadla `s` (v tomto pořadí):

- faul → `missed {seat: s, pieces: [firstHit] nebo [], cells: pots, detail: "foul"}`;
- jinak spadla aspoň jedna koule skupiny `s` (po přidělení; při lámání jakákoli mimo bílou) →
  `scored {seat: s, pieces: ty koule v pořadí pádu, cells: [firstHit]}`;
- jinak `missed {seat: s, pieces: [firstHit], cells: pots}`;
- pro `s` a pak soupeře: hra neskončila, skupina je přidělená, na stole z ní nic nezbylo a předtím zbývalo
  (nebo skupina ještě nebyla) → `nearWin {seat}` (zbývá osmička);
- konec → `won {seat}` / `draw`; jinak když tah přešel → `turnPassed {seat: nový na tahu}`.

`timeout` dá jen `won` / `draw`.

## Naproti

- **Stůl se neotáčí** (5.3): kulečník je souměrný kolem středu (kapsy a mantinely), jen trojúhelník leží u B. Kdo sedí
  jako pravidlové A, má hlavu stolu u sebe: když je A nahoře (`flip`), celý stůl je kreslený o 180°, jednou na partii.
- **Houpačka** (4.8): k hráči na tahu, a to až po doběhnutí simulace (všechny koule stojí); během úderu a houpání stůl
  nebere dotyky.
- Dotyk jen sedadla na tahu (`TurnTouch`, `SeatPointerRouter`): tah kdekoli po stole, směr tahu = směr úderu,
  délka = síla (`dragPower`, plná síla při `drag_full_share` výšky stolu, kratší než `drag_min_dp` nestřílí).
  Kreslí se vodicí čára od bílé (`guide_len`, jen směr, bez odrazů) a tágo za bílou, odtažené podle síly.
- Simulace se přehrává po `steps_per_frame` krocích na snímek; stav pravidel je hotový hned (`apply`), UI jen dohraje.
- Zástěry: skóre = spadlé koule své skupiny; řádek = skupina (`kulecnikSolids` / `kulecnikStripes` / `kulecnikOpen`),
  při lámání `kulecnikAim`, po faulu v obou zástěrách `kulecnikFoul` (`foul_toast_ms`).

## Sloty

Bez slotů světa (L0): plátno, mantinel a koule kreslí kód v barvách `color.kulecnik.*`. Později `props` (9.2) pro tágo.

## Průvodce

Bobr (kategorie flick) v sólu hraje B. Nápověda: `aiAction(stav, sedadlo, hint_level)` se proudem `seatAiPrng(seed ^ shots)`;
zobrazí se jako zlatá čára od bílé na 3 s. `explain`: výhra nebo vlastní koule dolů = `score`, bez faulu = `safe`,
jinak `generic`.

- **Tutoriál** (`content/games/kulecnik/tutorial.yaml`, `KulecnikTutorial`): malý stůl jen s vypsanými koulemi, po
  lámání; pravidla rozptyl nemají, ukázka tedy dopadne přesně. 1. Bobr srazí kouli 1 do boční kapsy; 2. dítě udělá
  úder (platí jakýkoli úder A); 3. A má plné a žádnou na stole, Bobr shodí osmičku a vyhraje; 4. dítě ještě jednou.
  Úder je spojitý: `legal` vrací vzorek pravidel, jehož `contains` se ptá `isLegal`.
- **Věty** (`comments.yaml`): `scored`, `missed.foul`, `missed`, `nearWin`. Hra volá `shellEvents` po každém kroku.
- **Fér hra** (`handicap.flick`): zvýhodněné sedadlo s rozdílem `e` má kapsy `× target_scale[e]` (config
  `pocketPmA`/`pocketPmB`, kreslí se kapsy sedadla na tahu, přehrávání simuluje s configem střelce) a vodicí čáru
  `guide_len × aim_scale[e]` (úder bere jen směr, takže se síla ani bod míření nemění).

## Změny

- 3: `pocketPmA`, `pocketPmB` (Fér hra), nové vektory `handicap-*`.
