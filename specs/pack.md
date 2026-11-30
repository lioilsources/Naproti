# Balíček světa pro appku

**version: 1** · plán: NAPROTI_PLAN 11.6, 7.1, 9.2 · vyrábí `naproti art pack` (M1) · čte `skin_kit` (M1)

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
  figures/<id>/atlas.webp          s alfou, nejvýš 2048 × 2048
  figures/<id>/still.png
  portraits/<id>/portrait.json
  portraits/<id>/atlas.webp        bez alfy; snímek 1x = 160 × 220, 2x = 240 × 330
  portraits/<id>/still.webp
  cards/  tiles/  props/  board/  dice/<type>/  audio/
```

## `world.json`

```json
{
  "id": "farma", "version": 1, "density": "1x",
  "teams": {"a": {"color": "#F2EDE4"}, "b": {"color": "#D2553F"}},
  "cast": [{"id": "ovecka", "team": "a", "role": "pawn", "voice": "maly"}],
  "slots": {"board.light": "board/light.webp", "board.dark": "board/dark.webp", "table": "board/table.webp",
            "props.ball": "props/ball.webp", "audio.music": "audio/music.ogg"},
  "materials": {"board": "dřevo", "edge": "dřevo"}
}
```

- `cast`: 14 postav, každý tým 6 rolí (`pawn, runner, heavy, sage, queen, king`) a neutrální `critter`, `racer`.
- `voice`: hlasová barva žvatlání (`maly, velky, pisklavy, brucoun, robot, bublavy`).
- Chybějící role: náhrada `queen → king → heavy → pawn`; chybějící soubor: nižší stupeň figurky (L2 → L1 → L0).

## `figure.json`

```json
{"tier": "L2", "class": "A", "pivot": [0.5, 0.96], "size": [256, 256], "fps": 12,
 "clips": {"idle": {"frames": [0, 1, 2], "loop": true}, "hop": {"frames": [3, 4], "loop": false}}}
```

- `tier`: `L1` (jen `still.png`) nebo `L2` (atlas a klipy).
- `pivot`: pata postavy jako podíl rámečku; appka kreslí stín pod ní a otáčí kolem ní.
- `size`: rámeček snímku v pixelech dané hustoty; snímky v atlasu po řádcích zleva doprava, index od 0.
- `fps`: 12 (`tuning.yaml` → `figures.fps`).

## `portrait.json`

```json
{"class": "P1", "size": [160, 220], "fps": 12, "clips": {"blink": {"frames": [0, 1], "loop": true}}}
```

## Rozpočty (11.5)

Základ appky do 150 MB, balíček světa do 45 MB (cíl 23 MB 1x, 40 MB 2x). Atlas nejvýš 2048 × 2048.
WebP: **OVĚŘ** v M1 rychlost dekódování na referenčním telefonu; když nevyhoví, `atlas.png` a `still.png` (změna = version 2).

## Změny

Změna formátu = vyšší `version` na obou stranách (`naproti art pack` i `skin_kit`).
