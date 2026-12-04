# Závod šneků

**version: 1** · engine `dice` · tahy `turns` · vektory `vectors/sneci.json`

## Účel

Šest barevných šneků závodí přes stůl. Každý hráč si na začátku vybere dva; pak se střídá v hodu barevnou kostkou
a padlá barva posune svého šneka o jedno pole. Vyhrává, čí šnek doleze první. Čistá náhoda kromě výběru, věk 5+,
partie 2–4 minuty.

**Varianta pravidel (OVĚŘ ve dvou zdrojích, 5.4):** klasická dětská závodní hra se šesti šneky a barevnou kostkou
(hráči si tipují šneka, vyhrává první v cíli) a rodinná varianta „každý si vybere své šneky" se shodují v jádru:
barevná kostka, padlá barva = jeden krok, vyhrává první šnek v cíli. Liší se v tom, zda šneci patří hráčům,
a v délce dráhy. Zvoleno: **dva šneci na hráče, výběr hadem A, B, B, A**, dva šneci zůstanou volní (běží
taky, ale nikomu nepatří), dráha `length` polí. Aby výběr něco znamenal, stojí šneci na startu rozházeně
o 0 až `head` polí (losuje `rng`); `head: 0` = všichni na startu.

## Config

`content/tuning.yaml` → `games.sneci`; ve vektoru `{length, head}`.

- `length`: počet kroků od startu do cíle, 4–20 (default 8). Pole `0` je start, `length` cíl.
- `head`: největší náskok na startu, `0 ≤ head ≤ length − 2` (default 1).
- `time_cap_s` (300) a časování (`step_ms`, `pick_ms`) jsou jen v ladění, pravidla je neznají.
- Junior varianta není potřeba (jediné rozhodnutí je výběr). Telefon i tablet mají stejnou dráhu, jen větší.

## Stav

```
{ pos: [6], owner, turn, plies, last, over, winner, rng }
```

- `pos`: pole šneků 0–5 (pořadí barev kostky: `lane1` až `lane6` v tokenech).
- `owner`: řetězec 6 znaků, `a` / `b` = šnek sedadla, `.` = volný.
- `last`: poslední padlá stěna 1–6 (stěna `k` = šnek `k − 1`), `0` před prvním hodem.
- `winner`: `""` za hry, pak `"a"`, `"b"` nebo `"draw"`. Nic není skryté; `view` vrací stav bez `rng`.
- Výběr trvá, dokud nemají oba hráči po dvou šnecích (4 znaky v `owner`).

## Akce

`{"by": "a"|"b", "op": "pick", "snail": i}`, `{"by": "a"|"b", "op": "roll"}` a `{"by": "timeout"}`.
Ve vektoru `{"by": "a"|"b", "level": L}` = tah AI.

- Výběr: smí sedadlo na tahu, šnek `i` musí být volný. Pořadí `legalActions`: podle `i` vzestupně.
- Hod: smí sedadlo na tahu po skončení výběru; je to jeho jediná legální akce.

## Průběh

Start: `r = Prng(seed)`, dvakrát `r.nextU32()` naprázdno (malé seedy dávají malá první čísla), pak pro šneky 0–5
po řadě `pos[i] = r.nextInt(head + 1)`, `rng = r.state`, `owner = "......"`, `turn = "a"`.

Výběr `k`-tého šneka (`k` = 0–3): šnek dostane majitele, tah přejde podle pořadí A, B, B, A; po čtvrtém výběru
hází `a`. `plies += 1`.

Hod sedadla na tahu:

1. `r = Prng(rng)`, `face = 1 + r.nextInt(6)`, `rng = r.state`, `last = face`, šnek `i = face − 1`.
2. Je-li `pos[i] < length`, šnek popoleze o jedno pole. Šnek v cíli stojí (hod propadne).
3. `plies += 1`. Došel-li do cíle šnek s majitelem, jeho majitel vyhrává. Jinak tah přejde na soupeře.

Volný šnek v cíli nic nerozhoduje, závod běží dál. Partie je konečná jen pravděpodobnostně, proto časový strop.

## Konec a výsledek

- Šnek s majitelem v cíli → vyhrává jeho majitel.
- `timeout` (UI po `time_cap_s`): pozice šneků každého sedadla seřazené sestupně se porovnají lexikograficky
  (nejdál, pak druhý; chybějící šnek = `−1`). Vyšší vyhrává, shoda = `draw`.

`{winner, score: {a, b}, stars, plies}`: `score` = pole nejdál došlého šneka sedadla (`0` bez šneka).
`stars` pro sedadlo A: výhra 3, remíza 2, prohra 1.

## AI

Hod: jediná akce, proud AI se nepoužije. Výběr (vždy právě jedno volání proudu AI):

- úroveň 1: `ai.nextInt(počet volných)` → volný šnek v pořadí `legalActions`;
- úrovně 2–5: volní šneci s největším `pos`, z nich `ai.nextInt(počet)` v pořadí indexů.

Nápověda: ve výběru ukáže šneka úrovně 5 (důvod `generic`, věta `sneciHintPick`), při hodu kostku
(`sneciHintRoll`).

## Události

- Výběr: `moved` – sedadlo, `pieces: [i]`, `detail: "pick"`; pak `turnPassed` (další, kdo vybírá nebo hází).
- Hod, v tomto pořadí:
  1. `rolled` – sedadlo, `pieces: [i]`
  2. `moved` – `seat` = majitel šneka (u volného chybí), `pieces: [i]`, `cells: [odkud, kam]`; jen když šnek popolezl
  3. `nearWin` – majitel, `pieces: [i]`, když šnek s majitelem stojí teď na `length − 1` a předtím ne
  4. `won` (majitel) po konci; jinak `turnPassed` (soupeř)
- `timeout`: `won` (vede) nebo `draw`.

## Naproti

- Dráha leží napříč stolem: šest vodorovných pruhů (šnek 0 nahoře), start vlevo, cíl vpravo z pohledu A. Oba hráči
  ji vidí z boku a nic se neotáčí ani při `flip`; šnek leze vodorovně.
- Každé sedadlo má u své hrany vpravo svou barevnou kostku (B tedy vlevo nahoře). Stůl se naklání k hráči na tahu.
- Výběr: ťukni kamkoli do pruhu volného šneka. Hod: ťukni na svou kostku (`SeatPointerRouter`, `TurnTouch`).
  Barevná kostka nemá číslice, takže se neotáčí. Výsledek dojede na stěnu z pravidel, šnek pak popoleze.
- Šnek s majitelem nese na ulitě terčík barvy týmu a jeho pruh má na startu praporek téže barvy.
  Skrytá informace žádná. Pauza a výsledek ve dvou kopiích.

## Sloty

Šneci jsou zatím kresba kódem (L0) v šesti barvách ulit (`design/tokens.json` → `color.sneci.lane1–6`);
role `racer` ze světa (9.2, 6 barev ulity) přijde, až ji dodá @L40S. Dráha, praporky a kostka jsou kresba kódem.

## Průvodce

Sova. V sólu hraje sedadlo B: po `ai.think_ms` vybere (úroveň z Galerie) nebo hodí. Tutoriál není (výběr a hod
jsou jediné akce). Handicap (8.4, dice: hod navíc) přijde s M5.
