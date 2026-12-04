# Mankala

**version: 2** · engine `board` · tahy `turns` · vektory `vectors/mankala.json`

## Účel

Kalaha 2 × 6: každý hráč má u své hrany šest důlků a na konci řady svou kalahu (domeček). Hráč nabere všechny
kamínky z jednoho svého důlku a rozsévá je po jednom proti směru hodinových ručiček; vyhraje, kdo má na konci víc
kamínků doma. Partie 4–6 minut, věk 6+.

**Varianta pravidel (OVĚŘ ve dvou zdrojích, 5.4):** anglická Wikipedie (*Kalah*) a česká Wikipedie (*Kalaha*) se
shodují v rozsevu proti směru hodinových ručiček s přeskočením soupeřovy kalahy, v tahu navíc za poslední kamínek
ve vlastní kalaze a v braní do prázdného vlastního důlku. Liší se, (1) jestli se bere i proti prázdnému důlku a
(2) komu patří zbylé kamínky na konci. Zvoleno: (1) bere se jen proti neprázdnému důlku (jinak kamínek zůstane
ležet), (2) když jedna strana nemá v důlcích nic, druhý hráč si své zbylé kamínky odnese do své kalahy (Kalah podle
anglické Wikipedie). Začíná sedadlo A (rozlosování dělá UI).

## Config

`content/tuning.yaml` → `games.mankala`; ve vektoru `{stones, aiDepth, aiErrorPct, aiNodes, starMargin}` a volitelně
`{fewerA, fewerB}` (v2).

- `stones`: kamínků v důlku na začátku, 4 (`stones_junior` 3 = junior varianta, kratší partie).
- `fewerA`, `fewerB` (v2, default 0): Fér hra. O tolik kamínků méně má na začátku **každý** důlek sedadla A (B);
  v důlku zůstane aspoň 1 kamínek. Pravidla jinak beze změny (konec, braní i hodnocení počítají se skutečnými počty).
- Jen pro UI: `time_cap_s` (480), `aspect` (poměr stolu šířka / výška), `sow_ms` (let jednoho kamínku),
  `take_ms` (braní a odnesení na konci).
- Telefon i tablet stejně: řada má 8 sloupců (6 důlků a 2 kalahy), na 360 dp je sloupec 45 dp.

## Stav

```
{ pits, turn, plies, over, winner, rng }
```

- `pits`: 14 celých čísel v souřadnicích sedadla A. `0–5` důlky A zleva doprava (z pohledu A, u spodní hrany),
  `6` kalaha A (vpravo), `7–12` důlky B zprava doleva (u horní hrany, z pohledu B zleva doprava), `13` kalaha B
  (vlevo). Protější důlek k `i` je `12 − i`. Deska je středově souměrná: B vidí svou řadu stejně jako A.
- `turn` `"a"`|`"b"`, `plies` počet tahů, `winner` `""` za hry, pak `"a"`, `"b"` nebo `"draw"`.
- `rng`: stav PRNG ze seedu; pravidla ho nevolají (hra nemá náhodu), zůstává kvůli kontraktu. Nic není skryté.

## Akce

`{"by": "a"|"b", "pit": i}` – `i` je vlastní neprázdný důlek (A: 0–5, B: 7–12). `{"by": "timeout"}`.
Ve vektoru `{"by": "a"|"b", "level": L}` = tah AI. Pořadí `legalActions`: `pit` vzestupně.

## Průběh

1. Hráč vezme všech `n` kamínků z důlku `i` (důlek je prázdný) a klade je po jednom do dalších polí
   `i + 1, i + 2, …` (mod 14), soupeřovu kalahu přeskočí. Při `n ≥ 13` dostane i výchozí důlek kamínek.
2. Poslední kamínek ve vlastní kalaze → **tah navíc** (`turn` se nemění).
3. Poslední kamínek ve vlastním důlku, který byl prázdný, a protější důlek není prázdný → **braní**: ten kamínek
   i všechny z protějšího důlku jdou do vlastní kalahy.
4. Jinak přejde tah na soupeře. `plies += 1` po každém tahu.
5. **Konec**: po tahu je jedna strana (všech šest důlků jednoho hráče) prázdná. Druhý hráč přesune všechny kamínky ze
   svých důlků do své kalahy (odnesení). Pak se počítají kalahy.
6. `timeout`: každý si odnese kamínky ze svých důlků (jako odnesení na konci) a počítají se kalahy.

Strop délky partie drží UI (`time_cap_s` → `timeout`).

## Konec a výsledek

