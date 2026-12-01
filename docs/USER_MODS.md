# Mod Workshop and player mods

Open **Play → Mod Workshop** on the title screen, below the save slots.
The Workshop creates player mods inside the game's user-data directory. Enable
one for a new save under **Mod Menu → Player Mods**, or for a loaded save under
**Settings → Mod Menu → Player Mods**. Editing a mod affects its next activation;
it does not rewrite the shipped content files.

For a first example, choose **Install the example mod**, select **Frost Pack**,
then **Edit**. It adds the Frost type, the three-tier Frost Bite move and the
Frostcub/Glaciger evolution line, adds Frostcub to the Floor 1 hatchery, changes
the first trainer and increases Bab-8r's base Attack. The example is installed
only when requested; ordinary saves do not enable it automatically.

## Make a mod

Enter a name beside **Create**. Each mod has a fixed ID, a name, a version,
an author and a description. Its ID is used by saves and by everything it adds;
changing a display name leaves those references intact.

Edits save automatically after a short pause. The top-right status reports
whether saving succeeded. Returning to the list, sharing and starting a test
battle flush pending edits first. A mod can be unfinished while editing: use
**Test → Check this mod for problems** before enabling or sharing it.

The editor groups its tabs into five categories along the top (**Mod**, **Create**,
**Change**, **World**, **Test**); the tabs of the chosen category appear on the
second row, with a count of what the mod holds. The editors are visual where
that helps: portraits, stat bars, a level 1-60 growth chart and the evolution
line for minions, a card with plain-language effect lines and a damage/healing
estimate for moves, a "what this change does" summary for patches, a matchup
overview for types, an odds bar for eggs, a skill grid for trees, a map and
blueprint for rooms, and a side-by-side matchup for test battles.

The Workshop uses the game's own menu look and art. Every reference to a type,
move, minion, skill tree or trainer shows its badge, icon or portrait, both on
the field and in the searchable picker, where minions and moves also show their
type badges (searching a type name such as "fire" filters by type). Hovering any
move shows the in-game move card, as the mod would play it: the mod's own moves
and changed moves are previewed, not just recovered ones. This works on fields,
pickers, the move lists and the skill grid.

