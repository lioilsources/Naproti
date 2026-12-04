# Plechovky

**version: 2** · engine `sport` · tahy `turns` (TF) · vektory `vectors/plechovky.json` · fyzika `specs/games/fyzika.gtt.md` v1
(`mg_physics`) · kód `packages/tg_plechovky`

Nová hra (NAPROTI_PLAN 5.2 č. 44). Varianta: pouťové házení míčkem na pyramidu plechovek (pyramida 3-2-1, tři míčky
na kolo, plechovka se počítá, když spadne). Pouťová verze dává cenu jen za všechny shozené; dětská zahradní verze
počítá každou shozenou plechovku. Zvolili jsme dětskou verzi (body za každou plechovku) a k ní bonus za všech šest
s méně míčky, aby se vyplatilo mířit do základny.

## Účel

Dva hráči se střídají v hodu míčkem na pyramidu šesti plechovek na poličce. Kdo za pět kol shodí víc, vyhrává.
Partie 3–5 minut, věk 5+.

## Config

`content/tuning.yaml` → `games.plechovky`. Klíče vektoru (camelCase) a význam:

| klíč | význam |
|---|---|
| `fieldW`, `fieldH` | hřiště v u; hráč na tahu sedí u `y = 0` |
| `throwY` | čára, odkud míček letí |
| `laneX` | `[x0, x1]`: kde na čáře smí míček začít |
| `shelf` | `[x0, y0, x1, y1]` polička; plechovka, jejíž střed ji opustí, spadla |
| `canX`, `canY`, `canR`, `canM` | střed pyramidy, řada základny, poloměr a hmotnost plechovky |
| `ballR`, `ballM` | míček |
| `eBody` | odrazivost těleso–těleso (promile) |
| `maxSpeed` | rychlost (u za krok) při síle 100 |
| `ballDec`, `canDec` | zpomalení míčku a plechovek |
| `topple` | posun plechovky z jejího místa, od kterého je spadlá |
| `maxSteps` | strop kroků simulace jednoho míčku |
| `maxAngle` | největší úhel hodu ve stupních na obě strany |
| `balls`, `rounds` | míčků na kolo (3), kol každého hráče (5) |
| `clearBonus` | bonus za všech šest po 1, 2, 3 míčcích (`[3, 1, 0]`) |
| `starPoints` | body A pro 3★ a 2★ po výhře |
| `aiTries`, `aiAngleScatter`, `aiXScatter`, `aiPower`, `aiPowerScatter` | AI podle úrovně 1–5 (viz AI) |
| `sampleX`, `sampleAngles`, `samplePowers` | vzorek `legalActions` |
| `targetScale` | `{a, b}` v promile `ballR`, default 1000 (chybí-li, 1000): poloměr míčku sedadla (Fér hra, 8.4) |

Jen UI: `steps_per_frame`, `time_cap_s`, `table_aspect`, `throw_zone` (podíl hřiště u hrany hráče, kde švih začíná),
`drag_full_share` (švih této části výšky hřiště = síla 100), `hold_ms` (po konci kola zůstanou plechovky ležet),
`toast_ms`. Junior varianta není (míření bez rozptylu je pro 5+ dost snadné). Telefon i tablet stejně, hřiště má poměr
`table_aspect` a vejde se do stolu (`WorldView.fit`).

**Pyramida:** místa plechovek 0, 1, 2 (základna zleva) v `y = canY`, `x = canX − 2r, canX, canX + 2r`; 3, 4 (střed)
v `x = canX ∓ r`, `y = canY + d`; 5 (vršek) v `x = canX`, `y = canY + 2d`, kde `r = canR` a `d = isqrt(3 r²) + 1`
(řady se dotýkají, nepřekrývají). Pyramida leží na poličce „shora": vyšší řada je dál od házejícího. Plechovka 3 stojí
na 0 a 1, plechovka 4 na 1 a 2, plechovka 5 na 3 a 4.

## Stav

```
{ round, turn: "a"|"b", balls, cans: [{x, y, up}] × 6, scores: {a: [..], b: [..]},
  last: {by: ""|"a"|"b", down: [..], ball: ""|"rest"|"out", points, cleared}, over }
```

`round` 1–5 (A i B hrají v každém kole, A první), `balls` hozené míčky hráče na tahu v tomto kole, `cans` pyramida
hráče na tahu (spadlá plechovka má `up = false` a polohu, kde zůstala), `scores` body dokončených kol. `last` popisuje
poslední míček: kdo házel, které plechovky shodil, zda míček zůstal na hřišti (`rest`) nebo z něj vyletěl (`out`),
`points` = body kola, které tím skončilo (jinak −1), `cleared` = tím míčkem spadla poslední plechovka. Nic není skryté,
`view` = stav. Náhoda v pravidlech není, `rng` ve stavu chybí; seed živí jen proudy AI.

