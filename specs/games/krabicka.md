# Zavři krabičku

**version: 2** · engine `dice` · tahy `turns` · vektory `vectors/krabicka.json`

## Účel

Každý hráč má u své hrany krabičku s destičkami 1–9. Hodí dvěma kostkami a sklopí destičky, které dají dohromady
hozený součet; když už žádná kombinace nejde, jeho kolo končí a připíše si součet nesklopených destiček. Po třech
kolech vyhrává menší součet. Sčítání do 12 s trochou plánování, věk 6+, partie kolem 5 minut.

**Varianta pravidel (OVĚŘ ve dvou zdrojích, 5.4):** anglická *Shut the Box* (Wikipedie; pravidla Masters Traditional
Games) a hospodské varianty se shodují v jádru: destičky 1–9, 2×d6, sklápí se libovolná kombinace se součtem hodu,
kolo končí, když žádná nejde, skóre je součet otevřených destiček (méně je lépe). Liší se v tom, zda smí sklopit jen
jedna nebo dvě destičky (podle kostek), a kdy se smí házet jednou kostkou. Zvoleno: **libovolná kombinace** a
**jedna kostka smí, až jsou 7, 8 a 9 sklopené** (klasická volba hráče, ne povinnost). Zavřená krabička se počítá 0
a partie běží dál (nevyhrává hned), aby oba odehráli stejně kol. Ověřeno z paměti obou zdrojů; Ol1n může potvrdit.

## Config

`content/tuning.yaml` → `games.krabicka`; ve vektoru `{tiles, dice, oneDie, rounds, aiErrorPct, extraRolls}`.

- `extraRolls` `[a, b]` (v2, default `[0, 0]`): náhradní hody za tah pro Fér hru, viz „Průběh“ a „Průvodce“.
- `tiles`: počet destiček `n` (krabička má destičky 1…n), 6 až 12.
- `dice`: stěny kostek, jedna nebo dvě kostky, každá d4–d12 (`[6, 6]` = 2×d6). Součet nejvýš 12.
- `oneDie`: u dvou kostek smí hráč hodit jen první kostkou, když žádná otevřená destička není větší než její stěny.
- `rounds`: počet kol (default 3). Kolo = celý tah A, pak celý tah B.
- Varianty (volí se před prvním hodem partie tlačítkem v zástěře hráče na tahu, cyklí, platí i pro odvetu):
  **klasická** 1–9 a 2×d6 (`tiles`, `dice`), **d12** 1–12 a jedna d12 (`d12_tiles`, `d12_dice`),
  **junior** 1–6 a jedna d6 (`junior_tiles`, `junior_dice`).
- `time_cap_s` (480) a časování (`flip_ms`, `pass_ms`) zná jen UI. Telefon i tablet stejně, 12 destiček ve dvou řadách.

## Stav

```
{ open: [[…], […]], score: [a, b], banked: [a, b], shut: [a, b], turn, round, need, dice, plies, over, winner, rng,
  spare: [a, b] }
```

- `spare` (v2): náhradní hody, které sedadlu v jeho tahu zbývají; start `extraRolls`, při předání tahu dostane sedadlo,
  které teď hraje, zpět `extraRolls[sedadlo]`.
- `open[i]`: otevřené (stojící) destičky krabičky sedadla A (`i = 0`) a B (`1`), vzestupně.
- `score`: součet bodů za dohraná kola; `banked`: `score` po posledním celém kole (po tahu B). `shut`: kolikrát kdo
  zavřel krabičku.
- `round`: běžící kolo od 1. `need`: `0` = hráč na tahu hází, jinak součet, který má sklopit.
- `dice`: stěny posledního hodu (`[]` před prvním). `winner`: `""` za hry, pak `"a"`, `"b"` nebo `"draw"`.
- Nic není skryté; `view` vrací stav bez `rng` a přidá `tiles` a `oneDie` (smí teď hodit jednou kostkou).

## Akce

- `{"by": s, "op": "roll", "n": k}` – hod `k` kostkami (`k` = počet kostek, nebo `1` při volbě jedné kostky);
  legální jen při `need == 0`. Pořadí `legalActions`: nejdřív všemi kostkami, pak jednou.
- `{"by": s, "op": "shut", "tiles": [t…]}` – sklopí otevřené destičky (vzestupně, různé) se součtem `need`.
  Pořadí `legalActions`: podle počtu destiček vzestupně, pak podle bitové masky (bit `t−1`) sestupně – tedy
  nejdřív jedna destička, mezi stejně velkými ta s vyššími čísly.
- `{"by": "timeout"}`. Ve vektoru `{"by": s, "level": L}` = tah AI.

## Průběh

Start: `rng = Prng(seed).state`, obě krabičky plné, `turn = "a"`, `round = 1`, `need = 0`.

Hod: `r = Prng(rng)`; pro kostky `i = 0…k−1` `face_i = 1 + r.nextInt(dice[i])`; `rng = r.state`, `dice = [face…]`,
`součet = Σ face`. Existuje-li kombinace otevřených destiček se součtem, `need = součet`. Jinak, má-li sedadlo
`spare[s] > 0`, `spare[s] −= 1` a hází znovu (`need = 0`, tah trvá; v2). Jinak **konec tahu**.

Sklopení: destičky zmizí z `open[s]`, `need = 0`. Je-li krabička prázdná (zavřená), `shut[s] += 1` a **konec tahu**.

