# NAPROTI_PLAN.md

**Stav:** nový projekt, plán 00. Další plány budou přírůstky (`01-…`, `02-…`); tento soubor se po zahájení práce nemění.
**Datum:** 2026-11-30
**Pro:** kódovací model (Opus, střední effort). **OVĚŘ** = ověř v dokumentaci, v kódu nebo měřením, než na tom postavíš kód. Kapitola 16 = rozhoduje Ol1n, do té doby platí default.
**Pracovní název:** Naproti. Repozitáře `Naproti` (appka) a `NaprotiArt` (grafika). Tento soubor patří do `Naproti/Prompts/00-NAPROTI_PLAN.md`.
**Vychází z:** GTT (`lioilsources/GTT` @ `95f260d`): kontrakt miniher, 36 her s pravidly a vektory, celočíselná fyzika, seznam 100 miniher (plán 00, kap. 9.4).
**Revize 2 (2026-11-30):** grafiku vyrábí session @L40S místo Sparku (R8, kap. 11); deska jako houpačka (R17, 4.8); ploché živé obrázky na kartách (R18, 7.5); opravené meze dotyku (4.1).

---

## 1. Cíl

Mobilní appka s 50 hrami pro dva na jednom zařízení. Telefon nebo tablet leží na stole, hráči sedí naproti sobě a každý vidí hru ze svého pohledu. Vzor je sbírka klasik typu „51 her na jedné konzoli": deskovky, karty, kostky, fyzikální hry.

- cílovka 5–10 let a rodič; appka musí jít ovládat bez čtení
- figurky ve stylu 3D animáku se hýbou, mávají, povídají si a reagují na průběh hry
- deska se v tahových hrách naklání k hráči na tahu jako houpačka, aby měl stůl hloubku
- obrázky na kartách jsou ploché a živé: mrkají, mávají a tančí jako obraz, který ožil v rámu
- zvířecí průvodci hru naučí a během partie radí
- každá hra v 10 skinech (jiné figurky, karty, prostředí)
- kostky nejen šestistěnné: d4, d6, d8, d10, d12, d20, barevná
- offline, bez reklam, bez sledování, jasný jednorázový nákup

**Hotovo znamená:** 50 her hratelných naproti sobě i sólo proti průvodci, 10 světů, 5 průvodců s tutoriálem ke každé hře, čeština a angličtina, vydáno v App Storu a na Google Play.

## 2. Co do v1 nejde

| Věc | Do v1? | Důvod |
|---|---|---|
| Online hra, účty, chat, žebříčky | ne | Hraje se u jednoho stolu. Bez sítě není co moderovat ani chránit. |
| 3D v reálném čase | ne | Figurky jsou předrenderované klipy (R3). Skutečný 3D engine by zdvojil práci a zahodil ComfyUI. Hloubku dodá houpačka (4.8). |
| Druhý telefon jako soukromá ruka | později | Řešilo by skryté karty a Lodě. Samostatný přírůstek (místní P2P). |
| Hry o peníze, sázky, žetony | ne | Děti a rating ve storech (R11). |
| LLM za běhu | ne | Offline, předvídatelnost, děti (R9). |
| Webový klient | ne | Web minihry řeší Mini-Games Arena z GTT. |
| Hry pro 3–4 hráče | později | Rozložení stolu je postavené na dvou hranách. |
| Lodě a jiné hry se skrytou deskou | později | Na jedné obrazovce nejde skrýt celé pole (4.4). |

## 3. Rozhodnutí

- **R1** Jedna appka, jeden stack: Flutter, iOS a Android, telefon i tablet.
- **R2** Scény kreslí `CustomPainter` jako minihry v GTT (`TickLoop`, `WorldView`, `FramePlayback` z `mg_api`), figurky přes `Canvas.drawAtlas`. Bez Flame a bez Forge2D: 21 převzatých her má pravidla i fyziku v tomto tvaru. **OVĚŘ** v M0 měřením: 40 animovaných figurek při 60 fps na referenčním telefonu. Teprve když to neprojde, zvaž Flame `SpriteBatch`.
- **R3** Figurky nejsou 3D v reálném čase. Jsou to klipy: obrázek z ComfyUI → rozhýbání ve WAI → výřez z pozadí → atlas (kap. 11).
- **R4** Skin není vlastnost hry, ale **svět**. 10 světů, každý dodá obsazení (postavy v rolích) a materiály. Hra jen mapuje své sloty na role (kap. 9). 50 her × 10 skinů tak stojí 10 sad grafiky, ne 500.
- **R5** Nejdřív zástupná grafika. Každá hra je hratelná s kresbou z kódu; hotová grafika přichází po částech přes `assets/index.json` (vzor `specs/art.md` v GTT). Figurka má tři stupně L0/L1/L2 (7.1).
- **R6** Pravidla jsou čisté moduly: determinismus ze seedu, jen celá čísla, vektory (P0 z GTT). Kód bez specifikace se nepíše; změna chování = vyšší `version` + nové vektory.
- **R7** Pravidla her, které GTT už má, se přebírají kopií s vyznačeným původem (6.3), ne závislostí. GTT se z tohoto projektu nemění; co stojí za vrácení, jde do GTT přes PR.
- **R8** Dva repozitáře a dvě session vedle sebe: `Naproti` (appka, kódovací session) a `NaprotiArt` (objednávka, obsazení, balíčky; patří session @L40S). Všechna grafika se vyrábí na L40S, kde modely a workflow už jsou. Spark se pro tento projekt nepoužívá. Rozhraní je objednávka (11.8), formát dodávky a balíčku (11.6) a `packs.lock`.
- **R9** Žádné LLM za běhu, žádná síť při hře. Síť jen pro stažení balíčku světa nebo hlasu.
- **R10** Žádné reklamy, sledování, účty ani chat. Profily hráčů jen v zařízení.
- **R11** Nic o peníze: žádné sázky, žetony ani herní měna. Oko a hold'em v appce nejsou.
- **R12** Figurky mluví piktogramy a žvatláním, tedy bez jazyka. Skutečnou řečí mluví jen průvodce: text v `i18n/`, hlas vyrobený předem (cs, en).
- **R13** Obecné názvy her. Chráněná jména her a jména filmových studií se v appce ani ve storu neobjeví (5.5).
- **R14** Nástroje v Go. Python jen pro ML a pro skripty Blenderu (`bpy` jinak nejde). Žádný bash.
- **R15** Hra pro dva je základ. Režim `solo` proti průvodci je navíc a využívá AI, kterou pravidla stejně potřebují pro nápovědu.
- **R16** Herní čísla jen v `content/tuning.yaml`, texty jen v `i18n/`, barvy jen v `design/tokens.json`. Natvrdo nic (invarianty GTT).
- **R17** Stůl se v tahových hrách naklání k hráči na tahu jako houpačka (4.8). Je to jen pohled: pravidla a fyzika zůstávají v rovině.
- **R18** Obrázky na kartách a kartičkách jsou ploché a živé (7.5): tytéž postavy jako figurky, překreslené do 2D, v krátkých klipech.

## 4. Stůl a pohled hráče

### 4.1 Rozložení

Zařízení leží na výšku. Hráč **A** sedí u spodní hrany, hráč **B** u horní. Obrazovka má tři pásy:

```
┌──────────────────────┐
│  zástěra B (o 180°)  │  avatar, skóre, ruka, nápověda, pauza
├──────────────────────┤
│                      │
│        stůl          │  deska, hřiště, hromádky, kostky
│                      │
├──────────────────────┤
│      zástěra A       │
└──────────────────────┘
```

- Stůl: u deskovek čtverec o straně `min(W, H − 2 × apronMin)`, u fyzikálních her obdélník přes celou šířku s poměrem podle hry.
- Obě zástěry jsou stejně vysoké. Bezpečný okraj (výřez, domovský proužek) se vezme jako větší z obou hran a použije se na obou stranách, aby nikdo neměl menší plochu.
- Zástěra zleva doprava z pohledu svého hráče: avatar a skóre, znamení „jsi na tahu", ruka nebo zásobník (karty, kostky, zajaté figurky), tlačítko průvodce, pauza.
- Nejmenší dotykový cíl: tlačítka 56 dp, pole desky 40 dp (po náklonu 36 dp, 4.8). Deska 8×8 má na telefonu širokém 360 dp pole 45 dp, takže se vejde. Tah na malé pole se přichytí k nejbližšímu legálnímu cíli. Když se pole nevejde, hra má menší variantu desky pro telefon (sloupec Poznámka v 5.2 a `tuning.yaml`).
- Hráči sedí vždy u krátkých hran, i na tabletu. Tablet má jen větší stůl a zástěry.

### 4.2 Pravidlo pohledu

Jediná tabulka, podle které se rozhoduje, co se komu otáčí. Platí pro všechny hry.

