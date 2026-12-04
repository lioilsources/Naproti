# Vrhcáby

**version: 1** · engine `board` · tahy `turns` · vektory `vectors/vrhcaby.json`

## Účel

Klasické vrhcáby (backgammon) pro dva: každý hodí dvěma kostkami a posouvá kameny po 24 bodech do svého domova, pak
je vyvede z desky. Kdo první vyvede všechny kameny, vyhrává. Partie 5–10 minut, věk 8+; junior s 8 kameny je kratší.

**Varianta pravidel (OVĚŘ ve dvou zdrojích, 5.4):** česká pravidla vrhcábů a anglická pravidla *backgammon*
(Wikipedia, bkgm.com) se shodují v rozestavení, směru, bráně (bar), vyhazování, vyvádění, povinnosti použít obě kostky
(a větší, když jde jen jedna) a čtyřech tazích při dublu. Zvoleno: **bez zdvojovací kostky**, **bez gammonu
v počítání** (gammon dává jen 3. hvězdu), **úvodní hod není**: rozlosování dělá UI a sedadlo A hodí normálně
oběma kostkami, dublet je dovolen.

## Config

`content/tuning.yaml` → `games.vrhcaby`; ve vektoru `{junior, aiErrorPct, aiReplies, aiNodes}` a volitelně `setup`.

- `junior` (bool): 8 kamenů místo 15 (rozestavení níže). Telefon i tablet stejně: 12 bodů na šířku desky, body jsou
  úzké (~25 dp na 360 dp), ale dotyk bere celý sloupec bodu v půlce desky (≈ 25 × 150 dp).
