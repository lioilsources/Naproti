# M7 Meta a obchod

Rozpis milníku M7 z NAPROTI_PLAN kap. 15 („profily, album, turnaj, nákup, rodičovská brána“) do položek
`plans/progress.yaml`. Obsah podle kap. 13, mantinely R9–R11 (kap. 2), otázky 5 a 7 z kap. 16.

Dosud má appka jen Galerii (ladicí seznam). M7 přidává domov pro děti, ze kterého se hraje, a kolem něj profily,
album, turnaj a obchod. Galerie zůstává v ladicím buildu.

## Mantinely

- **R9, R10:** nic nejde ven. Profily, statistiky, album i stav nákupu žijí jen v zařízení (`<app support>/meta/`).
  Žádné účty, žádná analytika. Síť jen pro balíčky světů a hlasů a pro systémový nákup (StoreKit, Play Billing).
- **R11:** album nemá měnu a nic v něm nejde koupit ani vyměnit. Body v turnaji platí jen do vyhlášení.
- **Bez čtení:** profil nemá jméno, jen avatar (zvíře z průvodců a figurek Farmy) a barvu; ovládání glyfy (`Glyph`).
- **Rodičovská brána** stojí před nákupem, obnovením nákupu, odkazy ven a nastavením, které maže data.
- **Default z otázky 5 (kap. 16), dokud Ol1n nerozhodne:** zdarma 10 her a 2 světy (Farma a jeden stažitelný),
  jeden jednorázový nákup odemkne všechno. Které hry a svět, určuje příznak `free` u her a světů
  v `content/games/catalog.yaml`. Cena podle pravidla IAP appek Ol1n: nekonzumovatelný produkt
  `com.ol1n.naproti.pack.all` za $4,99 (celá appka); v kódu žádná cena není.
- **Ol1n Pass (PASS_PLAN):** **OVĚŘ**, jestli a jak se napojit. Do té doby jen vlastní nákup v appce.

## Rozsah

| id | Položka | Důkaz |
|---|---|---|
| M7-S1 | spec `specs/meta.md`: domov, profily, album, turnaj, odemčení, brána, formát `meta/` (verze, migrace) | spec; testy `meta_kit` drží jeho tvar |
| M7-S2 | úložiště `meta_kit`: profily, statistiky, album, stav odemčení v JSON, atomický zápis, poškozený soubor = výchozí stav | testy `meta_kit` |
| M7-S3 | domov: výběr hry (kategorie, obrázek hry), světa a hráčů; hra se spouští stejně jako z Galerie | widget test domova |
| M7-S4 | profily: až 6 místních hráčů, avatar a barva bez psaní, výběr dvou hráčů ke stolu, statistiky her | testy `meta_kit`, widget test |
| M7-S5 | album nálepek: nálepka za dohranou hru v každém světě (50 × 10), medaile od průvodce za tutoriál | test: konec hry a tutoriálu zapíše nálepku; widget test alba |
| M7-S6 | turnaj: 3 nebo 5 náhodných her z vybraných kategorií, body za výhry, společné vyhlášení | test losování (PRNG ze `specs/prng.md`) a bodování; widget test vyhlášení |
| M7-S7 | rodičovská brána: úkol pro dospělého bez čtení dítětem (**OVĚŘ** druh podle pravidel storů), čísla v `tuning.yaml` | widget test: bez splnění se nákup ani odkaz neotevře |
| M7-S8 | odemčení: `free` v katalogu her a světů, zámek u ostatních, cesta k nákupu přes bránu | test: zamčená hra nejde spustit, odemčená ano |
| M7-S9 | nákup: jeden nekonzumovatelný produkt (`in_app_purchase`), obnovení, offline drží poslední stav | testy s falešným obchodem; zkouška v sandboxu obou obchodů |
| M7-S10 | soukromí: **OVĚŘ** pravidla App Storu a Google Play pro appky s dětskou cílovkou; privacy manifest, Data safety „nic se nesbírá“, věk a kategorie podle otázky 7 | zápis v `docs/overeni.md`, manifest v repu |

## Akceptace

| id | Kritérium | Důkaz |
|---|---|---|
| M7-A1 | dítě bez čtení založí profil, vybere hru, svět a soupeře a hraje | widget test domova; zkouška na zařízení |
| M7-A2 | album se plní za dohrané hry a tutoriály, přežije restart; nic se v něm nedá koupit | testy S2, S5 |
| M7-A3 | turnaj 3 i 5 her doběhne do vyhlášení v režimu naproti i solo | widget test turnaje |
| M7-A4 | zdarma hraje 10 her a 2 světy; nákup a obnovení odemknou vše, i po přeinstalaci | testy S8, S9; sandbox na iPhonu a Androidu |
| M7-A5 | nákup, obnovení a odkazy ven jsou jen za bránou; appka nic neodesílá | testy S7; kontrola síťových volání (R9, R10) |
| M7-A6 | brána: Ol1n rozhodne otázku 5 (které hry a světy zdarma) a schválí domov | čeká na Ol1na |

## Pořadí

1. Spec (S1) a úložiště (S2) jako první; na nich stojí všechno ostatní.
2. Domov a profily (S3, S4), pak album (S5) a turnaj (S6): jde je zkoušet i bez obchodu.
3. Brána (S7), odemčení (S8), nákup (S9). Ověření pravidel storů (S10) dřív, než se nastaví nákup v obchodech.
