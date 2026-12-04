# Vzdušný hokej

**version: 4** · engine `sport` · tahy `realtime` · vektory `vectors/hokej.json` (v4), `vectors/gtt/hokej.json` (v2 z GTT)
· fyzika `specs/games/fyzika.gtt.md` v1

Převzatá pravidla GTT v2 (`specs/games/hokej.gtt.md`, `packages/tg_hokej/lib/src/rules.dart`) mají soupeře jako
automat uvnitř tiku. Verze 3 (`packages/tg_hokej/lib/src/table_rules.dart`) z něj dělá dvě rovná sedadla podle
NAPROTI_PLAN 6.3 bod 2: obě pálky řídí akce sedadel a automat GTT je `aiAction` (zdroj akcí), ne součást tiku.
Fyzika tiku (kroky 1–9 GTT v2) se jinak nemění. Verze 4 dává každému sedadlu vlastní poloměr pálky (Fér hra).

## Účel

Vzdušný hokej pro dva u jednoho stolu: každý vede svou pálku prstem ve své polovině, kdo dá první `goals` gólů,
vyhrál. Sólo proti Bobrovi. Partie 2–5 minut, věk 5+.

## Config

`content/tuning.yaml` → `games.hokej` (převzato z GTT); ve vektoru stejná pole jako v2 (`level` se nepoužívá) a navíc
`speedA`, `speedB`: nejvyšší rychlost pálky sedadla (u/tik). UI je plní: člověk `malletSpeed`, průvodce v sólu
`aiSpeed[L-1]`, obojí × `speed_scale` Fér hry. Od v4 volitelně `malletA`, `malletB`: poloměr pálky sedadla
(default `malletR`). Platí pro náraz puku (krok 7); ořez cíle do poloviny (`clipHalf`) i automat GTT dál počítají
s `malletR`.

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
- Krok 7 (v4): dotyk pálky sedadla `s` je `puckR + mallet(s)` místo `puckR + malletR`.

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

Bobr. Nápověda se v realtime nedává.

**Tutoriál** (`content/games/hokej/tutorial.yaml`, adaptér `HokejTutorial`): ukaž, zkus, pochval; mezi kroky hodiny
stojí. Zamrzlý stůl nemá spojitý vstup, proto má adaptér pro každé sedadlo jen pár cílů pálky: `puck` (na puk),
`goal` (před vlastní branku), `left`, `right`; tah je `move` na cíl a po něm `ticks` tiků z `setup`. Ťuknutí vybere
nejbližší cíl, jen očekávaný se zahraje a UI pak tiky přehraje po jednom (stejný stav jako běh tutoriálu).
1. Bobr strčí do puku a dá gól, 2. hráč ťukne na puk, 3. puk letí k brance: hráč postaví pálku před branku.

**Komentáře** (`comments.yaml`): `scored`, `nearWin`, `won`, `draw`. Hra volá `shellEvents` po každém kroku, který
událost dá (gól, konec).

**Fér hra** (8.4, `realtime`): **silnější** sedadlo (soupeř zvýhodněného, `e = handicapEdge(zvýhodněný)`) má pálku
`malletR × handicap.realtime.paddle_scale[e]` (config `malletA`/`malletB`) a rychlost × `speed_scale[e]`
(`speedA`/`speedB`). Pálka se tak i kreslí.
