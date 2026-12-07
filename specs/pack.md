# Balíček světa pro appku

**version: 4** · plán: NAPROTI_PLAN 11.6, 7.1, 9.2, 7.4, 8.5, 9.1 · vyrábí `naproti art pack` · čte `skin_kit` (`Skin`, `PackStore`)

Balíček vzniká z dodávky (`specs/art-delivery.md`) a je jediná podoba grafiky, kterou appka zná. Vydává ho @L40S do
GitHub Releases; sha256 jde do `packs.lock` přes PR do `Naproti`.

## Jména

- `pack-<world>-<ver>-<1x|2x>` – svět; zařízení stahuje jen svou hustotu (1x telefon, 2x tablet a husté displeje).
- `pack-guides-<ver>-<1x|2x>` – pět průvodců.
- `pack-voice-<lang>-<ver>` – hlas průvodců.
- `<ver>` je celé číslo, roste s každým vydáním daného balíčku.

## Strom

```
pack-<world>-<ver>-<1x|2x>/
  world.json
  figures/<id>/figure.json
  figures/<id>/atlas_<n>.webp      L2: stránky s alfou, každá nejvýš 2048 × 2048
  figures/<id>/still.png           L1 i L2: oříznutý na postavu, delší strana 256 (1x) / 384 (2x)
  portraits/<id>/portrait.json
  portraits/<id>/atlas_<n>.webp    L2: bez alfy; snímek 1x = 160 × 220, 2x = 240 × 330
  portraits/<id>/still.webp
  board/<name>.webp                256 (1x) / 512 (2x)
  props/<name>.webp                128 (1x) / 256 (2x)
  dice/<type>/dice.json, atlas_<n>.webp   128 (1x) / 192 (2x)
  audio/<name>.ogg
  babble/<voice>/NN.ogg            jen pack-guides: slabiky žvatlání (7.4), v obou hustotách stejné

pack-voice-<lang>-<ver>/
  voice.json                       {"lang": "cs", "version": 1, "lines": {"ovecky_t1": "lines/ovecky_t1.ogg"}}
  lines/<key>.ogg                  věta průvodce, jméno = klíč z i18n (8.5)
```

Balíček hlasu nemá hustotu; cíl `content/qa.yaml` → `audio.voice_max_mb`.

## `world.json`

```json
{
  "id": "farma", "version": 1, "density": "1x",
  "teams": {"a": {"color": "#F2EDE4"}, "b": {"color": "#D2553F"}},
  "cast": [{"id": "ovecka", "team": "a", "role": "pawn", "voice": "maly"}],
  "tiers": {"ovecka": "L2"},
  "portraits": {"ovecka": "L1"},
  "slots": {"board.light": "board/light.webp", "board.table": "board/table.webp",
            "props.ball": "props/ball.webp", "dice.d6": "dice/d6/dice.json", "audio.music": "audio/music.ogg"},
  "materials": {"board": "dřevo", "edge": "dřevo"},
  "babble": {"maly": 12}
}
```

- `cast`: 14 postav, každý tým 6 rolí (`pawn, runner, heavy, sage, queen, king`) a neutrální `critter`, `racer`.
- `tiers`, `portraits`: stupeň každé postavy v tomto balíčku (L0 = soubor chybí, appka kreslí kódem).
- `slots`: klíč `<druh>.<jméno souboru>`; jména podle dodávky (`board/light.png` → `board.light`).
- `voice`: hlasová barva žvatlání (`maly, velky, pisklavy, brucoun, robot, bublavy`).
- `babble`: jen pack-guides; počet slabik každé barvy v `babble/<voice>/`. Barva bez slabik žvatlá zástupným zvukem z kódu.
- `audio.<name>`: nahradí zástupný zvuk appky téhož jména (`place, capture, roll, win, seesaw, flip, goal`).
- Chybějící role: náhrada `queen → king → heavy → pawn`; chybějící soubor: nižší stupeň figurky (L2 → L1 → L0).

## `figure.json`

```json
{"tier": "L2", "class": "A", "pivot": [0.5, 0.996], "size": [182, 256], "fps": 12, "pages": 2, "grid": [11, 8],
 "clips": {"idle": {"frames": [0, 1, 2], "loop": true}, "hop": {"frames": [3, 4], "loop": false}}}
```

- `tier`: `L1` (jen `still.png`) nebo `L2` (atlas a klipy).
- `pivot`: pata postavy jako podíl rámečku; appka kreslí stín pod ní a otáčí kolem ní.
- `size`: rámeček snímku v pixelech dané hustoty. Všechny snímky i `still.png` jsou oříznuté stejně (sjednocený obrys
  postavy ve všech klipech), takže pata sedí na `pivot` v každém snímku.
- Snímky jdou po řádcích zleva doprava přes stránky: plná stránka má `grid` = [sloupce, řádky]
  (`floor(2048 / w)`, `floor(2048 / h)`); index `i` leží na stránce `i / (sloupce × řádky)`. Poslední stránka může být menší.
- `fps`: 12 (`tuning.yaml` → `figures.fps`); klipy dodané v ≥ 16 fps se převzorkují.

## `portrait.json`