| Prvek | Jak se kreslí |
|---|---|
| deska, pole, dráha, hřiště | shora, bez „nahoře" a bez textu |
| stůl jako celek | v tahových hrách nakloněný k hráči na tahu (4.8) |
| figurka hráče | čelem k majiteli (figurky B jsou otočené o 180°) |
| neutrální figurka | k hráči na tahu; v simultánních hrách pohled shora |
| hrací karta | líc středově souměrný (indexy v protilehlých rozích, figura dvouhlavá a živá, 7.5), neotáčí se |
| kartička pexesa, kvarteta, domina | živý obrázek (7.5); otočí se k tomu, kdo ji odkryl nebo drží |
| kostka s tečkami | neotáčí se |
| kostka s číslem | otočí se k tomu, kdo hází; výsledek se zopakuje velkou číslicí v obou zástěrách |
| text, skóre, bublina průvodce | jen v zástěře, každému jeho kopie |
| bubliny figurek | piktogramy, otočené stejně jako figurka |
| směrové hřiště (kuželky, šipky, plechovky) | celé hřiště se otočí k hráči na tahu, 0,4 s |
| pauza, výsledek, rozlosování | dvě kopie, každá ve své polovině |

Pravidla počítají v souřadnicích sedadla A. Dotyk i kreslení pro B převádí jediná třída `SeatTransform`. Nikde jinde se o 180° neotáčí. Náklon stolu řeší jediná třída `TableProjection` (4.8).

### 4.3 Dotyk

- Víc prstů naráz je základní požadavek. `SeatPointerRouter` stojí na surových událostech (`Listener`), ne na `GestureDetector`.
- Zástěra přijímá dotyky jen ve své ploše, tedy od svého hráče.
- Tahové hry: stůl přijímá dotyk, jen když je někdo na tahu, a počítá ho hráči na tahu.
- Simultánní a realtime hry: prst patří sedadlu, v jehož polovině začal, a za půlku se ořízne.
- Vrácení tahu: tlačítko v zástěře, soupeř potvrdí ve své. S handicapem (8.4) bez potvrzení.

### 4.4 Skrytá informace

Na jedné obrazovce nejde nic schovat úhlem pohledu. V1 používá tři postupy a hry se podle nich vybíraly:

1. **Kukátko.** Skryté věci leží rubem v zástěře majitele. Přidržením prstu se ukážou malé a u hrany, dokud prst drží; hráč si je kryje dlaní. Platí pro ruku karet (`PeekHand`) i kelímek s kostkami (`PeekCup`). Průvodce to v tutoriálu ukáže.
2. **Výběr naslepo.** Taháš z rubů soupeře v jeho zástěře (Černý Petr). Tady sdílená obrazovka pomáhá.
3. **Otevřená varianta.** Kde skrytost není jádrem hry, hraje se s otevřenými kartami (Rychlík, junior Domino).

Každé pravidlo se skrytou informací má `view(state, seat)` (6.1); UI kreslí jen z něj.

### 4.5 Režimy sedadel

| Režim | Popis |
|---|---|
| `naproti` | default, popsáno výše |
| `solo` | B je průvodce řízený AI; nic se neotáčí, horní zástěra patří průvodci |
| `loutky` | ladicí: obě zástěry dole bez otáčení, jeden člověk hraje za oba |

### 4.6 Zařízení

- zámek na výšku, obrazovka nezhasíná
- celoobrazovkový režim a potlačení systémových gest od hran, protože hrany jsou přesně tam, kde mají hráči ruce. **OVĚŘ** Android `immersiveSticky`; na iOS odložení gest hran (`preferredScreenEdgesDeferringSystemGestures`) chce zásah do nativního kontroleru.
- příchozí hovor nebo odchod z appky = pauza

### 4.7 Průběh partie

Police s krabicemi (výběr hry) → výběr světa → kdo sedí kde (avatar, bez psaní) → animace „polož mě na stůl" → rozlosování (šipka nebo kostka) → partie → výsledek v obou polovinách → Odveta (začíná druhý) / Jiná hra.

Výběr hry obsluhuje jeden člověk s telefonem v ruce; teprve stůl je dvoustranný.

### 4.8 Houpačka

V tahových hrách stůl neleží rovně. Je to deska na ose jako houpačka a nakloní se k tomu, kdo je na tahu. Dává stolu hloubku a zároveň je to nejčitelnější znamení, kdo hraje.

- **Osa** je vodorovná, vede středem stolu rovnoběžně s hranami hráčů. Úhel `+θ` přiblíží hranu u A, `−θ` hranu u B, `0` je rovně.
- **Kdy:** hry T a TF k hráči na tahu. Hry S a R rovně, protože hrají oba naráz. Rovně také při pauze, rozlosování a výsledku. V `solo` se deska naklání k hráči, a když hraje průvodce, od něj.
- **Jak vypadá:** rovina stolu se promítne perspektivně. Bližší hrana zabere celou šířku stolu, vzdálená je užší a pole se k ní zmenšují. Deska má tloušťku: u bližší hrany je vidět její bok v materiálu světa a pod středem podstavec. Figurky se nepromítají a stojí dál kolmo: jen se posunou na promítnuté místo a zmenší podle hloubky. Stín se protáhne po svahu. Kreslí se od vzdálené hrany k bližší.
- **Čísla** jsou v `tuning.yaml` → `table.tilt`: `deg` (default 16), `camera` (vzdálenost kamery v násobcích výšky stolu, default 2.5), `swing_ms` (450), `bounce` (počet dozvuků, 2). S těmito čísly je vzdálená hrana zhruba o desetinu užší. Hra může úhel přepsat v `games.<id>.tilt_deg`; desky s velkými poli snesou až 25°.
- **Mez:** pole u vzdálené hrany musí mít po promítnutí aspoň 36 dp. Když nemá, `TableProjection` úhel pro tu hru a zařízení sníží sama.
- **Přehoupnutí:** při změně hráče na tahu se deska přehoupne s tlumeným dozvukem a zvukem podle materiálu světa. Figurky zavrávorají (pohyb z kódu) a jedna figurka hráče na tahu zamává. U her TF se deska přehoupne až po zastavení všech těles. Směrové hřiště: srovnat, otočit o 180°, naklonit; dohromady do 0,8 s.
- **Jen pohled:** náklon je čistě vizuální. Pravidla ani fyzika o něm nevědí, stav hry zůstává v rovině a kuličky se po nakloněné desce nerozjedou.
- **Dotyk:** `TableProjection` má `toScreen(bod)` a `toBoard(bod)` (inverzní promítnutí). Během přehoupnutí stůl dotyky nepřijímá, zástěry ano.
- **Figurky a náklon, pokus v M0:** default je 4.2, figurky stojí čelem k majiteli i na nakloněné desce. Druhá varianta `turn`: při přehoupnutí se všechny figurky otočí čelem k hráči na tahu. Hrající má plnější 3D dojem, čekající je vidí vzhůru nohama. Obě varianty jsou v M0 přepínač v Galerii na Dámě a vybere Ol1n (16).
- **Vypnutí:** nastavení „Bez houpání" a systémové omezení pohybu. Deska je pak rovně a tah ukazuje jen zástěra.
- Zástěry se nenaklánějí nikdy. **OVĚŘ** v M0 měřením, že perspektivní transformace vrstvy stolu drží 60 fps.

## 5. Hry

### 5.1 Kategorie a průvodci

| Kategorie | Engine | Her | Průvodce |
|---|---|---|---|
| Deskovky a logika | `board` | 15 | Sova |
| Karty a kartičky | `cards` | 9 | Lišák |
| Kostky | `dice` | 7 | Zajíc |
| Fyzikální | `flick`, `sport` | 13 | Bobr |
| Postřeh a rychlost | `arcade`, `puzzle` | 6 | Veverka |

### 5.2 Seznam 50 her

**Tahy:** T = tahová, TF = tahová s fyzikou, S = simultánní (oba naráz), R = reálný čas v tikách.
**Zdroj:** ♻ = pravidla a vektory existují v GTT (`packages/mg_<id>`), přebírají se podle 6.3. Jinak nová.
Partie má trvat 2–8 minut. Časový strop a junior varianta patří do specifikace hry.

