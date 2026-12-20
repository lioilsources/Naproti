# Stůl a pohled hráče

**version: 5** · plán: NAPROTI_PLAN kap. 4, 8.4 · kód `packages/table_kit` · čísla `content/tuning.yaml` → `table`,
`handicap` · průvodci a komentáře `specs/guides.md`

## 4.1 Rozložení (`TableLayout`)

Zařízení leží na výšku. Hráč A sedí u spodní hrany, B u horní. Tři pásy: zástěra B (otočená o 180°), stůl,
zástěra A.

- Deskovky: stůl je čtverec o straně `min(W, H − 2 × apron_min_dp)`; ostatní hry obdélník přes celou šířku s poměrem hry.
- Obě zástěry jsou stejně vysoké. Bezpečný okraj se vezme jako větší z horního a dolního a použije se na obou stranách.
- Zástěra zleva doprava z pohledu svého hráče: avatar a skóre, znamení „jsi na tahu", ruka (rozšíří se), nápověda,
  vrácení tahu, pauza.
- Nejmenší cíl: tlačítko `button_dp` (56), pole desky `cell_min_dp` (40), po náklonu `cell_min_tilted_dp` (36).
  Tah na malé pole se přichytí k nejbližšímu legálnímu cíli do `snap_cells` polí.
- Hráči sedí vždy u krátkých hran, i na tabletu.
- `loutky`: obě zástěry dole pod stolem, nic se neotáčí.

## 4.2 Pravidlo pohledu

| Prvek | Jak se kreslí |
|---|---|
| deska, pole, dráha, hřiště | shora, bez „nahoře" a bez textu |
| stůl jako celek | v tahových hrách nakloněný k hráči na tahu (4.8) |
| figurka hráče | čelem k majiteli (figurky B otočené o 180°) |
| neutrální figurka | k hráči na tahu; v simultánních hrách pohled shora |
| hrací karta | líc středově souměrný, neotáčí se |
| kartička pexesa, kvarteta, domina | otočí se k tomu, kdo ji odkryl nebo drží |
| kostka s tečkami | neotáčí se |
| kostka s číslem | otočí se k házejícímu; výsledek velkou číslicí v obou zástěrách |
| text, skóre, bublina průvodce | jen v zástěře, každému jeho kopie |
| bubliny figurek | piktogramy, otočené jako figurka |
| směrové hřiště | celé se otočí k hráči na tahu, `rotate_court_ms` |
| pauza, výsledek, rozlosování | dvě kopie, každá ve své polovině (`TwoSided`) |

O 180° otáčí jen `SeatTransform`, náklon řeší jen `TableProjection`.

**Kdo začíná** (rozlosování, 4.7): když začíná horní hráč, sedí na sedadle A pravidel. Hra pak kreslí desku
otočenou (`flip`), aby pravidla mohla dál začínat sedadlem A. Odveta prohodí, kdo začíná.

## 4.3 Dotyk (`SeatPointerRouter`)

- Víc prstů naráz; router stojí na `Listener`, ne na `GestureDetector`.
- Zástěra přijímá dotyky jen ve své ploše (vlastní tlačítka).
- Tahové hry (`TurnTouch`): stůl bere dotyk, jen když je někdo na tahu, a počítá ho hráči na tahu. Nikdo
  (`null`) během pauzy, rozlosování, přehoupnutí, animace tahu a tahu průvodce.
- Simultánní a realtime (`HalfTouch`): prst patří sedadlu, v jehož polovině začal, a za půlku se ořízne.
- Vrácení tahu: tlačítko v zástěře, soupeř potvrdí ve své (`table.undo.confirm`). V sólu se vrací až k tahu člověka.
  Hra se ptá `undoNeedsConfirm(physSeat)` (Fér hra: zvýhodněné sedadlo vrací bez potvrzení).

## 4.4 Skrytá informace

Tři postupy: kukátko (níže), výběr naslepo (Černý Petr, kreslí hra), otevřená varianta (hra hraje s otevřenými kartami).

### Kukátko (`PeekHand`, `PeekCup`)

