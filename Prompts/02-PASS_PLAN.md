# 02 – Napojení na Ol1n Pass

Přírůstek k plánu 00 (kap. 16 „Napoj na Ol1n Pass“, `plans/M7_META.md` OVĚŘ). Domluveno s Pass session
29. 12. 2026. Návod balíčku: `Pass/docs/INTEGRATION.md`, API: `Pass/docs/CONTRACTS.md` §6.

## Cíl
Kdo má Ol1n Pass (lifetime $49,99, zaváděcí cena podle `stores.md`), má v Naproti odemčené všechny balíčky.
Vlastní nákupy appky (`pack.all`, stupně `all_s1`–`all_s4`, 13 balíčků) zůstávají beze změny a jsou vždy
první nabídkou. Pass nemění, co je zdarma.

## Rozhodnutí
- **Vlastní UI bez Material.** `PassPaywall` a `PassBadge` z balíčku jsou Material; Naproti je `WidgetsApp`.
  Kreslíme vlastní widgety nad daty `PassService`: `state` (`hasPass`, `lifetimePrice`, `offeringsLoaded`,
  `supported`), `catalog` (appky, `unlock_value_usd`, `unlocks`, `totalUnlockValueUsd`), `buyLifetime()`,
  `restore()`. Odkaz na Google účet a zadání kódu na iOS nejsou (`showGoogleLink` false); Android později.
- **Kde:** karta Passu v obchodě hned pod „Vše“; nabídka při ťuknutí na zamčenou hru nebo svět (vždy nejdřív
  vlastní balíček, pak Pass). Do onboardingu ne. Odznak „Máš Ol1n Pass, odemčeno i v: …“ v obchodě.
- **Obsah karty** (je i na review screenshotu IAP): cena Passu ze storu, seznam appek z katalogu a součet
  hodnot („Hodnota všech balíčků dnes: $XX · Ol1n Pass $YY“, jen když hodnota převyšuje cenu). Ceny v kódu nejsou.
- **Jedno obnovení:** „Restore purchase“ volá `InAppPurchase.restorePurchases()` i `PassService.restore()`.
- **Transakce:** vlastní fronta nákupů dokončuje jen `com.ol1n.naproti.*`; `com.ol1n.pass.*` dokončuje RevenueCat.

## Kód (spec napřed, CLAUDE.md R6)
1. `specs/meta.md` § Odemčení: druhý zdroj nároku, karta Passu, odznak, obnovení obojího, offline stav
   (`hasPass` z cache balíčku). Výjimka z R9/R10: síť i pro RevenueCat a Pass API (jen nákup a nárok).
2. Závislost `ol1n_pass` (git tag `v0.2.1`, `path: ol1n_pass`); lokálně `dependency_overrides` jen mimo commit.
3. `PassService.instance.init(PassConfig(appSlug: 'naproti', kidsMode: false, …))` v `main` před `runApp`;
   klíče přes `--dart-define` `RC_IOS_KEY`, `RC_ANDROID_KEY`, `PASS_KEYCHAIN_GROUP` (v CI `<IOS_TEAM_ID>.com.ol1n.pass` jako u ostatních appek). Bez klíče Pass mlčí
   (karta se neukáže), stejně jako telemetrie bez `TELEMETRY_KEY`.
4. `Shop`/`unlocks.owns(pack)`: odemčeno = vlastní nákup || `hasPass`; poslouchat `hasPass` (překreslit domov).
5. `ShopScreen`: karta Passu, odznak, společné obnovení; stavy jako u vlastních nákupů (čeká, nepovedlo se, děkujeme).
6. Testy: `ol1n_pass_testing` (falešný `PassStore`), widget testy karty, zámku a obnovení. Texty v `i18n/`,
   barvy v `design/tokens.json`.
7. iOS: Keychain Sharing `$(AppIdentifierPrefix)com.ol1n.pass` v `Runner.entitlements`; po archivu ověřit
   `codesign -d --entitlements`.
8. `release-ios.yml` a `release-android.yml`: tři `--dart-define` ze secrets (šablona v Distribution).
9. Telemetrie: nákup Passu jako `purchase_start`/`purchase_end` s produktem Passu, jen když to
   `docs/telemetry.md` popíše (změna privacy).

## Obchody a soukromí
- App Privacy (domluveno s Pass session 29. 12.), mění se ve stejném vydání jako Pass (`docs/release.md`):
  - **Purchases → Purchase History**: účel App Functionality, propojeno s uživatelem ano (anonymní Pass
    `app_user_id` sdílený appkami Ol1n), sledování ne.
  - **Identifiers → User ID**: totéž.
  - Contact Info / Email ne: `linkGoogleAccount` vlastní UI nepoužívá na iOS ani na Androidu.
  - Data safety v Play: totéž, šifrováno při přenosu, smazání na žádost přes `business@olin.now`.
- `docs/privacy.html`: RevenueCat jako zpracovatel nákupů a anonymní ID sdílené mezi appkami Ol1n kvůli Passu.
- Review screenshot IAP Passu: MacBook ze simulátoru (karta Passu v obchodě).
- `pass_since` v `Pass/catalog/apps.json` nastaví Pass session na verzi poslanou do review; číslo jí napsat.

## Kdo co dělá
| Kdo | Co |
|---|---|
| Naproti session | body Kód 1–9, review screenshot, číslo verze pro `pass_since` |
| Pass session (po Olinově potvrzení v jejím chatu) | RevenueCat appka a produkty, ASC `com.ol1n.pass.lifetime.naproti` (Family Sharing), řádek v `scripts/rc-secrets.sh`, Play `pass_lifetime` po prvním AAB |
| Olin | `scripts/rc-secrets.sh naproti` (secrets do repa), založení appky v Play Console se stejným Play App Signing klíčem jako ostatní appky s Passem; vydání slovem „vydej do obchodu“ |

## Pořadí
Spec a kód s falešným obchodem → Pass session dodá RC a ASC produkt → Olin secrets → TestFlight, zkouška
v sandboxu (koupě, obnovení, druhá appka s Passem) → screenshot → review spolu s produktem Passu.
Android až po založení appky v Play.
