# Release Naproti — ruční kroky

Pipeline je z repa Distribution (`release-ios.yml`, `release-android.yml`, `ci.yml`); release spouští
tag `v*` (skill `release-flutter`). iOS jde do TestFlightu, Android do GitHub Release a do Firebase
App Distribution (krok se přeskočí, dokud není `FIREBASE_ANDROID_APP_ID`).

Bundle id `com.ol1n.naproti`. Složka v Distribution: `Naproti`.

Skript neudělá tyto kroky v účtech:

1. **Apple Developer**: App ID `com.ol1n.naproti` (bez App Group a extension), distribuční profil
   App Store pro `com.ol1n.naproti` → `Distribution/Apple/Naproti/*.mobileprovision`.
2. **App Store Connect**: nová aplikace Naproti, bundle `com.ol1n.naproti`, SKU `ol1nnaproti`;
   v TestFlightu interní skupina „Alfa“ s přístupem ke všem buildům.
3. **Google Play** (firemní účet, rovnou produkce): aplikace `com.ol1n.naproti`.
4. **Firebase App Distribution** (volitelně): Android aplikace `com.ol1n.naproti`,
   `google-services.json` → `Distribution/Android/Naproti/`.
5. **Secrets**: `Distribution/scripts/setup-gh-secrets.sh --repo lioilsources/Naproti --app Naproti`
   (vygeneruje i upload keystore do `Distribution/Android/Naproti/`).

## Podpisový tým iOS

Team ID se do veřejného repa necommituje. Lokálně ho drží gitignorovaný
`app/ios/Flutter/Team.xcconfig` (`DEVELOPMENT_TEAM = …`), který `Debug.xcconfig` a `Release.xcconfig`
načítají přes `#include?`. CI ho dostává ze secretu `IOS_TEAM_ID`.

## Soukromí, cílovka a nákupy v obchodech

Stránky jsou v `docs/` (GitHub Pages z `main` `/docs`):
privacy `https://lioilsources.github.io/Naproti/privacy.html`, support `…/support.html`, úvod `…/index.html`.

Naproti **není dětská appka** (Ol1n 17. 12. 2026): žádná Kids Category, žádný program Families, aby vydání
nečekalo na dětské schvalování. Rodičovská brána před nákupem není.

**Google zamítl 0.11.1 23. 12. 2026** (Target Audience: nepřesné cílové publikum). Vyplněno bylo 13+, ale popis na Play
psal „pro děti i dospělé“ a stránky „pro děti od 5 do 10 let“. Ol1n 2. 1. 2027: zůstává 13+. V listingu, na stránkách
ani na snímcích proto nesmí být nic, co míří na děti: žádný věk dětí, „kdo ještě nečte“, plyšová zvířátka.
Texty pro Play jsou ve `store/listing/play-{cs,en}.json`, snímky ve `store/screenshots/play/`.

**App Store Connect**
- Kategorie: Games → Board, vedlejší Casual (Ol1n 20. 12. 2026, ne Family). Kids Category **ne**.
- Věkové hodnocení: všechno „None“ → 4+. Neomezený web ne, uživatelský obsah ne, nákupy v appce ano.
- App Privacy: do vydání s anonymními statistikami (`docs/telemetry.md`) **Data Not Collected**. **Ve stejném vydání**,
  které je poprvé pošle (první tag po PR s `ol1n_telemetry`), se štítek mění na: **Usage Data** (Product Interaction)
  **+ Diagnostics** (Other Diagnostic Data), účel Analytics, **nepropojené s identitou**, **nepoužité ke sledování**
  (`stores/formulare.md`). Žádné sledování (ATT se neptá).
- App Privacy s **Ol1n Pass** (`Prompts/02-PASS_PLAN.md`), ve stejném vydání, které Pass poprvé má (build s
  `RC_IOS_KEY`): navíc **Purchases → Purchase History** a **Identifiers → User ID**, účel App Functionality,
  **propojené** (anonymní Pass `app_user_id` sdílený appkami Ol1n), nepoužité ke sledování. Contact Info ne.
  Play Data safety totéž (Purchase history, User IDs), šifrováno při přenosu, smazání na žádost přes
  `business@olin.now`. Produkt `com.ol1n.pass.lifetime.naproti` jde do review se stejnou verzí; `pass_since`
  v katalogu Passu nastaví Pass session na její číslo.
- Dostupnost: 174 zemí, **bez pevninské Číny** (Ol1n 20. 12. 2026). S Čínou Apple verzi odmítl (409): chtěl prohlášení
  Security Assessment a AI Generated or Synthetic Content. Po vyřazení Číny prošla bez nich.
- První nákupy se k verzi připojí přes API: `reviewSubmissionItems` s relací `inAppPurchaseVersion`.
- Privacy manifest: Flutter a pluginy (`in_app_purchase_storekit`, `path_provider`, …) mají své vlastní; kód appky
  nepoužívá API s povinným důvodem, vlastní `PrivacyInfo.xcprivacy` proto není potřeba.

**Play Console**
- Cílová skupina: **13–15, 16–17, 18+**; mimo program Families. Reklama: **ne**.
- Přístup pro kontrolory: „Ne“ (bez přihlášení; `stores/formulare.md`).
- Data safety: do vydání s anonymními statistikami nesbírá ani nesdílí žádná data. **Ve stejném vydání**, které je
  poprvé pošle, se mění na: sbírá **App activity** (App interactions) **+ App info and performance** (Diagnostics),
  účel Analytics, nesdílí se, nepropojené s identitou, šifrování přenosu ano (HTTPS), smazání na žádost **ne**
  (anonymní, nejde přiřadit k uživateli; vypínač v appce smaže čekající záznamy). Sběr je volitelný (vypínač
  v obchodě), ale ve výchozím stavu zapnutý: odpověď „sběr je povinný“ ne, „uživatel může odmítnout“ ano.
- Release buildy dostávají `TELEMETRY_KEY` a `TELEMETRY_HOST` z GitHub secrets; bez nich je build tichý a štítek
  se zatím nemění. Konzole obchodů tahle změna repa neupravuje, vyplňují se s vydáním.
- Obsahové hodnocení IARC: bez násilí, bez komunikace mezi uživateli, nákup digitálního zboží ano
  (Brazílie z toho dává 14+, Ol1n: nechat).

**Produkty** (oba obchody, Non-Consumable / jednorázové; seznam v kódu `app/lib/src/shop/packs.dart`, `shopProducts`)

| Product ID `com.ol1n.naproti.pack.…` | Cena | cs | en |
|---|---|---|---|
| `all` | $4.99 | Všechny hry a světy | All games and worlds |
| `all_s1` … `all_s4` | $3.99 … $0.99 | Všechny hry a světy (sleva) | All games and worlds (discount) |
| `board` | $0.99 | Deskové hry | Board games |
| `cards` | $0.99 | Karetní hry | Card games |
| `dice` | $0.99 | Kostky | Dice games |
| `sport` | $0.99 | Cvrnkání a sport | Flicks and sports |
| `skill` | $0.99 | Postřeh a hlavolamy | Quick hands and puzzles |
| `world_ocean`, `world_vesmir`, `world_dino`, `world_hrad`, `world_cukrarna`, `world_led`, `world_zahrada`, `world_hrackarna` | $0.99 | Svět: <název> | World: <name> |

Stupně `all_s1`–`all_s4` se nezapínají jako propagované nákupy (promoted purchase).
