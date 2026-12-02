# Beacon Climb

The fourth game built on Tiamat, of a fourth genre: a platformer seen from the side. The player climbs from the foot of a cliff, over the windy ledges, to the summit, and lights its beacon. It is short on purpose: three levels made of nothing but the `platformer` module's pieces and the core's travel, saves and achievements, and keeps the foundation honest for a world seen from the side rather than from above.

## Run

From the repository root, link the foundation and the addons once, then open `games/platformer1/project.godot` in Godot:

```text
node tools/link.js --game platformer1
```

The main scene is the core title screen, `res://tiamat/core/ui/title_screen.tscn`. `node tools/validate.js --game platformer1` runs this game's checks; its runtime check climbs the three levels, lights the beacon, saves and loads, and ends with `Climb smoke passed.`. The version lives in `config/version` of `project.godot`; a release is the tag `game/platformer1/v<version>`.

## Layout

```text
game/data/         Data resources, listed in the content pack content.tres
game/world/        The three levels: the Cliff Foot, the Windy Ledges and the Beacon Summit
game/player/       The player scene, the platformer module's SideViewPlayer
game/ui/           The HUD, which holds the core pause menu
game/i18n/         The Simplified Chinese catalog of the game's own text
game/game_setup.gd The game's own module
test/unit/         The player, the levels' pieces and their ways between them
test/runtime/      The climb smoke: the three levels, a fall, a stomp, the beacon, save and load
```

## Gameplay

- The player runs and jumps (the module's `SideViewPlayer`): a held jump leaps higher than a tap, a jump still leaves a ledge a moment after running off it, and down with jump drops through a plank (layer 6, `Platform`, the player's `drop_through_mask`)
- The Cliff Foot teaches the moves: a rock to hop on, a gap, a plank to jump up through and drop through, and a ladder up to the cliff (`SideViewLadder`), or a spring beside it (`SideViewSpring`)
- The Windy Ledges carry the player over a wide chasm on a platform (`MovingPlatform`), past a beetle that walks its ledge (`SideViewPatroller`: coming down on it stomps it, and its touch otherwise puts the player back), then up a stair of planks and over loose stones that give way under a player who stops on them (`CrumblingPlatform`), with a flag at each stretch (`SideViewCheckpoint`): a fall (the levels' `Fall`, a `RespawnZone` under them) brings the player back at the last flag they touched, or where they came in
- The Beacon Summit has spikes (`RespawnZone`), a lift that rises to a ledge, and a ladder to the summit, where touching the beacon lights it (a `SideViewCheckpoint` with a `world_flag`, which stays lit in that save, and the actions that unlock Beacon Keeper); a cleft hangs over the summit whose frosted sides the player climbs by sliding down and leaping off them (the player's `wall_slide_speed` and `wall_jump_push`, on layer 7, `Climbing Wall`, its `wall_mask`, so the levels' edges are never climbed) to a feather at its top
- Two feathers in each level and one atop the summit's cleft, seven in all, on the way or a little off it (the core's `Collectible`): a feather found stays found in that save, and the HUD counts them from the first (`CountLine`)
- Four achievements: Into the Wind and Above the Clouds for reaching the levels, Feather Finder for all seven feathers (triggers in `game/data/triggers/`), and Beacon Keeper for the beacon
- Two records under the achievements, kept across saves: the Fastest Climb, the time played to the beacon in the fastest save (`KEEP_FASTEST_PLAY_TIME`, a `RecordData` that `shows_time`), and the Beacons Lit, one for each time the player lights it; the HUD tells the time played beside the level's name (`PlaceLine.shows_play_time`), so the player sees the climb against the record
- The game saves on its own after each travel between levels (`AutoSave`); the clock stands still

Everything else is the foundation's: the title, pause and settings menus, the controls (jump on Space or A, the touch controls' Jump button on a phone), travel, saving, the profile and the triggers.
