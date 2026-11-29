# Goal Kickflip

*(working title)*

Rocket League-style soccer, but you're a skateboarder on a rocket-powered board.
Score goals in an outdoor concrete skatepark, earn boost by landing tricks off ramps, and use
that boost to fly and launch even higher.

Status: **Phase 4 (online)**, plus a first look pass. Play online with friends (host or join
by address, up to 3v3, bots fill empty slots), or locally: you against a test bot, or two
players in split-screen. Hit and kick a big floaty ball into goals set into the
end walls, bump and knock each other down, 5-minute clock with golden-goal overtime. A skater rides the Urban
Lot, a concrete bowl sunk into a city block with bleachers, big screens and team-colored
graffiti: carve and powerslide, ride up the bowl walls and launch off the coping, hit kickers
and humps, jump, double jump, boost and fly with full air control. Flip, grab, spin and
backflip in the air, grind rails, ledges and the coping, and link it all with manuals. Landing
a combo turns it into boost; ramp launches pay 4× what flat-ground ones do. Runs on a 60 Hz
netfox rollback loop.
See [docs/DESIGN.md](docs/DESIGN.md) for the design, roadmap and technical plan.

## Running it

1. Install [Godot 4.7.2](https://godotengine.org/download) (standard build, not .NET).
2. Open `project.godot` in Godot and press **F5**. The menu offers local play, hosting and
   joining.

Or from a terminal (`godot --path .` opens the menu; this skips straight to a local match):

```bash
godot --path . res://src/main.tscn
```

### Playing online

One player picks **Host** (default port 24680); everyone else types the host's address and
picks **Join**. In the lobby, pick a team; the host sets the team size (1v1 to 3v3), whether
bots fill empty slots, and starts the match. Over the internet the host needs to forward UDP
port 24680 to their machine, or everyone can join the same [Tailscale](https://tailscale.com)
network and use the host's Tailscale address. Everyone must run the same build.

To try it on one computer, run two copies: in the editor, *Debug → Customize Run Instances*,
enable multiple instances, and give the second one the arguments `-- --join=127.0.0.1` (the
first can use `-- --host`). The **Test lag** fields on the join screen add simulated latency
and packet loss to see how it plays on a worse connection.

### Controls (so far)

| Action | Controller | Keyboard + mouse |
|---|---|---|
| Steer | Left stick | A / D |
| Push | RT | W |
| Brake | LT | S |
| Powerslide | LT + steer | S + A / D |
| Jump (hold for higher; tap again in the air for a second jump) | A | Space |
| Board whack: second jump with the stick tilted (swing the board at the ball) | A + stick | Space + WASD |
| Boost | RB | Shift or right mouse |
| Air: pitch / yaw | Left stick | W S / A D |
| Air: roll (hold, then steer) | LT | Left Ctrl |
| Flip trick (stick picks which) | X | Q (+ WASD) |
| Grab trick (hold; stick picks which) | Y | E (+ WASD) |
| Grind: hold near a rail, ledge edge or coping | B | F |
| Manual: hold grind as you land, or press it on the ground | B | F |
| Balance (grinds: left/right, manuals: up/down) | Left stick | WASD |
| Kick (stick aims; mid-combo it's a Ball Touch) | LB | Left mouse |
| Ball cam on/off | R3 | C |
| Look around | Right stick | — |
| Restart the match (online: host only) | Back | R |
| Split-screen 2 players on/off (local) | — | F4 |
| Menu (local: back to the title; online: leave, rematch, back to lobby) | — | Esc |
| Network overlay (online: ping, loss, rollbacks, corrections) | — | F2 |
| Tuning panel / debug readout (hidden at start) | — | F1 / F3 |

Split-screen: with two joypads each player gets one; otherwise player 1 uses the keyboard
and mouse and player 2 the first joypad. Without split-screen, player 2 is the test bot.

Let go of the stick in the air and the board auto-aligns to where you'll land. Landing
tilted more than 40° or sideways more than 45°, mid-flip, or while still grabbing is a bail:
you keep rolling but lose the combo. Balance meters tip over faster the longer you hold a
grind or manual; push the stick against the lean.

The tuning panel (F1) edits the skater's and the ball's numbers live while you ride. **Save** writes them
back to `data/tuning/skater_default.tres` and `ball_default.tres`, so you can commit tuning you like.

## Tests

Tests use [GUT](https://github.com/bitwes/Gut) and run headless:

```bash
godot --headless -s addons/gut/gut_cmdln.gd -gexit
```

They also run on every push and pull request (GitHub Actions). In the editor, the GUT panel
at the bottom runs them too.

### Network tests

`tools/run_net_match.sh [clients] [latency_ms] [loss] [seconds]` plays a real online match
with several headless copies of the game: a host and N clients (each joining through the lag
simulator), a bot driving every player and bots filling a 3v3. It then compares what each
client saw with what the host decided: prediction error for your own skater, the others and
the ball, rollback cost, and that every scoreboard showed exactly the host's confirmed
goals. `TEAM_SIZE=1` makes it a 1v1, which scores more often. CI runs a short version.

`tools/run_sync_spike.sh` is the older Phase 1 spike (two skaters, no match). Both need
`python3`; set `GODOT` if `godot` isn't on your PATH.

## Project layout

```
addons/        netfox (rollback netcode), netfox.extras, gut (tests)
src/core/      PlayerInput, kinematic collide-and-slide
src/ball/      Ball (custom rollback physics), BallTuning, ball look
src/match/     SoccerMatch (kickoff, clock, goals, overtime), Contacts (hits, kicks, bumps)
src/ai/        BallChaser test bot
src/skater/    Skater node, movement rules (SkaterMotor), SkaterTuning resource;
               tricks/: TrickDef, TrickBook, TrickSystem, ComboRules
src/arena/     procedural arena (ArenaBuilder), ramp pieces, grind rails and ledges,
               surface tags, levels/,
               materials/ (shaders, noise), scenery/ (city block, graffiti)
src/net/       online session and lobby, online match, lag simulator, net logging, sync spike
src/presentation/  chase camera, skater rider and board, boost effects, team palette
src/ui/        boost gauge, combo display, scoreboard, live tuning panel, debug readout
data/tuning/   tuning resources
data/tricks/   one .tres per trick, plus trick_book.tres listing them
tests/         GUT tests: unit/, arena/, sim/ (headless simulation)
tools/         input map generator, screenshot capture, trick-line capture, network tests
docs/          design doc
```

The simulation (everything under `_rollback_tick`) is kept separate from presentation, and a
tick depends only on state + input, so netfox can rewind and re-simulate it for online play.
