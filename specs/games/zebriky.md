# Hadi a žebříky

**version: 1** · engine `board` · tahy `turns` · vektory `vectors/zebriky.json`

## Účel

Závod dvou figurek po klikaté cestě 50 polí do středu stolu: hodíš kostkou a jdeš o tolik polí; pata žebříku tě
vynese nahoru, hlava hada tě sveze dolů. Čistá náhoda pro nejmenší, věk 5+, partie 3–5 minut.

**Varianta pravidel (OVĚŘ ve dvou zdrojích, 5.4):** klasická indická *Moksha Patam* / anglická *Snakes and Ladders*
(1 kostka, žebřík nahoru, had dolů, figurky se neberou, víc figurek na jednom poli) a česká rodinná „Hadi a žebříky"
se shodují v jádru. Liší se v konci (přesný hod, odraz zpět, nebo stačí doběhnout) a v hodu navíc za šestku.
Zvoleno: **stačí doběhnout** (default, nejkratší a nejlaskavější pro malé), odraz zpět jako volba `bounce`;
hod navíc se nehraje (kostky d4/d8 nemají „šestku" a hra má zůstat krátká).

## Config

`content/tuning.yaml` → `games.zebriky`; ve vektoru `{faces, bounce, layouts}`.

- `faces`: kostka `4`, `6` (default) nebo `8` (d4, d6, d8 z `dice_kit`). Volí se před prvním hodem partie tlačítkem
  kostky v zástěře hráče na tahu (d4 → d6 → d8 → d4); volba platí i pro odvetu.
- `bounce`: `false` = stačí doběhnout na pole 50 nebo za něj; `true` = přesah se odrazí zpět (`100 − cíl`).
- `layouts`: seznam rozložení, každé je plochý seznam dvojic `od, kam` (žebřík `od < kam`, had `od > kam`).
  V ladění `layout_1` až `layout_3`, po 4 žebřících a 4 hadech. Rozložení se losuje při `init` (`rng`).
  Platné rozložení: pole 1–49, žádné pole není začátkem dvou skoků, žádný skok nekončí na začátku jiného.
- `time_cap_s` (420) a časování animací (`step_ms`, `jump_ms`) jsou jen v ladění, pravidla je neznají.
- Junior varianta je d4. Telefon i tablet mají stejnou cestu, jen větší.

## Stav

```
{ pos: [a, b], turn, plies, last, layout, over, winner, rng }
```

- `pos`: pole figurky sedadla A a B; `0` = domeček u vlastní hrany (mimo cestu), `1–50` cesta, `50` cíl.
- `last`: poslední padlé číslo (`0` před prvním hodem). `layout`: index rozložení v `layouts`.
- `winner`: `""` za hry, pak `"a"`, `"b"` nebo `"draw"`. Nic není skryté; `view` vrací stav bez `rng`
  a přidá `faces` a `jumps` (dvojice rozložení).

## Akce

`{"by": "a"|"b", "op": "roll"}` a `{"by": "timeout"}`. Ve vektoru `{"by": "a"|"b", "level": L}` = tah AI.
Hráč na tahu má jedinou legální akci: hod.

## Průběh

Start: `r = Prng(seed)`, dvakrát `r.nextU32()` naprázdno (malé seedy dávají malá první čísla a rozložení by bylo
pořád stejné), `layout = r.nextInt(len(layouts))`, `rng = r.state`, obě figurky na `0`, `turn = "a"`.

Hod sedadla na tahu:

1. `r = Prng(rng)`, `face = 1 + r.nextInt(faces)`, `rng = r.state`, `last = face`.
2. `cíl = pos + face`. Je-li `cíl > 50`: bez `bounce` → `50`, s `bounce` → `100 − cíl`.
3. Začíná-li na poli `cíl` skok rozložení, figurka po něm jede na jeho konec (jen jeden skok za hod).
4. `plies += 1`. Figurka na `50` vyhrává. Jinak tah přejde na soupeře.

Figurky se neberou a smějí stát na stejném poli. Partie je konečná jen pravděpodobnostně, proto časový strop.

## Konec a výsledek

- Figurka na poli 50 → vyhrává její sedadlo.
- `timeout` (UI po `time_cap_s`): vyhrává figurka dál na cestě, stejná pole = `draw`.

`{winner, score: {a, b}, stars, plies}`: `score` = pole figurek. `stars` pro sedadlo A: výhra 3, remíza 2,
prohra 1 (čistá náhoda, nikdo neodchází s prázdnou).

## AI

Rozhodovat není co: `aiAction` vrátí hod sedadla na tahu, úroveň ani proud AI nepoužije. Nápověda ukáže
na kostku hráče, důvod `generic` (průvodce řekne „Ťukni na svou kostku").

## Události

Pořadí v jednom hodu:

1. `rolled` – sedadlo, `detail`: `high` při nejvyšší stěně, `low` při jedničce, jinak prázdný
2. `moved` – sedadlo, `pieces: [0|1]` (figurka A nebo B), `cells: [odkud, kam došla]` před skokem;
   `detail: "bounce"`, když se odrazila
3. `promoted` (`detail: "ladder"`) nebo `missed` (`detail: "snake"`) – `cells: [od, kam]`, když jela po skoku
4. `nearWin` – figurka je teď 1 až `faces` polí od cíle a předtím nebyla
5. `won` (sedadlo) po konci; jinak `turnPassed` (soupeř)

`timeout`: `won` (vede) nebo `draw`.

## Naproti

- Cesta je spirála kreslená kódem shora, bez čísel a bez textu: začíná u levého okraje uprostřed, vine se ve třech
  otáčkách po směru hodin a končí cílem uprostřed stolu, takže je stejně čitelná z obou stran a nic se neotáčí.
- Každé sedadlo má u své hrany domeček (z pohledu hráče vlevo) a svou kostku (vpravo). Rozlosování (4.7) jen určí,
  čí figurka je sedadlo A pravidel; cesta se při `flip` neotáčí, domečky a kostky patří fyzickým sedadlům.
- Stůl se naklání k hráči na tahu (4.8). Hod: ťukni na svou kostku (`SeatPointerRouter`, `TurnTouch`).
  d6 má tečky a neotáčí se; d4 a d8 s číslicí se natočí k házejícímu (4.2, 10). Výsledek dojede na stěnu z pravidel.
- Figurka jde pole po poli, po žebříku šplhá, po hadovi sjede; Režisér (7.3) zahraje `promoted` (radost)
  a `missed` (smutek, pot).

## Sloty

Figurky: `pawn` týmu A a `pawn` týmu B ze světa (9.2), L0 je zástupná figurka. Cesta, žebříky, hadi, domečky
a kostky jsou kresba kódem (barvy `design/tokens.json` → `color.zebriky`, `color.dice`).

## Průvodce

Sova. V sólu hraje sedadlo B: po `ai.think_ms` hodí. Důvod nápovědy `generic` s vlastní větou `zebrikyHint`.

- **Tutoriál** (`content/games/zebriky/tutorial.yaml`, adaptér `ZebrikyTutorial`): setup `{pos, turn, face, layout}`,
  demo a expect `{by}`. Hod zůstává hodem pravidel: setup zvolí stav PRNG, jehož příští hod je `face` (1–4, platí pro
  d4, d6 i d8), takže každý krok je deterministický. Rozložení 0 (`layout_1`). Kroky: hod a chůze (ukázka), žebřík
  (zkus), had (ukázka soupeře), doběhnout do cíle (zkus). Během tutoriálu se kostka nevolí.
- **Komentáře** (`comments.yaml`): `promoted.ladder`, `missed.snake`, `nearWin`, `won`; hra volá
  `shellEvents(rules.events(…))` po každém hodu, věta Režiséra jde přes `guideCommentLine`.
- **Fér hra** (table.md 4.9): katalog řadí hru k enginu `board`, takže druh je `board`; každý má jedinou figurku
  a ubrat není co. Proto nic navíc (ani hod navíc z řádku `dice`, ten platí jen pro engine `dice`); platí obecné
  nápovědy bez omezení z `TableShell`. Pravidla beze změny (verze 1).
