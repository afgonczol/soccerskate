# Goal Kickflip

*(working title)*

Rocket League-style soccer, but you're a skateboarder on a rocket-powered board.
Score goals in an outdoor concrete skatepark, earn boost by landing tricks off ramps, and use
that boost to fly and launch even higher.

Status: **Phase 2 (tricks & boost loop)**, plus a first look pass. A skater rides the Urban
Lot, a concrete bowl sunk into a city block with bleachers, big screens and team-colored
graffiti: carve and powerslide, ride up the bowl walls and launch off the coping, hit kickers
and humps, jump, double jump, boost and fly with full air control. Flip, grab, spin and
backflip in the air, grind rails, ledges and the coping, and link it all with manuals. Landing
a combo turns it into boost; ramp launches pay 4× what flat-ground ones do. Runs on a 60 Hz
netfox rollback loop.
See [docs/DESIGN.md](docs/DESIGN.md) for the design, roadmap and technical plan.

## Running it

1. Install [Godot 4.7.2](https://godotengine.org/download) (standard build, not .NET).
2. Open `project.godot` in Godot and press **F5**.

Or from a terminal:

```bash
godot --path . res://src/main.tscn
```

### Controls (so far)

| Action | Controller | Keyboard + mouse |
|---|---|---|
| Steer | Left stick | A / D |
| Push | RT | W |
| Brake | LT | S |
| Powerslide | LT + steer | S + A / D |
| Jump (hold for higher; tap again in the air for a second jump) | A | Space |
| Boost | RB | Shift or right mouse |
| Air: pitch / yaw | Left stick | W S / A D |
| Air: roll (hold, then steer) | LT | Left Ctrl |
| Flip trick (stick picks which) | X | Q (+ WASD) |
| Grab trick (hold; stick picks which) | Y | E (+ WASD) |
| Grind: hold near a rail, ledge edge or coping | B | F |
| Manual: hold grind as you land, or press it on the ground | B | F |
| Balance (grinds: left/right, manuals: up/down) | Left stick | WASD |
| Look around | Right stick | — |
| Reset to spawn | Back | R |
| Tuning panel / debug readout (hidden at start) | — | F1 / F3 |

Let go of the stick in the air and the board auto-aligns to where you'll land. Landing
tilted more than 40° or sideways more than 45°, mid-flip, or while still grabbing is a bail:
you keep rolling but lose the combo. Balance meters tip over faster the longer you hold a
grind or manual; push the stick against the lean.

The tuning panel (F1) edits the skater's numbers live while you ride. **Save** writes them
back to `data/tuning/skater_default.tres`, so you can commit tuning you like.

## Tests

Tests use [GUT](https://github.com/bitwes/Gut) and run headless:

```bash
godot --headless -s addons/gut/gut_cmdln.gd -gexit
```

They also run on every push and pull request (GitHub Actions). In the editor, the GUT panel
at the bottom runs them too.

### Netcode sync spike

`tools/run_sync_spike.sh [latency_ms] [loss] [seconds]` starts a headless host and client
with bot-driven skaters, routes them through a latency/packet-loss proxy, and compares what
each side simulated (needs `python3`; set `GODOT` if `godot` isn't on your PATH).

## Project layout

```
addons/        netfox (rollback netcode), netfox.extras, gut (tests)
src/core/      PlayerInput, kinematic collide-and-slide
src/skater/    Skater node, movement rules (SkaterMotor), SkaterTuning resource;
               tricks/: TrickDef, TrickBook, TrickSystem, ComboRules
src/arena/     procedural arena (ArenaBuilder), ramp pieces, grind rails and ledges,
               surface tags, levels/,
               materials/ (shaders, noise), scenery/ (city block, graffiti)
src/net/       latency proxy, netcode sync spike
src/presentation/  chase camera, skater rider and board, boost effects, team palette
src/ui/        boost gauge, combo display, live tuning panel, debug readout
data/tuning/   tuning resources
data/tricks/   one .tres per trick, plus trick_book.tres listing them
tests/         GUT tests: unit/, arena/, sim/ (headless simulation)
tools/         input map generator, screenshot capture, trick-line capture, sync spike runner
docs/          design doc
```

The simulation (everything under `_rollback_tick`) is kept separate from presentation, and a
tick depends only on state + input, so netfox can rewind and re-simulate it for online play.
