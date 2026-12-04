# Prší

**version: 2** · engine `cards` · tahy `turns` · skrytá informace: kukátko · vektory `vectors/prsi.json` (v2),
`vectors/gtt/prsi.json` (v1 z GTT)

Pravidla jsou převzatá z GTT beze změny (`specs/games/prsi.gtt.md`, `packages/tg_prsi/lib/src/rules.dart`).
Verze 2 je kontrakt v2 (`specs/README.md`): sedadla, události, pohled bez cizí ruky, důvod nápovědy, AI pro obě sedadla.

## Účel

Česká karetní hra s 32 mariášovými kartami pro dva. Kdo se první zbaví karet, vyhrál kolo; kdo první vyhraje
`roundsToWin` kol, vyhrál partii. Kolo 1–2 minuty, partie 5–8 minut, věk 6+. Ruce jsou skryté: každý si svou
kartu prohlíží kukátkem (NAPROTI_PLAN 4.4).

## Config

`content/tuning.yaml` → `games.prsi`; ve vektoru `{hand, roundsToWin, aiErrorPct}` (jako v1).

| klíč | význam | default |
|---|---|---|
| `hand` | karet do ruky při rozdání | 4 |
| `rounds_to_win` | vyhraných kol na vítězství | 3 |
| `ai_error_pct` | šance náhodného tahu AI, úroveň 1–5 | [40, 25, 12, 5, 0] |
| `time_cap_s` | časový strop (UI) | 360 |
| `ai_think_s` | z GTT, tady nepoužito (pauzu průvodce dává `ai.think_ms`) | 0.7 |
| `aspect` | poměr šířka / výška stolu | 0.72 |
| `hand_share` | pás ruky u hrany stolu, podíl výšky stolu | 0.26 |
| `pile_share` | výška karty na balíčcích, podíl prostředního pásu | 0.62 |
| `hint_ms` | jak dlouho svítí nápověda a hláška „tuhle nejde“ | 3000 |

## Stav

```
{ deck, a, b, pile, suit, sevens, ace, turn, starter, round, winsA, winsB, last, over, rng }
```

Jako v1, jen se jmény sedadel: `a` = ruka `player`, `b` = ruka `ai`, `turn`, `starter` a `last` jsou `"a"`|`"b"`
(`last` i `""`), `winsA` = `playerWins`, `winsB` = `aiWins`. Karta 0–31: `suit = c div 8` (0 červené, 1 zelené,
2 kule, 3 žaludy), `rank = c mod 8` (7, 8, 9, 10, spodek, svršek, král, eso).

**Skryté:** ruka soupeře, pořadí i obsah `deck` a `rng` (z něj jde odvodit každé přemíchání).

## Pohled `view(state, seat)`

```
{ hand, count: {a, b}, deck, pile, suit, sevens, ace, turn, round, wins: {a, b}, last, over }
```

- `hand` jen vlastní ruka sedadla v pořadí lízání (`seat = null`: chybí).
- `count` počty karet v rukou, `deck` jen počet karet v balíčku, `pile` celý odkládací balík (karty šly lícem nahoru).
- Bez `rng` a bez pořadí `deck`. Test: záměna cizí ruky s kartami z balíčku (a jiné `rng`) pohled nezmění; ve vlastní
  ruce není žádná karta soupeře.

## Akce

`{"by": "a"|"b", "op": "play", "card": c, "suit": s}` (`s` je zvolená barva u svrška, jinak −1),
`{"by": "a"|"b", "op": "draw"}`, `{"by": "a"|"b", "op": "stand"}`, `{"by": "timeout"}`.
Ve vektoru `{"by": "a"|"b", "level": L}` = akce AI.

## Průběh

Pravidla v1 beze změny (`prsi.gtt.md`): `a` ↔ `player`, `b` ↔ `ai`. Kolo 1 začíná `a`, sudá kola `b` (parita kola,
ne vítěz). Míchání a lízání berou čísla z `rng` stavu. Sedma: další líže 2 × počet sedem, nebo přebije sedmou.
Eso: další stojí, nebo přebije esem. Svršek jde na cokoli kromě platné sedmy a esa a určí barvu.

## Konec a výsledek

`{winner, score: {a, b}, stars}`; `score` = vyhraná kola. `stars` (0–3) pro sedadlo A podle v1 (soupeř 0 kol → 3★,
1 kolo → 2★, jinak 1★). `timeout` při shodě → `draw`.

## AI

