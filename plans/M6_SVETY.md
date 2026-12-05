# M6 Světy 2–10

Rozpis milníku M6 z NAPROTI_PLAN kap. 15 („Světy 2–10: integrace balíčků, stahování, test 500 kombinací“) do položek
`plans/progress.yaml`. Světy a týmy podle kap. 9.1, sloty a náhrady rolí podle 9.2, formát balíčku `specs/pack.md`.

Farma je v základu appky (`app/assets/packs/farma`); ostatních devět světů appka stahuje. Grafiku dodává @L40S
po celých světech v pořadí z 9.1 (kap. 11.8), takže integrace jde svět po světu, jak dodávky přicházejí.
Do té doby hraje každá hra ve světě bez balíčku zástupnou grafikou L0 (9.2: „každá hra jde spustit v každém
světě od chvíle, kdy svět existuje“).

## Rozsah

| id | Položka | Důkaz |
|---|---|---|
| M6-S1 | stahování balíčků: spec (`specs/pack.md`, `packs.lock`), `skin_kit` (stažení, kontrola sha256, rozbalení, `FilePackSource`), výběr světa s průběhem a smazáním | testy `skin_kit`; Galerie (dělá samostatný agent) |
| M6-S2 | `dzungle`: Džungle z balíčku (`naproti art qa`, `art pack`, řádek v `packs.lock`) | balíček projde `art qa`; matice světů s reálným balíčkem |
| M6-S3 | `ocean`: Oceán z balíčku | totéž |
| M6-S4 | `vesmir`: Vesmír z balíčku | totéž |
| M6-S5 | `dino`: Dinosauři z balíčku | totéž |
| M6-S6 | `hrad`: Hrad z balíčku | totéž |
| M6-S7 | `cukrarna`: Cukrárna z balíčku | totéž |
| M6-S8 | `led`: Led a sníh z balíčku | totéž |
| M6-S9 | `zahrada`: Zahrada z balíčku | totéž |
| M6-S10 | `hrackarna`: Hračkárna z balíčku | totéž |
| M6-S11 | test 500 kombinací: každá hra z `playableGames` × každý svět z `WorldId` (Farma reálný balíček, ostatní syntetický z `skin_kit/testing.dart`) a navíc bez balíčku | `app/test/worlds_matrix_test.dart` |
| M6-S12 | kontrola rozpočtu: velikost balíčku (do 45 MB, cíl 23 MB 1x, 40 MB 2x) v `naproti art pack`, paměť dekódovaných listů (`tuning.yaml` → `skin.cache_mb`) při přepínání světů | `go test` v `tools/naproti`; test `skin_kit` |

Integrace světa (S2–S10) = balíček stažený přes S1, `naproti art qa` bez chyb, řádek v `packs.lock`, matice S11
přepnutá z umělého balíčku na skutečný. Kód her se kvůli světu nemění; chybí-li role nebo soubor, platí náhrady 9.2.

## Akceptace

| id | Kritérium | Důkaz |
|---|---|---|
| M6-A1 | všech 10 světů jde stáhnout, přepnout a smazat; bez sítě hraje stažený svět dál | testy S1, zkouška na zařízení |
| M6-A2 | 500 kombinací (50 her × 10 světů) i varianta bez balíčku proběhnou bez výjimky | `app/test/worlds_matrix_test.dart` v gate |
| M6-A3 | každý balíček v rozpočtu 11.5 (do 45 MB) a základ appky do 150 MB | `packs.lock` (`bytes`), velikost buildu |
| M6-A4 | paměť: přepnutí světa uvolní listy předchozího; nejhorší případ (pexeso 6×6 s živými obrázky) drží 60 fps na referenčním telefonu | test `skin_kit`, měření v profile buildu |
| M6-A5 | brána: Ol1n schválí vzhled každého světa | čeká na Ol1na |

## Pořadí

1. Stahování (S1) a matice světů na umělých balíčcích (S11) hned, nezávisle na grafice.
2. Kontrola rozpočtu (S12) v `naproti art pack` dřív, než přijde první dodávka světa 2.
3. Světy S2–S10 v pořadí z 9.1, jak je @L40S dodá; vždy celý svět najednou.
