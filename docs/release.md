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

## Soukromí a dětská cílovka v obchodech (M7-S10)

Stránky jsou v `docs/` (GitHub Pages z `main` `/docs`):
privacy `https://lioilsources.github.io/Naproti/privacy.html`, support `…/support.html`, úvod `…/index.html`.

**App Store Connect**
- Kategorie: Games → Family, Kids Category „5 and under“ ne, **6–8** (cílovka 5–10; 9–11 by vyřadilo mladší).
- Věkové hodnocení: všechno „None“ → 4+. Neomezený web ne, uživatelský obsah ne, nákupy v appce ano.
- App Privacy: **Data Not Collected**. Žádné sledování (ATT se neptá).
- Privacy manifest: Flutter a pluginy (`in_app_purchase_storekit`, `path_provider`, …) mají své vlastní; kód appky
  nepoužívá API s povinným důvodem, vlastní `PrivacyInfo.xcprivacy` proto není potřeba.
- Nákup: `com.ol1n.naproti.pack.all`, Non-Consumable, $0.99, název „Všechny hry a světy“.

**Play Console**
- Cílová skupina: 5 a méně ne, **6–8 a 9–12**; appka je pro děti → program Families, reklama: **ne**.
- Data safety: nesbírá ani nesdílí žádná data; šifrování přenosu ano (stahování světů přes HTTPS); smazání dat:
  odinstalace (data jsou jen v zařízení).
- Obsahové hodnocení IARC: bez násilí, bez komunikace mezi uživateli, nákupy v appce ano.
- Produkt: `com.ol1n.naproti.pack.all`, jednorázový, $0.99.