Úrovně 1–5 jako v1 (heuristika: sedma a eso navíc, když má soupeř ≤ 2 karty; svršek na barvu, které má nejvíc).
V1 hraje jen za `ai`; adaptér pro sedadlo A zrcadlí stav (prohodí ruce, výhry a `turn`), zeptá se v1 a akci vrátí
se sedadlem A. AI čte jen svou ruku a počet karet soupeře. Proud: B `seed XOR 0x5BD1E995` (shodný s GTT),
A `seed XOR 0x9E3779B9`. Nápověda: úroveň `ai.hint_level` (5) s čerstvým proudem
`seatAiPrng(seed XOR (round × 64 + délka pile), sedadlo)`.

## Události

1. `play`: `moved` – sedadlo, `pieces: [karta]`, `detail` = `seven` | `ace` | `queen` (svršek) | prázdné.
   Zbyla-li sedadlu jedna karta a kolo nekončí: `nearWin` – sedadlo.
2. `draw`: `missed` – sedadlo, `pieces: [počet líznutých karet]`, `detail` = `sevens` při trestu za sedmy.
3. `stand`: `blocked` – sedadlo, `detail` = `ace`.
4. Poslední karta: po `moved` ještě `scored` – vítěz kola, `pieces: [winsA, winsB]`.
5. Pak `won` / `draw`, když je konec partie, jinak `turnPassed` se sedadlem nově na tahu.
6. `timeout` dává jen `won` / `draw`.

## Naproti

- Každá ruka leží rubem v pásu u hrany svého hráče na stole (`hand_share`), ne v zástěře: v zástěře by se karty
  nevešly. Je to samostatný `PeekHand` (`turned: peekTurned`), kreslí jen z `view(state, seat)` majitele.
- Kukátko (specs/table.md): přidržení ruky ukáže líc malý u hrany; ťuknutí jiným prstem na kartu, nebo tah držené
  karty od sebe, kartu zahraje. Nelegální karta neodejde, v zástěře se ukáže `prsiNo`. Kukat jde i mimo svůj tah.
- Svršek otevře v zástěře hráče na tahu výběr barvy: 4 symboly barev (žádný text) a `Glyph.no` zpět.
- Uprostřed: balíček (ťuknutí = líznout, při sedmách trest, při esu stát), na něm červený odznak `+N` při sedmách
  nebo značka stop při esu; odkládací balík s vrchní kartou a platná barva v kroužku (zvýrazněná, když ji určil
  svršek). Líc na stole se v režimu naproti otočí k hráči na tahu (4.2); karty mají čísla v protilehlých rozích.
- Líc kreslí kód (L0): 7–10 číslo a symboly barvy, spodek postavička se symbolem dole, svršek se symbolem nahoře,
  král s korunou, eso jeden velký symbol. Barvy `color.prsi.*`, rub `card_kit`.
- Zástěra: „Kola: n z N“, hláška pro hráče na tahu (`prsiPeek`, `prsiDrawN`, `prsiAce`, `prsiSuit`), nápověda
  zvýrazní kartu v ruce (vidí ji jen majitel při kukání) nebo balíček.
- Sólo: ruka průvodce (B) se neodkryje nikdy (`canPeek`), průvodce hraje přes `aiAction`. Loutky: obě ruce se kukají.

## Sloty

Žádné sloty světa v1; avatar v zástěře podle týmu. Živé obrázky na figurách (7.5) mohou přijít ve verzi 3.

## Průvodce

Lišák (karty). Nápověda: `threat` (sedma, eso), `score` (poslední karta), jinak `generic`.

- **Tutoriál (8.1)** `content/games/prsi/tutorial.yaml`, `PrsiTutorial`: pozice staví adaptér přes `PrsiTable` (stav
  `PrsiState` z kroku: `a, b, pile, deck, suit, sevens, ace, turn`), převzatá pravidla (`rules.dart`) se nemění. Kroky:
  kukátko (podrž prst na kartách), průvodce přizná barvu, hráč zahraje kartu, která pasuje; sedma, hráč bez sedmy
  líže; svršek jde na všechno a hráč vybere barvu. Během tutoriálu není rozlosování, hodiny, AI ani komentáře; zástěra B ukazuje průvodce (`GuideSay`), špatný pokus nic nezmění, krok s `highlight: legal` rozsvítí tahy, které krok čeká.
- **Komentáře (8.3)** `comments.yaml`: `moved.seven`, `moved.ace`, `moved.queen`, `missed.sevens`, `nearWin`, `scored`.
  Hra volá `shellEvents(events)` po každém kroku pravidel.
- **Fér hra (8.4, `handicap.cards`)**: zvýhodněnému na tahu (`e ≥ highlight_from`) se v ruce jemně rozsvítí karty, které
  smí zahrát (`legalActions`), průhlednost `highlight_alpha[e]`, barva `color.board.highlight`. Vidí je jen při kukání
  (kreslí se v `paintFace`). Jen UI; verze a vektory beze změny.