| # | id | Hra | Tahy | Skryté | Zdroj | Věk | Poznámka |
|---|---|---|---|---|---|---|---|
| 1 | `dama` | Dáma | T | – | ♻ | 6+ | česká pravidla, povinné braní; junior 6×6 |
| 2 | `mlyn` | Mlýn | T | – | ♻ | 6+ | 9 kamenů |
| 3 | `piskvorky` | Piškvorky | T | – | ♻ | 5+ | 5 v řadě; telefon menší deska (**OVĚŘ**, co umí `mg_piskvorky`); junior 3×3 |
| 4 | `ctyri` | Čtyři v řadě | T | – | ♻ | 5+ | mříž leží napříč: dno po straně, žetony kloužou od druhé strany, oba tak mají stejný boční pohled |
| 5 | `reversi` | Reversi | T | – | ♻ | 7+ | žeton má na každé straně tvář jednoho týmu, otočení je animace |
| 6 | `ovecky` | Ovečky a vlk | T | – | nová | 5+ | šachovnice; 4 ovečky jen šikmo vpřed, vlk šikmo všemi směry; ovečky vyhrají obklíčením, vlk průchodem; dvě partie s výměnou rolí |
| 7 | `sachy` | Šachy | T | – | ♻ | 7+ | junior malé šachy 5×6; **OVĚŘ** rozsah `mg_sachy`; lekce ♻ PrincessChess (zkontroluj stav repozitáře) |
| 8 | `vrhcaby` | Vrhcáby | T | – | nová | 8+ | 2 kostky, bez zdvojovací kostky; junior s méně kameny |
| 9 | `clovece` | Člověče, nezlob se | T | – | nová | 5+ | dva hráči; krátká verze 2 figurky, plná 4 |
| 10 | `mankala` | Mankala | T | – | nová | 6+ | kalaha 2×6, 4 kamínky (junior 3); důlky leží u hrany svého hráče |
| 11 | `zajic` | Zajíc a psi | T | – | nová | 5+ | 11 polí, 3 psi nesmí couvat, zajíc musí proklouznout; výměna rolí |
| 12 | `halma` | Halma | T | – | nová | 7+ | 8×8, 10 figurek, přeskoky; **OVĚŘ** variantu pro dva |
| 13 | `tecky` | Tečky a čtverečky | T | – | nová | 6+ | uzavřený čtvereček = tah navíc a nastěhuje se do něj figurka hráče |
| 14 | `zebriky` | Hadi a žebříky | T | – | nová | 5+ | cesta 50 polí bez čísel; kostka podle volby d4, d6 nebo d8; čistá náhoda pro nejmenší |
| 15 | `sirky` | Sirky | T | – | ♻ | 6+ | 15 sirek, bereš 1–3, poslední prohrává |
| 16 | `pexeso` | Pexeso | T | – | nová | 5+ | 4×4, 4×6, 6×6; pár = tah navíc |
| 17 | `postreh` | Postřeh | S | – | nová | 5+ | kulaté karty, každé dvě mají právě jeden společný symbol; každý má svou kartu v zástěře, uprostřed leží společná; kdo dřív ťukne na společný symbol na své kartě, bere; špatný ťuk = 1 s stop |
| 18 | `prebijena` | Přebíjená | S | – | nová | 5+ | default: oba otočí vrchní kartu, vyšší bere, shoda = válka; strop 5 min, pak rozhoduje počet karet; varianta s trumfy viz 16 |
| 19 | `prsi` | Prší | T | kukátko | ♻ | 6+ | 32 karet |
| 20 | `petr` | Černý Petr | T | kukátko, výběr naslepo | nová | 5+ | taháš z rubů soupeře; soupeř si je smí přeskládat |
| 21 | `kvarteto` | Kvarteto | T | kukátko | nová | 6+ | 8 čtveřic; o kartu žádáš ťuknutím na obrázek, bez čtení |
| 22 | `rychlik` | Rychlík | S | – | nová | 7+ | dvě středové hromádky, přikládáš kartu o 1 vyšší nebo nižší, ruce otevřené; ♻ nápady z Fuse (zkontroluj stav repozitáře) |
| 23 | `placacka` | Plácačka | S | – | nová | 5+ | karty se střídavě otáčejí na hromádku; při dvou stejných plácni do své půlky hromádky; planý plác = karta soupeři |
| 24 | `domino` | Domino | T | kukátko | nová | 6+ | obrázkové pro malé, tečkové 0–6; junior s otevřenými kameny |
| 25 | `kostky` | Kostkový poker | T | – | ♻ | 7+ | 5×d6, 13 kolonek, tabulka v každé zástěře; junior jen horních 6 |
| 26 | `machacek` | Macháček | T | kukátko pod kelímek | nová | 7+ | 2×d6; pořadí 31…65, pak dvojice, 21 je nejvyšší; hlásíš ťuknutím v nabídce, aktivní jsou jen vyšší hodnoty; věřím / nevěřím; 5 životů |
| 27 | `prase` | Prase | T | – | ♻ | 6+ | riskuj, nebo zapiš |
| 28 | `desetitisic` | Desetitisíc | T | – | ♻ | 8+ | 6×d6; junior do 2000 |
| 29 | `trefa` | Trefa | T | – | nová, vlastní | 6+ | cíl 2–30; vybereš 1–3 různé kostky z d4, d6, d8, d10, d12, d20 a hodíš; blíž k cíli = bod, přesně = 2 body; do 5 bodů |
| 30 | `sneci` | Závod šneků | T | – | nová | 5+ | barevná kostka, 6 šneků, každý hráč si vybere 2; padlá barva posune šneka o pole |
| 31 | `krabicka` | Zavři krabičku | T | – | nová | 6+ | destičky 1–9 a 2×d6, sklopíš destičky se součtem hodu; každý má svou krabičku v zástěře; varianta d12 s destičkami 1–12 |
| 32 | `hokej` | Vzdušný hokej | R | – | ♻ | 5+ | druhou pálku vede člověk; do 5 gólů |
| 33 | `kulicky` | Kuličky | TF | – | ♻ | 5+ | důlek uprostřed, každý cvrnká od své hrany |
| 34 | `cara` | Čára | TF | – | ♻ | 5+ | čára uprostřed, každý hází od své hrany |
| 35 | `kulecnik` | Kulečník | TF | – | ♻ | 8+ | stůl shora, míří se tahem; junior s méně koulemi |
| 36 | `bowling` | Kuželky | TF | – | ♻ | 5+ | dráha se otáčí k hráči na tahu; 5 kol |
| 37 | `minigolf` | Minigolf | TF | – | ♻ | 6+ | 6 jamek, střídavě, hřiště shora |
| 38 | `sipky` | Šipky | TF | – | ♻ | 7+ | 101 místo 301, terč se otáčí; součet počítá průvodce |
| 39 | `soupana` | Šoupaná | TF | – | nová | 6+ | terč uprostřed, každý šoupe 4 kameny od své hrany, vyrážení dovoleno; 3 kola |
| 40 | `knofliky` | Cvrnkací fotbal | TF | – | nová | 6+ | 3 knoflíky na hráče a míč, jeden cvrnk za tah; do 3 gólů |
| 41 | `pinkani` | Pinkání | R | – | nová | 5+ | pálky u hran, míček zrychluje; do 7 |
| 42 | `petanque` | Pétanque | TF | – | nová | 6+ | prasátko u středu, 3 koule na hráče od vlastní hrany; fyzika jako `koulena` v GTT |
| 43 | `blechy` | Blechy | TF | – | nová | 5+ | cvrnkáš žetony do misky uprostřed, 6 žetonů |
| 44 | `plechovky` | Plechovky | TF | – | nová | 5+ | pyramida 6 plechovek, 3 míčky; hřiště se otáčí |
| 45 | `krtek` | Krtek | S | – | ♻ | 5+ | každý má svou polovinu děr; pořadí vylézání je pro oba stejné (stejný seed) |
| 46 | `posuvne` | Posuvné puzzle | S | – | ♻ | 7+ | závod; každý svou kopii 3×3 se stejným zamícháním |
| 47 | `had` | Hadi | R | – | ♻ | 7+ | dva hadi na jednom poli; směr se zadává tahem ve vlastní zástěře, relativně k hráči |
| 48 | `kdodriv` | Kdo dřív | S | – | nová | 5+ | 7 kol výzev: ťukni, až se figurka probudí / najdi zvíře / kolik je kuliček; předčasný ťuk = bod soupeři |
| 49 | `pretahovana` | Přetahovaná | S | – | nová | 5+ | ťukáním táhneš lano, týmy figurek se přetahují |
| 50 | `rybky` | Rybičky | S | – | nová | 5+ | rybník uprostřed, každý loví od svého břehu; 60 s; větší ryba = víc bodů |

Převzatých z GTT je 21, nových 29. „Table hockey" ze zadání = `hokej` (vzdušný); tyčkový stolní hokej je v zásobníku.

**Postřeh, matematika:** balíček je projektivní rovina řádu *n*: *n*² + *n* + 1 karet i symbolů, *n* + 1 symbolů na kartě. Default řád 5 (31 symbolů, 6 na kartě), junior řád 3 (13 symbolů, 4 na kartě). Generuje ho pravidlový modul, vektor hlídá, že každé dvě karty mají právě jeden společný symbol.

**Trefa** je vlastní hra a její účel je předvést všechny kostky. Pravidla výše jsou výchozí návrh; čísla doladí specifikace a schválí Ol1n.

### 5.3 Poznámky k enginům

- **board:** deska souměrná, A hraje zdola. Naklání se k hráči na tahu (4.8). Braní spustí souboj figurek (7.3).
- **cards:** líce karet skládá kód z rámečku, symbolů barev, číslic a živých obrázků (7.5, 9.2). Hrací karty jsou středově souměrné, takže společné hromádky se neotáčejí.
- **dice:** hodnotu určí pravidla z `rng`; animace hodu jen dojede na předem danou stěnu (kap. 10).
- **flick / sport:** `mg_physics` z GTT, celá čísla, pevný krok. Hřiště jsou buď souměrná kolem středu (kuličky, čára, šoupaná, pétanque, blechy), nebo se otáčejí k hráči na tahu. Stůl se naklání až po zastavení těles a náklon fyziku neovlivňuje.
- **arcade / puzzle:** kde to jde, má každý hráč vlastní kopii úlohy se stejným seedem. Je to spravedlivé a každý ji má otočenou k sobě.

