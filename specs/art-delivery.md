# Dodávka grafiky od @L40S

**version: 4** · plán: NAPROTI_PLAN 11.6, 11.4, 11.7, 7.4, 8.5 · kontroluje `naproti art qa` · prahy `content/qa.yaml` · objednávka `docs/art-requests.md`

Dodávka je vstup pro `naproti art qa` a `naproti art pack`. Vyrábí ji session @L40S v repu `Naproti-content`;
appka ji nikdy nečte přímo, jen balíček (`specs/pack.md`).

## Strom

```
delivery/<world>/
  figures/<id>/still.png             1024 × 1024, RGBA, schválený obrázek figurky
  figures/<id>/<clip>/0001.png …     snímky s alfou, aspoň 16 fps, výška postavy aspoň 512 px
  portraits/<id>/still.png           800 × 1100, RGB bez alfy, plochý živý obrázek
  portraits/<id>/<clip>/0001.png …   snímky bez alfy, aspoň 16 fps, 800 × 1100
  props/<name>.png                   RGBA, 512 × 512 (míč, puk, pálka, kulička, kámen, plechovka, ryba_s|m|l)
  board/<name>.png                   RGB, světlé pole, tmavé pole, čára, důlek, pozadí stolu, bok desky; 512 × 512
  puzzle/picture.png                 RGB, 1024 × 1024, obrázek světa pro posuvné puzzle (slot `puzzle.picture`)
  dice/<type>/roll/0001.png …        16 snímků smyčky kutálení, pohled shora, RGBA 256 × 256
  dice/<type>/face_<n>/0001.png …    4–6 snímků dojezdu na stěnu n, RGBA 256 × 256
  audio/<name>.ogg                   hudba (smyčka), zvuky (položení, braní, hod, výhra, houpačka)
  babble/<voice>/01.ogg … 12.ogg     jen v delivery/guides/: slabiky žvatlání, společné všem světům (7.4)
  SOURCES.yaml                       ke každému souboru: model, workflow, seed, licence výstupu
```

- `<world>` je id z `content/games/catalog.yaml` → `worlds` (`farma` první). Průvodci jdou jako `delivery/guides/`.
- `<id>` je id postavy z `Naproti-content/content/worlds/<world>/cast.yaml`; role a tým nese obsazení.
- Snímky klipu mají fps zapsané v `SOURCES.yaml` (klíč adresáře klipu nebo nadřazeného adresáře).
- Snímky číslované od `0001`, čtyři číslice, bez děr.
- `<type>` kostky: `d4, d6, d8, d10, d12, d20, color`. Stěny `face_1` … `face_<n>`; u barevné `face_1..6` v pořadí
  barev z `tuning.yaml` (přijde s `dice_kit`).

## Klipy

| Kdo | Třída | Klipy |
|---|---|---|
| figurka hrdina (`king`, `queen`, průvodci) | A | `idle, hop, cheer, sad, wave, talk, hit, sleep` |
| figurka ostatní (`pawn, runner, heavy, sage, critter, racer`) | B | `idle, hop, cheer, sad` |
| žeton | C | jen `still.png` |
| živý obrázek P1 (`runner, queen, king` obou týmů) | P1 | `blink, wave, dance, sad` |
| živý obrázek P2 (ostatních 8 postav) | P2 | `blink, wave` |

Délky a zadání pohybu: NAPROTI_PLAN 11.3. Každý klip začíná a končí ve výchozí póze. Smyčky (`idle, talk, sleep, blink`)
mají šev pod prahem `content/qa.yaml`.

## `cast.yaml` (v `Naproti-content/content/worlds/<world>/`)

```yaml
world: farma
teams: {a: {color: "#F2EDE4"}, b: {color: "#D2553F"}}   # pozadí živých obrázků
materials: {board: dřevo, edge: dřevo}
cast:
  - {id: ovecka, team: a, role: pawn, voice: maly}       # team: a | b | prázdné u critter a racer
```

Role: `pawn, runner, heavy, sage, queen, king, critter, racer, guide`. Hlas: `maly, velky, pisklavy, brucoun, robot,
bublavy`. Další pole (popis, paleta, prompty) si session @L40S přidává libovolně, nástroj je přeskočí.

## `SOURCES.yaml`

```yaml
licenses:
  wai-x: {commercial: true, url: "https://…", note: "výstupy smí do placené appky"}
files:
  figures/ovecka/still.png: {model: …, workflow: figure-v1, seed: 1234, license: wai-x}
  figures/ovecka/idle/:     {model: …, workflow: i2v-loop, seed: 77, license: wai-x, fps: 16}
```

Klíč je soubor, nebo adresář končící `/`, který kryje všechno pod sebou (platí nejdelší shoda). Licence musí být
v `licenses` s `commercial: true`.

