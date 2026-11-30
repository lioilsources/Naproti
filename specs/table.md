# Stůl a pohled hráče

**version: 1** · plán: NAPROTI_PLAN kap. 4 · kód `packages/table_kit` · čísla `content/tuning.yaml` → `table`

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

## 4.4 Skrytá informace

Kukátko (`PeekHand`, `PeekCup`), výběr naslepo, otevřená varianta. Přijde v M3.

## 4.5 Režimy sedadel (`SeatMode`)

`naproti` (default), `solo` (B je průvodce s AI, nic se neotáčí), `loutky` (ladicí).

## 4.6 Zařízení (`TableDevice`)

- Zámek na výšku (Flutter i nativní: `screenOrientation="portrait"`, `UISupportedInterfaceOrientations`).
- Obrazovka nezhasíná (`wakelock_plus`).
- Android: `SystemUiMode.immersiveSticky`. iOS: `TableViewController` vrací `preferredScreenEdgesDeferringSystemGestures = .all`
  a skrývá home indikátor; systémové gesto od hrany pak chce druhé přejetí. Ověřit na zařízeních (M0).
- Odchod z appky nebo hovor = pauza (`AppLifecycleListener.onHide`).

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
