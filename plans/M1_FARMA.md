# M1 Svislý řez: Farma

Rozpis milníku M1 z NAPROTI_PLAN kap. 15 do položek `plans/progress.yaml`.

Grafiku pro Farmu vyrábí @L40S souběžně (`docs/art-requests.md`). Ol1n 2026-12-01: kterýkoli navržený styl je
v pořádku, @L40S vybírá sám. Kód nečeká: každá položka funguje se zástupnou grafikou (L0) a skutečnou grafiku
převezme, jakmile přijde balíček.

## Rozsah

| id | Položka | Důkaz |
|---|---|---|
| M1-S1 | `naproti art qa` a `naproti art pack`: dodávka podle `specs/art-delivery.md` → balíček podle `specs/pack.md` | `go test ./internal/art` na vzorové dodávce; `content/qa.yaml` |
| M1-S2 | `skin_kit`: svět, sloty, `ArtIndex`, náhrada rolí a stupňů, načtení balíčku ze souboru | `flutter test` v `skin_kit` |
| M1-S3 | `figure_kit` L1 a L2 (atlas a klipy z balíčku) a Režisér reakcí z `content/reactions.yaml` | `flutter test` v `figure_kit` |
| M1-S4 | `card_kit` (balíček, hromádka, líc z kódu, živý obrázek na kartičce) a hra `pexeso` | `specs/games/pexeso.md`, `vectors/pexeso.json`, testy `tg_pexeso` |
| M1-S5 | `dice_kit` (d4–d20, barevná, tácek, hod) a hra `kostky` převzatá z GTT s adaptérem v2 | vektory GTT přes adaptér, `vectors/kostky.json`, testy `tg_kostky` |
| M1-S6 | hra `ovecky` (Ovečky a vlk), nová | `specs/games/ovecky.md`, `vectors/ovecky.json`, testy `tg_ovecky` |
| M1-S7 | hra `hokej` převzatá z GTT, druhá pálka pro člověka (realtime) | vektory GTT přes adaptér, `vectors/hokej.json`, testy `tg_hokej` |
| M1-S8 | `guide_kit`: tutoriál (`content/games/<id>/tutorial.yaml`), nápověda, komentář; tutoriál Oveček | test: každý `expect` jde splnit legální akcí |
| M1-S9 | zvuk přes `flutter_soloud` (položení, braní, hod, výhra, houpačka), zástupné zvuky z kódu | zkouška na zařízení; `docs/overeni.md` |
| M1-S10 | hlas průvodce (8.5) a žvatlání figurek (7.4): dodávka a balíček hlasu, `babble/` v pack-guides, zvuky světa z balíčku; zástupné žvatlání z kódu | `specs/pack.md` v3, `specs/art-delivery.md` v3; testy `naproti art` a `sound_kit`, `guide_kit` |

## Akceptace

| id | Kritérium | Důkaz |
|---|---|---|
| M1-A1 | pět her ve světě Farma (`dama`, `ovecky`, `pexeso`, `kostky`, `hokej`) se hraje naproti, solo i loutky | Galerie, widget testy her |
| M1-A2 | Farma z balíčku: figurky L2, živé kartičky v pexesu, mluvící Sova | první balíček Farmy od @L40S přes `art qa` a `art pack` |
| M1-A3 | změřeno: čas na klip na L40S, velikost balíčku, fps a paměť (pexeso 6×6 s živými obrázky) | `docs/overeni.md`, `plans/progress.yaml` → `counters` |
| M1-A4 | brána: Ol1n řekne, jestli figurky a karty vypadají, jak mají | rozhodnutí Ol1na |

## Pořadí

1. `art qa` a `art pack` (S1) a `skin_kit` (S2): pipeline od dodávky po appku je hotová dřív, než dorazí první dávka.
2. `pexeso` s `card_kit` (S4): první hra na živých obrázcích.
3. `kostky` s `dice_kit` (S5), `ovecky` (S6), `hokej` (S7).
4. Režisér (S3), `guide_kit` (S8) a zvuk (S9) napříč pěti hrami.

## Mimo M1 (posunuto)

- Hlas průvodců: v M1 jen bublina a žvatlání, nahrávky přijdou v M5.
- Stahování balíčků ze sítě: M6. V M1 se balíček Farmy čte z assetů appky (Farma je v základu, plán 9.1).
- `naproti soak`: M2.
