# Tournaments (Min Hero Hub)

Community tournaments run on **[Min Hero Hub](https://min-hero.angelfirela.dev)**: rules votes,
a team builder, registration, brackets and Discord announcements. The game plays the matches.

## Playing a match from the game (Tournament Mode)

1. **Link once.** Title screen → **Tournaments** → **Link my account**. The game shows a code
   like `ABCD-EFGH`; open **min-hero.angelfirela.dev/link**, log in with Discord and enter it.
   The game continues by itself. Unlink from the same panel or from the website.
2. **Your match.** When the website opens your match, it appears in **Tournaments**: the
   opponent, the set score and their pool (species only).
3. **Hidden picks.** Pick the minions you bring from your registered pool and lock them. Nobody
   sees the picks until both players have locked; then only the picked builds are sent.
4. **Battle.** **Start battle** opens the normal battle screen. Both games run the same engine;
   each move goes through the website (no port forwarding, no host). Forfeit works as usual.
5. **Result.** Both games report the winner. Matching reports settle the game; the next game of
   the set starts at the picks again; the website moves the bracket on and pings Discord.
   If the two games ever disagree, the game is marked disputed and the admin settles it.

## Arena with a tournament team

Without Tournament Mode, two players can still play in the multiplayer lobby Arena with their
registered builds: at the Arena door, **Tournament team…** → paste the `MHT1-…` team code →
pick up to 5 → **Use these minions**. Every arena fight then uses those level-60 builds (no gems
or star upgrades) until **Use my party**. Results are reported on the website by hand.

## How it works

| File | Role |
| --- | --- |
| `src/application/tournament_team.gd` | `TournamentTeam`: decodes/encodes `MHT1-` team codes (same format as the website), replays each build through `CampaignProgressionService.talent_choices` so only reachable builds are accepted, builds level-60 combatants (health multiplier, mod rules). |
| `src/infrastructure/hub_client.gd` | `HubClient`: HTTPS JSON calls, the account token (`user://hub_account.json`, sent as `X-Hub-Token`). A `base_url` in that file points the game at a local test server. |
| `src/application/tournament_relay.gd` | `TournamentRelay`: the NetSession surface `main.gd` uses for lockstep battles (`send_battle_command`, `battle_command_received`, peer ids), carried over HTTP: each command gets the next sequence number; the opponent's are polled every second. The state check is sent as text so 64-bit fingerprints survive JSON. |
| `src/application/tournament_mode_controller.gd` | Shell glue: opens the panel, builds the arena-style battle spec from the website data (identical on both games), runs the battle with `main.gd.hub_relay`, returns to the match. |
| `src/presentation/tournament_mode_view.gd`, `tournament_team_panel.gd` | The Tournaments panel and the Arena's tournament team picker. |

## Tests

```powershell
godot --headless --path . --script res://tests/tournament_team_smoke.gd
```

Decodes a code made by the website, checks every build against the game's golden builds,
round-trips the encoder and checks the health multiplier and tampering refusal.

`res://tests/tournament_relay_e2e.gd` needs a running Min Hero Hub API with two linked test
accounts (`--setup=<json>`): two engines play a whole battle through the relay, verifying the
state check on every turn, then both report and the website settles the match.

## Not yet

- Speed tiebreak options other than the current per-battle coin flip (and rock paper scissors
  for every tie) need an engine extension; the website already stores the chosen rule.
- Spectating a Tournament Mode battle and a browser replay viewer.