`{winner, score: {a, b}, stars, plies}`: `score` = kamínky v kalahách. Víc vyhrává, stejně = `draw`.
`stars` pro sedadlo A: výhra o aspoň `starMargin` kamínků 3, jiná výhra 2, remíza 1, prohra 0.

## AI

Minimax s ořezáváním alfa-beta a postupným prohlubováním do hloubky `aiDepth[L-1]` (1, 2, 4, 6, 8 tahů; tah navíc je
další úroveň stromu se stejným hráčem); rozpočet `aiNodes` uzlů (default 20 000) na tah. Platí nejlepší tah poslední
hloubky, která se prohledala celá; další hloubka začíná tímto tahem. Hodnocení z pohledu A:

- konec: `±(1000 + |rozdíl kalah|)` pro vítěze, remíza 0;
- jinak `4 × (kalaha A − kalaha B) + (kamínky v důlcích A − kamínky v důlcích B)`.

Hodnocení je souměrné (B minimalizuje), takže `aiAction` hraje za kterékoli sedadlo na tahu. Před hledáním
`ai.nextInt(100) < aiErrorPct[L-1]` → náhodný legální tah `ai.nextInt(n)`. Shodné hodnoty → první v pořadí
prohledávání (nejlepší tah předchozí hloubky, pak `legalActions`). Nápověda: úroveň `ai.hint_level` s čerstvým
proudem `seatAiPrng(seed XOR plies, sedadlo)`.

## Události

1. `moved` – sedadlo, `pieces: [i]`, `cells` = pole, kam padly kamínky, v pořadí rozsevu (i opakovaně).
2. `captured` – při braní: sedadlo, `pieces: [12 − poslední]`, `cells: [poslední, 12 − poslední]`.
3. `scored` – tah navíc: sedadlo, `cells: [jeho kalaha]`, `detail: extra`.
4. `nearWin` – kalaha tahajícího právě překročila polovinu všech kamínků (výhra je jistá) a hra trvá.
5. `won` (sedadlo) nebo `draw` po konci; jinak `turnPassed` (sedadlo na tahu, po tahu navíc tentýž hráč).
6. `timeout` dává jen `won` / `draw`.

## Naproti

- Stůl je obdélník (`aspect`) shora, bez textu; naklání se k hráči na tahu (4.8). Důlky A leží u spodní hrany,
  důlky B u horní, kalahy na koncích (kalaha každého vpravo od něj). Při prohozených sedadlech (rozlosování, odveta)
  se kreslení otočí o 180° přes `SeatTransform`; deska je středově souměrná, takže každý vidí totéž.
- Tah: ťuk na vlastní neprázdný důlek. Kamínky se rozsévají po jednom (`sow_ms`), braní a odnesení letí do kalahy
  (`take_ms`). Během animace stůl dotyky nepřijímá.
- Skóre (kamínky v kalaze) v zástěře každého hráče; po tahu navíc zástěra řekne „Hraješ znovu".
- Skrytá informace žádná.

## Sloty

`props.stone` (kámen), jinak `props.marble` (kulička) ze světa (9.2): obrázek kamínku. Bez nich kreslí kód (L0)
kulaté kamínky ve čtyřech barvách z `design/tokens.json` (`mankala.*`); důlky a kalahy jsou L0 v barvách `board.*`.
Avatar v zástěře: zástupný kruh týmu.

## Průvodce

Sova (deskovky a logika, 5.1). Důvody nápovědy: `capture` (tah bere), `score` (poslední kamínek doma = tah navíc),
`risk` (po tahu může soupeř hned brát z tvé strany víc než 2 kamínky), `generic`. Nápověda zvýrazní doporučený
důlek.

- **Tutoriál** (`content/games/mankala/tutorial.yaml`, adaptér `MankalaTutorial`): setup `{a, b, stores, turn}`
  (bez `a`/`b` základní rozestavení), demo a expect `{by, pit}`. Kroky: rozsev (ukázka), tah navíc (zkus), braní
  (zkus), konec a odnesení (ukázka).
- **Komentáře** (`comments.yaml`): `captured`, `scored.extra`, `nearWin`, `won`, `draw`; hra volá
  `shellEvents(rules.events(…))` po každém tahu.
- **Fér hra** (table.md 4.9, druh `board`): silnější sedadlo (soupeř zvýhodněného s rozdílem `e = handicapEdge`)
  má v každém důlku o `handicap.board.fewer_pieces[e]` kamínků méně (`fewerA`/`fewerB`, od `e ≥ 2`). Hra to
  počítá po rozlosování podle fyzických sedadel.

## Změny

- 2: config `fewerA`, `fewerB` (Fér hra); bez nich beze změny proti v1. Nový vektor `fair-play-fewer-b`.
