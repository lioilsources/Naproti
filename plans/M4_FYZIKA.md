# M4 Fyzikální a postřeh

Rozpis milníku M4 z NAPROTI_PLAN kap. 15 do položek `plans/progress.yaml`: hry č. 32–50 z 5.2 bez hotové (`hokej`),
realtime pro dva, otáčení hřiště. Fyzika `mg_physics` z GTT (celá čísla, pevný krok, 5.3 flick/sport).

Navazuje na M3 (`m3-karty`, PR #10). Ol1n 2026-12-04: „pokračuj v plánu bez zastavení“.

## Rozsah

Každá hra jako v M2/M3: `specs/games/<id>.md`, `vectors/<id>.json`, `packages/tg_<id>`, widget testy naproti i solo,
dlaždice v Galerii; tahové a TF hry i v soaku.

| id | Položka | Tahy | Zdroj |
|---|---|---|---|
| M4-S1 | převzetí z GTT: `kulicky`, `cara`, `kulecnik`, `bowling`, `minigolf`, `sipky`, `krtek`, `posuvne`, `had` (GTT `967a592`) | | `naproti vendor` |
| M4-S2 | `kulicky` Kuličky (důlek uprostřed, cvrnk od své hrany) | TF | ♻ |
| M4-S3 | `cara` Čára (hod od své hrany) | TF | ♻ |
| M4-S4 | `kulecnik` Kulečník (stůl shora, míří se tahem; junior méně koulí) | TF | ♻ |
| M4-S5 | `bowling` Kuželky (dráha se otáčí k hráči na tahu; 5 kol) | TF | ♻ |
| M4-S6 | `minigolf` Minigolf (6 jamek, střídavě) | TF | ♻ |
| M4-S7 | `sipky` Šipky (101, terč se otáčí, součet počítá průvodce) | TF | ♻ |
| M4-S8 | `krtek` Krtek (každý svou polovinu děr, stejný seed) | S | ♻ |
| M4-S9 | `posuvne` Posuvné puzzle (závod, každý svou kopii 3×3) | S | ♻ |
| M4-S10 | `had` Hadi (dva hadi, směr tahem ve vlastní zástěře, relativně k hráči) | R | ♻ |
| M4-S11 | `soupana` Šoupaná (terč uprostřed, 4 kameny, vyrážení, 3 kola) | TF | nová |
| M4-S12 | `knofliky` Cvrnkací fotbal (3 knoflíky a míč, do 3 gólů) | TF | nová |
| M4-S13 | `pinkani` Pinkání (pálky u hran, míček zrychluje, do 7) | R | nová |
| M4-S14 | `petanque` Pétanque (prasátko, 3 koule od vlastní hrany) | TF | nová |
| M4-S15 | `blechy` Blechy (cvrnk žetonů do misky, 6 žetonů) | TF | nová |
| M4-S16 | `plechovky` Plechovky (pyramida 6 plechovek, 3 míčky, hřiště se otáčí) | TF | nová |
| M4-S17 | `kdodriv` Kdo dřív (7 kol výzev, předčasný ťuk = bod soupeři) | S | nová |
| M4-S18 | `pretahovana` Přetahovaná (ťukáním táhneš lano) | S | nová |
| M4-S19 | `rybky` Rybičky (rybník uprostřed, 60 s, větší ryba víc bodů) | S | nová |

## Akceptace

| id | Kritérium | Důkaz |
|---|---|---|
| M4-A1 | 18 her č. 32–50 se hraje naproti, solo i loutky | Galerie, widget testy |
| M4-A2 | fyzika deterministická (celá čísla, pevný krok), stůl se naklání až po zastavení těles | vektory, testy |
| M4-A3 | vektory všech her projdou, soak bez chyb | gate, `naproti soak` |

## Pořadí

1. Převzetí (S1) a devět převzatých her (S2–S10).
2. Devět nových her (S11–S19) nad `mg_physics` a vzory převzatých.