| Tab | What it edits |
| --- | --- |
| **Info** | The name, version, author and description, plus tiles that count what the mod contains and jump to it. |
| **Minions** | New minions copied from an existing minion: portrait, types, base stats (live bars and a hoverable level 1-60 chart drawn with the game's stat formula), starting moves, specialization choices, skill trees, experience rate, gem sockets, evolution and art. |
| **Moves** | New move families copied from an existing move, with one to five tiers. A move card summarises cost, targets and what each effect does. Edit costs, timing, targeting and ordered effects for each tier (effects can be reordered). Choose an existing animation and icon through **Looks like**. Each damage, heal, shield, over-time or recoil effect has a **Scales with** source, whatever its kind: **Attack** or **Healing** use the battle formula with the user's stat (so a heal can scale with Attack), and **Health/Energy stat percent** use that percentage of the user's maximum Health or Energy. **None** is a flat amount (plus its random bonus) that ignores the user's stats. Energy effects with Energy percent give that share of the *recipient's* maximum, as in the recovered moves. **Power preview** estimates each scaled effect for a chosen user level and base stat, against neutral, strong and resisted types, with over-time totals. |
| **Skill trees** | New talent trees, copied from a recovered tree or started blank, and assigned to minions from the Minions tab. See below. |
| **Types** | New types with a name, color and generated badge, or an imported badge picture (framed and resized to the game's badge size). A "matchups at a glance" summary and one clickable box per pair (x1, x1.5, x0.67) in both directions. **Existing matchups** also edits recovered type pairs. Healing follows the game's reversed matchup rules. |
| **Changes** | Patches to existing minions or individual move tiers. Removing a patch restores the original definition when the mod next activates. Minion patches list every changed field as original → new (with stat deltas) and show a tick on each stat bar where the original value was. |
| **Trainers** | Existing tower trainers' teams (shown as portraits), levels, preferred moves, reward money basis and dialogue. |
| **Hatchery** | Adds weighted minions to a floor's egg pool or replaces the pool. A stacked bar shows the resulting odds. Additions can occupy at most 90%; replacements must total 100%. |
| **Rooms** | A floor map and a to-scale room blueprint. See below. |
| **Floors** | Build new side floors with linked rooms, puzzle tiles, trainers, healing stones, fixed eggs and room PNGs. |
| **Test** | Content checks and a sandbox battle using the edited mod. Choose one to five minions per side, or fight an existing trainer. |

## Skill trees

A talent tree is the grid on a minion's level-up screen: three columns by four
rows. Each **skill** is a line of moves, up to five **ranks**; buying rank 1
teaches the first move, rank 2 the second, and so on. Rows open as the minion
spends points in the tree (row 1 at 0, row 2 at 3, row 3 at 6, row 4 at 9). A
skill may require skills from an earlier row, shown as arrows.

In the Skill trees tab, press **New tree from...** to copy a recovered tree
(or one of your own) or **New blank tree**. In the grid, press an empty box to
add a skill (pick any move; its higher tiers become the ranks), press a skill
to edit its ranks and requirements below the grid, and drag a skill to move it
or swap it with another. The tree's name is the tab label on the in-game talent
screen, so it is limited to 14 characters.

A minion has up to three trees, one for each of its three specialization moves
(the same position in both lists). Give a tree to a minion in the Minions tab
(or a minion change in the Changes tab) under **Skill trees**. **Check this mod
for problems** warns about trees no minion uses. Removing a tree also takes it
off the mod's minions.

## Rooms

The Rooms tab opens on a **floor map**: the in-game minimap with the links
between rooms. Ordinary two-way doors are faint lines; one-way and rerouted
doors get arrows, and rerouted ones are gold. Selecting a room brightens its
links and labels every room they lead to. Gold outlines mark rooms the mod edits, red rooms can no longer be
reached from the floor's entrance, and small dots show trainers, eggs, healing
and services. Use the floor buttons to change floor. Press a room to see where
its doors lead; double-click it, or press **Edit this room**, to open it.

A room opens as a **blueprint**: the real room art drawn to scale, with its
walls (red), numbered doors (teal), arrival points (green) and interaction
zones (orange). Hover for details and press a marker to select it in the
inspector. Rooms open in **focus mode**, which gives the room editor the whole
screen (**Exit focus** or Esc brings back the Workshop header). The side panel
slides over the blueprint's right edge; **Panel** or **P** hides it so the room
uses the full width. **Show** hides layers, the grid menu sets snapping, and
**Undo**/**Redo** step through every change made to the room. Mouse wheel zooms around the cursor, right or middle
drag pans and **F** fits the room again.

The blueprint is also an object editor:

- Click art, a wall or an interaction zone to select it; Shift+click selects
  several. Drag to move (snapped to the grid; hold Ctrl to place freely).
  Arrow keys nudge (Shift for 10x), Delete removes, Ctrl+D duplicates and
  Ctrl+Z / Ctrl+Y undo and redo.
- To move a trainer, select both their figure (art) and their interaction zone,
  then drag. The same works for a healing stone and its zone.
- The **Objects** card edits the selection's exact position, scale (negative
  scale mirrors) and rotation, with **Flip**, **Duplicate**, **Remove** and
  **Reset**. **+ Add to room** opens a searchable art palette, with the room's
  own art first and an invisible **Wall** for blocking movement.
- Doors, entry markers and gated walls stay where they are, because exits and
  arrival points are bound to them. Eggs, chests and healing stones can be
  moved or removed but not added, as they carry saved game state.

The inspector also offers:

- **Doors:** where each door leads and which arrival point you appear at, with
  a thumbnail of the destination, a **Reset** button and **Go there**.
- **Arrival points:** where you stand after coming through a door. Drag the
  green circle on the blueprint, or type exact coordinates. Points must stay
  inside the room; the room's walls are not checked.
- **Inside this room:** the trainer who stands there, the hatchery eggs and
  their chances, key requirements for the boss and hatchery doors, and shop,
  combiner and storage text.

Opening a room does not change it; it joins the mod when you first change
something in it. **Reset room** removes the edit.

Starting a minion or move from a copy preserves the existing game's mechanics
and presentation. A copied minion keeps its talent trees but starts with no
evolution unless you choose one. Changing a minion's starting moves does not
replace moves that an already-owned minion has learned. Each minion needs one
or two types, at least one starting move, and either zero or three specialization
choices. Initially open and locked gem sockets must total at most eight.

New moves use the existing battle executors. The effect editor supports damage,
healing, energy, stat stages, shields, reflection, periodic damage/healing,
armor, self damage, percentage-health damage, stun, freeze, buff/debuff removal,
passive stat percentages, damage redirection and critical-chance changes.
Stat-stage and stat-percentage effects require a stat selection. Each tier can
contain one to eight ordered effects. Select appropriate targets and phases for
the intended effect; copying a similar recovered move is a useful starting point.

For minion art, copy an existing sprite and adjust hue, saturation and
brightness, or import a PNG of your own. An imported picture opens in a framing
window first: drag it to move it, scroll or use the slider to zoom in or out,
**Fit** / **Fill** / **Centre** it, and **Mirror** it (battle art faces right).
Zooming out past the picture's edges leaves transparent space. The framed
square keeps the picture's own resolution up to **512 × 512 pixels**, so there
is no need to resize anything beforehand (pictures up to 4096 × 4096 can be
opened). Saved art must be at most **1 MB**, and a shared mod code or ZIP at most **64 MB** in total. Imported art is copied into the
mod and included when sharing it. A mod can contain at most 48 PNG files. Type
badges are framed the same way and saved at the recovered badge size.

The minion editor shows the dimensions of the visible art and a **Battle
scale** control. For a large minion, start around 100–130 pixels tall after
scaling and compare it with an existing minion in a Workshop test battle.
Transparent margins on imported sprites are trimmed for battle placement.
The **Minion-pedia** card accepts a one-based list position. Use 0 for default
ordering.

Under **Create → Minions → Shiny appearance**, compare the normal and shiny
sprites side by side. **Automatic** uses the evolution family's palette.
**Recolor** adjusts hue, saturation, brightness and tint on gray tones.
**Import shiny PNG** uses separate artwork at the minion's Battle scale.
Each evolution stage has its own setting. Shiny artwork is shared with the
mod and is used whenever the minion is shiny.

In the move editor, **Animation** chooses the visual and **Icon → Import PNG**
sets the move's icon separately. Icons are framed at 53 × 51 pixels. Each
tier can have its own name and energy cost. **Animation timing** can play the
visual on all targets together, on one target at a time, or once per team.
Type art has separate **Roster badge** and **Move tooltip** import buttons.
Use **Badge text** to set the lettering color on both generated badges.
**Automatic** restores the default contrast for each badge.
Each cropper uses the dimensions of its in-game slot. Generated badges use
the original bevel and tooltip fade with lettering sized to fit the type name.

## Custom Floors

Open **World → Floors** in the Workshop to see the whole floor map. Drag room
cards to arrange the map. Each wire represents an outgoing door. Drag from a
room’s gold socket to another room’s blue socket to create a one-way door, or
select a room and use **+ Door to room**. The inspector can reroute or remove
doors, set a trainer lock, place a Side Hall exit, and mark the entrance.
Rooms with no route from the entrance are marked **Unreachable**.

**+ New floor** starts with an entrance and a return door. **+ Room** adds a
room and tries to link it in both directions to the selected room. Double-click
a room or press **Edit room** to open its blueprint. **< Floor map** returns
to the overview. The arrangement of cards is saved with the mod.

In the blueprint, set the room’s size and choose Stone, Frost or Blank. Drag
the green arrival point to set where the player enters. Use **+ Object → Wall**
to add collision and **+ Feature** to place doors, trainers, healing stones
and hatchery eggs. A door can require a victory against a trainer in the
same room. Mount a door on any wall and give it a short sign in its inspector.

**Import PNG** puts a picture on the blueprint and adds it to the mod’s art
palette. Room PNGs can be up to **2048 × 2048**, with an 8 MB per-image limit.
The mod’s PNGs travel with its ZIP or share code. You can resize or reorder
placed artwork, draw it above the player, and use it for a door or trainer.

| Tile | Effect |
| --- | --- |
| **Ice slide** | Continues in the direction the player entered until they leave the ice or hit a wall. |
| **Slow ground** | Slows walking and ends forced movement. |
| **Direction arrow** | Forces movement in its marked direction until stopped by a wall or brake. Another arrow can redirect it. |
| **Conveyor** | Uses the black-and-yellow belt art and the same movement rules as a direction arrow. |
| **Solid crate** | Stops players, conveyors and jumps at the crate. |
| **Light plate** | Lights up underfoot. Its state is saved per room and tower mode. |
| **Reset tile** | Returns the player to the room entrance, stops forced movement and clears the room’s plates for the current mode. |
| **Jump pad** | Launches the player in its marked direction and clears gaps. Solid walls stop a jump. |
| **Gap** | Blocks walking. Place jump pads for both directions if the player needs to return. |

Use **Paint tiles** to stamp terrain on a 64-pixel grid. Conveyors, direction
arrows and jump pads have a direction control. Choose **Place in** to make a
tile shared, Standard-only or Hard-only. Painting over a shared tile for
one mode keeps the original tile in the other mode. **Preview** filters the
blueprint so you can inspect each layout. A custom floor uses the save’s
selected tower mode. The **Rooms** tab can also place tiles in tower rooms.

Enable **Invisible in game** on the brush or on a placed tile to keep its
effect and hide its artwork during play. The blueprint shows a translucent
overlay for hidden tiles, so you can select and adjust their placement.
On direction arrows and conveyors, **Travel (tiles)** caps movement at
64 pixels per tile after activation. Walls and brakes can stop it sooner,
and another directional tile can redirect it. Leave it at zero for
continuous travel.

Select a door and enable **Require all light plates** to lock it until all
plates in that room are lit. For a door that only needs a puzzle in Hard Mode,
place its plates in Hard Mode only. The door’s plate counter appears in play.

For a fixed hatchery, assign a minion and level to each egg. Assign the same
minion to every egg if you want a guaranteed species. Players can inspect eggs
and keep one per custom floor per save. Trainer victories and the claimed
reward persist across visits. The **Check** button verifies room links,
arrival points, trainer references and art. Playtest the actual puzzle in a
campaign save to check that the route is walkable.

To play, enable the mod under **Settings → Mod Menu → Player Mods**. In
single-player, take the tower lobby’s right-hand door into the **Side Hall**,
then use the **Custom Floors** doorway. The built-in Ice Floor is enabled
under **Experimental Content → Ice Content**. In multiplayer the lobby’s
right-hand door opens the Arena.

## Check and try it

**Check this mod for problems** builds the definitions, validates references,
room links, spawns, egg weights and art, then restores the previous catalog.
It also reports new minions without a hatchery/evolution acquisition route and
new moves not yet assigned to minions.

**Start test battle** saves the edited manifest and activates that mod in a
sandbox. The battle uses the normal battle interface, custom art/types and the
selected trainer's team and battle modifiers. An opposing team chosen directly
uses the normal practice rules. Empty move lists use starting and specialization
moves; trainer opponents also build their talents for their level.

Use **Back to Workshop** to return to the same mod and Test tab. The sandbox
does not award experience, change campaign saves or record battle history.
Editor test-team choices survive this round trip for the current game session.

The **Rooms** editor changes the existing tower graph and its rooms. The
**Floors** editor creates separate side floors. The tower map’s red marking
follows door links from the entrance and ignores keys. Try route changes in a
separate campaign save before sharing them.

## Saves and multiplayer

A save records its enabled player mods with IDs, display names, versions and
content fingerprints. Missing or invalid mods stop loading with an explanation.
Reinstall the mod to resume that save. A changed installed mod can still load;
the save refreshes its reference and the game reports the updated mod. If the
author removed content the save still needs, restore a compatible copy first.

In **Settings → Mod Menu → Player Mods**, open a mod's **Contents** to
browse its custom types, minions, moves, skill trees, floors, and counts of
changes it makes to existing content.

Turning a player mod off is refused while party/storage minions, learned moves
or skill gems depend on its added content. Other enabled mods must also retain
valid references. Stat changes recalculate through the normal stat system;
lower maxima clamp current HP/energy without granting free healing.

Multiplayer partners need the same installed player mods, including their art.
During joining, the guest can activate the host's installed mod set automatically.
Missing files or different fingerprints stop the join and name the required
mods; the game does not download them. Send their share codes or ZIPs first.
Versus race states retain the host's mod references. Leave multiplayer before
changing enabled player mods.

Mods apply in save selection order, and later patches override earlier ones.
A manually authored mod that refers to another mod must come after it. The
Workshop edits one mod against the shipped catalog; it does not provide a
dependency manager.

## Share and install

Select **Share** in the mod list or editor:

- **Save as ZIP** writes a ZIP to the user-data `mod_exports` directory and
  opens that folder. A friend uses **Import a ZIP file**. This is the quickest
  way to share a mod with custom artwork.
- **Copy code** puts an `MHMOD1:` share code on the clipboard. A friend uses
  **Paste a share code → Paste & install**. For a downloaded `.txt` containing
  the full code, choose **Open code file** in the same dialog.
- **Open mods folder** opens the installed mod folders for manual editing or
  copying. A ZIP can contain `mod.json` and `sprites/` directly, or one containing
  folder with that structure.

Installing over an existing ID asks for replacement in the Workshop. Installation
validates the bundle and its PNGs, then stages the replacement before swapping
folders. Use **Test → Check this mod for problems** to check it against the
game's catalog. The game also validates the mod when a save activates it.
Manifest saves keep a backup. Deleting a mod removes its installed folder, so
saves using it need a compatible copy reinstalled before they can load again.

## JSON format

Each installed mod lives at `user://mods/<id>/mod.json`, with optional flat PNG
files under `sprites/`. Mods are JSON data and PNGs. They cannot register scripts
or supply effect executor paths. IDs use 2–32 lowercase letters, digits or
underscores, starting with a letter. The `base`, `extended` and `user` namespaces
are reserved. Added content IDs use `<mod_id>:<kind>/<local_name>`, where a local
name contains lowercase letters, digits or underscores.

This complete small mod changes Bab-8r's base Attack:

```json
{
  "format": 1,
  "id": "bab_balance",
  "name": "Bab Balance",
  "version": "1.0.0",
  "author": "Your name",
  "description": "A small Attack boost for Bab-8r.",
  "minion_patches": [
    {"target": "base:minion/anteater_1", "stats": {"attack": 34}}
  ]
}
```

Optional top-level arrays are `types`, `type_chart`, `moves`, `talent_trees`,
`minions`, `minion_patches`, `move_patches`, `trainers`, `hatchery`, `rooms` and `floors`.
The bundled [`frost_pack.json`](../content/mods/examples/frost_pack.json) is a
larger working example. Workshop edits write the same format; the generated
JSON is also a reference for the supported fields.

Move family records hold `id`, `name`, `description`, `type`, `looks_like`
(an existing move tier ID) and a `tiers` array. The builder generates
`<family>/tier1` through `/tier5`; minions and trainers reference those tier IDs.
Move patches use `target` to name one existing tier. Minion additions use `id`
and `based_on`; patches use `target`.

Hatchery JSON uses zero-based source floors: `floor: 0` is Floor 1. The UI shows
one-based floor numbers. A hatchery rule has `mode: "add"` or `"replace"` and
`entries: [{"minion": "<id>", "weight": 15}]`.

Talent trees have an `id` (`<mod_id>:talent_tree/<name>`), a `name` of at most
14 characters, and `nodes`: `{"column": 0-2, "row": 0-3, "moves": [1-5 move tier
IDs, one per rank], "requires": ["<column>_<row>", ...]}`. At most one skill sits
in each box, and a skill may only require skills from an earlier row. A minion
uses trees through its `talent_trees` list (up to three), which may mix
recovered trees and the mod's own.

Room edits use the room's `target` ID, `exits` with existing `transition_id`
values and `target_room_id`/`target_spawn_id`, and `interactions` with existing
interaction IDs. Trainer interactions accept `encounter_id`; other supported
interaction fields live inside a `set` object. Arrival points are edited
with `spawns`: `[{"id": "entry-1", "x": 417, "y": 672}]`, using the room's
existing spawn IDs and coordinates inside the room. Room objects are edited
with `objects`, addressed by their index in the room's payload:
`{"index": 12, "x": 400, "y": 310, "x_scale": 1.5, "y_scale": 1.5, "rotation": 90}`
moves or resizes one (any subset of fields), `{"index": 12, "remove": true}`
hides it, and `{"add": "plantRoom_bush", "x": 200, "y": 150}` places new art
(`"collRect"` adds a wall). Removed objects keep their index, so later indices
never shift; added objects follow the room's own in order. The game applies
them to a copy of the room's payload and rebinds healing stones to their zones.
Unknown references,
unsupported interaction fields and malformed field types are rejected before
activation.

A custom floor has an `id` of the form `<mod_id>:floor/<name>`, a `name`,
optional `description`, a local `start_room` ID, and a list of `rooms`.
Each room has a local `id`, `name`, `template`, `width`, `height`, `entry_x`,
`entry_y`, plus `objects` and `features`. Optional `map_x` and `map_y` fields
store where its card appears on the Workshop map. Each feature has a local `id`,
`kind`, `x`, and `y`. Puzzle objects can set `puzzle_mode` to `all`,
`standard` or `hard`, and `puzzle_hidden` to `true`. Arrows and conveyors
can set `travel_tiles` to a whole number from 0 to 40. These settings also
work on puzzle objects in room edits. Door features use `destination`, can set
`requires_trainer` to a local trainer feature ID, and can set
`requires_lit_tiles` to `true`. An egg sets `minion` and
`level`. Use a `return` feature to get back to the Side Hall. The bundled
[Ice Floor manifest](../content/mods/builtin/ice_floor.json) shows the complete
layout, including imported-source art names, door mounts and trainer teams.

## Implementation and checks

`UserModRepository` handles manifests, PNGs, fingerprints, share codes and ZIPs.
`UserModBuilder` builds definitions and records reversible patches.
`UserModService` activates one mod set on the shared catalog and restores it
when saves change. The Workshop controller owns sandbox transitions; its view,
form helpers and searchable pickers live under `src/presentation/mod_workshop/`.

Focused checks:

```powershell
godot --headless --path . --script tests/user_mods_smoke.gd
godot --headless --path . --script tests/mod_workshop_smoke.gd
godot --headless --path . --script tests/multiplayer_network_smoke.gd -- --user-mods
```

The Workshop check can also run with a renderer and
`-- --capture-dir=res://build/workshop` to capture its screens. These fixtures
use scratch mod folders and in-memory campaign repositories.
