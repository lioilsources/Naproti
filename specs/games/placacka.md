# Plácačka

**version: 1** · engine `cards` · tahy `simultaneous` · vektory `vectors/placacka.json`

## Účel

Obrázkové karty se střídavě otáčejí na společnou hromádku uprostřed stolu. Když leží navrchu dvě stejné, kdo dřív
plácne do své půlky hromádky, bere ji celou; planý plác stojí jednu kartu. Partie 2–5 minut, věk 5+.

**Varianta pravidel (OVĚŘ ve dvou zdrojích, 5.4):** klasický *Snap* (pagat.com „Snap“, Wikipedia „Snap (card game)“)
má u každého hráče vlastní lícovou hromádku a „snap pool“ jen jako variantu; plácací hry typu *Slapjack* mají jednu
společnou hromádku, na kterou se střídavě otáčí a do které se plácá. Shodné jsou v tom, že vyhrává, kdo získá všechny
karty, a že planý plác se trestá (obvykle kartou soupeři nebo do hromádky). Zvoleno podle plánu 5.2 #23: **jedna
společná hromádka, shoda = dvě stejné navrchu, planý plác = vrchní karta tvé hromádky soupeři**. Varianty „sendvič“
(stejné ob jednu) a trest do hromádky se nehrají.

## Config

`content/tuning.yaml` → `games.placacka`; ve vektoru `{pictures, copies, aiFalsePct}`.

- `pictures` 2–10 různých obrázků (default 8, junior 6), `copies` kopií každého (default 4); `pictures × copies` je sudé.
  Default 32 karet, junior 24.
- `aiFalsePct` – pravděpodobnost planého plácnutí AI v procentech podle úrovně 1–5.
- Jen UI (nejsou ve stavu): `ai_react_ms` (reakce AI na shodu podle úrovně), `ai_flip_ms` (otočení AI), `auto_flip_ms`
  (0 = vypnuto; jinak UI otočí za hráče, který se nemá k otočení – volba pro nejmenší), `out_ms` (poslední šance, viz
  Průběh 5), `time_cap_s` (300), `flip_ms`, `take_ms` (animace).
- Telefon i tablet stejně; karta má na telefonu 360 dp šířku asi 100 dp.

## Stav

```
{ pictures, copies, stacks: {a: [obrázek], b: [obrázek]}, pile: [obrázek], pileBy: ["a" | "b"], turn,
  takes: {a, b}, falses: {a, b}, flips, over, winner, rng }
```

- `stacks.<s>` je hromádka rubem sedadla `s`, index 0 = vrchní karta (otočí se jako další).
- `pile` je společná hromádka lícem nahoru, poslední prvek = vrchní karta; `pileBy[i]` = kdo kartu `pile[i]` otočil.
- `turn` = kdo otáčí další kartu. `takes` = počet vzatých hromádek, `falses` = planých plácnutí. `flips` = otočení.
- Obrázek je číslo `0 … pictures−1`; jaký je to obrázek, určuje UI (Sloty).
- Skryté: pořadí karet v hromádkách rubem, před oběma stejně. `view(s, seat)` místo nich dá jen počty
  (`stacks: {a: n, b: n}`) a vynechá `rng`; společná hromádka je veřejná.

## Akce

- `{"by": "a"|"b", "op": "flip"}` – otočí vrchní kartu své hromádky; smí jen sedadlo `turn`.
- `{"by": "a"|"b", "op": "slap"}` – plácnutí; smí kterékoli sedadlo kdykoli během hry, když hromádka není prázdná.
- `{"by": "timeout"}` – vypršel časový strop (čas měří UI).
- Ve vektoru `{"by": "a"|"b", "level": L}` = akce AI (viz AI).

Pravidla nemají hodiny: kdo plácl dřív, určí pořadí akcí, které UI posílá tak, jak přišly dotyky (4.3). Druhé
plácnutí do už vzaté (prázdné) hromádky je nelegální a UI ho zahodí.

## Průběh

1. `init`: balíček = každý obrázek `copies`× (obrázky po sobě), `rng.shuffle` celého balíčku. Rozdává se střídavě
   od `a`: karta `2k` do `stacks.a`, `2k+1` do `stacks.b`. `turn = a` (rozlosování dělá UI přes `flip`, 4.7).
   Po rozdání se `rng` už nevolá.
2. `flip`: vrchní karta sedadla jde na konec `pile`, do `pileBy` jeho id, `flips++`, `turn` přejde na soupeře
   (vždy, i když soupeř nemá karty – viz 5).
3. `slap` se **shodou** (`pile` má aspoň 2 karty a dvě vrchní jsou stejné): celá `pile` jde pod hromádku plácajícího
   ve svém pořadí (spodní karta hromádky první), `pile = []`, `takes++`. `turn` se nemění.
4. **Planý** `slap` (bez shody): vrchní karta plácajícího jde pod hromádku soupeře, `falses++`. Nemá-li plácající
   žádnou kartu, jen `falses++`.
5. **Došly karty:** hráč bez karet hraje dál a může shodou získat hromádku zpět (poslední šance). Když je na řadě a
   otočí (`flip` s prázdnou hromádkou), prohrál. UI tuhle akci pošle za něj po `out_ms`, aby měl čas plácnout.
