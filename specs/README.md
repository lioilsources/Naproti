# Kontrakt v2: hry pro dvě sedadla

**version: 2** · platí pro všechny `specs/games/<id>.md` · plán: NAPROTI_PLAN 6.1–6.2 · kód `packages/table_api`

Přírůstek nad kontraktem v1 z GTT (`specs/games/README.gtt.md`). Místo „hráč proti AI" jsou dvě rovnocenná
sedadla: **A** sedí u spodní hrany, **B** u horní. Pravidla počítají v souřadnicích sedadla A.

## Dvě vrstvy

1. **Pravidla** – čistý modul bez UI (`packages/tg_<id>/lib/src/rules.dart`, u převzatých her adaptér
   `table_rules.dart`), třída `TableRules<S, A, R>`:

   ```
   init(config, seed)            -> State
   toMove(state)                 -> a | b | null      // null u simultaneous/realtime a po konci
   legalActions(state, seat)     -> Action[]
   apply(state, action)          -> State             // čistá funkce, IllegalAction na nelegální tah
   aiAction(state, seat, level, ai) -> Action
   result(state)                 -> null | Result
   events(prev, action, next)    -> GameEvent[]
   view(state, seat | null)      -> JSON bez cizí skryté informace; null = veřejný pohled
   explain(state, action)        -> HintReason        // default generic
   actionFromJson, actionToJson, stateToJson
   ```

   `turnModel` je `turns`, `simultaneous` nebo `realtime`.
2. **Hra** – widget nad pravidly a `table_kit` (`lib/src/game.dart`, cíl do 400 řádků). UI kreslí jen z `view`.

## Stav a náhoda

- Stav i akce jsou JSON: jen celá čísla, řetězce, booleany, pole a objekty.
- **Náhoda pravidel** žije ve stavu jako `rng` (uint32 stav PRNG ze `specs/prng.md`), jako v1.
- **Náhoda AI**: vlastní proud pro každé sedadlo, jeden na partii. B: `Prng(seed XOR 0x5BD1E995)` (shodné s GTT,
  aby prošly jeho vektory), A: `Prng(seed XOR 0x9E3779B9)`. `aiAction` smí volat jen svůj proud.
- AI pro sedadlo A slouží nápovědě a sólu s prohozenými sedadly. Úroveň 1–5, rozpočet v hloubce nebo iteracích.
- Při shodě hodnocení vyhrává první akce v pořadí `legalActions`.
- **Handicap** (NAPROTI_PLAN 8.4) je součást `config` pro každé sedadlo, takže zůstává deterministický.

## Akce

Každá akce má pole `by`:

- `"a"`, `"b"` – tah sedadla (pole podle hry),
- `"clock"` – tik simulace: `{"by": "clock", "op": "tick", "n": 1}`,
- `"timeout"` – vypršel časový strop; čas měří UI.

Spojité akce (míření a síla v hrách TF): `legalActions` vrací jen vzorek tahů (pro soak a náhodnou hru) a o
legalitě rozhoduje `isLegal(state, seat, action)`; jinde je `isLegal` totéž co „je v `legalActions`".

Realtime: vstup hráče je akce (`{"by": "a", "op": "move", "x": …, "y": …}`), čas posouvá `clock`. AI v sólu
vydává stejné akce jako člověk, nesedí uvnitř tiku.

## Výsledek

`result` je `null`, dokud hra běží, pak aspoň `{winner, score: {a, b}, stars}`; `winner` je `"a"`, `"b"` nebo
`"draw"`. Hvězdy 0–3 se počítají pro sedadlo A a UI je ukáže jen v režimu `solo`. Hra může přidat pole.

## Události

`events()` popíše, co se tahem stalo; živí Režiséra reakcí (7.3) a komentář průvodce (8.3). Typy:
`moved, captured, promoted, blocked, threatened, scored, missed, rolled, matched, mismatched, bluffCalled, streak,
comeback, nearWin, turnPassed, idle, won, lost, draw`.

Událost nese `seat` (kdo ji způsobil, chybí u neutrálních), `pieces` (id dotčených kusů), `cells` (pole v souřadnicích
A) a `detail` (např. `high|low|special` u `rolled`). Odvozuje se jen ze stavů. Pořadí událostí v jednom tahu určuje
specifikace hry.

## Skrytá informace

Pravidlo se skrytou informací musí mít `view(s, seat)`, které vynechá cizí ruku. UI nikdy nekreslí ze surového stavu
takové hry. Vlastnostní test hlídá, že `view(s, a)` neobsahuje nic z ruky B a naopak (NAPROTI_PLAN 14).

## Vektory

`vectors/<id>.json` (schéma `schema/vector.schema.json`). Krok má `action`, `state` a `events`. Přehrání:

```
ai[a] = Prng(seed XOR 0x9E3779B9); ai[b] = Prng(seed XOR 0x5BD1E995)
state = init(config, seed)
pro každý krok:
  action = krok.action
  když action je jen {by: a|b, level}: action = aiAction(state, by, level, ai[by])
  next = apply(state, action); porovnej events(state, action, next) s krok.events
  state = next; porovnej stateToJson(state) s krok.state (klíče seřazené)
na konci porovnej result(state) s case.result
```

Nahrává `naproti vectors record --module <id>` (spustí test vektorů s `NAPROTI_RECORD=1`).
Převzaté hry mají navíc `vectors/gtt/<id>.json`; ty se nikdy nepřenahrávají a musí procházet přes adaptér.

## Šablona specifikace hry

`specs/games/<id>.md` podle NAPROTI_PLAN 5.4: Účel, Config, Stav, Akce, Průběh, Konec a výsledek, AI, Události,
Naproti, Sloty, Průvodce. U nových her ověř variantu pravidel ve dvou nezávislých zdrojích a zapiš, kterou jsi zvolil.
