# Pétanque

**version: 2** · engine `flick` · tahy `turns` (TF) · vektory `vectors/petanque.json` · fyzika `specs/games/fyzika.gtt.md` v1
(`packages/mg_physics`, celá čísla, pevný krok)

Nová hra (NAPROTI_PLAN 5.2 č. 42, M4-S14). Pravidla jsou vlastní, nad převzatou fyzikou `mg_physics`; z GTT `koulena`
se nic nepřebírá.

## Účel

Pétanque pro dva u jednoho stolu: prasátko leží u středu, každý má 3 koule a hází je od své hrany. Kolo vyhraje ten,
čí koule je nejblíž prasátku, a dostane bod za každou kouli bližší než nejlepší koule soupeře. Hraje se do 5 bodů.
Partie 4–8 minut, věk 6+.

**Varianta pravidel (OVĚŘ ve dvou zdrojích, 5.4; zapsáno podle pravidel FIPJP a ČAPEK, zatím jen z paměti):**
obě pravidla se shodují v tom, co tu bereme: hází strana, která bod **nedrží**; když jedné straně dojdou koule, dohází druhá;
po kole boduje jen bližší strana, a to každou koulí bližší než nejlepší koule soupeře; při stejné vzdálenosti
nejbližších koulí se neboduje. Zjednodušení pro děti: hraje se do 5 (ne do 13), prasátko nehází hráč, ale položí
ho pravidla k středu (náhoda ze stavu), hřiště má mantinely (koule se odrazí, nic nevypadne), každý hází vždy ze
středu své hrany (jen směr a síla), a když hra dojde do 7. kola, rozhodne skóre. Kolo začíná jeho vítěz (jako
FIPJP), po kole bez bodů začíná ten, kdo minule nezačínal (FIPJP by nechal házet
toho, kdo naposledy házel prasátko; tady se střídá kvůli férovosti).

## Config

`content/tuning.yaml` → `games.petanque`. Ve vektoru (camelCase): `fieldW`, `fieldH` (hřiště v u = 0,01 mm, na
výšku), `ballR`, `ballM`, `jackR`, `jackM` (poloměr a hmotnost koule a prasátka), `startInset` (střed hozené koule od
vlastní hrany), `jackJitter`, `maxSpeed` (u za krok při síle 100), `dec` (tření za krok), `eBall`, `eWall`
(odrazivost ‰), `maxSteps`, `angleMax`, `ballsPerSide` (3), `target` (5), `maxRounds` (7), AI `aiBudget`,
`aiAngleStep`, `aiPowerStep`, `aiAngleScatter`, `aiPowerScatter`, hvězdy `starOpp`, vzorek `sampleAngles`,
`samplePowers`, Fér hra `targetScale: {a, b}` (promile, default 1000 pro obě; chybí-li klíč, platí 1000).

Jen pro UI: `steps_per_frame`, `time_cap_s`, `round_pause_ms` (dohrané kolo zůstane ležet), `drag_full_share`
(tah přes tento podíl výšky stolu = síla 100), `drag_min_dp`, `guide_len` (délka mířicí čáry). Telefon i tablet
stejně, stůl má poměr `(fieldW + 2 ballR) : (fieldH + 2 ballR)`. Junior varianta zatím není.

## Stav

```
{ jack: {x, y}, balls: [{by, x, y}], turn, starter, round, score: {a, b}, throws,
  lastRound?: {winner, points, jack, balls}, over, winner, rng }
```

- Souřadnice sedadla A: x doprava, y nahoru; A hází od hrany `y = 0`, B od `y = fieldH`.
- `balls` jsou koule tohoto kola v pořadí hodů (`by` = `"a"` | `"b"`); index v poli je id koule v událostech.
- `starter` začínal toto kolo, `round` od 1, `throws` = hody za celou partii.
- `lastRound` (chybí v 1. kole) je naposledy dohrané kolo tak, jak leželo: `winner` `""` (nikdo) | `"a"` | `"b"`.
- `winner`: `""` za hry, pak `"a"`, `"b"` nebo `"draw"`. Nic není skryté, `view` = stav.

## Akce

- `{"by": "a"|"b", "angle": int, "power": 1–100}` – hod sedadla na tahu. `angle` je úhel v souřadnicích házejícího:
  o kolik jednotek do strany (kladně doprava z pohledu házejícího) na 1000 jednotek dopředu, `|angle| ≤ angleMax`.
- `{"by": "timeout"}` – vypršel časový strop. Ve vektoru `{"by": "a"|"b", "level": L}` = `aiAction`.

