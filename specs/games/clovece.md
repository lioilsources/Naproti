# Člověče, nezlob se

**version: 1** · engine `board` · tahy `turns` · vektory `vectors/clovece.json`

## Účel

Dva hráči honí své figurky kolem kříže z domečku do cíle; házejí jednou kostkou d6, šestka nasadí figurku a hází se
znovu, kdo dojde na pole soupeře, pošle ho zpátky domů. Plná verze 4 figurky (asi 10 minut), krátká 2 figurky
(asi 5 minut). Věk 5+.

**Varianta pravidel (OVĚŘ ve dvou zdrojích, 5.4):** česká „Člověče, nezlob se" (pravidla na krabici, cs Wikipedie)
a německá *Mensch ärgere dich nicht* (de/en Wikipedie) se shodují: dráha 40 polí, 4 cílová pole, nasazení na šestku,
po šestce hod navíc, vyhození doskokem, do cíle přesně, tři pokusy o šestku, když nejde táhnout. Liší se domácími
pravidly; zvoleno pro děti:

- nasazení ani uvolnění startu **nejsou povinné** – hráč si vybere kteroukoli táhnoucí figurku;
- v cíli se smí **přeskakovat** vlastní figurky, jen ne stoupnout na ni;
- do cíle se jde **přesně**, přehoz se nevrací (hod, který nikam nevede, propadne);
- nejvýš **3 šestky** za sebou: i třetí šestka táhne, ale další hod už není;
- pole startu není bezpečné.

Hrají vždy dva hráči naproti sobě (sedadla A a B), kříž se kreslí celý, ale zbylé dvě barvy jsou prázdné.

## Config

`content/tuning.yaml` → `games.clovece`; ve vektoru `{figures, maxSixes, tries, aiErrorPct, aiSafetyFrom}` a volitelně
`start`.

- `figures` – 4 (plná, `figures`) nebo 2 (krátká, `figures_short`); UI volí přepínačem hry, default plná.
- `maxSixes` (3) – šestek za sebou s hodem navíc; `tries` (3) – pokusy o šestku, když jinak nejde táhnout.
- `aiErrorPct` – pravděpodobnost náhodného tahu na úrovni 1–5; `aiSafetyFrom` (3) – od této úrovně AI hlídá nebezpečí.
- `start` – jen pro testy a tutoriál: `{a: [...], b: [...]}` počáteční postup figurek (viz Stav).
- Jen pro UI: `time_cap_s` (600), `step_ms` (krok figurky po dráze).

Deska je mřížka 11 × 11; na telefonu 360 dp má pole 32 dp, dotyk se proto přichytí k nejbližší táhnoucí figurce
(nebo kostce). Tablet stejně, větší.

## Stav

```
{ a, b, turn, phase, roll, sixes, tries, plies, over, winner, rng }
```

- `a`, `b`: postup figurek sedadla (pole délky `figures`): `-1` domeček, `0..39` dráha počítaná od vlastního startu,
  `40..43` cílová pole (43 je nejhlubší).
- Absolutní pole dráhy: `(postup + posun) mod 40`, posun A = 0, B = 20. Start A je absolutní pole 0, start B 20.
- `turn` `"a"|"b"`, `phase` `"roll"` (čeká se na hod) nebo `"move"` (vybírá se figurka), `roll` poslední hozené číslo
  (0 před prvním hodem), `sixes` šestky v tomto tahu, `tries` neúspěšné pokusy o šestku v tomto tahu, `plies` počet
  provedených akcí. `winner` `""` za hry, pak `"a"`, `"b"` nebo `"draw"`. Nic není skryté; `view` vynechá jen `rng`.
- `rng`: na začátku `Prng((seed XOR 0x2C1E7E5) mod 2^32)` (oddělené od rozlosování, které bere `Prng(seed)`); `init`
  z něj nic nebere. Začíná `a`.

Mřížka (souřadnice A, řádek 0 u B, buňka `r × 11 + c`): dráha jde od startu A `(10,4)` nahoru, doleva, nahoru, doprava
… po směru hodinových ručiček kolem středu; pole 39 je `(10,5)`. Cíl A je `(9,5)…(6,5)`, domeček A `(8,1) (8,2) (9,1)
(9,2)`, kostka A v pravém dolním rohu. Všechno B je otočené o 180° (`buňka → 120 − buňka`).

## Akce

`{"by": s, "op": "roll"}`, `{"by": s, "op": "move", "piece": i}` (`i` index figurky sedadla), `{"by": "timeout"}`.
Ve vektoru `{"by", "level"}` = akce AI. Ve fázi `roll` je jediná legální akce hod.

Legální tahy pro hod `v` (pořadí podle indexu figurky):

- figurka v domečku: jen při `v = 6` na postup 0, když tam nestojí vlastní figurka; nabízí se jen první figurka
  z domečku (ostatní by udělaly totéž);
- figurka na dráze nebo v cíli: na `postup + v`, když je to nejvýš 43 a nestojí tam vlastní figurka.

## Průběh

**Hod** (`roll`): `v = rng.nextInt(6) + 1` (jediné volání rng za akci). `sixes += 1` při `v = 6`. Před hodem se zjistí
`jenSestka` = hráč nemá tah pro žádné `v` z 1–5.