## Akce

- `{"by": "a"|"b", "x": int, "angle": int, "power": int}` – míček začne v `(x, throwY)`, letí pod úhlem `angle` stupňů
  od přímého směru (+ doprava), síla 1–100. Legální (`isLegal`): hra běží, `by` je na tahu, `laneX[0] ≤ x ≤ laneX[1]`,
  `|angle| ≤ maxAngle`, `1 ≤ power ≤ 100`.
- `{"by": "timeout"}` – vypršel `time_cap_s`.
- Ve vektoru `{"by": "a"|"b", "level": L}` = `aiAction`.

Akce je spojitá: `legalActions` vrací jen **vzorek** (soak): pro každé `x` ze `sampleX`, každý úhel ze `sampleAngles`
a každou sílu ze `samplePowers` (v tomto pořadí vnoření). Hráči na tahu jinak prázdný seznam.

## Průběh

- `init`: kolo 1, na tahu A, `balls = 0`, čerstvá pyramida, `scores` prázdné.
- **Úhel celými čísly:** `sin(d) = trunc(40000 · p / (40500 − p))`, `p = d (180 − d)` pro `0 ≤ d ≤ 180`,
  `sin(−d) = −sin(d)`, `cos(d) = sin(90 + d)` (× 10000, Bhaskarův vzorec). Rychlost: `sp = trunc(power · maxSpeed / 100)`,
  `vx = trunc(sp · sin(angle) / 10000)`, `vy = trunc(sp · cos(angle) / 10000)`.
- **Simulace** (`fyzika.gtt.md`): tělesa 0 = míček házejícího v `(x, throwY)` s `(vx, vy)`, poloměr
  `trunc(ballR · targetScale[házející] / 1000)`, hmotnost `ballM` (i v simulacích AI), 1–6 = plechovky 0–5 (`on = up`),
  bez statiky, `e = eBody`, tření míčku `ballDec`, plechovek `canDec`. Zachycení (krok 2): míček mimo hřiště
  (`x < 0`, `x > fieldW`, `y < 0`, `y > fieldH`) se vypne; plechovka, jejíž střed je mimo poličku, se vypne. Zachycení
  simulaci neukončí. Konec jako u úderu: `simulate` do klidu, nejvýš `maxSteps` kroků.
- **Pád:** stojící plechovka `i` spadla, když je vypnutá nebo `(x − hx)² + (y − hy)² ≥ topple²` od svého místa `(hx, hy)`.
  Pak v pořadí 3, 4, 5: stojící plechovka spadne, když některá z jejích dvou podpor spadla nebo už neleží (`up = false`).
  `down` = nově spadlé vzestupně; stojící plechovky si nechají novou polohu.
- `balls += 1`. Kolo hráče končí, když nic nestojí, nebo po `balls` míčcích. Body kola = spadlé plechovky (6 − stojící)
  a při všech šesti `clearBonus[balls − 1]`. Body se připíšou do `scores` hráče.
- Po kole A hraje B (stejné kolo); po kole B další kolo s A. Po kole B v kole `rounds` je konec (`over`, `turn` zůstane,
  pyramida zůstane, jak skončila). Jinak dostane další hráč čerstvou pyramidu a `balls = 0`.
- `timeout`: `over = true`, `last` prázdný.

## Konec a výsledek

`{winner, score: {a, b}, stars, scores: {a, b}}`. `score` = součet bodů kol, která dohráli **oba** (po `timeout` se
nedohrané kolo B nepočítá). Víc bodů vyhrává, shoda `draw`. Hvězdy pro A jen po výhře A: `score.a ≥ starPoints[0]` 3★,
`≥ starPoints[1]` 2★, jinak 1★.

## AI

Úroveň L (index `l = L − 1`). Cíl: stojící plechovka nejnižší řady nejblíž středu pyramidy (`|x − canX|`, při shodě
nižší index), jinak střed pyramidy. Pak `aiTries[l]` pokusů; v každém tři čísla z vlastního proudu `ai` v tomto
pořadí (`j(k) = ai.nextInt(2k + 1) − k`):

1. bod míření `(tx + j(aiXScatter[l]), ty)`; házející stojí před ním: `x = clamp(bod.x, laneX)`;
2. úhel = úhel `d ∈ [−maxAngle, maxAngle]` (vzestupně, první při shodě), jehož přímka z `(x, throwY)` míjí bod nejméně
   (`|x + trunc((ty − throwY) · sin d / cos d) − bod.x|`), plus `j(aiAngleScatter[l])`, oříznuto na `±maxAngle`;