### 5.4 Šablona specifikace hry

Jedna stránka `specs/games/<id>.md` před prvním řádkem kódu:

```
# <Název>
**version: 1** · engine `<engine>` · tahy `<turns|simultaneous|realtime>` · vektory `vectors/<id>.json`
## Účel              2 věty, délka partie, věk
## Config            klíče z tuning.yaml, junior varianta, telefon / tablet
## Stav              JSON tvar; co je skryté a komu
## Akce              JSON; kdo smí kdy
## Průběh            pravidla včetně pořadí volání rng
## Konec a výsledek  winner, score {a, b}; v solo hvězdy
## AI                úrovně 1–5, rozpočet v iteracích
## Události          které GameEvent a kdy (7.3)
## Naproti           co se otáčí, co je dvakrát, technika skryté informace (4.2, 4.4)
## Sloty             role a materiály ze světa (9.2)
## Průvodce          kroky tutoriálu, důvody nápovědy, handicapy (kap. 8)
```

U nových her **OVĚŘ** variantu pravidel ve dvou nezávislých zdrojích a zapiš, kterou jsi zvolil.

### 5.5 Názvy

V appce i ve storu jen obecné názvy. Před vydáním **OVĚŘ** v rejstřících známek (nejde o právní radu):

| Riziko | Použij |
|---|---|
| Dobble, Spot It! | Postřeh; mechanika je volná, jméno a původní symboly ne |
| Yahtzee | Kostkový poker |
| Connect 4 | Čtyři v řadě |
| Othello | Reversi |
| UNO | nepoužívat, Prší |
| Pexeso | **OVĚŘ**; záloha „Paměť" |
| Člověče, nezlob se | **OVĚŘ**; záloha „Honička" |
| Clubhouse Games | jen jako interní vzor, nikde v produktu |
| Pixar a jiná studia | jen interně v promptech; navenek „3D animované figurky"; žádná postava nesmí připomínat existující |
| Harry Potter (živé obrazy) | jen interní inspirace pro 7.5; navenek „živé karty"; styl ani postavy nesmí připomínat |

### 5.6 Zásobník pro hry 51+

Go 9×9, mini-šógi, čínské šachy, žolíky, durak ♻, srdce ♻, mahjong solitaire, okey, carrom, stolní fotbal, tyčkový stolní hokej, stolní tenis, gorodki ♻, koulená ♻, střelnice ♻, cihly pro dva ♻, kaštany, morra, lodě (až s druhým telefonem).

## 6. Pravidla: kontrakt v2 a převzetí z GTT

### 6.1 Kontrakt v2 (sedadla)

Přírůstek nad `specs/minigames/README.md` v1 z GTT. Místo „hráč proti AI" jsou dvě rovnocenná sedadla. Popiš ho ve `specs/README.md`.

```dart
enum Seat { a, b }                       // a = dole, b = nahoře
enum TurnModel { turns, simultaneous, realtime }

abstract class TableRules<S, A, R> {
  String get id;
  int get specVersion;
  TurnModel get turnModel;

  S init(Map<String, Object?> config, int seed);
  Seat? toMove(S s);                     // null u simultaneous/realtime a po konci
  List<A> legalActions(S s, Seat seat);
  S apply(S s, A action);                // čistá funkce
  A aiAction(S s, Seat seat, int level, Prng ai);
  R? result(S s);                        // null, dokud hra běží
  List<GameEvent> events(S prev, A action, S next);
  Map<String, Object?> view(S s, Seat? seat);  // stav bez cizí skryté informace; null = veřejný pohled
  HintReason explain(S s, A action);     // default HintReason.generic
  // JSON most jako v GTT: actionFromJson, stateToJson, resultToJson
}
```

- **Akce:** pole `by` je `"a"`, `"b"`, `"clock"` (tik simulace: `{"by":"clock","op":"tick","n":1}`) nebo `"timeout"`.
- **Výsledek:** `winner` je `"a"`, `"b"` nebo `"draw"`, `score` je `{a, b}`. Hvězdy (0–3) jen v režimu `solo` pro sedadlo A.
- **Náhoda:** pravidla mají `rng` ve stavu jako v GTT. AI má vlastní proud pro každé sedadlo: B `Prng(seed XOR 0x5BD1E995)` (shodné s GTT, aby prošly jeho vektory), A `Prng(seed XOR 0x9E3779B9)`.
- **Handicap** (8.4) je součást `config` pro každé sedadlo, takže zůstává deterministický.
- **Realtime:** vstup hráče je akce (`{"by":"a","op":"move","x":…,"y":…}`), čas posouvá `clock`. AI v režimu `solo` vydává stejné akce jako člověk, nesedí uvnitř tiku.
- **`view`:** UI nikdy nekreslí ze surového stavu hry se skrytou informací. Test (kap. 14) hlídá, že `view(s, a)` neobsahuje ruku B.
- Stav i akce jsou JSON jen z celých čísel, řetězců, booleanů, polí a objektů.

### 6.2 Události

`events()` popíše, co se tahem stalo. Živí reakce figurek (7.3) a komentář průvodce (8.3).

`moved, captured, promoted, blocked, threatened, scored, missed, rolled {high|low|special}, matched, mismatched, bluffCalled, streak, comeback, nearWin, turnPassed, idle, won, lost, draw`

Událost nese sedadlo, id dotčených figurek a pole. Je odvozená čistě ze stavu a pokrytá vektory jako stav.

### 6.3 Převzetí z GTT

Nástroj `naproti vendor --from <checkout GTT> --commit 95f260d --ids …`:

| Odkud v GTT | Kam |
|---|---|
| `packages/rules_core`, `packages/mg_physics` | `packages/rules_core`, `packages/mg_physics` beze změn |
| `packages/mg_<id>/lib/src/rules.dart` | `packages/tg_<id>/lib/src/rules.dart` |
| `specs/minigames/<id>.md`, `fyzika.md`, `specs/prng.md` | `specs/games/<id>.gtt.md` (původní znění, needitovat) |
| `vectors/<id>.json` | `vectors/gtt/<id>.json` |
| `content/tuning.yaml` → `minigames.<id>` | `content/tuning.yaml` → `games.<id>` |

Nástroj zapíše `VENDORED.md` (commit, soubory, sha256). `rules.dart` v GTT importuje `shared_gen` kvůli `Tuning`; po převzetí se přepojí na `Tuning` generovaný v tomto repozitáři.

Tři úrovně úprav:

1. **Tahové ♻** (`dama, mlyn, piskvorky, ctyri, reversi, sachy, sirky, prsi, kostky, prase, desetitisic, kulicky, cara, kulecnik, bowling, minigolf, sipky`): adaptér `'player'` ↔ `a`, `'ai'` ↔ `b`. Kontrakt GTT už dovoluje tah soupeře se všemi poli, takže dva lidé hrají bez zásahu do pravidel. Navíc zobecni `aiAction` na obě strany (kvůli nápovědě pro A), doplň `events`, `view`, `explain`. To je verze +1 s novými vektory ve `vectors/<id>.json`.
2. **Realtime a sólové ♻** (`hokej, krtek, had, posuvne`): nová verze s druhým lidským vstupem. V `hokej` je dnes soupeř automat uvnitř tiku; přesuň ho ven jako zdroj akcí sedadla B.
3. **Nové** (29 her): specifikace → pravidla → vektory → UI.

Vektory z GTT (`vectors/gtt/`) musí přes adaptér procházet dál. Je to pojistka, že se převzatá pravidla nerozbila.

`game.dart` z GTT slouží jen jako předloha (geometrie desky, zásahové testy, přehrávání fyziky). UI se píše znovu nad `table_kit`.

## 7. Figurky a reakce

### 7.1 Tři stupně figurky

Appka použije nejvyšší stupeň, který je v `assets/index.json`.

| Stupeň | Co to je | Kdy existuje |
|---|---|---|
| L0 zástupná | tvar s očima v barvě týmu a znakem role, kreslí kód | vždy |
| L1 obrázek | jeden PNG a pohyb z kódu: dýchání, poskok při tahu, náklon, zatřesení | jakmile Ol1n schválí obrázek |
| L2 klipy | atlas s klipy z WAI | po pipeline (kap. 11) |

Hra tak ožívá postupně a nikdy nečeká na grafiku.

### 7.2 Klipy a třídy

Klipy: `idle` (smyčka), `hop` (tah), `cheer`, `sad`, `wave`, `talk` (smyčka), `hit` (braní), `sleep` (dlouhé čekání). Zmizení sebrané figurky je efekt z kódu.

| Třída | Kdo | Klipy |
|---|---|---|
| A hrdina | král a královna obou týmů, průvodci | všech 8 |
| B figurka | ostatní role a neutrální postavy | `idle, hop, cheer, sad` |
| C žeton | kameny, kuličky, žetony | obrázek a otočení z kódu |

12 snímků za sekundu, klip 1–2 s. Pohyb po desce je posun z kódu a klip `hop`. Stín kreslí kód jako elipsu pod patou; zapečený stín by se u figurek B otočil špatně.