```json
{"tier": "L2", "class": "P1", "size": [160, 220], "fps": 12, "pages": 1, "grid": [12, 9],
 "clips": {"blink": {"frames": [0, 1], "loop": true}}}
```

## `dice.json`

```json
{"size": [128, 128], "fps": 12, "pages": 1, "grid": [16, 16], "roll": [0, 1, …, 15], "faces": {"1": [16, 17, 18, 19], "2": […]}}
```

## `packs.lock` (v repu Naproti)

```yaml
url: https://github.com/lioilsources/Naproti-content/releases/download/{tag}/{name}.zip
packs:
  pack-farma-1-1x: {sha256: …, bytes: 21300000}
```

- `url`: šablona adresy ke stažení (oddíl Stahování); `{name}` = jméno balíčku, `{tag}` = vydání GitHubu
  (`pack-<world>-<ver>` pro svět, celé jméno pro ostatní).

`naproti art pack` vypíše řádky; zip je reprodukovatelný (seřazené soubory, pevný čas), takže stejná dodávka dá
stejný sha256.

## Stahování (M6)

Farma je v základu appky (`app/assets/packs/farma/`); světy 2–10 si appka stáhne. Kód: `skin_kit` → `PackStore`.

- **Zdroj:** GitHub Release repa `Naproti-content`, asset `<name>.zip`. Adresa jen ze šablony `url` v `packs.lock`,
  v Dartu natvrdo není. `naproti gen` přenese `url` a všechny řádky `packs` do `shared_gen` (`packsUrl`, `packsLock`).
- **Kdy:** jen mimo hru, ve výběru světa, po ťuknutí rodiče. Během partie appka síť nepoužije (R10); síťový kód
  žije jen ve vrstvě appky (`fetch` předaný do `PackStore`), nikdy v `rules.dart`.
- **Co:** pro svět a hustotu zařízení nejvyšší `<ver>` z `packs.lock`; chybí-li ta hustota, vezme druhou.
  Ve výběru světa má svět bez balíčku glyf `Glyph.download` (`table_kit`); ťuknutí ukáže průběh v procentech.
  Svět bez řádku v `packs.lock` stáhnout nejde (glyf se neukáže).
- **Hustota:** `2x`, když kratší strana displeje v pixelech ≥ `tuning.yaml` → `skin.pack_2x_min_px`, jinak `1x`.
- **Kontrola:** počet bajtů a sha256 staženého zipu se musí shodovat s `packs.lock`, jinak se balíček zahodí.
  Položka zipu s absolutní cestou nebo `..` = vadný balíček.
- **Instalace atomicky:** stáhnout do `<app support>/packs/.tmp-<world>/`, ověřit, rozbalit (bez kořenové složky
  `pack-…/` ze zipu), zapsat `.pack` se jménem balíčku, pak přejmenovat na `<app support>/packs/<world>/`.
  Starý balíček téhož světa se odsune na `.old-<world>` a smaže až po přejmenování. Zbytky `.tmp-*` a `.old-*`
  uklidí další otevření úložiště. Do `<world>/` se nikdy nepíše po kouscích.
- **Průběh:** `install(world)` vrací proud 0–1 podle přijatých bajtů / `bytes`; chyba = chyba proudu, nic nezůstane.
- **Odebrání:** `remove(world)` smaže `<world>/`; svět je pak opět L0. Farmu (v základu) odebrat nejde.
- **Pořadí zdrojů:** balíček v základu appky > stažený > žádný (L0). Bez sítě nebo po chybě stahování svět hraje L0.

## Rozpočty (11.5)

Základ appky do 150 MB, balíček světa do 45 MB (cíl 23 MB 1x, 40 MB 2x). Atlas nejvýš 2048 × 2048.

- **Velikost:** `naproti art pack` balíček nad `content/qa.yaml` → `budget_mb.max` odmítne, nad cílem 1x/2x varuje.
  `naproti gen` odmítne `packs.lock`, ve kterém má některý balíček víc bajtů než `budget_mb.max` (MB = 10⁶ B).
- **Paměť:** dekódované listy jednoho světa drží `Skin` do `tuning.yaml` → `skin.cache_mb` (mimo listy právě
  hrané scény). Appka drží otevřený jen jeden svět (`WorldSkins`): otevření jiného světa uvolní listy předchozího.
WebP: **OVĚŘ** v M1 rychlost dekódování na referenčním telefonu; když nevyhoví, `naproti art pack --format png` (změna = version 3).

## Změny

Změna formátu = vyšší `version` na obou stranách (`naproti art pack` i `skin_kit`).

- 2: atlas po stránkách `atlas_<n>` (150 snímků figurky třídy A se do jedné stránky 2048² nevejde), ořez na postavu,
  `tiers` a `portraits` ve `world.json`, `dice.json`, tvar `packs.lock`.
- 3: `babble` ve `world.json` a `babble/` v pack-guides, balíček hlasu `pack-voice-<lang>-<ver>` s `voice.json`.
- 4: stahování světů 2–10 (`PackStore`), `url` v `packs.lock`, `packsLock` v `shared_gen`, `skin.pack_2x_min_px`.
  Formát balíčku beze změny.
