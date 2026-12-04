# Přetahovaná

**version: 1** · engine `arcade` · tahy `simultaneous` · vektory `vectors/pretahovana.json`

## Účel

Dva týmy figurek se přetahují o lano. Oba hráči naráz ťukají každý do své poloviny stolu; čím rychleji ťuká, tím víc
táhne. Kdo přetáhne stužku na laně přes svou čáru, vyhrává. Partie do 30 s, věk 5+.

**Varianta pravidel (OVĚŘ ve dvou zdrojích, 5.4):** encyklopedický popis přetahované a pravidla mezinárodní federace
přetahované se shodují: lano má uprostřed značku a po obou stranách ve stejné vzdálenosti další značky, na zemi je
středová čára; vyhrává tým, který přetáhne značku bližší soupeři přes středovou čáru. Tady je to zrcadlově a
jednodušeji pro děti: stužka ze středu lana se musí dostat přes čáru na straně táhnoucího (vzdálenost je stejná).
Navíc pro stůl: časový strop partie (pak vyhrává ten, ke komu je stužka blíž) a strop započtených ťuků za okno, aby
„kulomet" dvěma prsty nebyl výhoda. Názvy cizích her se nepoužívají (R13).

## Config

`content/tuning.yaml` → `games.pretahovana`; ve vektoru `{goal, windowTicks, cap, gameTicks, nearPct, comebackPct,
starPct, pull}`.

- `goal` čistých zatažení od středu k čáře (bez klíče 24; tuning 48 při síle `pull` 2, tedy stále 24 ťuků, aby
  šla Fér hra jemněji). `tick_hz` 20.
- `windowTicks` délka okna v ticích (default 4 = 0,2 s); ťuky se sečtou a lano se pohne až na konci okna.
- `cap` kolik ťuků jednoho sedadla se v okně započte (default 2, tj. 10 za sekundu); další ťuky v okně nic nedělají.
- `gameTicks` délka partie (default 600 = 30 s).
- `nearPct` (75), `comebackPct` (50), `starPct` (50) jsou procenta z `goal` pro události a hvězdy.
- `pull` síla zatažení za jeden započtený ťuk pro sedadla `[A, B]`, bez klíče `[1, 1]`, tuning `[2, 2]`. Fér hra
  (8.4): zvýhodněné sedadlo dostane `handicap_pull[e]` (tuning `[2, 3, 4, 5]`, jen UI vybírá), druhé `pull`.
- Junior varianta není. Telefon i tablet stejně; stůl má poměr `table_aspect`.

## Stav

```
{ rope, taps: {a, b}, pulls: {a, b}, worst: {a, b}, tick, over }
```

- `rope` poloha stužky: 0 střed, kladně k čáře A, záporně k čáře B; vždy `−goal ≤ rope ≤ goal`.
- `taps` započtené ťuky v běžícím okně (nejvýš `cap`); `pulls` zatažení za celou partii (ťuky × `pull`).
- `worst.x` nejhlubší ztráta sedadla `x` od chvíle, kdy naposledy vedlo (pro `comeback`).
- Náhoda žádná, `rng` ve stavu není. Nic není skryté; `view` = stav.

## Akce

- `{"by": "a"|"b", "op": "tap"}` – ťuk do vlastní poloviny. Smí kdykoli, dokud hra běží; nad `cap` v okně se stav
  nezmění (akce je legální, jen se nezapočte). `legalActions` = `[tap]`, po konci `[]`.
- `{"by": "clock", "op": "tick", "n": k}` – `k ≥ 1` tiků; po konci partie se další tiky nezpracují.
- `{"by": "timeout"}` – vypršel strop `time_cap_s` (měří UI). Rozpracované okno se nezapočte.
- Ve vektoru `{"by": "a"|"b", "level": L}` = ťuk AI.

## Průběh

- `init`: `rope = 0`, vše ostatní 0, `over = false`. Seed se nepoužije.
- Tik: `tick += 1`. Když `tick mod windowTicks == 0` nebo `tick ≥ gameTicks`, okno se uzavře:
  `pa = taps.a · pull[0]`, `pb = taps.b · pull[1]`, `rope = clamp(rope + pa − pb, −goal, goal)`, `pulls += pa, pb`,
  `taps = 0`. Pak `worst.a = max(worst.a, −rope)` když `rope < 0`, `worst.b = max(worst.b, rope)` když `rope > 0`;
  když `rope > 0`, `worst.a = 0`, když `rope < 0`, `worst.b = 0`.
