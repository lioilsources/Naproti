# OVĚŘ z plánu: co je zjištěné

Body označené v `Prompts/00-NAPROTI_PLAN.md` jako **OVĚŘ**. Stav k 2026-12-01 (M1).

| Kde | Co | Zjištění | Stav |
|---|---|---|---|
| 0 | GTT @ `95f260d` | commit existuje v `origin` (v lokálním checkoutu až po `git fetch`); vendor čte přes `git show`, pracovní strom GTT nemění | hotovo |
| 5.2 #3 | co umí `mg_piskvorky` | spec v2, deska 15×15, ale `size` je v configu (`minigames.piskvorky.size`); na telefonu 360 dp dá pole 40 dp deska 9×9 | zjištěno, rozhodne se v M2 |
| 5.2 #7 | rozsah `mg_sachy` | jsou to **Gardnerovy minišachy 5×5** (bez rošády, dvojkroku a mimochodem), ne plné šachy. Plán chce plné šachy a junior „malé šachy 5×6". Návrh: GTT pravidla jako junior (5×5 místo 5×6), plné šachy jako nová pravidla | čeká na Ol1na (M2) |
| 5.2 #7 | lekce PrincessChess | lokálně `Chess4Princesses` (repo existuje); obsah lekcí se projde v M5 | todo (M5) |
| 5.2 #22 | nápady z Fuse | Fuse jako repo neexistuje; jeho plán zmiňuje `MutantCards` (sdílený `cardkit`, síťová hra). Pro Rychlík (č. 22) jen inspirace, pravidla jsou v plánu | nepotřeba (Ol1n 2026-12-01) |
| 9.2 | FRAKCE_PLAN | podle Ol1na jsou frakce v projektu Archion/Chess; role figurek (`pawn` … `king`) už plán 9.2 určuje sám | nepotřeba (Ol1n 2026-12-01) |
| 13 | PASS_PLAN (Ol1n Pass) | repo `Pass` existuje; projde se v M7 | todo (M7) |
| 2, R2 | 40 figurek při 60 fps | měření je v appce: Galerie → „Měření 40 figurek" (drawAtlas, houpačka stále kmitá, fps z `FrameTiming`); chybí běh na referenčním telefonu v `--profile` | čeká na Ol1na |
| 4.8 | perspektivní vrstva stolu drží 60 fps | totéž měření (deska kreslená přes `Canvas.transform` s perspektivní maticí) | čeká na Ol1na |
| 4.6 | Android `immersiveSticky` | nastaveno (`TableDevice.enter`), zámek na výšku v manifestu | čeká na zkoušku na zařízení |
| 4.6 | iOS gesta od hran | `TableViewController` v `AppDelegate.swift`: `preferredScreenEdgesDeferringSystemGestures = .all`, skrytý home indikátor a status bar; storyboard ho používá | čeká na zkoušku na zařízení |
| 11.8 | workflow, WAI první/poslední snímek, Blender, TTS, kapacita L40S | otázky jsou v objednávce (`docs/art-requests.md`, PR do `Naproti-content`) | čeká na @L40S |
| 11.6 | dekódování WebP ve Flutteru | změří se v M1 na prvním balíčku | todo (M1) |
| 12 | `flutter_soloud` | zapojeno (`sound_kit`, 5.4.3): zástupné zvuky z kódu, iOS build projde; latenci a hlasitost ověřit na zařízení | čeká na Ol1na |
| 5.4 | varianty nových her ve dvou zdrojích | u každé nové hry ve specifikaci | průběžně |
| 5.5 | známky (Pexeso, Člověče…) | před vydáním | todo (L) |
| 13 | pravidla storů pro dětskou cílovku | 2026-12-09: Apple (Kids Category, 1.3) chce za rodičovskou bránou odkazy ven a nákupy, jako příklad brány uvádí matematický úkol (developer.apple.com/app-store/parental-gates/); bránu má Naproti před nákupem, odkazy i mazáním profilu. Google Play Families: neutrální dotaz na věk a certifikovaná reklamní SDK jen u appek s reklamou (Naproti nemá reklamu). Odpovědi do obou obchodů (kategorie, věk, Data safety, App Privacy) a stránky privacy/support: `docs/release.md`, M7-S10. Zbývá je vyplnit v konzolích | hotovo, vyplnit (Ol1n) |