**Rozpočet animací:** klip smí hrát nejvýš 6 figurek naráz, ostatní drží snímek s pohybem L1. Reversi má 64 žetonů třídy C a nesmí kvůli nim klesnout fps.

### 7.3 Režisér reakcí

`figure_kit` má Režiséra: z `GameEvent` (6.2) vybere, kdo co zahraje. Tabulka je v `content/reactions.yaml`, hry ji jen doplňují:

```yaml
captured:
  actor:          {clip: hit, bubble: star, sfx: capture}
  victim:         {clip: sad, then: poof}
  team_of_actor:  {clip: cheer, max: 2}
  team_of_victim: {bubble: sweat, max: 1}
  guide:          {line: capture, chance: 30}
  priority: 8
nearWin:
  team_of_actor:  {clip: cheer, bubble: trophy, max: 3}
  priority: 6
idle:               # 8–15 s nikdo nehraje
  pair_adjacent:  {clip: talk, bubbles: [question, heart], babble: true}
  priority: 1
```

- nejvýš jedna bublina na stranu naráz, fronta podle priority, mezi bublinami aspoň 4 s
- při braní souboj dvou figurek (`hit` proti `sad`), nejvýš 1,2 s, jde přeskočit ťuknutím; ♻ bitevní páry z PrincessChess jako inspirace
- bubliny jsou piktogramy z vlastní sady asi 24 ikon (srdce, hvězda, otazník, pot, spánek, pohár…), žádný text
- reakce nikdy neblokují vstup hráče

### 7.4 Žvatlání

Figurky „mluví" slabikami beze smyslu. 6 hlasových barev (malý, velký, pisklavý, bručoun, robot, bublavý), 12 slabik na barvu, věta = 2–4 slabiky podle seedu figurky. Vyrobí se jednou a je společné všem světům; svět jen přiřadí barvu hlasu postavě. Zdroj zvuků a licenci **OVĚŘ** (11.7).

### 7.5 Živé obrázky na kartách

Obrázky na kartách a kartičkách nejsou 3D. Jsou ploché, kreslené, a žijí v rámečku jako obraz na zdi: mrkají, mávají, tančí. Jsou to tytéž postavy jako figurky světa, jen překreslené do 2D.

- **Kde:** figury hracích karet (J, Q, K), pexeso, kvarteto, Černý Petr, obrázkové domino, avatary hráčů v zástěře.
- **Stupně** jako u figurek: L0 kresba z kódu, L1 plochý obrázek s jemným pohupováním z kódu, L2 klipy.
- **Klipy:** `blink` (klid: mrkne, pootočí hlavu; smyčka), `wave`, `dance`, `sad` (schová se za spodní okraj rámu).
- **Třídy:** P1 = `runner`, `queen`, `king` obou týmů (figury karet), všechny 4 klipy. P2 = ostatních 8 postav, `blink` a `wave`. Čtyři předměty do pexesa jsou statické a hýbe jimi kód.
- Obrázek je obdélník bez průhlednosti s vlastním pozadím v barvě týmu, takže odpadá výřez z pozadí. Rám karty kreslí kód přes okraj obrázku.
- **Hrací karty** zůstávají středově souměrné (4.2): figura je dvouhlavá a týž klip se kreslí dvakrát, nahoře a o 180° otočený dole. Kartičky pexesa, kvarteta, Petra a domina mají jeden obrázek a otáčejí se podle 4.2.
- **Chování** řídí Režisér ze stejné tabulky jako figurky:

| Co se stalo | Obrázek zahraje |
|---|---|
| karta vyložena, kartička odkryta | `wave` |
| pár v pexesu, vyhraná válka nebo štych | `dance`, u páru oba naráz |
| přebitá karta, nepovedený pár | `sad`, pak se karta otočí rubem |
| ťuknutí na vlastní odkrytou kartu | `wave` |
| klid | `blink` v náhodných rozestupech; dvě sousední odkryté karty si občas vymění piktogramy |

- **Rozpočet:** klip hrají nejvýš 4 obrázky naráz, ostatní stojí na prvním snímku. Atlasy se dekódují líně a drží v mezipaměti s rozpočtem z `tuning.yaml`. Nejhorší případ je pexeso 6×6 (18 různých obrázků); je to položka měření v M1.
- Číselné karty klipy nemají; symboly barev se mohou jemně pohupovat z kódu.

## 8. Průvodci

Pět zvířat, jedno na kategorii (5.1). Průvodce je stálá postava třídy A, nezávislá na světě, a má velký portrét v zástěře.

### 8.1 Naučí: tutoriál

Před první partií krátká lekce na malé desce: ukaž, zkus, pochval. 3–6 kroků, jde přeskočit a kdykoli pustit znovu z krabice hry.

```yaml
# content/games/ovecky/tutorial.yaml
guide: sova
steps:
  - say: ovecky.t1                    # „Ovečky chodí šikmo dopředu, vždy o jedno pole."
    setup: {sheep: [1, 3, 5, 7], wolf: 60}
    demo: {by: a, from: 1, to: 10}
  - say: ovecky.t2                    # „Zkus to. Posuň ovečku."
    expect: {by: a, piece: sheep}
    highlight: legal
  - say: ovecky.t3                    # „Vlk chodí všemi směry. Musíte ho obklíčit."
    demo: {by: b, from: 60, to: 51}
```

- `say` je klíč v `i18n/` a zároveň jméno zvukového souboru
- `expect` čeká na správný tah; špatný pokus nic nepokazí, figurka jen zavrtí hlavou
- tutoriál běží nad skutečnými pravidly hry, ne nad maketou
- k tomu nejvýš 3 karty pravidel jako v GTT, pro rodiče

### 8.2 Radí: nápověda

Tlačítko průvodce v zástěře. Appka zavolá `aiAction(view, seat, 5, …)` a `explain`, zvýrazní tah a průvodce řekne důvod: `capture, block, threat, safe, develop, score, risk, generic` → klíč `hint.<reason>`. Počet nápověd na partii je v `tuning.yaml` (default 3). Nápovědu vidí oba hráči a tak to má být.

### 8.3 Komentuje

Na události `streak, comeback, nearWin, won, lost, rolled special` a podobné řekne průvodce krátkou větu ze společné zásoby své kategorie (asi 40 vět) a z vět hry (asi 8). Nejvýš jedna věta za 20 s, nikdy přes tutoriál. V nastavení jde komentář vypnout.

### 8.4 Vyrovnává: handicap

Nastavení „Fér hra" pro každé sedadlo, stupně 0–3, aby mohl hrát rodič s pětiletým dítětem:

| Engine | Co handicap dělá |
|---|---|
| board | nápovědy bez omezení, vrácení tahu bez potvrzení; od stupně 2 méně kamenů soupeře tam, kde to pravidla dovolí |
| cards | hratelné karty se slabšímu jemně zvýrazní |
| dice | hod navíc za kolo |
| flick, sport | delší mířicí čára, větší důlek nebo branka pro slabšího |
| realtime | silnější má menší a pomalejší pálku |
| postřeh | silnějšímu se úloha ukáže o 0,3–1,0 s později |

Čísla jsou v `tuning.yaml` → `handicap.<engine>`.

### 8.5 Hlas

Text v `i18n/`, hlas vyrobený předem (dodá @L40S, 11.8), cs a en. Odhad 900 vět na jazyk, řádově 10 MB. Jazyk bez hlasu ukáže bublinu s textem a průvodce žvatlá. Synchronizace rtů se nedělá: při řeči hraje klip `talk`.

## 9. Světy a skiny

### 9.1 Deset světů

Každý svět má dva týmy (hodní a rošťáci, ne dobro proti zlu), materiály stolu a zvuky. Seznam je default, rozhoduje Ol1n (16).

| # | id | Svět | Tým A | Tým B | Materiály |
|---|---|---|---|---|---|
| 1 | `farma` | Farma | ovečky a zvířátka ze dvora | liščí banda | dřevo, seno |
| 2 | `dzungle` | Džungle | opičky a papoušci | tygříci | listy, bambus |
| 3 | `ocean` | Oceán | rybky a želvy | krabi a chobotnice | písek, mušle |
| 4 | `vesmir` | Vesmír | zvířátka kosmonauti | ufonci | kov, hvězdy |
| 5 | `dino` | Dinosauři | býložravci | raptoři | kámen, kapradí |
| 6 | `hrad` | Hrad | myší rytíři | dráčci | kámen, praporce |
| 7 | `cukrarna` | Cukrárna | dortíci | bonbóni | poleva, oplatka |
| 8 | `led` | Led a sníh | tučňáci | lední medvídci | led, sníh |
| 9 | `zahrada` | Zahrada | berušky a včelky | mravenci a brouci | tráva, květy |
| 10 | `hrackarna` | Hračkárna | plyšáci | hračky na klíček | dřevo, látka |

Farma je první, je v základu appky a vzniká na ní celá pipeline.

### 9.2 Sloty

