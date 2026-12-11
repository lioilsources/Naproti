# Objednávka grafiky pro @L40S

**Stav:** odesláno jako PR do `lioilsources/Naproti-content` → `docs/art-requests.md` (NAPROTI_PLAN 11.8).
Závazná je verze v `Naproti-content`; tahle kopie slouží kódovací session.

Appka dnes kreslí všechno z kódu (figurky L0: tvar s očima v barvě týmu a znakem role). Hotová grafika přichází po
celých světech přes balíčky (`specs/pack.md`) a nahrazuje zástupnou kresbu tam, kde existuje.

## Společná pravidla

- **Styl:** figurky jako postavy 3D animovaného filmu (velké oči, zaoblené tvary, čitelná silueta i při 96 px).
  Živé obrázky na kartách jsou tytéž postavy naplocho, jako obraz, který ožil v rámu (NAPROTI_PLAN 7.5, 11.1).
- **Názvy a podoba:** žádné jméno studia, filmu ani existující postavy v promptech, které by se dostaly ven; žádná
  postava nesmí připomínat existující (R13, 5.5). Interně lze psát „3D animated movie style".
- **Děti:** cílovka 5–10 let. Týmy jsou „hodní a rošťáci", ne dobro proti zlu. Nic strašidelného, žádné zbraně.
- **Formát:** `specs/art-delivery.md` (strom `delivery/<world>/…`, rozměry, alfa, snímky, `SOURCES.yaml`).
- **Balení:** @L40S spouští `naproti art qa` a `naproti art pack` (přijdou v M1) a vydává balíčky do GitHub Releases;
  sha256 posílá jako PR do `Naproti/packs.lock`.
- **Licence:** před první ostrou dávkou ověřit u každého modelu (obrázkový checkpoint, LoRA, WAI, výřez pozadí, TTS,
  zdroj žvatlání), že dovoluje komerční užití výstupů; zapsat do `SOURCES.yaml` (11.7). Model, který to nedovoluje,
  vyměnit dřív, než se na něm vyrobí tisíc klipů.
- **Ruční fronta:** neprošlý klip 3× nový seed, pak ruční fronta, hlásit přes PromoClown.

## Než se začne: otázky na @L40S (OVĚŘ z 11.8)

1. Které workflow pro figurku, pro plochou verzi téže postavy a pro klipy (obraz → video)?
2. Umí WAI zadat první a poslední snímek (smyčky, 11.3)? Když ne, `art pack` najde nejlepší okno a prolne 3 snímky.
3. Je na L40S Blender (kostky, kap. 10) a TTS (hlas, 8.5)? Když ne: kostky kreslí kód, průvodce bublina a žvatlání (16, otázka 15).
4. Do kdy je L40S k dispozici a kolik úloh denně zvládne? Změřit čas na klip na prvních 10 klipech.

## Pořadí (priorita)

Objednávka jde po celých světech, aby šla kdykoli přerušit a appka měla úplné světy.

### 0. Style check Farmy (S0) – první den

**Rozhodnutí Ol1na (2026-12-01):** kterýkoli z navržených stylů je v pořádku. @L40S vybere variantu sám, zapíše ji
do `review/style/pick.yaml` a rovnou pokračuje krokem 1; na výběr se nečeká.


4 varianty stylu, v každé: jedna figurka (ovečka, tým A, role `pawn`), tatáž postava naplocho na kartě, kus desky a
stolu (dřevo, seno). `review/style/v1..v4.png`, 1080 × 1920, a zdrojové obrázky vedle. Další kroky až po výběru.

### 1. Farma: 14 postav (S1, S1b, S2), po výběru klipy (S3, S4)

| id | tým | role | třída figurky | třída obrázku | vodítko |
|---|---|---|---|---|---|
| ovecka | a | pawn | B | P2 | ovečka, kudrnatá vlna |
| kuzlatko | a | runner | B | P1 | kůzle, skáče |
| byk | a | heavy | B | P2 | býček, silák, dobrák |
| pes | a | sage | B | P2 | ovčácký pes, moudrý |
| kravicka | a | queen | A | P1 | kravička s kytičkou |
| kohout | a | king | A | P1 | kohout, hrdý hřeben |
| lisak_malo | b | pawn | B | P2 | malé lištičky z bandy |
| lasicka | b | runner | B | P1 | lasička, mrštná |
| jezevec | b | heavy | B | P2 | jezevec, bručoun |
| vrana | b | sage | B | P2 | vrána, chytrá |
| liska | b | queen | A | P1 | liška, šibalka |
| lis | b | king | A | P1 | lišák, šéf bandy (pozor: jiný než průvodce Lišák) |
| krtecek | – | critter | B | P2 | vylézá v Krtkovi |
| snek | – | racer | B | P2 | šnek; 6 barev ulity kódem nebo 6 variant |

Id a popisy jsou návrh; obsazení (`cast.yaml`) a prompty vede @L40S. Ke každé postavě aspoň 4 varianty figurky napříč
modely a prompty (`review/farma/<id>/v*.png`) a plochá verze (`flat*.png`), kontaktní list `review/farma/index.html`
a `picks.yaml`. Bez schváleného obrázku se nic nerozhýbává. Schválený obrázek jde hned ven jako L1.

Klipy podle tříd v `specs/art-delivery.md`: figurky 4 × 8 + 10 × 4 = 72, živé obrázky 6 × 4 + 8 × 2 = 40.
Prvních 10 klipů schvaluje Ol1n okem; podle nich se nastaví prahy `content/qa.yaml`.

