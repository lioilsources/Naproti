# Anonymous statistics

Naproti sends a small set of anonymous events through
[`ol1n_telemetry`](https://github.com/lioilsources/Ol1nTelemetry) so the owner
can see what new players do in their first session, which games and worlds
are played, how games end, where purchases and downloads fail, and when
players stop. Ol1n decided on 27. 12. 2026 to measure every live app;
Naproti is not a kids app (Ol1n 17. 12. 2026), so measuring is allowed.

This file is the **event dictionary**: `naprotiDictionary`
(`app/lib/src/telemetry.dart`) and this document list exactly the same events
and properties, and `app/test/telemetry_test.dart` fails when they drift
apart. Adding an event or a property is a change to the privacy policy
(`docs/privacy.html`) and to the store privacy answers (`docs/release.md`).
Ask the owner first, and change the dictionary at most once per release.

## Rules

The rules of `ol1n_telemetry` apply unchanged (see its README):

- **No persistent identifier.** No install, device or advertising id. Each
  session gets a random 128-bit id that lives in memory; unsent events in the
  offline queue carry it and are deleted once sent.
- **Cohorts are computed on the device.** Only bands leave it.
- **Only enums, bands and numbers.** No free text, nothing about the player
  profiles (avatar, colour, statistics, album), no device model. Game, world
  and pack ids are catalogue constants.
- **No key, no network.** Without `TELEMETRY_KEY` and an `https`
  `TELEMETRY_HOST` nothing is recorded or sent, and the switch in the shop is
  hidden. Local builds, forks and tests are silent.
- **No network during a game (R9).** While a game is on the table (or the
  Galerie is open) every batch waits in the queue (`HoldDuringPlaySink`); it
  goes out after the table is left.
- **The app never waits**, **off wipes the queue at once**, and
  **measuring never steers the app**: nothing reads anything back.
- The queue and the package's few values live in
  `<app support>/telemetry/` (`FileTelemetryStore`), next to `meta/`.

## Switch

The last row of the shop page, under Restore and Rate the app: "Anonymous
statistics: on / off". The shop tile stays among the kinds of games even
when everything is bought, so the switch is always reachable.

## Screens

Pushed screens are named routes (`screenRoutes`): `game` (the table),
`rules`, `album`, `profile` (profile editor), `shop`, `gate` (parental gate),
`gallery`. The home route reports its step: `players` (who plays),
`category` (kind of game), `games`, `worlds`, `tournament` (tournament
setup), `standings`. Screens inside the Galerie are `other`.

## Games

A visit to the table is the flow `game_start` / `game_end`. The table may
hold several games (rematch), so each game played to the end is one
`game_result`.

- `game_start` when a game is set on the table from home: a world tapped,
  the next tournament game, or the lesson from the rule cards. The Galerie
  is not counted.
- `game_end` when the table is left: `finished` (at least one game played to
  the end), `quit` (left before any end), `background` (the app went to the
  background at the table and the process never came back; parked by the
  package).

## Purchases

A purchase is the flow `purchase_start` / `purchase_end`: Buy tapped and the
store asked. `ok` (bought), `cancel` (sheet dismissed), `error` (the store
refused or the sheet did not start), `pending` (waiting for approval, Ask to
Buy), `background` (the app went away during the purchase and never came
back). Restore is a feature, not a purchase.

## Activation

The first game played to the end on this install (`game_result`). Once per
install.

## Features

Used by `feature_snapshot` (3rd, 6th and 11th session):

| Feature | When |
|---|---|
| `album` | the sticker album opened |
| `rules` | the rule cards opened from the world choice |
| `rules_in_game` | the rule cards opened from the pause of a game |
| `lesson` | the guide's lesson started from the rule cards |
| `tournament` | a tournament drawn |
| `profile_add` | a new profile saved |
| `restore` | Restore purchase tapped |

## Packs

Pack ids (`app/lib/src/shop/packs.dart`): categories `board`, `cards`,
`dice`, `sport`, `skill`; worlds `world_ocean`, `world_vesmir`, `world_dino`,
`world_hrad`, `world_cukrarna`, `world_led`, `world_zahrada`,
`world_hrackarna`; and `all` for everything (any discount step).

## Common properties

Sent with every event.

| Property | Type | Values |
|---|---|---|
| `app_version` | enum | the app version (`PackageInfo`; the release workflow sets it from the tag) |
| `platform` | enum | `ios`, `android`, `macos`, `windows`, `linux`, `other` |
| `lang` | enum | the app's language: `cs`, `en` |
| `session_band` | band | session number: `1`, `2`, `3-5`, `6-10`, `11+` |
| `days_band` | band | days since measuring began: `0`, `1`, `2-6`, `7-29`, `30+`, `pre` (played before measuring began: `meta.json` existed) |
| `first_session` | bool | the very first session of a new install |
| `tester` | bool | tester build (`--dart-define=TESTER=true`) or tester device |

## Events

Each event answers a question from the plan (`DevConventions`
`Prompts/04-PLAN-analytika.md` §1).

### `app_open`

Cold start, or a new session after more than 30 minutes in the background.
*New player: what happens after the first launch; do they come back.*

| Property | Type | Values |
|---|---|---|
| `start` | enum | `cold`, `resume` |
| `session_band_first` | bool | the first session of this install in its `session_band` |
| `days_band_first` | bool | the first session of this install in its `days_band` |
| `day_first` | bool | the first `app_open` on this device in its local calendar day (DAU) |
| `week_first` | bool | the first `app_open` on this device in its Monday-based week (WAU) |
| `month_first` | bool | the first `app_open` on this device in its calendar month (MAU) |
| `install_week` | int | optional, only with `day_first: true`; the Monday-based week of the first measured launch |
| `day_index` | int | optional, only with `day_first: true`; days since the first measured launch, capped at 400 |
| `campaign` | campaign | optional; QR campaign of a new install, `^[a-z0-9-]{1,24}$` (not sent by Naproti) |

### `screen_view`

A screen appeared. *First-session funnel; where players go.*

| Property | Type | Values |
|---|---|---|
| `screen` | enum | `players`, `category`, `games`, `worlds`, `tournament`, `standings`, `game`, `rules`, `album`, `profile`, `shop`, `gate`, `gallery`, `other` |
| `prev` | enum | the previous screen, or `none` |

### `screen_leave`

A screen was left. *How long players stay on each screen.*

| Property | Type | Values |
|---|---|---|
| `screen` | enum | as in `screen_view` |
| `secs` | int | foreground seconds on the screen |
| `actions` | int | app events, feature uses and locked taps during the stay |

### `session_pause`

The app went to the background or is closing. Recorded at once; sent at once
unless a game is on the table. *When and where players stop.*

| Property | Type | Values |
|---|---|---|
| `active_secs` | int | foreground seconds in this session |
| `screen` | enum | the screen at the time, or `none` |
| `screen_secs` | int | foreground seconds on that screen |
| `games` | int | games played to the end since the app was launched |

### `activation`

The first game played to the end on this install. Once per install.
*New player: how fast they reach the first full game.*

| Property | Type | Values |
|---|---|---|
| `secs` | int | seconds since this session's `app_open` |

### `feature_use`

The first use of a feature in a session (see Features).
*Experienced player: what they use.*

| Property | Type | Values |
|---|---|---|
| `feature` | enum | `album`, `rules`, `rules_in_game`, `lesson`, `tournament`, `profile_add`, `restore` |

### `feature_snapshot`

After `app_open` of the 3rd, 6th and 11th session: which features this
install has ever used. *Experienced player: what they never use.*

| Property | Type | Values |
|---|---|---|
| `f_album` | bool | album opened |
| `f_rules` | bool | rule cards opened from the world choice |
| `f_rules_in_game` | bool | rule cards opened from a game's pause |
| `f_lesson` | bool | lesson started from the rule cards |
| `f_tournament` | bool | tournament drawn |
| `f_profile_add` | bool | profile added |
| `f_restore` | bool | restore tapped |
| `features_used` | int | how many of them |

### `error_shown`

The player saw an error state. *Where they struggle.*

| Property | Type | Values |
|---|---|---|
| `kind` | enum | `store_unavailable` (the shop could not get prices), `purchase_failed` (the store reported a failed purchase), `download_failed` (a world did not download) |
| `screen` | enum | the screen at the time, or `none` |

### `locked_tap`

A locked game or world tapped (opens the shop at its pack). *Which paid
packs attract players.*

| Property | Type | Values |
|---|---|---|
| `target` | enum | the pack, see Packs (without `all`) |

### `core_action`

A game played to the end at home (the app's main action, `game_finished`),
sent by `ol1n_liveops`. *How often the main action happens; feeds the review
prompt rules on the device.*

| Property | Type | Values |
|---|---|---|
| `action` | enum | `game_finished` |

### `paywall_view`

The shop page opened while something is still for sale (from the shop tile
or a locked game or world), sent by `ol1n_liveops`. *How many reach the
offer.*

### `review_requested`

The native store review dialog was asked for after a finished game, sent by
`ol1n_liveops`. The store decides whether it shows; the app never learns the
rating. *How often the prompt is offered.*

| Property | Type | Values |
|---|---|---|
| `moment` | enum | `game_finished` |

### `store_review_link`

"Rate the app" in the shop was tapped and the parental gate passed (opens
the store page), sent by `ol1n_liveops`. *How many rate on their own.*

### `game_start`

A game was set on the table from home. *Which games and worlds are played,
alone with the guide or by two.*

| Property | Type | Values |
|---|---|---|
| `game` | enum | the game id: `dama`, `mlyn`, `piskvorky`, `ctyri`, `reversi`, `ovecky`, `sachy`, `vrhcaby`, `clovece`, `mankala`, `zajic`, `halma`, `tecky`, `zebriky`, `sirky`, `pexeso`, `postreh`, `prebijena`, `prsi`, `petr`, `kvarteto`, `rychlik`, `placacka`, `domino`, `kostky`, `machacek`, `prase`, `desetitisic`, `trefa`, `sneci`, `krabicka`, `hokej`, `kulicky`, `cara`, `kulecnik`, `bowling`, `minigolf`, `sipky`, `soupana`, `knofliky`, `pinkani`, `petanque`, `blechy`, `plechovky`, `krtek`, `posuvne`, `had`, `kdodriv`, `pretahovana`, `rybky` |
| `engine` | enum | the kind of game: `board`, `cards`, `dice`, `flick`, `sport`, `arcade`, `puzzle` |
| `world` | enum | `farma`, `dzungle`, `ocean`, `vesmir`, `dino`, `hrad`, `cukrarna`, `led`, `zahrada`, `hrackarna` |
| `vs_guide` | bool | seat B is the guide (AI) |
| `from` | enum | `home` (a world tapped), `tournament` (the next tournament game), `lesson` (the lesson from the rule cards) |
| `tutorial` | bool | the guide teaches the game (a profile at the table lacks its medal, only guests, or the lesson) |
| `profiles` | int | profiles at the table, `0`–`2` (the rest are guests or the guide) |

### `game_end`

The table was left. *How often players leave before the end; rematches.*

| Property | Type | Values |
|---|---|---|
| `result` | enum | `finished`, `quit`, `background`; `ok`, `cancel`, `error` exist in every flow and are unused |
| `secs` | int | foreground seconds at the table |
| `game` | enum | as in `game_start` |
| `games` | int | games played to the end at this table (rematches included) |

### `game_result`

A game at the table was played to the end (also each rematch).
*Are games balanced; does the guide win too often.*

| Property | Type | Values |
|---|---|---|
| `game` | enum | as in `game_start` |
| `winner` | enum | `a` (seat A), `b` (seat B, the guide when `vs_guide`), `draw` |
| `vs_guide` | bool | seat B is the guide (AI) |

### `download_start`

A world's art started downloading (a grown-up tapped the download glyph).

| Property | Type | Values |
|---|---|---|
| `world` | enum | as in `game_start` |

### `download_end`

The download ended. *Where downloads fail.*

| Property | Type | Values |
|---|---|---|
| `result` | enum | `ok`, `error`, `background`; `cancel` is unused |
| `secs` | int | foreground seconds of the download |
| `world` | enum | as in `game_start` |

### `purchase_start`

Buy tapped in the shop. *Purchase funnel: which packs, from where.*

| Property | Type | Values |
|---|---|---|
| `pack` | enum | see Packs |
| `from` | enum | `locked` (the shop opened from a locked game or world), `shop` (from the shop tile) |

### `purchase_end`

The purchase ended. *Where purchases fail or are abandoned.*

| Property | Type | Values |
|---|---|---|
| `result` | enum | `ok`, `cancel`, `error`, `pending`, `background` |
| `secs` | int | foreground seconds from the request |
| `pack` | enum | as in `purchase_start` |

## Reading the data

`store-metrics report naproti` on the receiver (tester builds excluded).
Useful cuts:

1. First-session funnel: `app_open` → `screen_view` `players` → `worlds` →
   `game_start` → `activation` → second session (`session_band_first` with
   band `2`).
2. Games: `game_start` by `game`, `world` and `vs_guide`; `game_end` by
   `result` (how often a table is left before the end) and `games`
   (rematches); `game_result.winner` with `vs_guide` (does the guide win too
   often).
3. Where sessions end: the last `session_pause` per session by `screen`.
4. Shop: `locked_tap` → `paywall_view` → `purchase_start` → `purchase_end`
   by pack; `error_shown` by `kind`.
5. Worlds: `download_end` by `result` and `world`.
6. Feature adoption: `feature_snapshot` at the 6th and 11th session.

## Build and checking by hand

| `--dart-define` | Meaning |
|---|---|
| `TELEMETRY_KEY` | the app key at the receiver; empty → nothing is sent |
| `TELEMETRY_HOST` | the receiver, `https`; empty → nothing is sent |
| `TELEMETRY_DEBUG` | `true` prints events to the console instead of sending them |
| `TESTER` | `true` marks the build as a tester build |

The release workflows (`release-ios`, `release-android`) pass the key and
host from the GitHub secrets of the same names; an absent secret makes a
silent build. The key and the receiver address never go into this public
repository.

```bash
(cd app && flutter run --profile --dart-define=TELEMETRY_DEBUG=true)
```

prints one event per line; play one full game and compare with this file.