3. síla = `clamp(aiPower[l] + j(aiPowerScatter[l]), 1, 100)`.

Při jediném pokusu se hází ten. Jinak se každý pokus nasimuluje a hodí se ten s nejvíc spadlými plechovkami (první při
shodě). Rozpočet = počet simulací (`aiTries`). Průměr bodů za hru (měřeno, AI proti AI): úroveň 1 ≈ 22, 3 ≈ 34, 5 ≈ 41.

## Události

Po míčku hráče `s` v tomto pořadí:

1. `down` neprázdné → `scored {seat: s, pieces: down, detail: "clear"}` (`detail` jen když spadla poslední plechovka);
   jinak `missed {seat: s, detail: last.ball}` (`rest` = míček nedoletěl nebo se zastavil, `out` = vyletěl z hřiště);
2. konec → `won {seat}` / `draw`; jinak když se změnil hráč na tahu, `turnPassed {seat: nový}`.

`timeout` dá jen `won` / `draw`.

## Naproti

- Hřiště je **směrové** (polička u vzdálené hrany), proto se podle 4.2 a 5.3 celé otočí k hráči na tahu
  (`rotate_court_ms`). V `solo` a `loutky` se neotáčí. Pravidla počítají vždy v souřadnicích házejícího.
- Stůl se nakloní k házejícímu až po doběhnutí simulace a podržení (`hold_ms` po konci kola); během letu je rovně a nebere
  dotyk (4.8, TF).
- Dotyk `TurnTouch` přes `SeatPointerRouter`: prst položený v pásu `throw_zone` u vlastní hrany a tažený k plechovkám.
  Místo položení = `x` (oříznuté do `laneX`), směr tahu = úhel (oříznutý), délka = síla (`dragPower`). Tah od plechovek
  nebo kratší než 10 px nehází. Kreslí se míček na čáře pod prstem a šipka hodu.
- Simulace se přehrává po `steps_per_frame` krocích na snímek; stav pravidel je hotový hned (`apply`).
- Plechovky stojí kolmo (jako figurky, 4.8): kreslí se od vzdálené řady k bližší a vyšší řady se zvednou o výšku
  plechovky minus vzdálenost řad, takže z pohledu házejícího stojí pyramida na sobě. Spadlé leží.
- Zástěry: skóre = součet bodů hráče; řádek `plechovkyRound` (kolo, míček). Po míčku v obou zástěrách
  `plechovkyDown` / `plechovkyMiss`, po konci kola `plechovkyPoints` nebo `plechovkyClear` (s bonusem).

## Sloty

Plechovka `props.can`, míček `props.ball` (9.2; Farma je má). Bez nich (L0) kreslí kód barvami `color.plechovky.*`.
Hřiště a polička jsou vždy z kódu.

## Průvodce

Bobr (kategorie sport). Nápověda: `aiAction` na úrovni `ai.hint_level` vlastním proudem sedadla, ukáže šipku hodu na
3 s; důvod `score` (hod shodí aspoň jednu plechovku), jinak `generic`.

**Tutoriál** (`content/games/plechovky/tutorial.yaml`, adaptér `PlechovkyTutorial`): `setup {turn, balls, down}`
(čerstvá pyramida, `down` = plechovky, které už leží), `demo {by, x, angle, power}`, `expect {by, down}` (`down: true`
= míček musí shodit aspoň jednu plechovku). Kroky: 1) Bobr švihne od hrany doprostřed (spadnou 1, 3, 4, 5),
2) „zkus to“ (jakýkoli hod), 3) Bobr míří šikmo do spodní řady a shodí všech šest, 4) „shoď aspoň jednu“.
Hod je spojitý: `legal` vrací vzorek pravidel, ale obsahuje každý hod, který projde `isLegal`. Špatný pokus nic
nezmění. Hřiště je během tutoriálu u sedadla A, nic se neotáčí.

**Komentáře** (`comments.yaml`): `scored`, `scored.clear`, `missed.rest`, `missed.out`, `won`, `draw`;
hra po každém míčku volá `shellEvents(rules.events(...))`.

**Fér hra** (8.4, `sport`): zvýhodněné sedadlo hází větší míček (`targetScale` = `handicap.sport.target_scale[e]`
× 1000, takže snáz trefí pyramidu) a jeho šipka hodu je × `handicap.sport.aim_scale[e]` delší (jen UI).

## Změny

- 1: první verze.
- 2: `targetScale` (Fér hra): poloměr míčku podle sedadla; tutoriál a komentáře.