- `setup` (jen vektory a testy): `{points: [24 čísel], bar: [a, b], off: [a, b]}` místo základního rozestavení.
- Jen pro UI: `time_cap_s` (600), `move_ms` (jízda kamene), `pass_ms` (oznámení „nemáš tah"), `ai_think_s`.

## Stav

```
{ points, bar, off, dice, rolled, turn, turns, over, winner, rng }
```

- `points`: 24 celých čísel, index 0–23 = bod 1–24 z pohledu A. Kladné = počet kamenů A, záporné = kameny B.
  A táhne od 23 k 0, domov A = 0–5. B táhne od 0 k 23, domov B = 18–23.
- `bar: [a, b]` vyhozené kameny, `off: [a, b]` vyvedené kameny.
- `dice`: zbývající hodnoty k použití (dublet = 4×), prázdné = hráč na tahu ještě nehodil.
  `rolled`: poslední hod `[k1, k2]` (pro kreslení, zůstává i po předání tahu), na začátku `[]`.
- `turns`: počet dokončených tahů obou hráčů. `winner`: `""` za hry, pak `"a"`, `"b"` nebo `"draw"`.
- Start (body z pohledu A, B zrcadlově `index → 23 − index`): A 2 kameny na indexu 23, 5 na 12, 3 na 7, 5 na 5.
  Junior: A 2 na 23, 3 na 12, 3 na 5 (B 2 na 0, 3 na 11, 3 na 18). `turn = "a"`, `rng = Prng(seed).state`.
- Nic není skryté; `view` vynechá jen `rng`.

## Akce

- `{"by": s, "op": "roll"}` – jen když je `s` na tahu a `dice` je prázdné.
- `{"by": s, "op": "move", "from": f, "to": t, "die": d}` – jeden kámen o jednu kostku `d`.
  `from` 0–23 nebo **24 = bar**, `to` 0–23 nebo **25 = ven** (vyvedení).
- `{"by": "timeout"}`. Ve vektoru `{"by": s, "level": L}` = akce AI (hod nebo tah).

`legalActions`: před hodem jen `roll`; po hodu tahy seřazené podle `from`, pak `die` vzestupně.

## Průběh

**Hod:** `k1 = 1 + rng.nextInt(6)`, pak `k2 = 1 + rng.nextInt(6)` (stavový `rng`, jiná volání nejsou). `rolled = [k1, k2]`,
`dice = [k1, k2]`, při dubletu `[k, k, k, k]`. Když hráč nemá žádný legální tah, tah hned přejde (viz Předání).

**Krok kostkou `d`** (A: cíl `from − d`, z baru `24 − d`; B: cíl `from + d`, z baru `d − 1`):

1. Má-li hráč kámen na baru, smí jen vstoupit z baru.
2. Cílový bod nesmí mít 2 a více soupeřových kamenů. Jediný soupeřův kámen (blot) se vyhodí na soupeřův bar.
3. Vyvedení (cíl mimo desku): jen když jsou všechny hráčovy kameny v jeho domově a žádný na baru; buď přesně
   (A cíl −1, B cíl 24), nebo vyšší kostkou, když na vzdálenějších bodech domova (A index > from, B index < from)
   žádný jeho kámen není.

**Povinnost:** `M` = nejvyšší počet kostek, které jde v tomto tahu použít (prohledají se všechna pořadí). Legální je jen
krok, po kterém jde použít ještě `M − 1` kostek. Když `M = 1` a zbývají dvě různé kostky, musí se hrát větší, pokud
jde; jinak menší.

**Předání:** po kroku, který spotřeboval poslední kostku, nebo když zbylé kostky nejde použít: `dice = []`,
`turn` přejde, `turns += 1`. Po hodu bez tahu stejně.

## Konec a výsledek

- Hráč, který nemá kámen na desce ani na baru, vyhrál (hned po kroku).
- `timeout`: vyhrává menší počet ok (pips; A: index + 1, B: 24 − index, bar 25); shoda = remíza.
- `{winner, score: {a, b}, stars, turns}`: `score` = počet vyvedených kamenů. `stars` pro A: výhra vyvedením všech kamenů, kdy B nevyvedl nic
  (gammon) 3, jiná výhra (i na čas) 2, remíza 1, prohra 0.

## AI

Hraje se celý tah: AI vyjmenuje všechna koncová rozestavení tahu (pořadí podle `legalActions`, první cesta ke stejnému
rozestavení vyhrává) a vrátí první krok cesty k nejlepšímu. Před hodem vrací `roll` (bez volání `ai`).
Jen jeden legální krok → ten, bez volání `ai`. Jinak nejdřív `ai.nextInt(100) < aiErrorPct[L-1]` → náhodný krok
`ai.nextInt(n)`.

Hodnocení `e(pozice, já)` v celých číslech: všechny moje kameny venku `+100000`, soupeřovy `−100000`; jinak
`4 × (oka soupeře − moje oka) + 15 × (soupeř na baru − já na baru)`; za každý můj bod se ≥ 2 kameny `+5`, v domově
`+10`; za každý můj blot podle nejbližšího soupeřova kamene (i z baru), který na něj může dojít: do 6 ok `−12`, do 12
`−6`, dál `−2`, žádný `0`.

- Úrovně 1–3: 1 tah dopředu, liší se jen chybou `aiErrorPct` (default `[40, 20, 8, 0, 0]`).
- Úrovně 4–5: `aiReplies` (default `[0, 0, 0, 2, 5]`) nejlepších kandidátů se prověří odpovědí soupeře: pro všech 21
  hodů (dublet váha 1, jinak 2) jeho nejlepší koncové rozestavení podle `e(·, soupeř)`; hodnota kandidáta je
  `−Σ váha × nejlepší`. Rozpočet `aiNodes` (20 000) hodnocení na krok včetně 1. kola; kandidát, jehož prověrka se do
  rozpočtu nevejde, se nepočítá. Vyhrává nejlepší prověřený, bez prověrek nejlepší podle 1. kola; shoda = dřívější.

Nápověda: úroveň `ai.hint_level` s proudem `seatAiPrng(seed XOR turns, sedadlo)`, jen po hodu.

## Události

Hod: 1. `rolled` (sedadlo, `detail`: `special` dublet, `high` součet ≥ 9, `low` součet ≤ 4, jinak bez detailu);
2. bez tahu `blocked` (sedadlo soupeře, který blokuje) a `turnPassed` (další sedadlo).

Krok: 1. `moved` (`pieces: [from]`, `cells: [from, to]`); 2. `captured` při vyhození (`cells: [to]`);
3. `scored` při vyvedení (`cells: [from]`); 4. `nearWin`, když po vyvedení zbývá hráči na desce 1–2 kameny;
5. `won` po konci, jinak `turnPassed` při předání tahu.

`timeout`: `won` (sedadlo) nebo `draw`.

## Naproti

- Deska leží napříč stolem: horní řada bodů 13–24 (z pohledu A) míří od hrany B, dolní 1–12 od hrany A. Domov A je
  vpravo dole (u A), domov B vpravo nahoře (u B, pro B vlevo blízko). Bar je svislý pruh uprostřed, žlábek pro vyvedené
  kameny vpravo (A dole, B nahoře). Při `flip` (začíná horní hráč) se celá deska kreslí otočená o 180°.
- Kameny jsou kotouče v barvách týmů kreslené kódem (L0), shora, neotáčí se. Kostky d6 s tečkami (`dice_kit`) leží ve
  středním pruhu pravé půlky, neotáčí se; hod jen dojede na stěny, které určila pravidla.
- Deska se naklání k hráči na tahu (4.8). Hod: ťuk na stůl nebo tlačítko s kostkou v zástěře. Tah: ťuk na kámen
  (bod nebo bar), pak na cíl (bod nebo žlábek). Skrytá informace žádná.

## Sloty

Kameny: 9.2 dává vrhcábům `pawn` obou týmů; v M2 jsou kameny kotouče L0 v barvách týmů (kámen s portrétem `pawn`
přijde se světem). Kostky: `dice` materiál světa, d6 (10).

## Průvodce

Sova. Důvody nápovědy: `capture` (vyhození), `score` (vyvedení), `block` (nový bod se 2 kameny), `safe` (ubude blotů),
`risk` (přibude blot na dostřel 6), `develop` (vstup z baru), jinak `generic`.

- **Tutoriál** (`content/games/vrhcaby/tutorial.yaml`, adaptér `VrhcabyTutorial`): setup `{a, b, bar, off, dice, turn}`
  (`a`/`b` jeden index bodu za každý kámen, bez nich základní rozestavení; `dice` je už hozený hod, takže je každý krok
  deterministický a nehází se), demo a expect `{by, from, to, die}`. Kroky: kámen jde podle kostky (ukázka), tvůj tah
  (zkus), vyhození blotu na bar (zkus), vyvedení (zkus). Platí i pro junior variantu.
- **Komentáře** (`comments.yaml`): `rolled.special`, `captured`, `scored`, `nearWin`, `won`; hra volá
  `shellEvents(rules.events(…))` po každém hodu a kroku.
- **Fér hra** (table.md 4.9): katalog řadí hru k enginu `board`, druh je `board`. Ubrat soupeři kameny pravidla
  nedovolí: vyhrává, kdo první vyvede všechny, takže by méně kamenů soupeři pomohlo. Proto nic navíc (hod navíc
  z řádku `dice` patří jen enginu `dice`); platí obecné nápovědy bez omezení a vrácení tahu bez potvrzení
  z `TableShell`. Pravidla beze změny (verze 1).
