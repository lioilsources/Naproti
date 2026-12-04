# M5 Průvodci

Rozpis milníku M5 z NAPROTI_PLAN kap. 15 a kap. 8 do položek `plans/progress.yaml`: tutoriály pro všech 50 her,
všech 5 průvodců, komentáře, hlas cs a en, handicapy. Ol1n 2026-12-04: „pokračuj tutoriály a průvodci“.

Tutoriál a komentář Oveček (M1) a tutoriál Zajíce (M2) už jsou; vzor pro ostatní hry.

## Rozsah

| id | Položka | Důkaz |
|---|---|---|
| M5-S1 | 5 průvodců (Sova, Lišák, Zajíc, Bobr, Veverka) podle kategorie (5.1), portrét v zástěře L0 z kódu, hlas a žvatlání podle průvodce | `guide_kit` testy; Galerie |
| M5-S2 | komentáře (8.3): zásoba kategorie (~40 vět) + vět hry, nejvýš jedna za 20 s, nikdy přes tutoriál, vypínač | `guide_kit` testy, `content/` |
| M5-S3 | „Fér hra“ (8.4): handicap 0–3 pro každé sedadlo, `tuning.yaml` → `handicap.<engine>`, nastavení v Galerii, `TableSetup.handicap` | `table_kit` testy |
| M5-S4 | deskovky: tutoriál, handicap a věty hry u 13 her (bez `ovecky`, `zajic`) | `checkTutorial` test u každé hry |
| M5-S5 | karty a kostky: totéž u 16 her M3 + `pexeso`, `kostky` | totéž |
| M5-S6 | fyzikální a postřeh: totéž u 18 her M4 + `hokej` | totéž |
| M5-S7 | karty pravidel pro rodiče (nejvýš 3 na hru, 8.1) | i18n, Galerie |
| M5-S8 | hlas cs a en: seznam vět (`naproti art qa --voice` zná všechny klíče), objednávka pro @L40S | `docs/art-requests.md`, `GuideKeys` |

## Akceptace

| id | Kritérium | Důkaz |
|---|---|---|
| M5-A1 | každá z 50 her má tutoriál 3–6 kroků nad skutečnými pravidly; každý `demo` legální, každý `expect` splnitelný | `checkTutorial` v testech všech her |
| M5-A2 | handicap funguje u všech enginů podle tabulky 8.4 | testy her |
| M5-A3 | průvodce mluví (nahrávka nebo bublina se žvatláním) v cs i en | testy `guide_kit`, zkouška na zařízení |

## Pořadí

1. Základ (S1–S3) jedním agentem: API, se kterým pak pracují hry.
2. Hry ve vlnách (S4–S6), po několika hrách na agenta: tutoriál, handicap, věty.
3. Karty pravidel (S7) a objednávka hlasu (S8).