- Po uzavření okna: `|rope| = goal` nebo `tick ≥ gameTicks` → konec.

## Konec a výsledek

Konec přetažením přes čáru, uplynutím `gameTicks` nebo `timeout`. `{winner, score: {a, b}, stars, rope}`:
vyhrává sedadlo, ke kterému je stužka (`rope > 0` A, `< 0` B), `rope = 0` = `draw`. `score` = `pulls`.
Hvězdy pro A: přes čáru 3; výhra na čas s `rope · 100 ≥ starPct · goal` 2; jiná výhra 1; remíza 1; prohra 0.

## AI

`aiAction` vrátí `tap` svého sedadla, bez hledání a bez náhody (rozpočet 0). Tempo řídí UI: interval mezi ťuky je
`1000 / ai_taps_per_s[L−1]` ms ± `ai_jitter_pct` % (vlastní PRNG UI `Prng(seed XOR 0x3A7E)`), úroveň 1–5 je
2,5–6,5 ťuku za sekundu. Nápověda v této hře není (není co radit; tlačítko se neukazuje), `explain` = `generic`.

## Události

Odvozené z `prev` a `next` jedné akce, v tomto pořadí:

1. `comeback` (sedadlo, `detail` = `prev.worst`) když stužka přešla střed na stranu sedadla
   (`prev ≤ 0 < next` z jeho pohledu) a `prev.worst · 100 ≥ comebackPct · goal`.
2. `nearWin` (sedadlo) když hra běží a stužka právě vstoupila do jeho blízké zóny (`rope` z jeho pohledu
   `· 100 ≥ nearPct · goal`, předtím ne).
3. Po konci `won` (sedadlo) nebo `draw`. Ťuk sám událost nemá (přišlo by jich deset za sekundu).

## Naproti

- Stůl rovně (hra S), lano vede svisle přes celý stůl, uprostřed bláto a stužka, na každé půlce čára. Tým A stojí na
  laně v půlce u fyzického sedadla A, tým B naproti; figurky se dívají ke svému hráči (B o 180°) a s lanem se posouvají.
- Dotyk `SeatPointerRouter` s `HalfTouch`: každý prst patří sedadlu podle poloviny stolu, kde dosedl; oba ťukají naráz.
  V sólu ťuky do půlky průvodce nic nedělají.
- Napětí: figurky se kývají podle toho, jak rychle jejich hráč ťuká (`strain`), z kódu. Na konci poražený tým padne
  (náklon z kódu) a Režisér zahraje `won` (vítězové `cheer` a pohár, poražení `sad`); `nearWin` a `comeback`
  hrají podle `content/reactions.yaml` (řádek `comeback` přidala tato hra).
- Zástěra ukazuje počet zatažení, zbývající sekundy a „Ještě kousek" v blízké zóně.

## Sloty

Tým A a tým B ze světa: od středu `pawn`, `runner`, …, poslední (kotva) `heavy`; počet `team_size` (3). Chybí-li role,
platí náhrada 9.2, jinak L0 kresba z kódu. Lano, stužka, tráva a čáry kreslí kód (barvy `design/tokens.json` →
`pretahovana`); materiál `props` lana později.

## Průvodce

Veverka (postřeh a rychlost). Nápovědy nejsou.

- **Tutoriál** (8.1, `content/games/pretahovana/tutorial.yaml`, `PretahovanaTutorial`): 4 kroky, hodiny stojí;
  každý ťuk se přehraje se zbytkem svého okna, takže se lano pohne hned: Veverka zatáhne za A, hráč zatáhne,
  Veverka ukáže tah soupeře, hráč posledním ťukem přetáhne stužku za čáru. Hráč je sedadlo A dole, bez
  rozlosování; průvodce mluví v zástěře B.
- **Komentáře** (8.3, `content/games/pretahovana/comments.yaml`): `comeback`, `nearWin`, `won`, `draw`; hra volá
  `shellEvents` po každé akci pravidel.
- **Fér hra** (8.4): hra je `postreh`, ale úloha tu není, tak místo zpoždění platí síla: zvýhodněné sedadlo táhne
  za započtený ťuk `games.pretahovana.handicap_pull[e]` (3, 4, 5 proti 2), druhé `pull`. Pravidla se nemění
  (`pull` už v configu je), verze zůstává.
