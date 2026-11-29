# Goal Kickflip

*(working title)*

Rocket League-style soccer, but you're a skateboarder on a rocket-powered board.
Score goals in an outdoor concrete skatepark, earn boost by landing tricks off ramps, and use
that boost to fly and launch even higher.

Status: **Phase 0 (foundation)**. A greybox skater rides around the Urban Lot arena on a
60 Hz netfox tick loop. See [docs/DESIGN.md](docs/DESIGN.md) for the design, roadmap and
technical plan.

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
| Jump (tap again in the air for a second jump) | A | Space |
| Boost | RB | Shift or right mouse |
| Look around | Right stick | — |
| Reset to spawn | Back | R |
| Tuning panel / debug readout | — | F1 / F3 |

The tuning panel (F1) edits the skater's numbers live while you ride. **Save** writes them
back to `data/tuning/skater_default.tres`, so you can commit tuning you like.

## Tests

Tests use [GUT](https://github.com/bitwes/Gut) and run headless:

```bash
godot --headless -s addons/gut/gut_cmdln.gd -gexit
```

They also run on every push and pull request (GitHub Actions). In the editor, the GUT panel
at the bottom runs them too.

## Project layout

```
addons/        netfox (rollback netcode), netfox.extras, gut (tests)
src/core/      PlayerInput, kinematic collide-and-slide
src/skater/    Skater node, movement rules (SkaterMotor), SkaterTuning resource
src/arena/     procedural greybox arena (ArenaBuilder), surface tags, levels/
src/presentation/  chase camera, skater visuals
src/ui/        live tuning panel, debug readout
data/tuning/   tuning resources
tests/         GUT tests: unit/, arena/, sim/ (headless simulation)
tools/         input map generator, screenshot capture
docs/          design doc
```

The simulation (everything under `_rollback_tick`) is kept separate from presentation, and a
tick depends only on state + input, so netfox can rewind and re-simulate it for online play.