Konec tahu sedadla `s`: `score[s] += Σ open[s]`, `need = 0`. Je-li `s = B` a bylo-li to kolo `rounds`:
`banked = score`, partie končí (menší `score` vyhrává, stejné = remíza), `turn` ani krabičky se nemění. Jinak tah
přejde na soupeře a jeho krabička se otevře celá (`open[soupeř] = 1…n`); po tahu B ještě `banked = score`,
`round += 1`. `plies += 1` po každé akci hráče. Partie je vždy konečná.

## Konec a výsledek

- Po kole `rounds` vyhrává menší `score`.
- `timeout` (UI po `time_cap_s`): rozhoduje `banked` (jen celá kola), stejné = remíza.

`{winner, score: {a, b}, stars, rounds, shut: [a, b]}`: `score` = `banked`. `stars` pro A: výhra 3, remíza 2,
prohra se zavřenou krabičkou 2, jinak 1.

## AI

Hodnota krabičky `E(maska)` = očekávaný součet, který na konci tahu zůstane, při nejlepší hře (celá čísla, pevná
řádová čárka ×1024): `E(∅) = 0`; jinak minimum přes legální hody `k` z
`(Σ_součet počet_k(součet) × V) ÷ (počet výsledků k)` (celočíselné dělení), kde `V = min E(maska bez S)` přes
kombinace `S` se součtem, nebo `Σ maska × 1024`, když žádná není. Přesné DP přes podmnožiny (nejvýš 2¹² masek,
rozpočet 3¹² kroků výčtu podmasek), výsledek se pamatuje pro config.

Má-li sedadlo víc než jednu legální akci: `ai.nextInt(100) < aiErrorPct[L−1]` → náhodná `ai.nextInt(počet)`.
Jinak úroveň 2 hraje první legální akci (dvě kostky, nejvyšší destičky), úroveň 3–5 akci s nejmenší `E`
(shoda → první v pořadí `legalActions`). Default `aiErrorPct = [100, 20, 10, 4, 0]` (úroveň 1 je náhodná).
Jediná legální akce proud AI nečerpá. Nápověda: úroveň `ai.hint_level`, proud `seatAiPrng(seed XOR plies, sedadlo)`.

## Události

Hod:

1. `rolled` – sedadlo, `detail`: `high` při nejvyšším součtu kostek, `low` při samých jedničkách, jinak prázdný
2. bez kombinace: `blocked` – sedadlo, `pieces` = zbylé otevřené destičky; pak konec tahu (níže). S náhradním hodem
   (v2) `blocked` s `detail: again` a tah trvá.

Sklopení:

1. `moved` – sedadlo, `pieces` = sklopené destičky
2. zavřená krabička: `scored` – sedadlo, `detail: "shut"`; pak konec tahu
3. jinak `nearWin` – zbyla právě jedna destička a předtím víc

Konec tahu: `won` (sedadlo) nebo `draw`, když partie skončila; jinak `turnPassed` (soupeř). `timeout`: `won`/`draw`.

## Naproti

- Stůl shora: každé fyzické sedadlo má u své hrany svou krabičku (rám a řada destiček, u 12 dvě řady); destičky
  s číslicí jsou otočené k majiteli (B v `naproti` o 180°, `SeatTransform`). Uprostřed tácek s kostkami.
- Stůl se naklání k hráči na tahu (4.8). Hod: ťukni kamkoli na stůl (kostky v tácku svítí). d6 má tečky
  a neotáčí se, d12 s číslicí se natočí k házejícímu (4.2, 10); kostky dojedou na stěny z pravidel.
- Sklápění: ťukáš destičky své krabičky; jdou vybrat jen ty, které patří do nějaké legální kombinace, a když výběr
  dá `need`, akce `shut` odejde sama. Druhé ťuknutí výběr zruší. Destička se sklopí animací (`flip_ms`).
- Volba jedné kostky: tlačítko v zástěře hráče na tahu (jen když `oneDie` smí). Bez kombinace ukáže zástěra
  „Nejde nic sklopit" po dobu `pass_ms`.

## Sloty

Krabičky, destičky a tácek kreslí kód (barvy `design/tokens.json` → `color.krabicka`, kostky `color.dice`, list
kostek ze světa přes `Skin.die`). Figurky nejsou.

## Průvodce

Zajíc (engine dice). V sólu hraje sedadlo B po `ai.think_ms`. Důvody nápovědy: `score` (sklopení zavře krabičku),
jinak `generic` s větou `krabickaHint`.

**Tutoriál** (`content/games/krabicka/tutorial.yaml`, adaptér `KrabickaTutorial`, vždy klasická krabička 1–9 a 2×d6):
1. Zajíc hodí (pevný `rng` 1 dá 4 + 2), 2. hráč sklopí destičky se součtem 6, 3. krabička 1, 2, 3 a hod 6: sklop
všechny (`all`), 4. ukázka: zbyla devítka, hod 1 + 1 nic nesklopí a tah končí. Volba varianty je v tutoriálu skrytá.

**Komentáře** (`comments.yaml`): `scored.shut`, `blocked`, `blocked.again`, `nearWin`, `rolled.high`.

**Fér hra** (8.4, `dice`): zvýhodněné sedadlo má za tah `handicap.dice.extra_rolls[e]` náhradních hodů (config
`extraRolls`, stav `spare`): když hod nejde sklopit, hází znovu místo konce tahu. Zástěra ukáže „Nic nejde sklopit,
ale máš hod navíc“ (`krabickaAgain`) po dobu `pass_ms`.