Ke Farmě: materiály desky (světlé a tmavé pole, čára, důlek, pozadí stolu, bok desky), rub a rámeček karet,
4 symboly barev (dvě týmu A, dvě týmu B, liší se tvarem i barvou), předměty (míč, puk, pálka, kulička, kámen,
plechovka, 3 ryby), zvuky (položení, braní, hod, výhra, houpačka dřevo) a klidná smyčka hudby.

Rekvizity, o které si hry řeknou, ale Farma je zatím nemá (do dodání je kreslí kód). Patří do každého světa,
512 × 512 RGBA, pohled shora, pokud není řečeno jinak:

| slot | co | hra |
|---|---|---|
| `props.pin` | kuželka | bowling |
| `props.dart` | šipka, špička nahoru | šipky |
| `props.coin` | mince nebo placka | čára |
| `props.button` | knoflík s obličejem | knoflíky |
| `props.food` | jídlo (pro hada) | had |
| `props.match` | zápalka nastojato, hlavička nahoře | sirky |
| `props.domino` | prázdné tělo kostky domina, na výšku | domino |
| `props.pool_cue_ball`, `props.pool_1` … `props.pool_15` | kulečníkové koule | kulečník |
| `props.pool_cue` | tágo vodorovně, špička vpravo | kulečník |
| `puzzle.picture` | čtvercový obrázek světa pro posuvné puzzle, 1024 × 1024 | posuvné |

Díra v `board.pit` je uprostřed dlaždice a má asi 48 % její šířky (blechy ji ořezávají do kruhu).

### 2. Průvodci: Sova, pak Lišák, Zajíc, Bobr, Veverka

Třída A (všech 8 klipů) a velký portrét do zástěry. Nezávislí na světě (`delivery/guides/`).

### 3. Kostky: d6, pak d4, d8, d10, d12, d20 a barevná

Blender, ne difuzní model (čísla a tečky komolí). Smyčka kutálení 16 snímků (rozmazaná, společná všem výsledkům) a
dojezd na každou stěnu 4–6 snímků, pohled shora. Materiál podle světa; pro Farmu dřevo.

### 4. Světy 2–10 v pořadí z 9.1, vždy celý svět najednou

dzungle, ocean, vesmir, dino, hrad, cukrarna, led, zahrada, hrackarna. Týmy a materiály: NAPROTI_PLAN 9.1.

### 5. Hlasy cs a en

Seznam vět: `docs/voice/lines-cs.tsv` a `docs/voice/lines-en.tsv` (sloupce `key`, `guide`, `text`; generuje
`naproti gen`, takže je vždy aktuální). 832 vět na jazyk: Sova 230, Bobr 197, Lišák 155, Zajíc 127, Veverka 113,
společné 10 (nápovědy, `tutorialDone`, reakce; čte se neutrálním hlasem). Jméno souboru = klíč.
Dodávka `delivery/voice/<lang>/<key>.ogg` se `SOURCES.yaml` (klíč `./`), model podle licence (komerční užití,
u CC BY jméno autora do Titulků). Kontrola a balení `naproti art qa|pack --voice cs`; chybějící věty report
vypíše jako varování (průvodce pak jen ukáže bublinu a žvatlá).

Pořadí:
1. Tutoriály všech her (`<id>_t<n>`) a společné věty, hlasem průvodce podle sloupce `guide`.
2. Zásoby průvodců (`guide_<průvodce>_…`).
3. Věty her (`<id>_comment_…`).

Každý průvodce má jeden stálý hlas v obou jazycích: Sova klidná a vlídná, Lišák hravý a šibalský,
Zajíc rychlý a nadšený, Bobr pomalý a dobrácký, Veverka čilá a zvědavá.

### 6. Žvatlání

Šest hlasových barev (`maly, velky, pisklavy, brucoun, robot, bublavy`), každá 12 slabik beze smyslu
`delivery/guides/babble/<voice>/01.ogg … 12.ogg`, 0,06–0,5 s, Ogg. Do té doby žvatlá appka zástupným zvukem z kódu.

### 7. Farma: živé obrázky L2 (doobjednávka 2026-12-09)

Balíček `pack-farma-5` má figurky L2, ale obrázky (`portraits/<id>/`) jen L1: pexeso tak nemá živé kartičky a M1-A2
nejde uzavřít. Pro všech 14 postav Farmy rozhýbat schválený obrázek podle tříd ze `specs/art-delivery.md`:
P1 (kuzlatko, kravicka, kohout, lasicka, liska, lis) 4 klipy, P2 (ostatních 8) 2 klipy, celkem 6 × 4 + 8 × 2 = 40.
Obrázek se nemění (stejný `still`, jen klipy), takže kartičky dál patří k figurkám. Výstup: `pack-farma-6`
(1x, 2x), řádek v `packs.lock` přes PR, `naproti art qa` bez chyb. Hlídat paměť: na pexesu 6×6 hrají nejvýš
4 klipy naráz (12), měří se v M1-A3.

### 8. Obrázky her a světů pro domov (M7)

Domov (`specs/meta.md`) vybírají děti, které neumí číst. Potřebuje ke každé z 50 her obrázek dlaždice
(`delivery/home/games/<id>.png`, 512 × 512, co je ve hře vidět: deska, karty, míček…) a ke každému z 10 světů
(`delivery/home/worlds/<world>.png`, 512 × 512, typická scéna světa). Styl jako průvodci, bez textu a čísel.
Balíček `pack-home-<ver>` jde do základu appky (formát doplní `specs/pack.md`, až přijde dodávka).

## Stav

| Krok | Stav |
|---|---|
| 0 style check Farmy | styl vybírá @L40S sám (Ol1n: kterýkoli je v pořádku) |
| 1–5 | todo |
