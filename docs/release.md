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