**Obsazení: 14 postav na svět.** Každý tým má 6 rolí: `pawn` (pěšák), `runner` (skokan), `heavy` (silák), `sage` (mudrc), `queen`, `king`. K tomu dvě neutrální postavy: `critter` (vylézá v Krtkovi) a `racer` (šnek v šesti barvách). Role navazují na frakce z FRAKCE_PLAN ♻ (zkontroluj stav).

| Hra potřebuje | Bere ze světa |
|---|---|
| šachy | všech 6 rolí obou týmů |
| dáma, mlýn, piškvorky, halma, tečky | `pawn`, po proměně `king` |
| ovečky a vlk, zajíc a psi | lovení: `pawn` týmu A; lovec: `heavy` týmu B |
| člověče, vrhcáby, hadi a žebříky | `pawn` obou týmů |
| reversi, čtyři v řadě, blechy | žeton s portrétem `pawn` |
| životy, skóre, avatary v zástěře | `king` a `queen` |

Chybí-li role, platí pořadí náhrady `queen → king → heavy → pawn`. Chybí-li soubor, platí nižší stupeň figurky (7.1). Každá hra tak jde spustit v každém světě od chvíle, kdy svět existuje.

**Materiály a sady:**

- `board`: světlé a tmavé pole, čára, důlek; `table`: pozadí stolu; `apron`: styl zástěry
- `cards`: rub, rámeček, 4 symboly barev (liší se tvarem i barvou; dvě barvy patří týmu A, dvě týmu B). Figury jsou živé obrázky (7.5): spodek nebo J = `runner`, svršek nebo Q = `queen`, král = `king`; eso je velký symbol barvy. Šest obrázků tak pokryje 12 figur. Líc skládá kód; číslice z `cute_kid_fonts` ♻.
- `tiles`: všechno z téže sady 14 živých obrázků postav (7.5): pexeso 18 obrázků (14 postav a 4 předměty), domino 7 postav, kvarteto 8 postav × 4 barvy rámečku, Černý Petr = `heavy` týmu B
- `symbols`: sada 31 symbolů pro Postřeh je default společná všem světům (vektorová, v základu appky)
- `props`: míč, puk, pálka, kulička, kámen, plechovka, 3 ryby (statické obrázky)
- `dice`: materiál kostek (kap. 10)
- `audio`: klidná smyčka hudby, sada zvuků (položení, braní, hod, výhra), přiřazení hlasových barev

## 10. Kostky

Balíček `dice_kit`.

- typy `d4, d6, d8, d10, d12, d20`, barevná kostka (6 barev), symbolová (6 obrázků ze světa)
- model: `Die(type)`, `roll(Prng) → face`. Hodnotu určují pravidla, animace jen dojede na danou stěnu.
- vzhled L0: mnohoúhelníky s číslicí kreslené kódem (vždy)
- vzhled L2: předrenderované v Blenderu, ne difuzním modelem; ten čísla a tečky na stěnách komolí. Dodá @L40S (11.8). Pro každý typ smyčka kutálení (16 snímků, rozmazaná, společná všem výsledkům) a dojezd na každou stěnu (4–6 snímků, pohled shora). Materiál podle světa (dřevo, kost, cukr, kov, led…).
- d6 má tečky a neotáčí se. Ostatní mají číslice: kostka se natočí k házejícímu a výsledek se zopakuje v obou zástěrách (4.2). U d4 platí číslo u horního vrcholu.
- hod: tah prstem z vlastní zástěry na stůl, kostky dopadnou do tácku uprostřed; zvuk podle materiálu
- kde se používají: `trefa` (všechny), `zebriky` (volba d4/d6/d8), `krabicka` (2×d6 nebo d12), `sneci` (barevná), `clovece`, `vrhcaby`, `machacek`, `kostky`, `prase`, `desetitisic` (d6)

## 11. Výroba grafiky (session @L40S)

Grafiku vyrábí session **@L40S** na stroji s L40S, stejně jako pro GTT. Modely a workflow tam už jsou. Na Spark se nic neinstaluje a Spark se pro tento projekt nepoužívá. Kódovací session negeneruje nic: píše přesnou objednávku, formát dodávky a nástroj, který dodávku zkontroluje a zabalí (11.8).

### 11.1 Obsazení a zadání obrazu

`NaprotiArt/content/worlds/<world>/cast.yaml`: pro každou postavu `id`, `team`, `role`, třída figurky a obrázku, popis, paleta, hlasová barva. Prompty a volbu workflow si vede @L40S. Společné zadání je v `content/style.yaml`.

**Figurka (3D styl):**

- celá postava zepředu, mírně shora (asi 30°), dívá se do kamery, nohy dole uprostřed
- měkké světlo zepředu shora, žádný vržený stín
- jednobarevné pozadí v barvě, která není v paletě postavy
- velké oči, zaoblené tvary, čitelná silueta i při 96 px
- stejný rozměr a stejná výška očí u všech postav jednoho světa

**Živý obrázek (plochý, 7.5):**

- tatáž postava odvozená ze schváleného obrázku figurky, překreslená do ploché 2D ilustrace
- poprsí, dívá se z obrazu ven, kolem hlavy je místo na mávání a tanec
- jednoduché pozadí v barvě týmu, bez rámu (rám kreslí kód) a bez textu
- poměr stran 8 : 11, stejné měřítko hlavy u všech postav světa

### 11.2 Kroky

| Krok | Kdo | Co dělá | Výstup |
|---|---|---|---|
| S0 style check | @L40S | 4 varianty stylu: figurka, tatáž postava naplocho na kartě, kus desky a stolu | `review/style/v1..v4` |
| — | Ol1n | vybere styl | |
| S1 `still` | @L40S | obrázek figurky, aspoň 4 varianty napříč modely a prompty | `review/<world>/<id>/v*.png` |
| S1b `flat` | @L40S | plochá verze téže postavy | `review/<world>/<id>/flat*.png` |
| S2 `sheet` | @L40S | kontaktní list světa: figurka a plochá verze vedle sebe | `review/<world>/index.html`, `picks.yaml` |
| — | Ol1n | vybírá. Bez schváleného obrázku se nic nerozhýbává. | `picks.yaml` |
| S3 `animate` | @L40S | WAI obraz → video pro každý klip figurky i živého obrázku, pevná kamera | `raw/<id>/<clip>.mp4` |
| S4 `matte` | @L40S | výřez z pozadí po snímcích, jen figurky; živé obrázky zůstávají s pozadím | snímky podle 11.6 |
| S5 `qa` | `naproti art qa` | kontrola dodávky (11.4); neprojde → nový seed, nejvýš 3 pokusy, pak ruční fronta | `qa/report.json` |
| S6 `pack` | `naproti art pack` | 12 fps, ořez na společný rámeček, dvě hustoty, atlasy, `figure.json`, `portrait.json` | `packs/…` |
| S7 `release` | @L40S | balíček do GitHub Releases, sha256 do `packs.lock` přes PR do `Naproti` | `pack-<world>-<ver>-<1x\|2x>` |

Schválený obrázek jde hned ven jako L1, takže appka má grafiku dřív, než doběhnou klipy. Ruční frontu hlásí @L40S přes PromoClown.

### 11.3 Zadání pohybu

Figurky:

| Klip | Zadání pro WAI (anglicky v šabloně) | Délka |
|---|---|---|
| `idle` | stojí na místě, jemně dýchá, mrkne, nohy se nehnou | 2 s, smyčka |
| `hop` | malý poskok na místě, dopad do výchozí pózy | 1 s |
| `cheer` | zvedne ruce, zaraduje se, vrátí se | 1,5 s |
| `sad` | svěsí hlavu a ramena, vrátí se | 1,5 s |
| `wave` | zamává jednou rukou do kamery | 1,5 s |
| `talk` | mluví, pohyb úst a hlavy, tělo na místě | 2 s, smyčka |
| `hit` | krátký výpad vpřed a zpět | 1 s |
| `sleep` | zavřené oči, pomalé dýchání | 2 s, smyčka |

Živé obrázky:

| Klip | Zadání | Délka |
|---|---|---|
| `blink` | dívá se z obrazu, mrkne, pootočí hlavu, vrátí se | 2 s, smyčka |
| `wave` | zamává divákovi, usměje se, vrátí se | 1,2 s |
| `dance` | tančí na místě, ruce nahoře, vrátí se | 1,5 s |
| `sad` | zamračí se a schová se za spodní okraj, pak vykoukne | 1 s |

Všechny klipy postavy vycházejí z jejího schváleného obrázku, tím drží podobu. Kamera a pozadí se nehýbou. Každý klip končí ve výchozí póze, aby na sebe klipy navazovaly. Smyčky: **OVĚŘ** u @L40S, jestli workflow umí zadat první a poslední snímek; když ne, `art pack` najde nejlepší okno podle podobnosti snímků a prolne 3 snímky.

### 11.4 Kontrola kvality

`naproti art qa` nad dodávkou:

- figurka: pata se v `idle` nehne o víc než 2 % výšky postavy
- figurka: alfa bez ostrůvků mimo největší souvislou plochu, okraj bez barvy pozadí
- živý obrázek: pozadí u okrajů se mezi snímky nemění (kamera stojí); hlava obraz neopustí, kromě klipu `sad`
- oba: šev smyčky pod prahem rozdílu snímků, první a poslední snímek klipu ve výchozí póze
- oba: počet snímků, rozměry a velikost v rozpočtu (11.5, 11.6)
- prahy nastav podle prvních 10 klipů, které Ol1n schválí okem, a zapiš je do `content/qa.yaml`

