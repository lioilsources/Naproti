# Naproti

Hry pro dva u jednoho stolu: telefon nebo tablet leží mezi hráči, každý vidí hru ze svého pohledu.
Deskovky, karty, kostky, fyzikální hry; figurky ve stylu animáku, zvířecí průvodci, deset světů.
Offline, bez reklam a bez sledování.

Zadání: [`Prompts/00-NAPROTI_PLAN.md`](Prompts/00-NAPROTI_PLAN.md). Postup: [`plans/PROGRESS.md`](plans/PROGRESS.md).

## Stav

M0 Kostra: stůl pro dvě sedadla s houpačkou, Galerie a Dáma se zástupnou grafikou v režimech
naproti, sólo a loutky. Pravidla Dámy, PRNG a fyzika převzaté z GTT (`VENDORED.md`).

## Jak spustit

```
(cd tools/naproti && go build -o ../../run/bin/naproti ./cmd/naproti)
run/bin/naproti gen
flutter pub get
(cd app && flutter run --profile)
```

V Galerii: režim sedadel, svět, seed, úroveň průvodce, varianta houpačky, „Bez houpání" a měření 40 figurek
(ťuknutím se vrátíš).

Testy a gate před pushem: viz [`CLAUDE.md`](CLAUDE.md).

## Struktura

- `app/` – Flutter shell (Galerie, měření).
- `packages/` – `table_api` (kontrakt v2), `table_kit` (stůl), `figure_kit` (figurky), `tg_<hra>`, převzaté
  `rules_core` a `mg_physics`, generované `shared_gen`.
- `tools/naproti/` – Go nástroj: generování, validace, vektory, převzetí z GTT, postup.
- `content/`, `i18n/`, `design/`, `schema/`, `specs/`, `vectors/` – sdílená vrstva.
- `docs/` – objednávka grafiky (`art-requests.md`), ověření z plánu (`overeni.md`).

## Licence

Repo je veřejné. Grafika a obsah světů žijí v [`Naproti-content`](https://github.com/lioilsources/Naproti-content).