Licence s povinným uvedením autora (např. CC BY) se v appce uvádí v Titulkách (Galerie → Titulky): jeden klíč
`credits<Co>` v `i18n/` na odstavec, seznam v `app/lib/src/credits.dart`. Bez záznamu tam balíček do appky nejde.

## Figurka (`figures/`)

- Celá postava zepředu, mírně shora (~30°), dívá se do kamery, nohy dole uprostřed.
- Alfa po výřezu (S4): jedna souvislá plocha, bez barvy pozadí na okraji, bez vrženého stínu (stín kreslí kód).
- Stejné měřítko a výška očí u všech postav světa.

## Živý obrázek (`portraits/`)

- Tatáž postava naplocho (2D ilustrace), poprsí, kolem hlavy místo; poměr 8 : 11.
- Bez alfy, jednoduché pozadí v barvě týmu, bez rámu a bez textu (rám kreslí kód).
- Kamera ani pozadí se nehýbou; hlava neopustí obraz kromě klipu `sad`.

## Zvuk (`audio/`, `babble/`, `voice/`)

Vše Ogg Vorbis nebo Ogg Opus, mono, normalizované na stejnou hlasitost. Limity v `content/qa.yaml` → `audio`.

- `audio/<name>.ogg`: jména jako zástupné zvuky appky (`place, capture, roll, win, seesaw, flip, goal`) a `music`
  (klidná smyčka). Zvuk nejvýš `sound_max_s`, hudba nejvýš `music_max_s`.
- `babble/<voice>/NN.ogg` v `delivery/guides/`: pro každou hlasovou barvu (`maly, velky, pisklavy, brucoun, robot,
  bublavy`) 12 slabik beze smyslu, `01.ogg` … `12.ogg`, každá `syllable_s` dlouhá. Věta = 2–4 slabiky; skládá je appka.
- Hlas průvodce (8.5) je zvláštní dodávka `delivery/voice/<lang>/<key>.ogg` s vlastním `SOURCES.yaml`
  (klíč `./` kryje celý adresář). `<key>` je klíč z `i18n/<lang>.json`, věta nejvýš `line_max_s`.
  Průvodce mluví klíči `say` z `content/games/*/tutorial.yaml`, komentáři `guide_<line>` z `content/reactions.yaml`,
  nápovědami `hintCapture … hintGeneric` a `tutorialDone`. Chybějící věta je varování: appka ukáže bublinu a průvodce
  žvatlá.

## Kontrola (`naproti art qa`)

```
naproti art qa   --content <Naproti-content> --world farma
naproti art pack --content <Naproti-content> --world farma --version 1   # nejdřív QA, pak balíček
naproti art qa   --content <Naproti-content> --voice cs                  # hlas průvodce → qa/voice-cs/report.json
naproti art pack --content <Naproti-content> --voice cs --version 1      # → packs/pack-voice-cs-1
```

`naproti` se staví z repa Naproti (`tools/naproti`); prahy čte z jeho `content/qa.yaml`. Balení do WebP potřebuje
`cwebp`. Neúplná dodávka je v pořádku: postava bez `still.png` zůstane L0, bez všech klipů své třídy L1 (varování).

1. Strom a jména podle tohoto souboru; každý soubor má záznam v `SOURCES.yaml` s licencí, která dovoluje komerční užití.
2. Rozměry, alfa (figurky ano, živé obrázky ne), počet snímků a fps.
3. Figurka: pata se v `idle` nehne o víc než 2 % výšky postavy; alfa bez ostrůvků mimo největší plochu.
4. Živý obrázek: pozadí u okrajů se mezi snímky nemění.
5. Oba: šev smyčky a výchozí póza první a poslední snímek pod prahem.
6. Velikost v rozpočtu (11.5).
7. Zvuk: platné Ogg (Vorbis/Opus), délka v limitu; žvatlání 12 slabik ke každé známé barvě; věty hlasu jsou klíče `i18n`.

Prahy se nastaví podle prvních 10 klipů, které Ol1n schválí okem, a zapíšou do `content/qa.yaml`. Neprošlý klip:
nový seed, nejvýš 3 pokusy, pak ruční fronta (hlásí @L40S přes PromoClown). Výstup `qa/<world>/report.json`
v `Naproti-content`: chyby a varování po souborech a stupeň (L0–L2) každé postavy.

## Změny

Změna formátu = vyšší `version` tady i v `Naproti-content` a nová objednávka.

- 2: formát `cast.yaml` a `SOURCES.yaml` (adresářové klíče, `fps`), příkazy a cesta k reportu.
- 3: zvuk: `babble/` v `delivery/guides/`, dodávka hlasu `delivery/voice/<lang>/`, kontrola Ogg a délek.
- 4: `puzzle/picture.png` (slot `puzzle.picture`, v balíčku 512 px 1x a 1024 px 2x); kostky a kulečníkové koule
  jdou do každého světa zvlášť.