Skryté věci leží rubem v zástěře majitele. Přidržený prst je ukáže malé u hrany majitele, dokud drží; hráč si je
kryje dlaní. Puštění je skryje. Čísla `table.peek`, barvy `color.peek`, žádný text.

- **Co kreslí:** jen to, co hra předá z `view(state, seat)` pro majitele; plný stav nikdy. Líc kreslí hra
  (`paintFace` / `paintDie`), widget ho zavolá jen během odkrytí (`reveal > 0`), jinak kreslí rub (`paintBack`)
  nebo kelímek. Karty tedy v kódu kukátka nikdy nejsou.
- **Otočení:** v zástěře `Apron` (už otočené) `turned: false`. Samostatně v pásu zástěry `turned: true` u sedadla B
  v režimu `naproti`: kreslení i dotyk otočí `SeatTransform` (`peekTurned(seat, mode)`; `canPeek` pro průvodce).
- **Dotyk:** surové události přes `SeatPointerRouter` nad plochou widgetu (`TurnTouch(seat)`, nebo `null`, když
  nejde kukat). První prst drží: po `hold_ms` se odkryje (otočení karet / zvednutí kelímku za `reveal_ms`, se
  `disableAnimations` hned). Prst puštěný dřív nic neodkryje (jen zhoupne znamení kukátka). Puštění držícího prstu
  skryje vše. Ostatní prsty (víc naráz) ťukají.
- **Hraní (jen `PeekHand`):** během odkrytí (a) ťuknutí jiným prstem na kartu (posun < `slop_dp`), nebo (b) tah
  držící karty od majitele o `play_drag_dp` → `onPlay(index)`, nejvýš jednou za přidržení. Zda je tah legální,
  rozhoduje hra. Karta pod držícím prstem se pozvedne o půl `select_lift`.
- **Výběr:** `selected` (od hry) se pozvedne o `select_lift` výšky karty a dostane obrys `color.peek.selected`.
- **Rozložení ruky** (souřadnice majitele, jeho hrana dole): skrytá karta má výšku `hand_share` × výška a poměr
  `card_aspect`; karty se překrývají, aby se vešly, index 0 vlevo, poslední navrchu. Odkryté: `reveal_scale`,
  dolní hrana `edge_inset` nad hranou majitele.
- **Kelímek:** výška `cup_share`; při držení se zvedne o `cup_lift` své výšky a nakloní k majiteli, kostky se ukážou
  v řadě u hrany v `reveal_scale`.
- **Znamení:** malý glyf `Glyph.peek` (oko) v rohu, `hint_share` výšky, jen když lze kukat a nic není odkryto.
- **Režimy (4.5):** `naproti` každý své; `solo`: ruka/kelímek průvodce (B) se neodkryje nikdy; `loutky`: obě
  zástěry dole, kuká se dál po sedadlech. `enabled: false` (pauza, rozlosování) odkrytí zruší.
- `onPeek(bool)`: odkrytí začalo / skončilo (průvodce v tutoriálu, zvuk).
- **API:** `PeekHand(seat, mode, tuning: table.peek, count, paintFace, paintBack, selected, onPlay, onPeek, turned,
  enabled)`, `PeekCup(seat, mode, tuning, count, paintDie, onPeek, turned, enabled)`; společné jádro `PeekSurface`,
  rozložení `PeekHandLayout`, `PeekCup.dieRect`. Widget potřebuje omezenou velikost (např. `ApronData.hand`).

Testy (`packages/table_kit/test/peek_test.dart`): přidržení odkryje, puštění skryje, rychlé ťuknutí neodkryje,
otočené B zrcadlí dotyk, ruka průvodce v sólu se neodkryje, ťuknutí během odkrytí volá `onPlay`.

## 4.5 Režimy sedadel (`SeatMode`)

`naproti` (default), `solo` (B je průvodce s AI, nic se neotáčí), `loutky` (ladicí).

V sólu má zástěra průvodce (`ApronData.guide`) místo avataru týmu portrét průvodce hry (`GuideScope`, specs/guides.md).

## 4.9 Fér hra (`TableSetup.handicap`, NAPROTI_PLAN 8.4)