### 11.5 Objemy (odhad, změř na Farmě)

- 10 světů × 14 postav = 140 postav a 5 průvodců
- klipy figurek: svět 4 × 8 + 10 × 4 = 72, celkem 720 a 40 za průvodce = 760
- klipy živých obrázků: svět 6 × 4 + 8 × 2 = 40, celkem 400
- dohromady 1 160 klipů, s opakováním počítej 2 300 úloh. Čas na klip na L40S změř na prvních 10 a spočítej z něj, kolik dní zabere jeden svět.
- obrázky: asi 600 variant figurek, 600 plochých verzí a předměty
- velikost: figurka B asi 0,4 MB (1x) a 1,2 MB (2x), hrdina asi 1 a 3 MB, živý obrázek P1 asi 0,25 MB a P2 asi 0,1 MB (1x). Svět asi 23 MB pro telefon a 40 MB pro tablet. Zařízení stahuje jen svou hustotu.
- strop: základ appky do 150 MB, balíček světa do 45 MB

### 11.6 Formát dodávky a balíčku

Dodávka od @L40S je vstup pro `art qa` a `art pack`. Popiš ji ve `specs/art-delivery.md`:

```
delivery/<world>/
  figures/<id>/still.png             1024 × 1024, alfa
  figures/<id>/<clip>/0001.png …     snímky s alfou, aspoň 16 fps, výška postavy aspoň 512 px
  portraits/<id>/still.png           800 × 1100, bez alfy
  portraits/<id>/<clip>/0001.png …   snímky bez alfy, aspoň 16 fps
  props/  board/  dice/<type>/  audio/
  SOURCES.yaml                       model, workflow, seed a licence ke každému souboru
```

Balíček pro appku popiš ve `specs/pack.md`:

```
pack-<world>-<ver>-<1x|2x>/
  world.json                    id, verze, sloty → soubory, hlasové barvy
  figures/<id>/figure.json      tier, pivot [x, y], size, fps, clips {name: {frames, loop}}
  figures/<id>/atlas.webp       s alfou
  figures/<id>/still.png
  portraits/<id>/portrait.json  třída, size, fps, clips
  portraits/<id>/atlas.webp     bez alfy; 1x = 160 × 220, 2x = 240 × 330
  portraits/<id>/still.webp
  cards/  tiles/  props/  board/  dice/<type>/  audio/
```

Další balíčky: `pack-guides-<ver>` (průvodci) a `pack-voice-<lang>-<ver>`. Změna formátu = vyšší verze na obou stranách. Atlas nejvýš 2048 × 2048. **OVĚŘ** rychlost dekódování WebP ve Flutteru na referenčním telefonu, jinak PNG.

### 11.7 Licence

Appka je komerční. Před první ostrou dávkou **OVĚŘ** s @L40S u každého modelu (obrázkový checkpoint, LoRA, WAI, výřez pozadí, TTS, zdroj žvatlání), že licence dovoluje komerční užití výstupů. Zapisuje se do `SOURCES.yaml` v dodávce a odtud do `assets/LICENSES.md`. Model, který to nedovoluje, vyměň dřív, než se na něm vyrobí tisíc klipů.

### 11.8 Objednávka pro @L40S

| Kdo | Co |
|---|---|
| kódovací session (`Naproti`) | `specs/pack.md`, `specs/art-delivery.md`, objednávka, `naproti art qa` a `art pack`, napojení v appce |
| @L40S (`NaprotiArt`) | style check, obsazení a prompty, obrázky, ploché verze, klipy, výřez, kostky, hlasy; spouští `qa` a `pack`, vydává balíčky |
| Ol1n | vybírá styl a obrázky, schvaluje prvních 10 klipů |

Objednávka je `NaprotiArt/docs/art-requests.md` ve tvaru, jaký má GTT (`docs/art-requests.md`): společná pravidla, formát, cesty, pořadí podle priority, stav. Kódovací session ji posílá jako PR; jinak do `NaprotiArt` nezapisuje. Domluva jde přes hub, závazné je to, co stojí v objednávce.

Než objednávku pošleš, **OVĚŘ** u @L40S:

- které workflow použije pro figurky, pro plochou verzi téže postavy a pro klipy
- jestli WAI umí první a poslední snímek (smyčky, 11.3)
- jestli je na L40S Blender (kostky, kap. 10) a TTS (hlas, 8.5); když ne, platí default z 16
- do kdy je L40S k dispozici a kolik úloh denně zvládne

Pořadí:

0. Style check Farmy (S0). Vybírá Ol1n.
1. Farma: 14 postav, obrázky a ploché verze, po výběru klipy.
2. Průvodce Sova, pak Lišák, Zajíc, Bobr, Veverka.
3. Kostka d6, pak d4–d20 a barevná.
4. Světy 2–10 v pořadí z 9.1, vždy celý svět najednou.
5. Hlasy cs a en.

Objednávka jde po celých světech, aby šla po kterémkoli z nich přerušit a appka měla úplné světy, ne deset rozdělaných.

## 12. Architektura appky

```
Naproti/
  CLAUDE.md  README.md  VENDORED.md  packs.lock
  Prompts/00-NAPROTI_PLAN.md
  plans/            M-plány, progress.yaml, PROGRESS.md, progress.log
  app/              Flutter shell: police her, výběr světa, sedadla, nastavení, obchod
  packages/
    rules_core/     PRNG, přehrávání vektorů (z GTT)
    mg_physics/     celočíselná fyzika (z GTT)
    table_api/      kontrakt v2: Seat, TableRules, GameEvent, HintReason
    table_kit/      TableScaffold, Apron, SeatTransform, TableProjection, SeatPointerRouter, PeekHand, PeekCup,
                    pauza, výsledek, rozlosování, TickLoop, WorldView, FramePlayback
    figure_kit/     přehrávač atlasu, figurky a živé obrázky, stupně L0–L2, Režisér, bubliny, žvatlání
    card_kit/       balíček, ruka, hromádka, líc skládaný kódem, rozdávání
    dice_kit/       kostky d4–d20, tácek, hod
    guide_kit/      tutoriál, nápověda, komentář, hlas
    skin_kit/       světy, sloty, ArtIndex, stahování balíčků
    shared_gen/     generovaný kód (Tuning, Tokens, zprávy, katalog); needitovat
    tg_<id>/        jedna hra: lib/src/rules.dart, lib/src/game.dart, test/
  content/          games/catalog.yaml, games/<id>/tutorial.yaml, worlds/, guides/,
                    reactions.yaml, tuning.yaml
  i18n/  design/tokens.json  schema/  specs/  vectors/  assets/
  tools/naproti/    Go: gen, validate, vectors, vendor, progress, soak, art qa, art pack
```

- `tools/naproti` vznikne ořezáním `tools/metro` z GTT (bez parity, sync a guard).
- `tg_<id>` závisí jen na `table_api`, sadách (`*_kit`) a `shared_gen`. `rules.dart` neimportuje Flutter ani `dart:ui`; hlídá to test.
- `game.dart` má cíl do 400 řádků. Co se opakuje ve třech hrách, patří do sady.
- Galerie: ladicí seznam všech her z katalogu s volbou světa, režimu sedadel, seedu a úrovně AI. Chybějící hry jsou šedé.
- Zvuk: **OVĚŘ** `flutter_soloud` (nízká latence pro zvuky a žvatlání).
- Rozpočty: 60 fps na referenčním telefonu, studený start do 3 s, načtení hry do 1,5 s, paměť do 350 MB. Atlasy se načítají jen pro běžící hru a svět.

## 13. Meta a obchod

- **Profily:** až 6 místních hráčů, avatar a barva, bez psaní jména. Statistiky jen v zařízení.
- **Album nálepek:** za každou dohranou hru v každém světě nálepka (50 × 10), za tutoriál medaile od průvodce. Žádná měna, nic se nedá koupit.
- **Turnaj:** série 3 nebo 5 náhodných her z vybraných kategorií, body za výhry, na konci společné vyhlášení.
- **Obchod (default, 16):** zdarma 10 her a 2 světy; jeden jednorázový nákup odemkne všechno. Napoj na Ol1n Pass (PASS_PLAN ♻). Nákup a odkazy ven jsou za rodičovskou bránou.
- **Soukromí:** appka nesbírá nic. **OVĚŘ** aktuální pravidla App Storu a Google Play pro appky, jejichž cílovka zahrnuje děti, než nastavíš kategorii a věk.

## 14. Testy, dogfooding, měření

