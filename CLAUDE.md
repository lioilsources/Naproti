# Naproti

## Účel
Mobilní appka (Flutter, iOS a Android) s 50 hrami pro dva na jednom zařízení: telefon nebo tablet leží
na stole, hráči sedí naproti sobě a každý vidí hru ze svého pohledu. Cílovka 13+ a dospělí, není dětská appka (`docs/release.md`).
Zadání: `Prompts/00-NAPROTI_PLAN.md` (plán 00 se nemění; přírůstky `01-…`). Postup: `plans/PROGRESS.md`.
Grafiku vyrábí session @L40S v repu `Naproti-content`; tady jen objednávka, formát a `naproti art qa|pack`.

## Build a test
```
(cd tools/naproti && go build -o ../../run/bin/naproti ./cmd/naproti)
run/bin/naproti gen && run/bin/naproti validate && run/bin/naproti vectors check
flutter pub get && flutter analyze packages app
for p in packages/*/ app; do [ -d $p/test ] && (cd $p && flutter test); done
(cd tools/naproti && go test ./...)
run/bin/naproti gen --check && run/bin/naproti progress --check
run/bin/naproti progress --tests   # po každé dokončené položce plans/progress.yaml
(cd app && flutter run --profile)  # lokálně vždy --profile
```
Gate před pushem: všechny řádky výše kromě `flutter run`.

## Mapa
- `app/` – shell: domov (`src/home/`, `specs/meta.md`), `GameLauncher`, Galerie (ladicí seznam her, podržením rohu domova), měření 40 figurek, iOS `TableViewController` (gesta od hran).
- `packages/table_api/` – kontrakt v2 (`specs/README.md`): `Seat`, `TableRules`, `GameEvent`, `HintReason`, přehrávání vektorů.
- `packages/table_kit/` – stůl (`specs/table.md`): `TableLayout`, `SeatTransform`, `TableProjection` (houpačka),
  `SeesawController`, `SeatPointerRouter`, zástěry, pauza, výsledek, rozlosování, `TickLoop`,
  `TableShell` (společná kostra tahové hry: rozlosování, pauza, vzdání, nápovědy, průvodce, odveta), kukátko `PeekHand`/`PeekCup`,
  `GridBoardView` a `CheckerBoardPainter` (šachovnice n × n).
- `packages/figure_kit/` – figurky L0–L2, `FigurePainter` (`drawAtlas` na obrázek), `ClipBudget`, `SpriteSheet`,
  Režisér reakcí (`Director`, `StageCues`) z `content/reactions.yaml` (generuje `naproti gen`), bubliny.
- `packages/dice_kit/` – kostky d4–d20 a barevná: kresba L0, list z balíčku, animace hodu na danou stěnu.
- `packages/card_kit/` – kartičky: `TileGrid` (8 : 11), rub a rámeček z kódu, živý obrázek, otočení.
- `packages/guide_kit/` – průvodci: `TutorialRun` nad skutečnými pravidly (`content/games/<id>/tutorial.yaml`), `GuideSay`.
- `packages/sound_kit/` – zvuk přes `flutter_soloud`: efekty, hlas průvodce (`speak`), žvatlání; zástupné zvuky syntetizuje kód; `TableSetup.sound`.
- `packages/skin_kit/` – svět z balíčku (`specs/pack.md`): `Skin`, náhrady rolí a stupňů, rozpočet paměti, `PackStore` (stahování světů 2–10).
- `packages/meta_kit/` – meta v zařízení (`specs/meta.md`): profily, statistiky, album, odemčení; `MetaStore` (`meta.json`).
- `packages/tg_<id>/` – jedna hra: `rules.dart` (čistý), `table_rules.dart` (adaptér v2 u převzatých), `game.dart` (UI).
- `packages/rules_core/`, `packages/mg_physics/` – převzato z GTT beze změn (`VENDORED.md`).
- Všech 50 her: `plans/M0_KOSTRA.md` až `plans/M4_FYZIKA.md`; potvrzená rozhodnutí o pravidlech v sekcích „Rozhodnutí“.
- `packages/shared_gen/` – generuje `naproti gen`, needitovat.
- `tools/naproti/` – Go: `gen`, `validate`, `vectors check|record`, `vendor`, `progress`, `soak` (náhodné partie všech tahových her,
  `app/test/soak_test.dart`), `art qa|pack` (svět i `--voice`, prahy `content/qa.yaml`).
- `content/` (katalog her, tuning, reakce), `i18n/`, `design/tokens.json`, `schema/`, `specs/`, `vectors/`.

## Invarianty
- Herní čísla jen v `content/tuning.yaml`, texty jen v `i18n/`, barvy jen v `design/tokens.json`;
  kód je čte přes `shared_gen` (`Tuning`, `tr`, `Tokens`). Natvrdo nic (R16). Typ v `Tuning` určuje literál: `25` int, `25.0` double.
- Kód bez specifikace v `specs/` se nepíše; změna chování = vyšší `version` + nové vektory (R6).
- Pravidla jen celá čísla, PRNG ze `specs/prng.md`, AI rozpočet v iteracích; `rules.dart` neimportuje Flutter (test hlídá).
- Pravidla počítají v souřadnicích sedadla A. O 180° otáčí jen `SeatTransform`, náklon jen `TableProjection`.
- Dotyk přes `SeatPointerRouter` (surové `Listener` události), ne `GestureDetector` na stole.
- Převzaté z GTT se mění jen přes `naproti vendor`; `specs/games/*.gtt.md` a `vectors/gtt/` needitovat. GTT se odsud nemění.
- Žádné LLM za běhu, žádná síť při hře, žádné reklamy ani sledování (R9, R10). Nic o peníze (R11).
  Výjimka: anonymní statistiky `ol1n_telemetry` (Ol1n 27. 12. 2026), mimo hru, vypínač v obchodě (`docs/telemetry.md`).
  Výjimka: síť jen pro nákup a nárok Ol1n Pass (RevenueCat + Pass API), za bránou v obchodě (`Prompts/02-PASS_PLAN.md`).
- Obecné názvy her; chráněná jména her a studií nikde v produktu (R13).
- Nástroje v Go, žádný bash (R14).

## Odchylky
- Art repo se jmenuje `Naproti-content` (plán píše `NaprotiArt`); obě repa jsou public (plán 16, otázka 6: rozhodl Ol1n).
  Každý push je publikace: žádné LAN adresy, domovské cesty, názvy svazků, e-maily, klíče (`public-repo.md`).
- Odchylka od lang.md / flutter.md (l10n přes ARB): texty jdou z `i18n/*.json` přes generovanou tabulku `tr()`
  v `shared_gen`, ne přes ARB a `gen-l10n`. Důvod: čtou je i čisté balíčky a sady mimo `BuildContext` (stejně jako GTT).
- Appka používá `WidgetsApp` bez Material; ikony kreslí kód (`Glyph`), hra jde ovládat bez čtení.

## Kam dál
`specs/README.md` (kontrakt v2), `specs/table.md` (stůl), `specs/pack.md`, `specs/art-delivery.md`,
`docs/art-requests.md` (objednávka pro @L40S), `docs/overeni.md` (OVĚŘ z plánu), `plans/M0_KOSTRA.md`, `VENDORED.md`.