Nastavení pro každé **fyzické** sedadlo, stupně 0–3 (`Handicap(a: …, b: …)`, default `Handicap.none`); čím vyšší,
tím víc sedadlu pomáhá. Počítá se jen rozdíl: `handicapEdge(physSeat)` = stupeň sedadla minus stupeň soupeře, nejméně 0.
Seznamy v `tuning.yaml` → `handicap.<druh>` mají 4 položky a indexují se tímto rozdílem. Hra počítá s fyzickým
sedadlem (`phys`, `rulesOf` z `TableShell`); pravidla o handicapu nevědí, dostanou jen jiný `config` nebo jiný vstup.

Druh hry: `handicapKindOf(gameId)` nebo `TableShell.handicapKind`. Realtime hry (`turns: R`) jsou `realtime`;
`arcade`, `puzzle` a simultánní karetní hry (`turns: S`) jsou `postreh`; ostatní podle enginu.

**Obecně dělá `TableShell` sám** (všechny hry s nápovědou nebo vrácením tahu):

| Stupeň rozdílu | Co | Odkud |
|---|---|---|
| ≥ `handicap.unlimited_hints_from` (1) | nápovědy bez omezení: `takeHint`/`spendHint` neubírá, `hintBadge(p)` vrací null (bez čísla) | shell |
| ≥ `handicap.free_undo_from` (1) | vrácení tahu bez potvrzení: `undoNeedsConfirm(p)` je false | shell |

**Každý druh dělá hra sama** (M5-S4…S6), vždy pro sedadlo s rozdílem `e = handicapEdge(p) > 0`:

| Druh | Hra udělá | Čte |
|---|---|---|
| `board` | od `e ≥ 2` vynechá na začátku `fewer_pieces[e]` kamenů soupeře, jen kde to pravidla dovolí (nový `config` klíč, vyšší `version` a vektory); jinak nic navíc | `handicap.board.fewer_pieces` |
| `cards` | od `e ≥ highlight_from` jemně zvýrazní hratelné karty v ruce zvýhodněného (průhlednost `highlight_alpha[e]`, barva `color.board.highlight`) | `handicap.cards.*` |
| `dice` | zvýhodněný má za kolo `extra_rolls[e]` hodů navíc (pravidla dostanou počet hodů v `config`) | `handicap.dice.extra_rolls` |
| `flick` | mířicí čára zvýhodněného × `aim_scale[e]`, důlek, jamka nebo cíl × `target_scale[e]` (cíl jen pro jeho strely) | `handicap.flick.*` |
| `sport` | totéž: čára × `aim_scale[e]`, branka, jamka nebo zóna × `target_scale[e]` | `handicap.sport.*` |
| `realtime` | **silnější** sedadlo (soupeř zvýhodněného) má pálku × `paddle_scale[e]` a rychlost × `speed_scale[e]` (had: rychlost) | `handicap.realtime.*` |
| `postreh` | **silnějšímu** se každá úloha ukáže o `delay_ms[e]` později (zvýhodněný ji vidí hned) | `handicap.postreh.delay_ms` |

Výsledek partie se handicapem nemění; hvězdy v sólu se s handicapem nedávají (`stars` jen bez handicapu).

Galerie: dva čipy „Fér hra" (váhy, šipka k sedadlu, 0–3 tečky), ťuknutí zvedne stupeň.

## 4.6 Zařízení (`TableDevice`)

- Zámek na výšku (Flutter i nativní: `screenOrientation="portrait"`, `UISupportedInterfaceOrientations`).
- Obrazovka nezhasíná (`wakelock_plus`).
- Android: `SystemUiMode.immersiveSticky`. iOS: `TableViewController` vrací `preferredScreenEdgesDeferringSystemGestures = .all`
  a skrývá home indikátor; systémové gesto od hrany pak chce druhé přejetí. Ověřit na zařízeních (M0).
- Odchod z appky nebo hovor = pauza (`AppLifecycleListener.onHide`).
- Pauza: pokračovat, „?“ (kartičky pravidel, když je appka nabízí přes `TableSetup.onRules`), vzdát.

## 4.8 Houpačka (`TableProjection`, `SeesawController`)