- **Vektory:** každá hra má `vectors/<id>.json`; převzaté navíc `vectors/gtt/<id>.json` přes adaptér.
- **Soak:** `naproti soak` odehraje u každé tahové hry 200 partií AI proti AI. Žádná výjimka, žádné zacyklení, každá partie skončí do stropu tahů.
- **Skrytá informace:** vlastnostní test, že `view(s, a)` neobsahuje nic z ruky B, a naopak.
- **Souměrnost pohledů:** zlatý test. Pro souměrný stav je vykreslená zástěra B po otočení o 180° shodná se zástěrou A.
- **Houpačka:** `toBoard(toScreen(p)) == p` pro mřížku bodů a všechny úhly; stůl nakloněný k B je po otočení o 180° shodný se stolem nakloněným k A; nejmenší pole po promítnutí má aspoň 36 dp u každé hry na telefonu i tabletu.
- **Tutoriály:** každý `tutorial.yaml` projde bez UI: každý `expect` jde splnit legální akcí.
- **Kombinace:** každá hra × každý svět se načte a nechybí jí slot (500 kombinací, automaticky).
- **Balíčky:** `naproti art qa` ověří dodávku i balíček podle 11.6; stejný kód používají testy appky.
- **Dogfooding:** každá položka končí buildem, ve kterém ji Ol1n vyzkouší. Sám přes `loutky` a `solo`, ve dvou naproti. Funkce přibývají po jedné, aby šla poznat regrese.
- **Postup:** `plans/progress.yaml` a generovaný `PROGRESS.md` podle pravidel GTT (stavy `todo | wip | hotovo | čeká na Ol1na | ověřeno`, hotovo jen se spustitelným důkazem).

## 15. Milníky

Každý milník rozepiš do `plans/M<n>_*.md` a položek v `progress.yaml`, než začneš.

**M0 Kostra**
- repozitář, `tools/naproti`, převzetí `rules_core` a `mg_physics`, kontrakt v2 a adaptér
- `table_kit`: rozložení, `SeatTransform`, houpačka (`TableProjection`) s přepínačem obou variant, víc prstů, pauza, výsledek, rozlosování, potlačení gest od hran
- Galerie; Dáma se zástupnou grafikou v režimech `naproti`, `solo`, `loutky`
- `specs/pack.md`, `specs/art-delivery.md` a objednávka pro @L40S s krokem 0 (style check Farmy) hned na začátku, ať grafika běží souběžně
- Hotovo: dva lidé dohrají partii dámy naproti sobě na telefonu i tabletu; vektory GTT `dama` projdou přes adaptér; test souměrnosti projde; měření R2 (40 figurek, 60 fps) má výsledek i s nakloněnou deskou; Ol1n vybral variantu houpačky (16).

**M1 Svislý řez: Farma**
- pět her přes všechny enginy: `dama`, `ovecky`, `pexeso`, `kostky`, `hokej`
- všechny sady v první verzi: `figure_kit` s Režisérem, `card_kit`, `dice_kit`, `guide_kit` (tutoriál, nápověda, komentář), `skin_kit`
- od @L40S: Farma (14 figurek, 14 živých obrázků), Sova a kostka d6; `naproti art qa` a `art pack` od dodávky po balíček
- změřeno: čas na klip na L40S, velikost balíčku, fps, paměť (nejhorší případ pexeso 6×6 s živými obrázky)
- Hotovo: pět her ve světě Farma s figurkami L2, živými kartičkami v pexesu a mluvící Sovou. **Brána:** Ol1n řekne, jestli figurky a karty vypadají tak, jak mají. Když ne, řeší se styl a zadání pro @L40S, ne dalších 45 her.

**M2 Deskovky:** zbylých 13 her z č. 1–15, zástupná grafika a sloty Farmy.
**M3 Karty a kostky:** č. 16–31 bez hotových; `PeekHand`, `PeekCup`, kostky d4–d20.
**M4 Fyzikální a postřeh:** č. 32–50 bez hotových; realtime pro dva, otáčení hřiště.
**M5 Průvodci:** tutoriály pro všech 50 her, všech 5 průvodců, hlas cs a en, handicapy.
**M6 Světy 2–10:** integrace balíčků, stahování, test 500 kombinací.
**M7 Meta a obchod:** profily, album, turnaj, nákup, rodičovská brána.
**L Vydání:** podklady pro story přes Ol1novy pipeline (upload, web projektu, screenshoty, videa, lokalizace), uzavřený test na organizačním účtu.

M2–M4 běží na zástupné grafice a na grafiku nečekají. @L40S jede souběžně podle pořadí v 11.8: style check → Farma → průvodci → kostky → světy 2–10 → hlasy.

## 16. Otevřené otázky pro Ol1na

Do rozhodnutí platí default.

| # | Otázka | Default |
|---|---|---|
| 1 | Název appky | pracovní „Naproti"; jiné: Stůl pro dva, Tváří v tvář |
| 2 | Seznam 10 světů a týmů (9.1) | jak je v tabulce |
| 3 | Zvířata a jména průvodců | Sova, Lišák, Zajíc, Bobr, Veverka; jména později |
| 4 | Přebíjená: která pravidla | jednoduchá (vyšší karta bere, shoda = válka) |
| 5 | Kolik her a světů zdarma, cena | 10 her, 2 světy, jeden nákup na vše; cenu určí Ol1n |
| 6 | Repozitáře veřejné, nebo soukromé | soukromé do vydání |
| 7 | Dětská kategorie ve storech | ne, běžná kategorie her jako u SwypeKids; rodičovská brána přesto |
| 8 | Referenční telefon pro měření | nejslabší, který je doma |
| 9 | Hlas průvodců: model, jazyky | cs a en; model podle licence (11.7) |
| 10 | Trefa: vlastní pravidla | návrh z 5.2 |
| 11 | Režim, kdy oba sedí vedle sebe | ne ve v1 |
| 12 | Symboly pro Postřeh podle světa | společná sada, světové později |
| 13 | Houpačka: figurky čelem k majiteli, nebo všechny k hráči na tahu (4.8) | k majiteli; rozhodne pokus v M0 |
| 14 | Do kdy je L40S k dispozici | neznámé; objednávka jde po světech, aby šla kdykoli přerušit |
| 15 | Kostky a hlas, když na L40S není Blender nebo TTS | kostky kreslené kódem, průvodce s bublinou a žvatláním |

## 17. Rizika

| Riziko | Dopad | Co s tím |
|---|---|---|
| Figurky nevypadají dost dobře nebo nedrží podobu | padá hlavní tahák | brána v M1, stupně L0–L2, výběr obrázků před rozhýbáním |
| Výřez z videa bliká na okrajích | laciný dojem | pozadí mimo paletu postavy, kontrola 11.4, záloha L1 |
| Objem grafiky | týdny L40S | světy místo skinů na hru (R4), třídy A/B/C a P1/P2, společné symboly a žvatlání, čas změřit na Farmě |
| Telefon je pro dva malý | špatná hratelnost | meze dotyku (4.1), menší desky, tablet doporučený ve storu |
| Skrytá informace na jedné obrazovce | podvádění, hádky | kukátko, výběr her, později druhý telefon |
| 50 různých UI | rozpad kvality | sady, limit 400 řádků, šablona specifikace |
| Systémová gesta u hran | přerušená partie | 4.6, vyzkoušet v M0 na obou platformách |
| Chráněné názvy a podoba postav | stažení ze storu | 5.5, kontrola před vydáním |
| Licence modelů | nepoužitelná grafika | 11.7 před první dávkou |
| Pravidla storů pro děti | zamítnutí | ověřit před M7, žádná data, rodičovská brána |
| Přístup k L40S skončí dřív, než je grafika hotová | světy bez klipů | objednávka po celých světech, stupeň L1 jako záloha, workflow a seedy uložené v `NaprotiArt` |
| Houpačka zmenší vzdálená pole nebo vadí pohybem | horší ovládání | mez 36 dp, úhel podle hry, nastavení „Bez houpání" |
| Na nakloněné desce vypadají figurky soupeře vzhůru nohama divně | kazí 3D dojem | malý úhel, pokus obou variant v M0 (4.8) |
| Živé obrázky zaplní paměť | pády na slabších telefonech | nejvýš 4 klipy naráz, líné dekódování, měření na pexesu 6×6 |
| Plochá verze nevypadá jako tatáž postava | karty a figurky k sobě nepatří | odvozuje se ze schváleného obrázku a schvaluje se s ním na jednom listu |

## 18. První kroky

1. Přečti tento plán, pak v GTT `specs/minigames/README.md`, `specs/minigames/fyzika.md`, `specs/art.md` a `plans/PROGRESS.md`.
2. Založ `Naproti` se strukturou z kap. 12 a `CLAUDE.md` (účel, build a test, mapa, invarianty R6, R9, R14, R16).
3. Ořež `tools/metro` na `tools/naproti` a přidej `vendor`.
4. Převezmi `rules_core`, `mg_physics`, `dama`; zapiš `VENDORED.md`.
5. Napiš `specs/README.md` (kontrakt v2) a `specs/table.md` (kap. 4).
6. Rozepiš M0 do `plans/M0_KOSTRA.md` a `progress.yaml`.
7. Postav `table_kit` a Dámu a předej build Ol1novi.
8. Hned po kroku 5 napiš `specs/pack.md` a `specs/art-delivery.md` a pošli do `NaprotiArt` PR s objednávkou (11.8). Krok 0, style check Farmy, má @L40S dostat první den.
