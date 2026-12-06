# M3 Karty a kostky

Rozpis milníku M3 z NAPROTI_PLAN kap. 15 do položek `plans/progress.yaml`: hry č. 16–31 z 5.2 bez hotových
(`pexeso`, `kostky`), kukátko `PeekHand` a `PeekCup` (4.4), kostky d4–d20 (kap. 10). Zástupná grafika, sloty Farmy.

Navazuje na větev M2 (`m2-deskovky`, PR #9). Ol1n 2026-12-04: „pokračuj v plánu bez zastavení“.

## Rozsah

Každá hra jako v M2: `specs/games/<id>.md`, `vectors/<id>.json`, `packages/tg_<id>`, widget testy naproti i solo,
dlaždice v Galerii, zápis do soaku (`app/test/soak_test.dart`, jen tahové hry).

| id | Položka | Zdroj |
|---|---|---|
| M3-S1 | převzetí z GTT: `prsi`, `prase`, `desetitisic` (GTT `967a592`) | `naproti vendor` |
| M3-S2 | `PeekHand` a `PeekCup` v `table_kit` (4.4): rub v zástěře, přidržení ukáže malé u hrany, puštění skryje; `specs/table.md` | nová |
| M3-S3 | `postreh` Postřeh (S, projektivní rovina řádu 5, junior 3) | nová |
| M3-S4 | `prebijena` Přebíjená (S, válka, strop 5 min) | nová |
| M3-S5 | `prsi` Prší (kukátko) | ♻ |
| M3-S6 | `petr` Černý Petr (kukátko, výběr naslepo) | nová |
| M3-S7 | `kvarteto` Kvarteto (kukátko, žádost ťuknutím na obrázek) | nová |
| M3-S8 | `rychlik` Rychlík (S, otevřené ruce) | nová |
| M3-S9 | `placacka` Plácačka (S) | nová |
| M3-S10 | `domino` Domino (kukátko, junior otevřené) | nová |
| M3-S11 | `machacek` Macháček (kukátko pod kelímek, `PeekCup`) | nová |
| M3-S12 | `prase` Prase | ♻ |
| M3-S13 | `desetitisic` Desetitisíc | ♻ |
| M3-S14 | `trefa` Trefa (všechny kostky d4–d20) | nová, vlastní |
| M3-S15 | `sneci` Závod šneků (barevná kostka) | nová |
| M3-S16 | `krabicka` Zavři krabičku (2×d6, varianta d12) | nová |

## Akceptace

| id | Kritérium | Důkaz |
|---|---|---|
| M3-A1 | 16 her č. 16–31 se hraje naproti, solo i loutky | Galerie, widget testy |
| M3-A2 | skrytá informace jen přes `view(state, seat)`; kukátko nic neukáže soupeři | testy `view` u her s kukátkem, widget test `PeekHand` |
| M3-A3 | vektory všech her projdou, soak bez chyb | gate, `naproti soak` |

## Pořadí

1. Převzetí (S1) a `PeekHand`/`PeekCup` (S2) souběžně s hrami bez kukátka (S3, S4, S8, S9, S12–S16).
2. Hry s kukátkem (S5–S7, S10, S11) nad hotovým `PeekHand`/`PeekCup`.

## Rozhodnutí v specifikacích (potvrdil Ol1n 2026-12-05)

Defaulty níže Ol1n potvrdil; změna jen jeho rozhodnutím. Podrobnosti v `specs/games/<id>.md`.

- **Ruce s kukátkem** (Prší, Kvarteto, Domino, Černý Petr) leží v pásu u hrany stolu, ne v řádku zástěry: tam by
  na telefonu zbylo asi 45 dp. Nabídky (Kvarteto, Macháček) a výběr kostek (Trefa) jsou na stole u hráče.
- **Postřeh:** vzatá prostřední karta je tvoje nová karta; vyhrává víc karet; špatný ťuk = 1 s stop.
- **Přebíjená:** čísla 1–8 ve 4 českých barvách (junior 1–5); válka 1 rubem + 1 lícem.
- **Prší:** svršek mění barvu výběrem ze 4 symbolů; líce karet bez písmen.
- **Černý Petr:** 12 párů; páry se odkládají samy; tahá se z vějíře soupeře uprostřed stolu; míchat smí majitel
  jednou mezi dvěma taháními.
- **Kvarteto:** rozdání 7 karet + balíček (Go Fish); výběr ukazuje všechny 4 karty čtveřice, aby neprozradil ruku.
- **Rychlík:** 1–10 ve 4 barvách, 10 a 1 sousedí; řada 4 míst; když nikdo nemůže, stůl sám otočí boční karty.
- **Plácačka:** jedna hromádka, planý plác = karta soupeři; bez sendviče.
- **Domino:** lízací, do 3 vyhraných kol (junior 2, otevřené ruce a obrázky).
- **Macháček:** kdo uvěří, musí hodit znovu a ohlásit víc; 21 se nedá přebít, nevěřit pravdivé 21 = −2 životy.
- **Prase, Desetitisíc:** pravidla GTT; Desetitisíc junior do 2000.
- **Trefa:** hází se střídavě na stejný cíl; přesně 2 body, bližší 1; do 5 bodů, při shodě se hraje dál.
- **Závod šneků:** výběr hadem A, B, B, A; šnekům se losuje náskok 0–1 pole; dráha 8 polí.
- **Zavři krabičku:** 3 kola, menší součet vyhrává; jedna kostka smí, když jsou 7–9 sklopené; d12 = destičky 1–12
  a jedna d12.
- U Plácačky, Macháčka, Mankaly a Domina jsou pravidla z paměti autorů specifikací, označená OVĚŘ.