6. Hned po vzaté hromádce: nemá-li soupeř plácajícího žádnou kartu, partie končí.

## Konec a výsledek

- Výhra: soupeř po vzaté hromádce nemá nic (6), nebo otočil s prázdnou hromádkou (5).
- `timeout`: vyhrává víc karet v hromádce rubem (společná hromádka se nepočítá), stejně = `draw`.
- `{winner, score: {a, b}, stars, cards}`: `score` = počet karet v hromádkách rubem, `cards` = velikost balíčku.
- `stars` pro sedadlo A: prohra 0, remíza 1, výhra 2, výhra bez planého plácnutí 3.

## AI

Rozpočet 1 krok, bez hledání. Úroveň dělá rychlost reakce (UI: `ai_react_ms` 1–5: 1600, 1250, 950, 700, 500 ms)
a planá plácnutí (`aiFalsePct` 1–5: 15, 10, 6, 3, 0).

`aiAction(s, seat, L, ai)`:

1. Shoda navrchu → `slap` (bez hodu).
2. Sedadlo je na řadě: s neprázdnou `pile` jeden hod `ai.nextInt(100)`; pod `aiFalsePct[L-1]` → `slap` (planý),
   jinak `flip`. S prázdnou `pile` hned `flip`.
3. Jinak nelegální (`IllegalAction`): AI nemá co dělat. UI se AI ptá jen při shodě (po `ai_react_ms`) a na jejím
   tahu (po `ai_flip_ms`, se shodou navrchu po `ai_react_ms`).

Nápověda: žádná (hra na postřeh, tlačítko nápovědy v zástěře není).

## Události

- `flip`: `moved` – sedadlo, `pieces: [obrázek]`. S prázdnou hromádkou místo toho `won` pro soupeře.
- `slap` se shodou: `matched` – sedadlo, `pieces: [obrázek]`, `detail` = počet vzatých karet; po konci `won`.
- planý `slap`: `mismatched` – sedadlo, `pieces: [daná karta]` (prázdné, když nic nedalo).
- `timeout`: `won` (sedadlo) nebo `draw`.

## Naproti

- Stůl rovně (hra S, 4.8). Uprostřed společná hromádka; hromádka rubem každého hráče leží na stole u jeho hrany
  vpravo z jeho pohledu (středově souměrně), aby šla otočit ťuknutím přes `SeatPointerRouter` (žádný dotyk zástěry).
- Dotyk `HalfTouch` (4.3): prst patří půlce, kde začal. Ťuk na svou hromádku = `flip` (jen na řadě), ťuk do své půlky
  společné hromádky (s okrajem) = `slap`. Plácnout jde i bez řady.
- Karta na hromádce se kreslí otočená k tomu, kdo ji otočil (4.2: kartička s jedním obrázkem), s malým natočením.
- Zástěra: počet karet, „otoč kartu“, když je hráč na řadě, krátce „bereš!“ nebo „planý plác“. Bez nápovědy a vrácení.
- Solo: průvodce sedí nahoře, plácá a otáčí přes `aiAction`; loutky: oba hráči dole, půlky stolu platí dál.
- Skrytá informace žádná mezi hráči: rub skrývá pořadí před oběma.

## Sloty

Obrázky ze sdílené sady kartiček (`card_kit`, `tilePicture`, specs/games/pexeso.md): 0–5 postavy týmu A
(`pawn, runner, heavy, sage, queen, king`), 6 `critter`, 7 `racer`, 8 míč, 9 ryba. Každý obrázek má vlastní barvu
pozadí (`design/tokens.json` → `color.placacka.pic0…pic9`), aby se dvojice poznala i bez živého obrázku. Se světem
živé obrázky (`blink`, při shodě `dance`); bez něj L0 kresba z kódu. Rub ze slotu `cards`, jinak z kódu.

## Průvodce

Lišák (karty, `specs/guides.md`).

- **Tutoriál** (`content/games/placacka/tutorial.yaml`, `PlacackaTutorial`): 5 kroků nad skutečnými pravidly; hráč
  je sedadlo A, Lišák mluví v zástěře B. 1) ťukni na hromádku a otoč, 2) Lišák otočí jiný obrázek (neplácej),
  3) Lišák otočí do páru a hráč plácne (očekávané plácnutí platí jen na pár), 4) ukázka planého plácnutí: karta
  jde soupeři, 5) kdo získá všechny karty, vyhrává. Během tutoriálu neotáčí ani neplácá AI.
- **Komentáře** (`comments.yaml`): `matched`, `mismatched`, `won`; UI po každém kroku pravidel volá `shellEvents`.
- Nápověda žádná.
- **Fér hra** (8.4): simultánní karetní hra je druh `postreh` (`handicapKindOf`). **Silnějšímu** se plácnutí
  započte až `handicap.postreh.delay_ms[e]` po posledním otočení: UI ho podrží a pošle po prodlevě, jen když se
  stav mezitím nezměnil (slabší mezitím hromádku vzal → zahodí se). Průvodce jako silnější plácá o tutéž dobu
  později. Pravidla zůstávají deterministická a beze změny (pořadí akcí určuje UI, viz Akce); vektory se nemění.
  Zvýraznění shody pro slabšího se nedělá (8.4 pro `postreh` ho nemá).
