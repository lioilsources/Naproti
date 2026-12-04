# M3 Karty a kostky

Rozpis milníku M3 z NAPROTI_PLAN kap. 15 do položek `plans/progress.yaml`: hry č. 16–31 z 5.2 bez hotových
(`pexeso`, `kostky`), kukátko `PeekHand` a `PeekCup` (4.4), kostky d4–d20 (kap. 10). Zástupná grafika, sloty Farmy.

Navazuje na větev M2 (`m2-deskovky`, PR #9). Ol1n 2026-12-04: „pokračuj v plánu bez zastavení“.

## Rozsah

Každá hra jako v M2: `specs/games/<id>.md`, `vectors/<id>.json`, `packages/tg_<id>`, widget testy naproti i solo,
dlaždice v Galerii, zápis do soaku (`app/test/soak_test.dart`, jen tahové hry).

| id | Položka | Zdroj |
|---|---|---|
| M3-S1 | převzetí z GTT: `prsi`, `prase`, `desetitisic` (GTT `967a592`) | `naproti vendor` |
| M3-S2 | `PeekHand` a `PeekCup` v `table_kit` (4.4): rub v zástěře, přidržení ukáže malé u hrany, puštění skryje; `specs/table.md` | nová |
| M3-S3 | `postreh` Postřeh (S, projektivní rovina řádu 5, junior 3) | nová |
| M3-S4 | `prebijena` Přebíjená (S, válka, strop 5 min) | nová |
| M3-S5 | `prsi` Prší (kukátko) | ♻ |
| M3-S6 | `petr` Černý Petr (kukátko, výběr naslepo) | nová |
| M3-S7 | `kvarteto` Kvarteto (kukátko, žádost ťuknutím na obrázek) | nová |
| M3-S8 | `rychlik` Rychlík (S, otevřené ruce) | nová |
| M3-S9 | `placacka` Plácačka (S) | nová |
| M3-S10 | `domino` Domino (kukátko, junior otevřené) | nová |
| M3-S11 | `machacek` Macháček (kukátko pod kelímek, `PeekCup`) | nová |
| M3-S12 | `prase` Prase | ♻ |
| M3-S13 | `desetitisic` Desetitisíc | ♻ |
| M3-S14 | `trefa` Trefa (všechny kostky d4–d20) | nová, vlastní |
| M3-S15 | `sneci` Závod šneků (barevná kostka) | nová |
| M3-S16 | `krabicka` Zavři krabičku (2×d6, varianta d12) | nová |

## Akceptace

| id | Kritérium | Důkaz |
|---|---|---|
| M3-A1 | 16 her č. 16–31 se hraje naproti, solo i loutky | Galerie, widget testy |
| M3-A2 | skrytá informace jen přes `view(state, seat)`; kukátko nic neukáže soupeři | testy `view` u her s kukátkem, widget test `PeekHand` |
| M3-A3 | vektory všech her projdou, soak bez chyb | gate, `naproti soak` |

## Pořadí

1. Převzetí (S1) a `PeekHand`/`PeekCup` (S2) souběžně s hrami bez kukátka (S3, S4, S8, S9, S12–S16).
2. Hry s kukátkem (S5–S7, S10, S11) nad hotovým `PeekHand`/`PeekCup`.
