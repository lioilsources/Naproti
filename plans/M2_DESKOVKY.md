# M2 Deskovky

Rozpis milníku M2 z NAPROTI_PLAN kap. 15 do položek `plans/progress.yaml`: zbylých 13 her z č. 1–15 (5.2),
zástupná grafika a sloty Farmy. Grafika na M2 nečeká; figurky berou role Farmy (9.2) a co svět nemá, kreslí kód (L0).

Ol1n 2026-12-04 (dogfood v0.4.0): „je to super, pokračuj v plánu bez zastavení“.

## Rozsah

Každá hra má `specs/games/<id>.md` (šablona 5.4), `vectors/<id>.json` (kontrakt v2), balíček `packages/tg_<id>`
(`rules.dart` čistý, u převzatých `table_rules.dart` jako adaptér v2, `game.dart` nad `TableShell`), widget testy
naproti i solo a dlaždici v Galerii.

| id | Hra | Zdroj | Důkaz |
|---|---|---|---|
| M2-S1 | převzetí z GTT: `mlyn`, `piskvorky`, `ctyri`, `reversi`, `sirky` (GTT `967a592`) | `naproti vendor` | `VENDORED.md`, `gtt_rules_test.dart`, `vectors/gtt/*.json` |
| M2-S2 | `mlyn` Mlýn | ♻ | `vectors/mlyn.json`, testy `tg_mlyn` |
| M2-S3 | `piskvorky` Piškvorky (telefon menší deska, junior 3×3) | ♻ | `vectors/piskvorky.json`, testy `tg_piskvorky` |
| M2-S4 | `ctyri` Čtyři v řadě (mříž napříč, žetony kloužou z boku) | ♻ | `vectors/ctyri.json`, testy `tg_ctyri` |
| M2-S5 | `reversi` Reversi (otočení žetonu = animace) | ♻ | `vectors/reversi.json`, testy `tg_reversi` |
| M2-S6 | `sirky` Sirky | ♻ | `vectors/sirky.json`, testy `tg_sirky` |
| M2-S7 | `sachy` Šachy (junior 5×6) | nová | `specs/games/sachy.md`, `vectors/sachy.json`, testy `tg_sachy` |
| M2-S8 | `vrhcaby` Vrhcáby (2 kostky, bez zdvojovací kostky) | nová | totéž pro `vrhcaby` |
| M2-S9 | `clovece` Člověče, nezlob se (dva hráči, 2 nebo 4 figurky) | nová | totéž pro `clovece` |
| M2-S10 | `mankala` Mankala (kalaha 2×6) | nová | totéž pro `mankala` |
| M2-S11 | `zajic` Zajíc a psi (11 polí, výměna rolí) | nová | totéž pro `zajic` |
| M2-S12 | `halma` Halma (8×8, 10 figurek, varianta pro dva) | nová | totéž pro `halma` |
| M2-S13 | `tecky` Tečky a čtverečky | nová | totéž pro `tecky` |
| M2-S14 | `zebriky` Hadi a žebříky (cesta 50 polí, d4/d6/d8) | nová | totéž pro `zebriky` |
| M2-S15 | `naproti soak`: náhodné partie všech her přes pravidla (legální akce, konec do stropu tahů) | nová | `go test` nebo `flutter test` soaku |

## Akceptace

| id | Kritérium | Důkaz |
|---|---|---|
| M2-A1 | všech 15 deskovek se hraje naproti, solo i loutky | Galerie, widget testy her |
| M2-A2 | vektory všech 15 her projdou (`naproti vectors check`, `flutter test`) | gate |

## OVĚŘ z plánu

- `mg_sachy` v GTT není: Šachy jsou nová hra (pravidla, AI, junior 5×6). Lekce z PrincessChess až v M5.
- `mg_piskvorky` umí `size` z ladění; telefon dostane menší desku přes `games.piskvorky`.
- Halma pro dva: 8×8, 10 figurek v rohovém trojúhelníku, krok nebo řetěz přeskoků; vyhrává, kdo první obsadí cílový roh.

## Pořadí

1. Převzetí (S1), pak pět převzatých her (S2–S6): adaptér v2 a UI nad `GridBoardView`.
2. Nové hry (S7–S14), jednodušší dřív: `sirky` → `zajic` → `mankala` → `tecky` → `zebriky` → `clovece` → `vrhcaby` → `halma` → `sachy`.
3. Soak (S15) nad všemi hrami.

## Rozhodnutí v specifikacích (potvrdil Ol1n 2026-12-05)

Defaulty níže Ol1n potvrdil; změna jen jeho rozhodnutím. Podrobnosti v `specs/games/<id>.md`.

- **Šachy:** pěšec se mění vždy na dámu; remízy (trojí opakování, 50 tahů, nedostatek materiálu, pat) končí samy;
  po časovém stropu rozhoduje materiál. Junior = Gardnerovy minišachy 5×6 bez dvojkroku a rošády.
- **Vrhcáby:** bez úvodního hodu (začíná A podle rozlosování), skóre = vyvedené kameny, gammon jen jako 3. hvězda.
  Junior 8 kamenů.
- **Člověče:** do cíle jen přesným hodem, nasazení není povinné, 3 pokusy o šestku, nejvýš 3 šestky za sebou.
- **Mankala:** braní jen když protější důlek není prázdný; po vyprázdnění strany si zbytek bere jeho majitel.
- **Zajíc a psi:** zajíc startuje náhodně na jednom ze 4 bodů; psi jsou `pawn`, zajíc `runner` (odchylka od 9.2).
  Psi při dokonalé hře vyhrají, proto úroveň 5 jako psi neprohraje.
- **Halma:** proti blokování se cizí figurky v cíli počítají až od 60. půltahu (junior 36.); po 240 půltazích
  rozhoduje počet figurek v cíli.
- **Tečky:** telefon 4×4, tablet 5×5, junior 3×3; tah navíc je povinný.
- **Hadi a žebříky:** přestřelení cíle se počítá jako cíl (odraz je volba); tři pevná rozložení, jedno se losuje.
- **Piškvorky:** telefon 9×9 místo 15×15; junior 3×3 s řadou tří přes adaptér.
- **Sirky:** shoda po časovém stropu je remíza (GTT dával výhru B).
- Junior varianty jsou parametr widgetu; Galerie je zatím nepřepíná.
