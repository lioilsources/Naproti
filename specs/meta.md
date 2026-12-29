# Meta: domov, profily, album, turnaj, odemčení, hodnocení, brána

**version: 6** · plán: NAPROTI_PLAN 13, 15 (M7), R9–R11 · rozpis `plans/M7_META.md` · kód `packages/meta_kit`, `app/`

Všechno v tomhle souboru žije jen v zařízení a nic nepotřebuje účet ani síť (R9, R10). Jediné, co odchází, jsou
anonymní statistiky (kap. Anonymní měření); nic z profilů v nich není.

## Domov

Domov je první obrazovka appky v release buildu (Galerie zůstává v ladicím). Ovládá se bez čtení: obrázky her,
glyfy (`Glyph`), barvy a avatary. Kroky: kdo hraje → kategorie (engine z katalogu, obrázek průvodce) → hra → svět
→ stůl. Šipka zpět vrací o krok. Volba světa se pamatuje (`lastWorld`).

- **Kdo hraje:** první ťuknutí obsadí sedadlo A, druhé B. Profil nesedí dvakrát, host ano. Průvodce (AI, `solo`)
  může jen na B, úroveň `tuning.yaml` → `meta.ai_level`. Ťuknutí na obsazené sedadlo nahoře ho uvolní.
- **Svět:** stažený nebo v základu hraje hned; svět se zveřejněným balíčkem ukáže glyf stažení a ťuknutí ho stáhne;
  svět bez balíčku hraje L0 (9.2). Během stahování se hra nespouští (R10).
- **Galerie** (ladicí seznam) se otevře podržením pravého horního rohu po `meta.gallery_hold_ms` a přes bránu.
- Hry a světy zatím mají na dlaždici jen název; obrázky her a světů jsou objednané (`docs/art-requests.md` krok 8).

## Pravidla a lekce

- Při volbě světa je v pravém horním rohu „?“ (`Glyph.help`; dlouhé podržení rohu dál otevírá Galerii). Otevře
  tři kartičky pravidel hry (`RulesScreen`) s tlačítkem „Lekce s průvodcem“.
- Lekce se spustí znovu i s medailí, v naposledy zvoleném světě (jinak Farma), a po ní hra normálně pokračuje.
- „?“ je i v pauze každé hry: ukáže jen kartičky, otočené k hráči, který ťukl; hra zůstane v pauze.
- Zamčená hra vede do obchodu, kartičky nemá.

## Profily

- Nejvýš `tuning.yaml` → `meta.max_profiles` (6) místních hráčů.
- Profil = `id` (kladné celé číslo, nikdy se znovu nepoužije), `avatar` a `color`. **Bez jména**, nic se nepíše.
- `avatar` je id postavy z obsazení Farmy (obrázek z balíčku v základu, `Skin.castPortrait`); neznámé id = barevný kruh.
- `color` je index do palety `design/tokens.json` → `color.profile` (6 barev).
- Nový profil: dlaždice s plusem; úprava: dlouhý stisk profilu. Smazání jen přes rodičovskou bránu.
- Smazání profilu smaže i jeho statistiky, nálepky a medaile.
- Ke stolu sedají nejvýš dva profily (sedadla A a B); sedadlo bez profilu je host nebo AI a nic nesbírá.

## Statistiky

Pro každý profil a hru: `played`, `won`, `lost`, `draw`. Zapisuje se jen dohraná partie (výsledek z `result`,
`specs/README.md`); vzdaná partie se počítá jako prohra toho, kdo vzdal. Přerušená (opuštěná) partie se nepočítá.

## Album

- **Nálepka** `<game>@<world>` za každou dohranou partii hry v daném světě, každému profilu u stolu (vítězství není
  podmínka). 50 her × 10 světů = 500 nálepek na profil. Opakovaná partie nic nepřidá.
- **Medaile** od průvodce za dokončený tutoriál hry (`TutorialRun` doběhne do konce), jedna na hru a profil.
- Žádná měna, nic se nedá koupit, vyměnit ani ztratit (R11). Album jen ukazuje, co je sesbírané.
- Hra hlásí konec přes `TableSetup.onFinished` a dokončený tutoriál přes `onTutorialDone` (`specs/table.md` v5).
- Tutoriál hry se spustí, dokud ho nemá každý profil u stolu (medaile); sami hosté ho dostanou vždy, jde přeskočit.
- Album se otevře hvězdou na stránce Kdo hraje; nahoře se přepíná profil, pod medailemi je pro každý svět
  50 políček a počet sesbíraných nálepek.

## Turnaj

- Série `tuning.yaml` → `meta.tournament_lengths` (3 nebo 5) her ze zvolených kategorií, losuje se bez opakování
  PRNG ze `specs/prng.md` se seedem turnaje.
- Body: výhra `meta.points_win`, remíza `meta.points_draw`, prohra 0. Na konci společné vyhlášení: oba dostanou
  pohár, vítěz série větší. Rozehraný turnaj se neukládá; body platí jen do vyhlášení.
