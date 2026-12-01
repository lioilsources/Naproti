# Vzdušný hokej

**version: 3** · engine `sport` · tahy `realtime` · vektory `vectors/hokej.json` (v3), `vectors/gtt/hokej.json` (v2 z GTT)
· fyzika `specs/games/fyzika.gtt.md` v1

Převzatá pravidla GTT v2 (`specs/games/hokej.gtt.md`, `packages/tg_hokej/lib/src/rules.dart`) mají soupeře jako
automat uvnitř tiku. Verze 3 (`packages/tg_hokej/lib/src/table_rules.dart`) z něj dělá dvě rovná sedadla podle
NAPROTI_PLAN 6.3 bod 2: obě pálky řídí akce sedadel a automat GTT je `aiAction` (zdroj akcí), ne součást tiku.
Fyzika tiku (kroky 1–9 GTT v2) se jinak nemění.

## Účel

Vzdušný hokej pro dva u jednoho stolu: každý vede svou pálku prstem ve své polovině, kdo dá první `goals` gólů,
vyhrál. Sólo proti Bobrovi. Partie 2–5 minut, věk 5+.

## Config

`content/tuning.yaml` → `games.hokej` (převzato z GTT); ve vektoru stejná pole jako v2 (`level` se nepoužívá) a navíc
`speedA`, `speedB`: nejvyšší rychlost pálky sedadla (u/tik). UI je plní: člověk `malletSpeed`, průvodce v sólu
`aiSpeed[L-1]`; handicap (M5) zmenší rychlost silnějšího.

## Stav

```
{ tick, puck: {x, y, vx, vy}, a: {x, y, tx, ty}, b: {x, y, tx, ty}, goals: {a, b}, pause, over }
```

Souřadnice jako v2: `y` nahoru, sedadlo A dole (jeho branka `y = 0`), B nahoře. `a` je pálka A (v2 `me`), `b` pálka B
(v2 `ai`). Pole `aiClock` v3 není. Nic není skryté, `rng` se nepoužívá.

## Akce

- `{"by": "a"|"b", "op": "move", "x": int, "y": int}` – nový cíl pálky sedadla, oříznutý do jeho poloviny
  (`clipHalf`, B = horní).
- `{"by": "clock", "op": "tick", "n": int ≥ 1}` – `n` tiků.
- `{"by": "timeout"}`.
- Ve vektoru `{"by": "a"|"b", "level": L}` = `aiAction` sedadla (vrací `move`).

`legalActions` je prázdné (spojitý vstup). Po konci je každá akce nelegální.

## Tik

Jako v2 s těmito změnami:

- Krok 2 platí pro obě pálky: pálka A jede k cíli rychlostí `speedA`, pálka B `speedB` (místo automatu v kroku 3).
- Krok 3 (přehodnocení cíle automatem) odpadá; `aiClock` není.
- Gól (krok 5): do branky B (`y > h`) → `goals.a += 1`, puk na `(w div 2, h div 2 + serveY)`; do branky A → `goals.b += 1`,
  puk na `(w div 2, h div 2 − serveY)`. Pálky a jejich cíle na výchozí místa, `pause = goalPause`.

## AI

`aiAction(s, sedadlo, L, ai)` vrátí `move` na cíl automatu GTT (`hokejAiTarget`, v2 „Soupeř"). Pro sedadlo A se stav
zrcadlí (`y → h − y`, `vy → −vy`, pálky A a B se prohodí) a cíl se zrcadlí zpět. Úroveň a proud `ai` se nepoužívají;
obtížnost je v `speedB` / `speedA` a v tom, jak často UI `aiAction` volá: každých `aiReact[L-1]` tiků (v2 krok 3).

## Konec a výsledek

Konec, když někdo dosáhne `goals`, nebo po `timeout`. `{winner, score: {a, b}, stars}`: víc gólů vyhrává, shoda
(jen po `timeout`) `draw`. `stars` pro sedadlo A podle `starMargins` jako v2.

## Události

Jen při gólu: `scored` (sedadlo střelce, `detail` = jeho nový počet gólů), když střelci chybí jeden gól do výhry
`nearWin`, při konci `won` / `draw`. Pohyb pálek a tiky události nedávají.

## Naproti

- Hřiště je souměrné kolem středu, neotáčí se a nenaklání (realtime, 4.8). Každý vidí svou branku u sebe.
- Dotyk po polovinách (`HalfTouch`): prst patří polovině, kde začal, a je do ní oříznutý (4.3). Víc prstů najednou.
- Skóre u středové čáry dvakrát (pro každého čitelně), gól zahlásí obě zástěry.

## Sloty

Puk a pálka ze slotu `props` (9.2); pálky v barvě týmu. Bez nich kreslí kód (L0).

## Průvodce

Bobr. Nápověda se v realtime nedává. Handicap (M5): silnější má menší a pomalejší pálku.