1. Je-li tah pro `v`: `phase = move`.
2. Jinak (hod propadl): je-li `v = 6` a `sixes < maxSixes`, hází znovu (`tries = 0`); jinak je-li `jenSestka`
   a `tries + 1 < tries(config)`, hází znovu s `tries += 1`; jinak tah přejde.

**Tah** (`move`): figurka jde na nový postup. Stojí-li na tom absolutním poli dráhy figurka soupeře, vrací se do
domečku (`-1`). Má-li hráč všechny figurky v cíli, konec. Jinak při `roll = 6` a `sixes < maxSixes` hází znovu
(`tries = 0`), jinak tah přejde.

**Přechod tahu**: `turn` druhý, `phase = roll`, `sixes = tries = 0`. Každá akce zvýší `plies`.

## Konec a výsledek

Vyhrává, kdo má první všechny figurky v cíli. `timeout` (časový strop měří UI) ukončí hru: víc figurek v cíli, pak
větší součet `postup + 1`, jinak remíza.

`{winner, score: {a, b}, stars, plies}`: `score` = figurky v cíli. `stars` pro A: výhra, když B nemá v cíli nic, 3;
jiná výhra 2; remíza 1; prohra 0.

## AI

Ve fázi `roll` hod, s jediným tahem ten tah – v obou případech bez čerpání z proudu AI. Jinak
`ai.nextInt(100) < aiErrorPct[L−1]` → náhodný tah `ai.nextInt(n)`; jinak tah s nejvyšším skóre (shoda → první):

- vyhození +1000, vstup do cíle (`postup ≥ 40`) +600, nasazení +400, plus cílový postup (táhne se vedoucí figurkou);
- od úrovně `aiSafetyFrom`: figurka utíká z ohrožení +200, cíl v ohrožení −150.

Ohrožené pole dráhy: soupeřova figurka na dráze stojí 1–6 polí za ním (a nepřešla by do svého cíle), nebo je to start
soupeře a soupeř má figurku v domečku. Cílová pole ohrožená nejsou. Rozpočet je triviální (nejvýš 4 tahy).
Nápověda: úroveň `ai.hint_level` s proudem `seatAiPrng(seed XOR plies, sedadlo)`.

## Události

Hod:

1. `rolled` – sedadlo, `detail` `special` (6), `high` (4–5), `low` (1–3)
2. když hod propadl: `missed` – sedadlo
3. když tah přešel: `turnPassed` – sedadlo na tahu

Tah (id figurky: A `i`, B `4 + i`; `cells` jsou buňky mřížky v souřadnicích A):

1. `moved` – sedadlo, `pieces: [id]`, `cells: [odkud, kam]`
2. `captured` – sedadlo, `pieces: [id oběti]`, `cells: [kam]` (souboj figurek, 7.3)
3. `scored` – figurka vstoupila do cíle, `pieces: [id]`
4. `nearWin` – po `scored`, když hráči zbývá poslední figurka mimo cíl
5. `won` (sedadlo) po konci, jinak `turnPassed`, když tah přešel (při hodu navíc nic)

`timeout`: `won` nebo `draw`.

## Naproti

- Kříž shora bez textu, naklání se k hráči na tahu (4.8); během hodu navíc se nehoupe. Figurky stojí čelem k majiteli.
- Každý hráč má svou kostku v pravém rohu u své hrany; hází ťuknutím na ni nebo tlačítkem v zástěře. Kostka d6
  s tečkami se neotáčí (4.2), padlé číslo se ukáže v obou zástěrách. Hodnotu určují pravidla, animace jen dojede.
- Figurku vybere ťuknutí; přichytí se k nejbližší táhnoucí figurce. Rozlosování a odveta jako u dámy.
- Skrytá informace žádná.

## Sloty

`pawn` obou týmů (9.2), kostka `d6` ze světa (10). L0 je zástupná figurka a kostka kreslená kódem.

## Průvodce

Sova. Důvody nápovědy: `capture` (vyhození), `score` (do cíle), `develop` (nasazení), `safe` (útěk z ohrožení), `risk`
(cíl v ohrožení), `generic` (hod a ostatní).

- **Tutoriál** (`content/games/clovece/tutorial.yaml`, adaptér `CloveceTutorial`): setup `{a, b, roll, turn}` (postup
  figurek jako config `start`, `roll` je už hozené číslo, krok je ve fázi `move` a deterministický), demo a expect
  `{by, piece}`. Kroky: šestka nasadí figurku (ukázka), tvůj tah (zkus), vyhození (zkus), do cíle (zkus). Platí
  i pro krátkou hru se 2 figurkami.
- **Komentáře** (`comments.yaml`): `rolled.special`, `captured`, `scored`, `nearWin`, `won`; hra volá
  `shellEvents(rules.events(…))` po každém hodu a tahu, věta Režiséra jde přes `guideCommentLine`.
- **Fér hra** (table.md 4.9): katalog řadí hru k enginu `board`, druh je `board`. Ubrat soupeři figurky pravidla
  nedovolí: vyhrává, kdo má první všechny v cíli, takže by méně figurek soupeři pomohlo. Proto nic navíc (hod navíc
  z řádku `dice` patří jen enginu `dice`); platí obecné nápovědy bez omezení z `TableShell`. Pravidla beze změny
  (verze 1).