- Dohrané partie turnaje se počítají do statistik a alba jako každé jiné.
- Turnaj je dlaždice s pohárem mezi druhy her. Výběr: druhy her (obrázky průvodců, aspoň jeden) a délka jako
  řada teček. Hry se hrají ve světě `lastWorld` (jinak Farma). Mezi hrami je pořadí s body a vítězem každé hry;
  odveta už odehrané hry se nepočítá. Šipka zpět turnaj zruší. Losování a body: `meta_kit` `Tournament`.

## Odemčení

- Zdarma je 10 her s `free: true` a světy z `free_worlds` v `content/games/catalog.yaml` (`GameMeta.free`,
  `freeWorlds`): Dáma, Piškvorky, Čtyři v řadě, Pexeso, Postřeh, Prší, Kostky, Hokej, Minigolf, Krtek; světy Farma
  a Džungle. V každé kategorii obchodu je aspoň jedna hra zdarma (Ol1n 17. 12. 2026).
- Obchod prodává nekonzumovatelné balíčky ve dvou dimenzích (`app/lib/src/shop/packs.dart`):
  - **kategorie her** = police průvodce (všechny druhy her jednoho průvodce): `board` (sova), `cards` (lišák),
    `dice` (zajíc), `sport` (bobr), `skill` (veverka), každá $0,99;
  - **světy** mimo zdarma: `world_<id>`, každý $0,99;
  - **vše** `all` $4,99; každý koupený balíček ho zlevní o $1 přes stupně `all_s1`–`all_s4` (3,99 … 0,99).
- Product ID `com.ol1n.naproti.pack.<balíček>`. Ceny v kódu nejsou; appka ukazuje ty, které vrátí obchod.
- Stav se ukládá do `meta.json` (`unlock.full` pro vše, `unlock.packs` pro balíčky), aby appka hrála i offline.
  Při startu appka jen poslouchá frontu nákupů (dokončí čekající, i po restartu); obchod se ptá na ceny až na
  stránce obchodu. Obnovení nákupů je tlačítko tamtéž (na iOS si může říct o přihlášení).
- Stránka obchodu (`ShopScreen`): nahoře vše (přeškrtnutá plná cena, když platí stupeň), pak kategorie her
  s obrázkem průvodce a řadou ukázek her (`assets/shop/games/<hra>.webp`, štítek Zdarma), pak světy s ukázkou
  (`assets/shop/worlds/<svět>.webp`); chybějící ukázku kreslí kód. Koupený balíček ukazuje „Vaše“. Stavy:
  nedostupný obchod, čeká na schválení (Ask to Buy), nepovedlo se, děkujeme.
- Zamčená hra nebo svět se v domově ukáže se zámkem (`Glyph.lock`); ťuknutí otevře obchod u jeho balíčku a hra
  se nespustí. Mezi kategoriemi je dlaždice Obchod (`Glyph.bag`), i když je koupeno vše (obnovení, hodnocení
  a vypínač statistik jsou tam). Před nákupem žádná
  brána není (appka není v dětských programech obchodů). Turnaj losuje jen z odemčených her. Galerie hraje
  všechno, proto je za bránou.
- **Ol1n Pass** (`Prompts/02-PASS_PLAN.md`, balíček `ol1n_pass`): druhý zdroj nároku. Kdo má Pass, má otevřené
  všechny balíčky (`Unlocks.pass`); do `meta.json` se nezapisuje a stupně „vše“ nezlevňuje. Nárok drží balíček
  (RevenueCat, cache v zařízení), takže platí i offline. Build bez klíčů `RC_IOS_KEY` / `RC_ANDROID_KEY` Pass
  nemá vůbec (`app/lib/src/shop/pass.dart`).
  - Obchod: karta Passu hned pod „Vše“: cena ze storu (do odpovědi storu cena z katalogu), ostatní appky
    s Passem z katalogu (ne tahle, ne „brzy“) a „Hodnota všech balíčků dnes: … · Ol1n Pass …“, jen když hodnota
    převyšuje cenu. U zamčené hry nebo světa je pod tlačítkem jeho balíčku druhá volba „Nebo všechny appky Ol1n
    s Ol1n Pass“; balíček je vždy první. Do onboardingu Pass nepatří.
  - S Passem karta ukáže „Máš Ol1n Pass“ a appky, kde je odemčeno i jinde; balíčky mají „Vaše“.
  - Obnovení nákupů obnoví vlastní balíčky i Pass jedním tlačítkem. Fronta nákupů appky dokončuje jen
    `com.ol1n.naproti.*`; transakce Passu dokončuje RevenueCat.
  - Síť: kromě obchodu i RevenueCat a katalog Passu (`olin.now/pass.json`), jen při startu a v obchodě, nikdy
    kvůli hře (výjimka z R9/R10 jen pro nákup a nárok). Pass na Androidu bez propojení s Google účtem a bez kódu.

## Hodnocení

Žádost o hodnocení obstarává balíček `ol1n_liveops` (stejná pravidla a limity ve všech appkách ol1n; Ol1n
19. 12. 2026). Kód `app/lib/src/liveops.dart`.

