# Průvodci

**version: 1** · plán: NAPROTI_PLAN kap. 8, 5.1, 7.4 · kód `packages/guide_kit` (čistý), napojení `packages/table_kit`
(`TableShell`, `GuideSay`, `GuideScope`) · data `content/guides.yaml`, `content/games/<id>/{tutorial,comments}.yaml` ·
čísla `content/tuning.yaml` → `guides` · barvy `design/tokens.json` → `color.guide`

## Pět průvodců (`Guide`)

| Průvodce | `GuideId` | Enginy (catalog.yaml) | Her | Hlas (`guides.voices`) |
|---|---|---|---|---|
| Sova | `sova` | `board` | 15 | `velky` |
| Lišák | `lisak` | `cards` | 9 | `pisklavy` |
| Zajíc | `zajic` | `dice` | 7 | `maly` |
| Bobr | `bobr` | `flick`, `sport` | 13 | `brucoun` |
| Veverka | `veverka` | `arcade`, `puzzle` | 6 | `bublavy` |

- `Guide.forGame(GameId)`, `Guide.forEngine(EngineId)`, `Guide.all`; `nameKey` (`guideSova` …), `voice(tuning)`, `pool`.
- Průvodce je stálá postava nezávislá na světě. Hlas: nahraná věta z balíčku hlasu, jinak žvatlání barvou `voice`.
- `TableShell.guide` je průvodce hry (`TableSetup.game`, hra může přepsat `gameId`); bez hry Sova.

## Portrét (`GuideAvatar`)

- L0 kreslí kód (`GuidePortraitPainter`): kruh v barvě průvodce, obrys zvířete. Sova: ouška-pera, velké oční terče,
  zobák. Lišák: vysoké špičaté uši, bílé tváře. Zajíc: dvě dlouhé uši. Bobr: kulatá ouška, dva velké zuby.
  Veverka: huňatý ocas za hlavou, ouška se štětičkou. Barvy jen z `color.guide`.
- Ukazuje se v `GuideSay` (tutoriál, nápověda), v bublině komentáře a v zástěře průvodce v sólu (`ApronData.guide`).
- **pack-guides**: svět `guides` (`specs/pack.md`), `portraits/<guide id>/` se stupněm v `world.json` → `portraits`.
  `Skin.guidePortrait(GuideId)` vrátí obrázek, nebo null. Galerie otevře `assets/packs/guides/`, je-li přibalený,
  a předá obrázky v `TableSetup.guideArt`; `shellStack` je dá do `GuideScope.art`. Bez obrázku platí L0.

## Naučí: tutoriál (8.1)

- `content/games/<id>/tutorial.yaml` (schema `tutorial.schema.json`): `guide` a 3–6 kroků `say`, `setup`, `demo`,
  `expect`, `highlight`. `say` je klíč v `i18n/` (konvence `<id>_t<n>`). `naproti gen` → `tutorials['<id>']`.
- Hra napíše `TutorialAdapter<S, A>` (`lib/src/tutorial.dart`): `setup` (pozice z mapy), `demo` (tah z mapy), `matches`
  (splní tah `expect`?), `legal`, `apply` — nad skutečnými pravidly.
- Běh: `TutorialRun(tutorials['<id>']!, adapter, state)`; hra při startu nastaví `tutorialActive = true`, na konci nebo
  při přeskočení `false`. Zástěra B ukazuje `GuideSay(say: …, onNext: …, onSkip: …)`; špatný pokus nic nezmění.
- Test každé hry: `expect(checkTutorial('<id>', tutorials['<id>']!, adapter, initial), isEmpty)`.
- Vzor: `tg_ovecky`, `tg_zajic`.

## Radí: nápověda (8.2)

`takeHint(p, toMove)` (tahové) nebo `spendHint(p)` (simultánní), `hintKey(reason)` → `guideSpeak`. Počet
`table.hints_per_game`; s Fér hrou bez omezení (`specs/table.md` 4.9). Badge tlačítka: `hintBadge(p)`.

## Komentuje (8.3, `GuideCommentator`)

**Data.** `content/guides.yaml` → `pools.<guide>`: štítek události → počet vět; věta n je klíč
`guide_<guide>_<štítek>_<n>` (tečka ve štítku → `_`). Každý průvodce má kolem 40 vět: společné `won, lost, draw,
nearWin, comeback, streak` a vlastní podle kategorie (Sova `captured, promoted, blocked, threatened, scored`; Lišák
`matched, mismatched, scored, bluffCalled, captured`; Zajíc `rolled.special, rolled.high, rolled.low, scored, missed`;
Bobr `scored, missed, captured, blocked`; Veverka `scored, missed, matched, captured, mismatched`).

Hra přidá asi 8 vlastních vět v `content/games/<id>/comments.yaml` (schema `comments.schema.json`):

```yaml
blocked: 3        # i18n: ovecky_comment_blocked_1 … _3
won.a: 2          # vyhrálo pravidlové sedadlo A
nearWin.b: 1
```

Texty jdou do `i18n/cs.json` i `en.json` (krátké, vlídné, pro děti 5–10). `naproti gen` z obojího udělá `guidePools`
a `gameComments` (`shared_gen/guides.g.dart`) a zkontroluje, že štítek je `GameEventType` a klíč existuje.

**Štítky.** `GameEventType.name`, případně s detailem (`rolled.special`) nebo s pravidlovým sedadlem (`won.a`).
Hledá se od nejpřesnějšího: `<typ>.<detail>`, `<typ>.<sedadlo>`, `<typ>`. V sólu se výhra průvodce komentuje jako
prohra hráče (`lost`).

**Výběr.** Z událostí jednoho kroku vyhraje ta s nejvyšší prioritou z `content/reactions.yaml` (jinak 4). Velké
události (`won, lost, draw, comeback, nearWin, streak`) se komentují s šancí `guides.big_pct`, ostatní
`guides.comment_pct`. Má-li hra pro štítek vlastní věty, vybere je s šancí `guides.game_line_pct`, jinak zásobu.
Neopakuje posledních `guides.recent` vět. Vše deterministicky z `Prng(seed)`.

**Omezení.** Nejvýš jedna věta za `guides.comment_gap_s` (20 s, čas u stolu, i přes odvety), nikdy během tutoriálu
(`tutorialActive`), nikdy s vypnutým nastavením (`TableSetup.comments`) a nikdy bez `gameId`.

**Napojení.** Hra po každém kroku pravidel zavolá `shellEvents(rules.events(prev, action, next))`. Shell vybere větu,
řekne ji (`guideSpeak`) a na `guides.show_ms` ukáže bublinu u hrany stolu: v sólu u průvodce, naproti u obou hran
(horní otočená), v loutkách dole. Věta Režiséra (`Direction.guideLine`, `guideLineKey`) jde přes
`guideCommentLine(key)`, aby platila stejná mezera.

## Hlas (8.5)

Průvodce mluví klíči tutoriálů, nápověd (`hint*`), `tutorialDone` a komentářů (`guide_<guide>_*`, `<id>_comment_*`,
`guide_capture`). Chybí-li nahrávka, bublina s textem a žvatlání hlasem průvodce. Objednávka hlasu: M5-S8.

## Testy

`packages/guide_kit/test`: průvodce pro všech 50 her a počty podle 5.1, zásoby 35–45 vět v každém jazyce, mezera
komentářů, ticho v tutoriálu a s vypnutým nastavením, determinismus, priorita a štítky, portrét L0.
`packages/table_kit/test/shell_test.dart`: hlas a portrét průvodce hry, bublina komentáře, Fér hra (nápovědy, vrácení).