Akce je spojitá: `legalActions` vrací jen **vzorek** (pro soak) – každý `sampleAngles` s každou `samplePowers`
v tomto pořadí. O legalitě rozhoduje `isLegal`: hra běží, `by` je na tahu, úhel a síla v mezích.

## Průběh

1. `init`: `rng = Prng(seed)`, prasátko `x = fieldW/2 + rng.nextInt(2j + 1) − j`, pak `y` stejně od `fieldH/2`
   (`j = jackJitter`); `turn = starter = "a"`, kolo 1, skóre 0 : 0.
2. **Hod** (`simulateThrow`): tělesa jsou prasátko (index 0), koule kola v pořadí hodů a nová koule ve středu
   házejícího (`x = fieldW/2`, `y = startInset` u A, `fieldH − startInset` u B). Nová koule dostane rychlost
   `shotVelocity(start, start + f·(angle, 1000), trunc(power · maxSpeed, 100))`, `f = +1` u A a `−1` u B (hřiště je
   souměrné kolem středu, hod B je zrcadlem hodu A). Svět `mg_physics`: čtyři stěny `RectStatic` kolem hřiště
   s `eWall`, srážky těles s `eBall` a hmotnostmi, tření `dec` pro všechna tělesa, bez záchytu, nejvýš `maxSteps`
   kroků. Prasátko se při zásahu hýbe (je lehčí), koule se navzájem vyrážejí.
3. **Kdo dál** (kolo běží): když jedné straně došly koule, hází druhá. Jinak „bod drží“ strana, jejíž nejbližší
   koule je k prasátku ostře blíž podle **bodové vzdálenosti**; hází ta druhá. Bodová vzdálenost koule sedadla S je
   `d² · t(soupeř S)²` (`d²` čtverec vzdálenosti středů, `t` = `targetScale` sedadla, celá čísla): to je `d²/t(S)²`
   vynásobené `t(a)² · t(b)²`, takže sedadlo s větším `t` má „větší prasátko“. Při `t(a) = t(b)` stejné pořadí
   a shody jako čtverec vzdálenosti. Při shodě hází soupeř
   toho, kdo právě házel.
4. **Konec kola** po `2 · ballsPerSide` koulích: bod drží-li strana S, dostane bod za každou svou kouli ostře bližší
   (bodová vzdálenost) než nejbližší koule soupeře; při shodě nikdo. `lastRound` = toto kolo.
5. Když má někdo `≥ target` bodů nebo to bylo kolo `maxRounds`, hra končí a koule zůstanou ležet. Jinak nové kolo:
   prasátko z `rng` jako v bodě 1, `balls = []`, `round + 1`, začíná vítěz kola (`starter = turn`), po kole bez
   bodů soupeř minulého `starter`.
6. `timeout`: hra končí hned se současným skóre.

## Konec a výsledek

`{winner, score: {a, b}, stars, rounds}`: vítěz má víc bodů, stejně = `draw`. Hvězdy pro A jen při výhře A:
soupeř má nejvýš `starOpp[0]` bodů 3★, nejvýš `starOpp[1]` 2★, jinak 1★.

## AI

Rozpočet = počet simulovaných hodů `aiBudget[L−1]` (3, 6, 12, 20, 28). Kandidáti v tomto pořadí:

1. **přihrávka**: úhel ke středu prasátka (`angleTo`: `trunc(bok · 1000, dopředu)`, dopředu aspoň 1, ořez na
   `±angleMax`) a síla, která kouli zastaví těsně před prasátkem: `v = isqrt(2 · dec · d)`, `d` = vzdálenost
   start–prasátko `− ballR − jackR`, síla = `ceil(v · 100 / maxSpeed)` v 1–100;
2. **vyražení** nejbližší soupeřovy koule (je-li nějaká): úhel na její střed, síla 100;
3. mřížka kolem přihrávky: posuny `(i, j)`, `i, j ∈ [0, −1, 1, −2, 2]`, po kruzích `|i| + |j| = 1…4`, v kruhu
   v tomto pořadí `i`, pak `j`; úhel `+ i · aiAngleStep`, síla `+ j · aiPowerStep` (s ořezem);
4. vyražení dalších soupeřových koulí podle vzdálenosti od prasátka (shoda → nižší index).

