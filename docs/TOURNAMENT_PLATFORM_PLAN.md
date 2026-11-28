# Min Hero Extended — Tournament Platform Plan (draft)

Status: **proposal; stack decided, second-round questions open** (see [Open questions](#13-open-questions)).
Hosting target: **Namecheap Stellar Plus** (shared cPanel, CloudLinux LVE limits).

**Decided (2026-11-25):** PHP 8 + MariaDB API · Svelte + Vite (TypeScript) static SPA ·
website in a **separate repository `C:\Dev\basard\min-hero-hub`** · **voting site ships first** ·
voters must be **members of the Discord server `1260113819124895744`** · ballots list
**base campaign minions only** (`base:` namespace; recovered Flash mods and Ice Content excluded) ·
poll results are **always public and live** · site at **https://min-hero.angelfirela.dev**
(`.dev` is HSTS-preloaded, so HTTPS through cPanel AutoSSL is mandatory; Discord OAuth redirect
`https://min-hero.angelfirela.dev/api/auth/callback`) · hosting **stays on Stellar Plus** for the
expected 10–20 players (the GCP e2-micro VM runs other bots and is not used) · match lengths
**Bo1 / Bo3 / Bo5** (no Bo2) · new votable rules: **health multiplier** and **speed tiebreak**.
This game repo keeps the game-side work: catalog export tool, golden vectors, the
ruleset/team-code readers and the in-game Tournament Mode.

**Progress (2026-11-27):** Phase 0–1 built and verified locally, not yet deployed or committed.
`tools/export_web_catalog.gd` exports the bundle (125 minions, 887 moves, 165 trees, images,
5 250 golden stat lines, 1 125 talent builds; pedia #86–102 = Rexabee…Seiryu as in Kylast's rule).
`C:\Dev\basard\min-hero-hub` has the voting site: Discord login with server-membership check, eight
question kinds including minion bans, move tier caps and **availability with write-in dates**
(weekends suggested by default, the date with the most "Yes" wins), live public results, admin editor
with Tournament rules / Ban list / Schedule presets, Discord webhook outbox, light Minion-pedia.
Its `docs/DEPLOY.md` covers cPanel. Deployed to https://min-hero.angelfirela.dev on 2026-11-27.

**Progress (2026-11-27, later):** Phases 2–4 built and tested locally (not deployed yet).
Team builder with the game's skill-tree layout and exported in-game move tooltips; talent rules
ported to TypeScript and PHP, both agreeing with all 1 125 golden builds (the game counts a
starting move inside a tree and a move shared by two trees as owned ranks, so a build is a set of
known moves, not per-node ranks). Tournaments with all five formats, byes, check-in, reports,
admin tools and Discord pings (full simulations pass). Game side: `TournamentTeam` (MHT1 codes,
Arena "Tournament team…"), and Tournament Mode (title screen **Tournaments**, account link on
`/link`, hidden picks, `TournamentRelay` carrying lockstep commands over HTTPS; an end-to-end test
plays a full battle through the relay with every state check verified). See docs/TOURNAMENTS.md.
Still open: engine support for the speed tiebreak variants (incl. per-tie rock paper scissors).

---

## 1. Goals

1. **Rules voting**: community votes on bans/restrictions (minions, move tiers),
   formats, match length, duplicates, reserves, gems… Votes guide; the admin decides.
2. **Minion-pedia website**: reactive stats (level slider, +5% bonus), evolutions,
   skill trees, moves, type chart.
3. **Team builder + sharing**: level-60 builds (talents, +5% stat bonus, later gems),
   saved teams, share codes importable into the game.
4. **Tournaments**: admin-only creation, start date, registration in advance,
   rules that can be finalized later, check-in, brackets/standings, Discord announcements.
5. **In-game Tournament Mode**: link account, see your match, pick team, play,
   results + replays reported automatically, admin controls rounds/no-shows/forfeits.

## 2. Hosting constraints that shape the design

| Stellar Plus reality | Consequence |
| --- | --- |
| Shared hosting, LVE limits on CPU/RAM/**entry processes** | Every request must be short. No long-polling, no long-lived workers. |
| WebSockets not guaranteed on shared hosting | **Short HTTP polling** for live state. Fine for a turn-based game and a ~10–40 player community. |
| No always-on process (a Discord bot gateway would be killed) | Discord via **webhooks** + mentions; scheduled work via **cron**. |
| PHP + MySQL/MariaDB are first-class; Node.js exists via cPanel/Passenger but is idle-killed | Recommended backend: **PHP 8 + MariaDB** (see Q1). |
| Static files are cheap | Frontend is a **static SPA** + static catalog JSON/images; the API only handles dynamic data. |
| No Godot on the server | The server **never simulates battles**. It relays commands and records results. |

Expected load: 10–20 players, a handful of simultaneous matches, so ~1 s short polling stays far
below the entry-process limit. The user's GCP e2-micro VM is shared with other bots and is **not**
part of this design. Escape hatch only if the community grows a lot: move the match relay to a
Cloudflare Worker/Durable Object (WebSockets), keep everything else on Namecheap.

## 3. Architecture

```
            ┌──────────────── Namecheap (yourdomain) ────────────────┐
Browser ───▶│ Static SPA (pedia, builder, votes, brackets, admin)    │
            │ /data/catalog-<ver>.json + /img/*.webp  (from Godot)   │
            │ /api/*  PHP 8 ──▶ MariaDB                               │
            │ cron (1 min): deadlines, check-in, no-shows, outbox     │──▶ Discord webhooks
            └──────────────▲──────────────────────────▲──────────────┘
                           │ HTTPS (token)            │ OAuth2
Godot game ────────────────┘                    Discord login
 (Tournament Mode: match lobby, picks, battle commands, results, replays)
```

**Key idea: battles run on the two players' machines with the existing deterministic engine;
the website is the relay + referee log.**
The engine is already lockstep (seeded `BattleRng`, `submit(command)` with revisions,
16-bit state checks used by replays). Instead of ENet peer-to-peer (which needs a port
forward), both clients post their commands to the API and poll for the opponent's.
Turn-based play tolerates 1 s polling easily. Benefits:

- **No port forwarding / NAT problems**; works for anyone who can open a website.
- The server-generated **seed** and server-locked **teams** remove client trust for setup.
- The server **keeps the full command log** = replay + reconnect (a client that crashes
  rebuilds the battle by re-running the log) + dispute evidence.
- Both clients post their state check per revision; a mismatch flags a desync/cheat.

## 4. Data pipeline (single source of truth = the game)

A headless Godot tool `tools/export_web_catalog.gd` dumps the `ContentCatalog`:

- `catalog-<contentVersion>.json`: minions (types, base stats, growth, evolution + level,
  pedia number, gem sockets, initial/specialization moves, talent tree IDs), talent trees
  (3×4 grid nodes, ranks, prerequisites), move families/tiers (cost, cooldown, targets,
  effects + the Workshop's plain-language effect lines), types + type chart, gems, stat bonus list.
- Portraits, move icons, type badges → WebP (only what the site uses, not the 44 MB art tree).
- **Golden test vectors**: stats for many (minion, level, bonus) cases and lists of valid/invalid
  talent builds computed by Godot. The website's TypeScript/PHP ports must reproduce them in CI,
  so the stat calculator and talent validator never drift from the game.

Re-run on every game release; the site can host several catalog versions (tournaments pin one).
Because the website is a separate repository, the export writes a versioned bundle
(`catalog-<ver>.json`, images, `golden-<ver>.json`) that a script copies into the web repo's
`public/data/` and `tests/golden/`; the web CI fails if its ports disagree with the bundle.

## 5. Website features

### 5.1 Accounts (Discord OAuth2)
- Login with Discord (`identify`; optionally `guilds` to check membership of your server).
- Roles: `admin` (your Discord ID in server config, cannot be granted from the UI),
  `organizer` (optional later), `player`.
- **Game linking via device code**: the game shows `ABCD-1234` → you enter it on
  `/link` while logged in → the game receives a revocable per-user API token. No passwords ever.

### 5.2 Minion-pedia
- Grid with filters (type, stage, pedia number range, source mod), search.
- Minion page: art, types, base stats, **level slider 1–60** with live stats and the
  **+5% bonus** toggle (ports `LegacyMinionStats.raw_stats`), evolution chain with levels,
  the three skill trees as clickable grids, all learnable moves, type matchups.
- Moves page: family → tiers table (energy, cooldown, targets, effects), who learns it.
- Type chart page (damage and the reversed healing rules).

### 5.3 Team builder
- Level 60 assumed. **17 talent points** at Lv60 (`maximum_talent_points(60)`), specialization
  and tree-unlock rules ported exactly from `CampaignProgressionService.talent_choices`.
- Pick the **+5% stat bonus** (health / energy / attack / healing / speed).
- Gems (only when a ruleset enables them): sockets, tier caps, budget meter.
- Live validation against a chosen ruleset ("Death Call is banned", "Holy Light capped at tier 3").
- Save teams/pools to your account; **share links + share codes** (`MHT1-…`) that the game imports.

### 5.4 Voting (rules polls)
Admin creates a poll (global or attached to a tournament). Question kinds:

| Kind | Example |
| --- | --- |
| Single choice | Best of 1 / 3 / 5; format; team preview detail; health multiplier; speed tiebreak |
| Multi choice | Which mod rules apply (Piercing Over-Time, Gem Affinity) |
| Number/range | Pool size (8?), gem stat budget, max gem tier |
| **Per-minion tri-state** | Allowed / Restricted (max 1 per team) / Banned — grid of portraits |
| **Per-move tier cap** | Each family: no cap / cap at tier N / banned |
| Yes/No | Duplicates allowed? Reserve minions? |

- Ballots editable until close; results as bars/heatmaps (e.g. "% wanting Domisteam banned"),
  **public and live** for everyone (decided; herding accepted for transparency).
- **Anti-brigading**: one ballot per Discord account, and the voter must be a member of the
  Discord server `1260113819124895744` (checked at login with the `guilds` scope and re-checked
  when a ballot is cast if the cached check is older than a day).
- Ballot roster: **base campaign minions** and their move families only.
- The admin "finalizes" a ruleset version from the results (votes are guidance, not automatic).

### 5.5 Tournaments
- **Admin-only** create/edit (enforced server-side by role, never by hidden UI).
- Lifecycle: `draft → announced (registration open) → rules locked → check-in → running → finished`.
  Rules may stay "pending vote" during registration; pools are re-validated when the rules lock
  and players get time to fix invalid builds.
- Registration: register + submit a **pool** (e.g. 8 builds). Species public, builds private.
- Brackets/standings pages for every format (section 7), schedule, participant list.
- Player pages: history, win/loss, replays, favourite minions.
- Later: usage stats (pick/ban/win rate per minion), handy for the next tier-list argument.

### 5.6 Admin panel
Create/publish tournaments, manage polls and rulesets, seed, start each round, see live
match status, extend timers, award wins / forfeits / DQs, reset or replay a game, resolve
disputes (with the command log/replay), edit Discord webhook settings. Every admin action
goes to an **audit log**.

### 5.7 Discord integration (works on shared hosting)
- **Channel webhooks**: announcements ("Registration open", "Round 2 started"), with a
  `@Tournament` role ping and per-match player mentions (`<@discordId>`), so players get notified.
- Messages are queued in a DB outbox and sent by cron (retries, rate limits).
- **DMs need a bot** (REST is fine from PHP, but bots must share a server and have connected to the
  gateway once). Proposed as a later, optional phase; webhooks + mentions cover the need.

## 6. Ruleset model (the contract between website and game)

```jsonc
{
  "content_version": "1.7.0+abc123",       // game/catalog version the rules apply to
  "battle": { "team_size": 5, "level": 60, "talents": "max",
              "stat_bonus": "free_choice",   // or "none"
              "star_upgrades": "none", "ivs": "none",
              "health_multiplier": 1,             // 1 | 3 | 5 × max health (longer, less bursty games)
              "speed_tiebreak": "seeded_battle",  // see "Speed tiebreaks" below
              "mods": { "piercing_over_time": false, "gem_affinity": false } },
  "pool":   { "size": 8, "public": "species", // what opponents see before the match
              "preview": "species_types",     // in-match team preview detail
              "pick": "pick_5_each_game",     // or "opponent_bans_n" + "bans": 1
              "duplicates": "allowed" },      // "species_clause" | "line_clause"
  "minions": { "base:minion/x": "banned" },
  "groups": [ { "name": "Legendaries (pedia 86–102)", "members": ["…"], "max_per_team": 1 } ],
  "moves":  { "base:move_family/death_call": "banned",
              "base:move_family/holy_light": { "max_tier": 3 } },
  "gems":   { "enabled": false, "max_tier": 2,
              "budget": { "scope": "per_minion", "stat_points": 0 }, "skill_gems": false },
  "match":  { "best_of": 3, "rematch_tokens": 0 }, // best_of: 1 | 3 | 5
  "timers": { "check_in_minutes": 30, "no_show_minutes": 15, "decision_seconds": 90 }
}
```

**Health multiplier.** Applied once when the battle spec is built: `max_health` and starting
`health` of every combatant × 1, 3 or 5. Energy, attack and healing are unchanged, so fights last
longer and one-turn bursts matter less. Pure setup data, so the deterministic engine needs no new rule.

**Speed tiebreaks.** Today `_build_turn_order` sorts by effective speed, then **slot index**
(lower slot first, whatever the team), then `tie_first_team`, then instance ID. `tie_first_team`
comes from the setup (`seed & 1` in arena fights) or one RNG roll. So the "coin flip" only decides
between two minions with equal speed *and* the same slot. Tournament options (all votable), applied
only to ties between opposing minions:

| Value | Rule |
| --- | --- |
| `seeded_battle` | Current behaviour, one seeded coin per battle (`tie_first_team`). Slot order still applies first. |
| `seeded_battle_no_slot` | One seeded coin per battle, decided before slot order, so the coin really settles cross-team ties. |
| `seeded_per_tie` | A fresh seeded roll for every tied pair each round (derived from seed + round + IDs, so it never consumes the battle RNG). |
| `rock_paper_scissors` | **Every time** a speed tie happens, the battle pauses and both players commit R/P/S to the server, which reveals both once locked (repeat on a draw). The winner's minion acts first; the result is recorded as a command so replays reproduce it. |
| `random_stat` | The seed picks one other stat (health / energy / attack / healing) per battle; the tied minion with the higher value goes first; equal again → seeded coin. |
| `alternate` | Ties alternate between teams each time one occurs (first one by seeded coin). |
| `higher_seed` | The player with the better bracket seed / standing wins ties (deterministic, rewards earlier results). |
| `loser_previous_game` | In Bo3/Bo5, the loser of the previous game wins ties in the next (game 1 by seeded coin). |

These need a small engine extension (`setup.speed_tiebreak` + data), tested with replays so all
three engines (both players + replays) agree.

- Move cap = the talent rank above the cap simply can't be bought (points go elsewhere).
- Kylast's proposal maps directly: 5v5, pool of 8 public / builds private, legendary group max 1,
  Bo3 for elimination; Death Call + Destabilize proposed bans go to the vote.
- Unevolved forms at Lv60, gems and IVs default to "not allowed / zero", but they can be voted on.

## 7. Formats and match length

| Format | Notes |
| --- | --- |
| Single elimination | Byes for non-power-of-2; seeding random or manual. |
| Double elimination | Winners/losers brackets; grand final reset option. |
| Swiss | N rounds ≈ log2(players); pairing by score, no repeats; Buchholz tiebreak. |
| League / round robin | Everyone plays everyone; best for ≤8 players. |
| "Leaderboard" (Kylast) | Pair by equal losses, refresh every 3 games; final = most wins vs fewest losses. |

Match length: **Best of 1 / 3 / 5** (Best of 2 dropped, so a set never ends in a draw).
Kylast's **rematch tokens** stay available as an option for any non-elimination format: each player
gets N tokens (3 proposed) to replay their most recent opponent, never the same player twice.

## 8. In-game Tournament Mode

New title-screen entry **Tournaments** (and in the Multiplayer panel):

1. **Link account** (device code, section 5.1). Token stored in user settings, revocable on the site.
2. **My tournaments**: registered events, the current match, the opponent, the deadline.
3. **Match lobby** (both players present, "Ready" + check-in timer; the server marks no-shows).
4. **Team preview**: the opponent's 8 species (public) → each player picks 5 (and bans if the format
   has them). Picks are sent to the server and **revealed only when both are locked**. With the
   `rock_paper_scissors` speed tiebreak, each tie during the battle triggers a commit/reveal throw.
5. **Battle**: the server returns the spec `{seed, rules, both locked builds}`. Each client builds
   combatants from the *builds* via a new `TournamentTeamBuilder` (not from client-sent stats like
   the current arena's `provide_pvp_team`). Battle role `tournament` in `main.gd` behaves like
   `pvp`, but the transport is the HTTP relay:
   - `POST commands {revision, command, state_check}`, `GET commands?after=n` (poll ~1 s when waiting).
   - **Reconnect**: re-download the spec + log and fast-forward the engine.
   - **Decision timer** (optional): on timeout the server records a `timeout` marker and both
     clients play that turn with `submit_ai_turn()`, which is deterministic, so nobody needs to wait.
6. **Result**: both clients report the winner + final check; agreement = auto-confirmed.
   Mismatch or a missing report = dispute for the admin. The replay is stored server-side
   (spec + command log) and the game also uploads its `MHR1-` share code.
7. Next game of the set (re-pick 5 if the format allows), then the match closes and the bracket updates.

Spectating: other players' games can watch from the same log (they run the engine locally,
like replay playback). A **browser replay viewer** (Godot web export of the replay scene) is a stretch goal.

Version gate: the tournament pins `content_version`. The game refuses to enter a tournament match
with a different version or with player mods active (reusing the mod fingerprint check).

## 9. Integrity & anti-abuse

- Server-side role checks; admin identity = Discord user ID allowlist in server config.
- CSRF protection for cookie sessions; per-route rate limits (DB-backed); input size caps.
- Builds validated server-side (PHP port + golden vectors) **and** again in the game.
- Seeds generated by the server; picks use server-held commit/reveal.
- State checks from both clients each revision; result agreement required.
- **Known limit**: in lockstep, each client holds the opponent's full team once the battle starts,
  so a modded client could reveal hidden builds *during* a battle. Mitigated (nothing is sent
  before lock-in, replays audited), not prevented. Fine for a community event; documented in the rules.

## 10. API sketch

```
Auth     GET  /auth/discord · GET /auth/callback · POST /auth/logout · GET /api/me
Link     POST /api/device/start → {user_code, device_code} · POST /api/device/poll · POST /api/device/approve (web)
Catalog  static: /data/catalog-<ver>.json
Teams    GET/POST/PUT/DELETE /api/teams · GET /api/teams/code/:code
Polls    GET /api/polls/:id · PUT /api/polls/:id/ballot · GET /api/polls/:id/results
Tourn.   GET /api/tournaments · GET /api/tournaments/:id · POST …/register · PUT …/pool · POST …/checkin
Match    GET /api/matches/:id · POST …/ready · POST …/picks · GET …/games/:n/spec
         POST …/games/:n/commands · GET …/games/:n/commands?after= · POST …/games/:n/result
Admin    POST /api/admin/tournaments · PATCH …/:id · POST …/:id/rounds/start · POST /api/admin/matches/:id/override
         POST /api/admin/polls · POST /api/admin/rulesets/:id/finalize · GET /api/admin/audit
```

## 11. Database sketch (MariaDB)

`users`, `sessions`, `game_tokens`, `device_links`, `teams`, `team_members`, `polls`,
`poll_questions`, `ballots`, `rulesets` (versioned JSON), `tournaments`, `registrations`,
`pools` (snapshot of 8 builds at lock), `rounds`, `matches`, `games`, `game_commands`,
`game_checks`, `replays`, `disputes`, `discord_outbox`, `audit_log`, `rate_limits`.

## 12. Roadmap

| Phase | Deliverable | Notes |
| --- | --- | --- |
| **0. Foundations** | Repo layout, hosting skeleton (SPA + PHP API + DB migrations), Discord app, catalog/image export + golden vectors, deploy script (FTP/SSH to cPanel) | |
| **1. Vote** | Discord login, polls (all question kinds incl. minion tri-state and move tier caps), results, admin poll editor, light minion/move browser for voting | Fastest path to the community's current need |
| **2. Pedia + builder** | Full pedia, stat calculator, evolutions, skill-tree builder, moves, type chart, saved teams, share codes | Builder is required for tournament pools |
| **3. Tournaments (web)** | Create/announce/register/pools/check-in, all formats, match pages, manual result + replay-code reporting, admin tools, Discord webhooks; **in-game "import tournament team" for the existing Arena** | A first tournament can run here (Arena + direct connection, results reported on the site) |
| **4. In-game Tournament Mode** | Account link, match lobby, preview/picks, HTTP relay battles, reconnect, timers, auto results, replay storage | Removes port forwarding and manual reporting |
| **5. Extras** | Browser replay viewer, usage stats, DMs via bot, seasons/Elo | |

Suggested first event: Phase 1 now; Phases 2–3 for a first tournament in December
(Arena-based); Phase 4 for the second.

## 13. Open questions

Answered: backend PHP 8 + MariaDB; first milestone = voting site; frontend Svelte + Vite;
website repo `C:\Dev\basard\min-hero-hub`; voters = Discord server members; ballots = base
campaign minions only; results public and live.

Still open (needed by deploy time at the latest):
1. ~~Domain~~ (decided: `min-hero.angelfirela.dev`).
2. ~~Voter eligibility~~ (decided: server members).
3. Is the site readable without login (pedia/brackets/results public, voting/registration logged-in)?
4. Phase 3 matches: Arena over direct connection (port forward/VPN), or wait for Phase 4?
5. Are unevolved forms at Lv60 allowed by default, or only via vote?
6. Should team share codes also work outside tournaments (Arena with imported teams)?
7. Do you want an `organizer` role for trusted helpers (e.g. Kylast as referee), or admin only?
8. Is the hidden-information limit of lockstep battles (section 9) acceptable?
