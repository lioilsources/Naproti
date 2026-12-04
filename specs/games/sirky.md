# Sirky

**version: 2** · engine `puzzle` · tahy `turns` · vektory `vectors/sirky.json` (v2), `vectors/gtt/sirky.json` (v1 z GTT)

Pravidla jsou převzatá z GTT beze změny (`specs/games/sirky.gtt.md`, `packages/tg_sirky/lib/src/rules.dart`).
Verze 2 je kontrakt v2 (`specs/README.md`): sedadla, události, pohled, důvod nápovědy, AI pro obě sedadla.

## Účel

Na stole leží hromádka sirek, hráči střídavě berou 1–3; kdo vezme poslední, prohrál kolo. Hraje se do 5 vyhraných
kol. Partie 3–5 minut, věk 6+.

## Config

`content/tuning.yaml` → `games.sirky` (převzato z GTT); ve vektoru `{start, minStart, maxStart, maxTake, roundsToWin,
aiErrorPct}`. Jen pro UI: `time_cap_s` (300), `ai_think_s`, `aspect` (poměr stolu), `take_ms` (odjezd sebraných sirek),
`round_pause_ms` (prázdný stůl mezi koly). Junior varianta není potřeba (pravidla jsou junior sama o sobě); telefon i
tablet stejně, mřížka sirek se jen zvětší.

## Stav

```
{ left, turn, starter, round, a, b, over, rng }
```

Jako v1, jen se jmény sedadel: `a` = vyhraná kola `player`, `b` = kola `ai`, `turn` a `starter` `"a"`|`"b"`.
Začíná `a`. Nic není skryté; `view` vynechá jen `rng`.

## Akce

`{"by": "a"|"b", "take": k}`, `1 ≤ k ≤ min(maxTake, left)`; `{"by": "timeout"}`. Ve vektoru `{"by": "a"|"b", "level": L}`
= akce AI. Táhnout smí jen sedadlo na tahu.

## Průběh

Pravidla v1 beze změny (`sirky.gtt.md`): `a` ↔ `player`, `b` ↔ `ai`. Počet sirek dalšího kola bere jedno číslo z `rng`
stavu (`minStart + nextInt(maxStart − minStart + 1)`); konec hry ani `timeout` `rng` nevolá. Další kolo začíná ten,
kdo předchozí nezačínal.

## Konec a výsledek

Konec po `roundsToWin` vyhraných kolech jednoho sedadla, nebo po `timeout` (časový strop měří UI).
`{winner, score: {a, b}, stars}`; `score` = vyhraná kola. **Odchylka od v1:** shoda (jen po `timeout`) je `draw`, ne
výhra `ai`; sedadla jsou rovnocenná. `stars` (0–3) pro sedadlo A podle v1 (soupeř ≤ 2 kola → 3, 3 → 2, 4 → 1).

## AI

Úrovně 1–5 jako v1 (`ai_error_pct` [60, 45, 30, 15, 0]): vždy `nextInt(100)`, při chybě náhodný tah, jinak optimum
`(left − 1) mod (maxTake + 1)` nebo 1. AI v1 čte jen `left` a `turn`, takže hraje za obě sedadla bez zrcadlení.
Proud: B `seed XOR 0x5BD1E995` (shodný s GTT), A `seed XOR 0x9E3779B9`. Rozpočet: jeden výpočet, bez hledání.
Nápověda: úroveň `ai.hint_level` (5) s čerstvým proudem `seatAiPrng(seed XOR (round × 64 + left), sedadlo)`.

## Události

1. Tah: `moved` – sedadlo, `pieces: [k]`, `cells` = pořadí sebraných sirek `left − k … left − 1` (před tahem).
2. Když tah sebral poslední sirku: `missed` (tahající, `detail: last`), `scored` (vítěz kola, `pieces: [jeho kola]`),
   a když vítězi kola chybí do výhry jedno kolo a hra trvá, `nearWin` (vítěz kola).
   Jinak, zbyla-li jediná sirka: `threatened` (tahající, `cells: [0]`): soupeř musí prohrát kolo.
3. Nakonec `won` / `draw`, když je konec, jinak `turnPassed` (sedadlo na tahu, i po začátku nového kola).
4. `timeout` dává jen `won` / `draw`.

## Naproti

- Stůl je obdélník (`aspect`), hry T: naklání se k hráči na tahu (4.8). Sirky leží uprostřed v mřížce po 5,
  hlavičky střídavě nahoru a dolů, takže hromádka je středově souměrná a oba ji vidí stejně. Nic se neotáčí.
- Hráč na tahu ťuká na sirky na stole (výběr 1 až `min(maxTake, left)`, další ťuk na vybranou ji pustí), tah potvrdí
  tlačítkem ✓ ve své zástěře. Sebrané sirky odjedou k jeho hraně.
- Vyhraná kola: řada `roundsToWin` koleček u hrany každého hráče (v jeho barvě) a číslo v jeho zástěře.
- Skrytá informace žádná.

## Sloty

Žádné: sirky, stůl i počítadlo kol kreslí kód (L0) z `design/tokens.json` (`card.prop`, `card.ball`, `board.*`).
Avatar v zástěře: zástupný kruh týmu.

## Průvodce

Sova (deskovky a logika, 5.1). Důvody nápovědy: `threat` (zbude soupeři jediná sirka), `safe` (soupeři zbude prohraná
hromádka `4n + 1`), `generic` (prohraná pozice, bere 1). Nápověda rovnou vybere doporučené sirky; potvrdit musí hráč.

- **Tutoriál** (`content/games/sirky/tutorial.yaml`, adaptér `SirkyTutorial` nad `SirkyTable`, převzatá pravidla
  beze změny): setup `{left, turn, a, b}` (`a`/`b` vyhraná kola), demo a expect `{by, take}`. Kroky: braní 1–3 sirek
  (ukázka), tvůj tah (zkus), nech soupeři poslední sirku (zkus), trik s pěti sirkami (zkus).
- **Komentáře** (`comments.yaml`): `threatened`, `missed.last`, `nearWin`, `won`, `draw`; hra volá
  `shellEvents(rules.events(…))` po každém tahu.
- **Fér hra** (table.md 4.9, druh `board` podle katalogu): sirky jsou společná hromádka, soupeři nejde žádnou
  „ubrat" a jiný počet do tahu by měnil převzatá pravidla GTT. Proto nic navíc; platí obecné nápovědy bez omezení
  z `TableShell`. Dřívější záměr „slabší bere až o 1 sirku víc" se nedělá. Pravidla beze změny (verze 2).