- Hlavní akce je dohraná hra v domově (`game_finished`): po zápisu partie appka zavolá `coreAction` a hned
  `happyMoment`. Galerie se nepočítá.
- Nativní dialog obchodu se po hře občas ukáže sám (`liveOpsKids = false`, Ol1n 20. 12. 2026; appka není
  v dětských programech obchodů). Kdy, rozhoduje jen balíček: aspoň 3 aktivní dny a 5 her, 2 dny od instalace,
  nejvýš jednou za 120 dní a třikrát za rok. Stav balíčku je v `meta/liveops.json` vedle `meta.json`; jeho
  události (`core_action`, `paywall_view`, `review_requested`, `store_review_link`) jdou přes anonymní měření.
- Obchod zavřený bez nákupu = `paywallClosed` (žádost nejdřív za 10 minut). Se vším koupeným obchod nic nenabízí:
  `paywallView` ani `paywallClosed` se nevolá.
- Řádek „Ohodnotit appku“ pod obnovením nákupu na stránce obchodu: za rodičovskou bránou otevře stránku appky
  v obchodě, nikdy dialog. Vlastní hvězdičkový dialog, předotázka ani odměna za hodnocení nejsou dovolené.

## Anonymní měření

Anonymní statistiky přes `ol1n_telemetry` (Ol1n 27. 12. 2026: každá živá appka; Naproti není dětská appka,
Ol1n 17. 12. 2026). Slovník událostí `docs/telemetry.md`, kód `app/lib/src/telemetry.dart`.

- Bez trvalého identifikátoru, jen výčty, pásma a čísla; nic o profilech (avatar, barva, statistiky, album).
- **Během hry se nic neodesílá (R9):** dokud je hra na stole nebo otevřená Galerie, dávky čekají ve frontě
  (`HoldDuringPlaySink`) a odejdou po odchodu od stolu.
- Bez `TELEMETRY_KEY` a `TELEMETRY_HOST` se nic nezaznamená ani neodešle a vypínač se neukáže.
- Vypínač je poslední řádek stránky obchodu („Anonymní statistiky: zapnuté / vypnuté“, bez brány); vypnutí hned
  smaže čekající záznamy. Výchozí stav zapnuto.
- Fronta a pár hodnot balíčku: `<app support>/telemetry/`. `days_band: pre`, když `meta.json` existoval dřív.

## Rodičovská brána

Stojí před odkazy ven (i „Ohodnotit appku“), mazáním profilu a Galerií. Úkol pro dospělého: „Kolik je sedm krát osm?“ –
oba činitele jsou napsané **slovy** (`num_3` … `num_9` v `i18n/`), odpověď se ťuká na číselníku. Dítě, které ještě
dobře nečte, ji nesplní; Apple uvádí matematický úkol jako příklad brány (`docs/overeni.md`, kap. 13).

- Činitele, počet pokusů a čekání: `tuning.yaml` → `meta.gate` (3–9, 3 pokusy, 30 s). Úloha z PRNG `specs/prng.md`.
- Špatná odpověď = nová úloha; po posledním pokusu brána čeká a žádnou odpověď nebere.
- Šipka zpět bránu opustí bez výsledku; akce za ní se neprovede. Logika `meta_kit` `ParentalGate`, obrazovka
  `askParent` v appce.

## Úložiště

Soubor `<app support>/meta/meta.json`, JSON, UTF-8:

```json
{
  "version": 1,
  "nextProfileId": 3,
  "profiles": [{"id": 1, "avatar": "ovecka", "color": 0}, {"id": 2, "avatar": "sova", "color": 4}],
  "stats": {"1": {"dama": {"played": 3, "won": 2, "lost": 1, "draw": 0}}},
  "stickers": {"1": ["dama@farma", "pexeso@ocean"]},
  "medals": {"1": ["dama"]},
  "lastWorld": "farma",
  "unlock": {"full": false, "packs": ["board", "world_ocean"]}
}
```

- Klíče map jsou `id` profilu jako text; seznamy nálepek a medailí jsou seřazené a bez duplicit.
- Neznámá hra nebo svět (starší či novější katalog) se při čtení zahodí, nic nespadne.
- **Zápis atomicky:** `meta.json.tmp` a přejmenování. Do `meta.json` se nikdy nepíše po kouscích.
- **Poškozený soubor** (nečitelný JSON, špatný tvar): odsune se na `meta.json.bad` a appka začne s prázdným stavem.
- **Novější `version`** (appka byla vrácena na starší verzi): soubor se nečte ani nepřepíše; appka běží s prázdným
  stavem jen v paměti, aby se data novější verze neztratila.
- **Migrace:** `version` se zvedá jen se změnou tvaru; čtení starší verze ji převede a uloží novou.

## Změny

Změna tvaru `meta.json` = vyšší `version` a migrace v `meta_kit`. Nepovinné `unlock.packs` (spec v2) tvar
nemění: soubor bez něj znamená žádný koupený balíček.