Každý kandidát se odsimuluje a ohodnotí z pohledu házejícího: drží-li bod, `10⁶ · (počet jeho bodových koulí) −
isqrt(jeho nejbližší d²)`; jinak `−10⁶ · (počet soupeřových koulí bližších než jeho nejbližší) − (isqrt(jeho d²) −
isqrt(soupeřova d²))`. Vyhrává nejvyšší, shoda → dřívější kandidát. Pak rozptyl ze svého proudu sedadla, vždy dvě
čísla: `úhel += ai.nextInt(2a + 1) − a`, `síla += ai.nextInt(2p + 1) − p` (`a = aiAngleScatter[L−1]`,
`p = aiPowerScatter[L−1]`) a ořez do mezí, takže hod AI je vždy legální (`isLegal`).

## Události

Po hodu sedadla `s` (v tomto pořadí), hodnoceno na koulích hned po hodu (u posledního hodu kola na `lastRound`):

1. `s` drží bod → `moved {seat: s, pieces: [id nové koule], detail: "point"}`, jinak `missed {seat: s, pieces: [id]}`;
2. konec kola s vítězem `w` → `scored {seat: w, pieces: [ids bodových koulí], detail: "round"}`; když tím `w`
   poprvé dosáhl `target − 1` a hra běží → `nearWin {seat: w}`;
3. konec hry → `won {seat}` / `draw`; jinak když hází jiné sedadlo než `s` → `turnPassed {seat}`.

`timeout` dá jen `won` / `draw`.

## Naproti

- **Hřiště se neotáčí** (5.3): je souměrné kolem středu, každý hází od své hrany. Kdo sedí jako pravidlové A, má
  svou hranu dole; když je A nahoře (`flip`), celé hřiště je kreslené o 180°, jednou na partii.
- **Houpačka** (4.8): k hráči na tahu, až když se všechna tělesa zastaví a dohrané kolo chvíli poleží (`round_pause_ms`).
  Během hodu, pauzy po kole a houpání stůl nebere dotyky.
- Dotyk jen sedadla na tahu (`TurnTouch`, `SeatPointerRouter`): tah prstem po stole od sebe k prasátku; směr tahu
  = směr hodu, délka = síla (`dragPower`). Tah k vlastní hraně nehází. Kreslí se mířicí čára ze středu vlastní hrany
  (délka roste se silou) a koule na startu.
- Simulace se přehrává po `steps_per_frame` krocích na snímek; stav pravidel je hotový hned (`apply`).
- Zástěry: skóre sedadla; řádek: na začátku `petanqueAim`, po kole `petanqueRoundWon` / `Lost` / `Tie`, čekající
  vidí, kdo drží bod (`petanqueMine` / `petanqueTheirs`), házející počet koulí v ruce a kolo (`petanqueBalls`).
  Bodové koule mají kroužek.

## Sloty

Bez slotů světa (L0): písek, mantinel, prasátko kreslí kód v barvách `color.petanque.*`, koule v barvách týmů
(`color.team.a`, `color.team.b`). Později `props` (9.2) pro koule a prasátko.

## Průvodce

Bobr (kategorie flick) v sólu hraje B. Nápověda: `aiAction(stav, sedadlo, hint_level)` se proudem
`seatAiPrng(seed ^ throws, sedadlo)`, zobrazí se jako zlatá mířicí čára na 3 s. `explain`: výhra nebo držený bod
po hodu = `score`, jinak `generic`. AI počítá se skutečnými vzdálenostmi (`targetScale` nezná, jen ho vidí v tom,
kdo drží bod).

**Tutoriál** (`content/games/petanque/tutorial.yaml`, 8.1, 4 kroky, prasátko ve středu): 1) Bobr hodí kouli
k prasátku, 2) „zkus to“ (jakýkoli hod A), 3) koule A u prasátka, Bobr za B hodí blíž, 4) B je blíž, hráč musí
hodit tak, aby bod držel A (`expect: {by: a, point: true}`). Adaptér `PetanqueTutorial`: `setup {jack, a, b, turn}`,
`demo {by, angle, power}`; `legal` je vzorek, ale obsahuje každý hod, který povolí `isLegal` (hod dítěte je spojitý).

**Komentáře** (8.3): `content/games/petanque/comments.yaml` – `moved.point`, `missed`, `scored.round`, `nearWin`,
`won`; hra posílá `shellEvents(events)` po každém hodu.

**Fér hra** (8.4, flick): zvýhodněné sedadlo (`e = handicapEdge`) má mířicí čáru × `handicap.flick.aim_scale[e]`
(tah i nápověda) a prasátko pro své koule × `handicap.flick.target_scale[e]` (`targetScale` v promile). Na hřišti
má prasátko kroužek v tmavé barvě týmu zvýhodněného.

## Změny

- 2: Fér hra – `targetScale` a bodová vzdálenost (Průběh 3, 4); tutoriál, komentáře.
