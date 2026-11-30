# M0 Kostra

Rozpis milníku M0 z NAPROTI_PLAN kap. 15 do položek `plans/progress.yaml`.

## Rozsah

| id | Položka | Důkaz |
|---|---|---|
| M0-S1 | repozitář se strukturou kap. 12, `CLAUDE.md`, README | strom repa, `CLAUDE.md` do 80 řádků |
| M0-S2 | `tools/naproti` ořezaný z `tools/metro` (gen, validate, vectors, progress) | `go test ./...`, `naproti gen --check`, `naproti validate` |
| M0-S3 | `naproti vendor`; převzetí `rules_core`, `mg_physics`, `dama`; `VENDORED.md` | `go test ./internal/vendor`; `VENDORED.md`; testy `mg_physics` |
| M0-S4 | kontrakt v2 (`specs/README.md`, `table_api`) a adaptér Dámy | `flutter test` v `table_api` a `tg_dama` |
| M0-S5 | `table_kit`: rozložení, `SeatTransform`, zástěry, víc prstů, pauza, výsledek, rozlosování | `flutter test` v `table_kit` |
| M0-S6 | houpačka (`TableProjection`, `SeesawController`) s přepínačem obou variant figurek | testy projekce; Galerie: „Figurky k majiteli / k hráči na tahu" |
| M0-S7 | potlačení gest od hran, zámek na výšku, obrazovka nezhasíná | `TableDevice`, `TableViewController`; zkouška na zařízení |
| M0-S8 | Galerie; Dáma se zástupnou grafikou v režimech `naproti`, `solo`, `loutky` | widget testy `tg_dama/test/game_test.dart` |
| M0-S9 | `specs/pack.md`, `specs/art-delivery.md`, objednávka pro @L40S se style checkem Farmy | soubory; PR do `Naproti-content` |

## Akceptace

| id | Kritérium | Důkaz |
|---|---|---|
| M0-A1 | dva lidé dohrají partii dámy naproti sobě na telefonu i tabletu | Ol1n, profile build |
| M0-A2 | vektory GTT `dama` projdou přes adaptér | `tg_dama/test/vectors_test.dart` |
| M0-A3 | test souměrnosti projde | `table_kit/test/symmetry_test.dart`, testy houpačky |
| M0-A4 | měření R2 (40 figurek, 60 fps) má výsledek i s nakloněnou deskou | Galerie → Měření 40 figurek na referenčním telefonu |
| M0-A5 | Ol1n vybral variantu houpačky (otázka 13) | rozhodnutí Ol1na |

## Mimo M0 (posunuto)

- Junior Dáma 6×6: pravidla GTT mají pevnou desku 8×8; přijde jako `dama` verze 3 v M2.
- `soak`, `art qa`, `art pack`: M1 (`art`) a M2 (`soak`, až bude víc tahových her).
- Režisér reakcí, žvatlání, `card_kit`, `dice_kit`, `guide_kit`, `skin_kit`: M1. V M0 jen poskok tahu, zavrávorání
  po přehoupnutí a zmizení sebraného kusu z kódu.