Rovina stolu se otočí kolem vodorovné osy středem stolu o úhel θ a promítne perspektivně. Kamera je ve vzdálenosti
`D = camera × výška stolu` nad středem. Pro bod `(x, y)` relativně ke středu stolu:

```
w = D − y · sin θ
X = cx + k · D · x / w
Y = cy + k · D · y · cos θ / w
k = (D − h · |sin θ|) / D,   h = výška / 2     // bližší hrana má přesně celou šířku
```

`+θ` přiblíží hranu A, `−θ` hranu B. Inverze (`toBoard`): `y = ŷD / (D cos θ + ŷ sin θ)`, `x = x̂ (D − y sin θ) / D`
pro `x̂ = (X − cx)/k`, `ŷ = (Y − cy)/k`. Stejné zobrazení jako matice 4×4 (`matrix`) pro `Canvas.transform`.

- Kdy: hry T a TF k hráči na tahu, S a R rovně; rovně i při pauze, rozlosování a výsledku. V sólu k člověku i od něj.
- Figurky se nepromítají: stojí kolmo, posunou se na promítnuté místo a zmenší podle `depthScale`. Kreslí se od vzdálené
  hrany k bližší.
- Deska má tloušťku (`thickness`): u bližší hrany je vidět bok, pod středem podstavec.
- Čísla `table.tilt`: `deg` 16, `camera` 2.5, `swing_ms` 450, `bounce` 2. Vzdálená hrana je o ~10 % užší.
- Mez: vzdálené pole aspoň `cell_min_tilted_dp` po promítnutí; `TableProjection.safeDeg` sníží úhel po 1°, až mez platí.
- Přehoupnutí: tlumený kmit `seesawAngle(from, to, t, bounce)`; figurky zavrávorají, jedna figurka hráče na tahu poskočí.
  Během přehoupnutí stůl nebere dotyk.
- Varianta figurek `table.tilt.turn_figures` / Galerie: `owner` (default) nebo `turn` (všechny k hráči na tahu). Rozhodne Ol1n.
- „Bez houpání" a systémové omezení pohybu (`MediaQuery.disableAnimations`): deska rovně.
- Jen pohled: pravidla a fyzika o náklonu nevědí.

Testy (`packages/table_kit/test`): `toBoard(toScreen(p)) == p` pro mřížku a úhly ±25°; náklon k B otočený o 180° je
náklon k A; matice = `toScreen`; 8×8 na 360 dp drží 36 dp; zástěra B otočená = zástěra A (pixely).

## Změny

- 2: kukátko `PeekHand` a `PeekCup` (4.4), čísla `table.peek`, barvy `color.peek`, `Glyph.peek`.
- 3: **Průvodci** – `TableShell` zná hru (`TableSetup.game`, `gameId`) a jejího průvodce: `guideSpeak` mluví jeho hlasem,
  `shellStack` dává `GuideScope` (portrét v `GuideSay` a v zástěře průvodce). `GuideSay` se přesunul z `guide_kit`
  do `table_kit` (`guide_kit` je teď čistý a `table_kit` na něm stojí). **Komentáře** – `shellEvents(events)`,
  `guideCommentLine(key)`, `tutorialActive`, bublina u hrany stolu; nastavení `TableSetup.comments`.
  **Fér hra** (4.9) – `TableSetup.handicap`, `handicapEdge`, `handicapKind`, `hintBadge`, `spendHint`, `hasHint`,
  `undoNeedsConfirm`; `Glyph.fair`, `Glyph.talk`.
- 4: glyfy domova (`specs/meta.md`): `Glyph.plus`, `Glyph.back`, `Glyph.robot`, `Glyph.guest`, `Glyph.star`, `Glyph.cup`, `Glyph.lock`.
- 5: hlášení ven (`specs/meta.md`): `TableSetup.onFinished(winner)` jednou za dohranou partii (fyzické sedadlo,
  null = remíza, vzdání se počítá), `TableSetup.onTutorialDone` jen za dokončený tutoriál; hry volají
  `tutorialEnded(completed:)` místo `tutorialActive = false`.
