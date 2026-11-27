# SoccerSkate: Design & Technical Plan

> Status: **draft v0.1** (planning, nothing built yet). Working title.
> Every number in this doc is a starting guess, to be tuned in playtests.

## 1. Pitch

Arcade car-soccer, but you're a skateboarder. Teams try to knock a giant ball
into the other team's goal in an enclosed arena that is basically a skatepark.
**Boost comes only from landing tricks.** Boost makes you faster, and speed
into a ramp means more air, which means bigger tricks and even more boost. The
skill is knowing when to farm style and when to go after the ball.

## 2. Decisions so far

| Topic | Decision |
|---|---|
| Platform | PC (Windows first; Linux is cheap to add with Godot) |
| Engine | Godot 4 (latest stable, version pinned in the project), GDScript with static typing |
| Multiplayer | Online with friends (one player hosts), local split-screen, bots. **No** public matchmaking or dedicated servers |
| Ball interaction | Body hits plus a kick button |
| Tricks | Arcade combos: flip, grab, and grind buttons with direction variants, plus manuals to link combos |
| Player contact | Bumps always on; fast/boosted hits cause knockdowns |
| Bails | A bad landing **loses the combo's boost only**. You keep riding with no ragdoll or downtime |
| Goal | A game to play with friends, not a commercial release (but nothing should rule out Steam later) |
| Style | Arcade, readable, bright, exaggerated physics |

## 3. Core loop

```
skate → hit a ramp/rail → trick/combo → land clean → +boost
  ↑                                                     ↓
  └── bigger air ← faster into ramps ← spend boost ─────┤
                                                        ↓
                         spend boost on soccer: chase, shoot, defend, knock down
```

The central tension is that **boost spent on soccer isn't spent on getting
more boost.** A team that sends someone to farm combos is one player short on
the ball. That trade-off is the game's strategic layer.

## 4. Movement & boost

**Ground**
- **Push** (hold accelerate) up to cruise speed (~10 m/s). Coasting slowly bleeds speed.
- **Carve** by steering. The board heading turns and velocity follows it,
  since wheels kill most sideways sliding. Turn radius grows with speed.
- **Powerslide** (brake + steer): a sharp turn that sheds speed. Essential
  for soccer, because you need to turn around fast to chase the ball.
- **Boost**: accelerates past cruise speed up to max speed (~20 m/s). A full
  tank (100) lasts ~3 s. Boost shows as board thrusters and trails.

**Ramps & walls**
- The board snaps to and follows any rideable surface: ramps, bowl walls,
  quarter pipes.
- **Ramp assist**: curved transitions lose less speed than real physics
  would, so normal speed gives moderate air and boosted speed gives huge air.
- Air height scales with launch speed squared, so doubling your speed into a
  ramp gives about 4x the height. **This is the payoff for boosting.**
- The arena walls are vert ramps. Ride up, launch straight up off the
  coping, trick, and land back in the ramp.

**Air**
- **Ollie**: press to pop. Hold to crouch for a higher **charged ollie**.
- **Boosted ollie** (boost during a charged ollie): spends a chunk of boost
  for a big launch from flat ground. Deliberately *less efficient than ramps*,
  so ramps stay the main source of air.
- **Spin** with the stick in the air (180/360/540…). Light air steering.
- **Air boost** (recommended, see open questions): weaker thrust along the
  stick direction. Allows aerial ball hits and recoveries without needing a
  separate aerial control system.
- **Landing is forgiving (arcade)**: an auto-align assist rotates the board
  toward the landing surface. A landing is clean if the board is within ~40°
  of the surface, the heading is within ~45° of travel (forward or fakie),
  and no flip/grab animation is still playing.

## 5. Tricks & combos

**Trick types (v1)**

| Input | Trick | Notes |
|---|---|---|
| Flip button + direction | 4 flip tricks + 1 neutral (kickflip, heelflip, shove-it, …) | Fixed duration; landing mid-flip = bail |
| Grab button + direction | 4 grabs + 1 neutral | Hold to keep grabbing for more points |
| Stick rotation in air | Spins 180/360/540/… | Add to any trick |
| Grind button near rail/coping | Grinds, with stick choosing variant | Balance meter that gets harder over time |
| Grind button on flat ground | Manual | Balance meter; **links combos** across landings |
| Kick touching the ball mid-combo | **Ball Touch** | Big multiplier. Ties soccer into tricks |

Trick names are standard skating vocabulary. Tricks are data files
(Godot Resources), so adding or tuning one doesn't require code changes.

**Combo rules**
- A combo continues while you're airborne, grinding, or manualing, and ends
  when you touch down normally.
- Combo score = sum of trick points × number of tricks in the combo.
- **Repeat penalty**: the same trick repeated in a combo, or within the last
  few seconds, is worth less each time (×0.75, ×0.5, …). This prevents
  spamming one trick.
- **Clean landing** turns the combo score into boost on a curve that flattens
  out: a single trick gives a little, a decent combo about a quarter tank, a
  huge combo fills it. The tank caps at 100.
- **Bail** (bad landing or failed balance meter): combo lost, no boost. You
  keep rolling.
- **Style goal**: scoring off a Ball Touch mid-combo gets a banner and a
  boost bonus. This is pure flair and the goal still counts as 1.

## 6. Ball & soccer

- **Big ball**, ~2 m diameter (taller than a skater), for readability and
  consistent hits.
- **Floaty and bouncy**: lower gravity than skaters, lively bounces, rolls
  up and down the bowl walls.
- **Custom physics, not a Godot RigidBody**, for arcade tuning and because
  online rollback needs to rewind and re-simulate it (see §12).
- **Body hits**: contact pushes the ball based on relative speed plus an
  extra "hit punch" aimed from the skater's center toward the ball's center,
  so hits feel predictable. Faster or boosted means harder.
- **Kick** (dedicated button): short, generous reach in front of the skater
  and a ~0.5 s cooldown. Aim follows the stick, or your heading if the stick
  is neutral, with built-in lift. Power scales with your speed. Works in the
  air (volleys). A mid-combo kick counts as a Ball Touch trick.
- Goal is scored when the ball fully crosses the goal line.

## 7. Player contact

- **Bumps**: skaters collide and push each other based on relative speed.
- **Knockdown**: hitting someone above a speed threshold (roughly
  boosting near max speed) knocks them off their board. They ragdoll for
  ~2 s, then get back up on the spot, with ~1.5 s of knockdown immunity.
  The victim's in-progress combo is lost; the boost already in their tank
  stays.
- The ragdoll is **visual only**. While knocked down, the player doesn't
  affect the ball. This keeps it simple and fair online.

## 8. Arena (v1: one arena, sized for 3v3)

- **Floor** ~60 × 84 m (to tune). Mirror-symmetric so neither team has
  better trick features.
- **Perimeter = bowl walls**: a curved transition into a short vert section,
  ~6 m tall, with grindable **coping** along the lip. Above that, transparent
  barrier walls and a ceiling keep everything in, and the ball bounces off
  them. Corners are rounded bowl corners, good for carving lines.
- **Goals** are set into the end walls at floor level (~14 × 6 m). The wall
  above the goal is still rideable.
- **Sideline trick zones**: kickers, ledges, rails, and a spine near
  midfield on each side. These are where you farm combos, close to the
  action but out of the main ball lanes.
- **Mostly flat center** so ball play stays readable, with one or two low,
  rounded features (for example a hump at midfield) that launch both ball
  and skaters.
- **Rails and thin features are skater-only collision**, so the ball passes
  through instead of making weird bounces.
- Built as modular greybox pieces first, with rails as editable curves
  (Path3D), so layouts are fast to iterate.

## 9. Match rules & modes

- 1v1, 2v2, 3v3 (arena tuned for 3v3). Bots can fill any slot.
- 5-minute matches, golden-goal overtime.
- Kickoff: countdown, symmetric spawn positions, everyone starts with 33 boost.
- Goal → ~3 s celebration → kickoff. (Goal replays are a later extra.)
- HUD: score, clock, boost meter, combo display (trick list, score, multiplier),
  landed/bailed feedback.
- **Later modes**: Freeskate (no ball, trick practice), Trick Attack (score
  contest), Training (ball drills).

## 10. Controls (first draft, all rebindable)

| Action | Controller (Xbox layout) | Keyboard + mouse |
|---|---|---|
| Steer / trick direction / spin | Left stick | WASD |
| Push / accelerate | RT | W |
| Brake / powerslide | LT | S (+ A/D) |
| Ollie (hold = charge) | A | Space |
| Flip trick | X | Q |
| Grab trick | Y | E |
| Grind / manual | B | F |
| Kick | LB | Left mouse |
| Boost | RB | Shift or right mouse |
| Camera / ball cam toggle | Right stick / R3 | Mouse / C |

Controller-first. That's a lot of buttons, so watch for overload in
playtests. A fallback is an "auto-grind" assist option.

## 11. Camera, art, audio

- **Camera**: third-person chase that **stays upright** during flips and
  spins (it never rolls with the board). Ball-cam toggle. FOV widens at high
  speed so speed reads on screen.
- **Art direction**: stylized, bright, chunky characters, flat- or
  cel-shaded low-poly. Our own name, palette, and team colors, with no
  borrowed look or assets from existing games.
- **Tricks are mostly procedural**: board rotations driven by curves, plus a
  few key character poses. This keeps animation cost low and is a good fit
  for networking (§12).
- **Big readable VFX**: boost trails in team color, trick name popups,
  landing bursts that scale with the boost earned, knockdown impacts.
- **Asset path**: greybox (capsules and boxes) → free CC0 packs (e.g. Kenney,
  Quaternius) → custom art only if we want it.
- Audio comes later: wheel roll by surface, pop/flip/grind sounds, crowd,
  music.

## 12. Technical architecture

**Core rule: split simulation from presentation.**

- **Simulation** runs at a fixed **60 Hz tick** and is driven only by
  `state + inputs`. It includes the skater motor, trick state machine,
  combos, boost, ball, contact, and match rules. It never depends on frame
  rate or animations. It must be **re-runnable** for any past tick, which is
  required for online rollback.
- **Presentation** covers models, animation, ragdolls, VFX, audio, camera,
  and HUD. It reads simulation state and interpolates between ticks.

**One input type for everything.** A `PlayerInput` struct (steer, push,
brake, ollie, flip, grab, grind, kick, boost) can come from a local device,
the network, a bot brain, or a replay file. The simulation doesn't know or
care which, so split-screen, online, bots, and replays all use the same code
path.

**Data-driven tuning.** Trick definitions and a `SkaterTuning` resource hold
the numbers, and an in-game debug panel edits them live while playing. Most
"feel" work becomes number tweaking instead of code changes.

**Addons**
- [netfox](https://github.com/foxssake/netfox): rollback/prediction netcode
  framework for Godot.
- GodotSteam (Phase 6): Steam lobbies, friend invites, NAT relay.
- GUT or gdUnit4: automated tests.

**Planned layout**
```
project.godot
addons/            netfox, (later) godotsteam, test framework
src/
  core/            tick loop, PlayerInput, match state & rules
  skater/          motor, trick system, combo/boost, tuning
  ball/            ball physics & hit/kick resolution
  arena/           modular pieces, rails (Path3D), arena scenes
  net/             lobby, session, transport (ENet → Steam)
  ai/              bot brains
  presentation/    skater visuals, VFX, camera, audio
  ui/              HUD, menus, debug panels
data/              trick definitions, tuning resources
tests/             unit + headless simulation tests
docs/              this file
```

## 13. Multiplayer & netcode

- **Topology**: listen server. One player hosts and is authoritative. Up to
  6 players. No servers to pay for.
- **Transport**: Godot's built-in ENet first (direct IP / LAN; friends can
  use Tailscale or port forwarding in the meantime). Then **Steam
  networking** through GodotSteam for one-click invites and NAT relay with no
  port forwarding. Steam's free test app ID works for a friends-only game,
  so the $100 Steamworks fee only matters for a public release.
- **Prediction + rollback (netfox)**:
  - Clients send inputs every tick (with redundancy for packet loss).
  - The host simulates the authoritative state and broadcasts it.
  - Clients **predict their own skater and the ball**, so your touches feel
    instant. When the host's state disagrees, they rewind and re-simulate.
  - Remote skaters are predicted by repeating their last input, with visual
    smoothing to hide corrections.
- This is why the ball uses custom physics: Godot's built-in rigid bodies
  can't easily be rewound and re-simulated.
- **The host decides discrete events**: goals, knockdowns, and boost awards.
  Clients may show boost gains right away, but **goals are only shown once
  the host confirms**, to avoid phantom goals.
- **Targets**: playable at ≤120 ms round-trip and 2% packet loss.
- **Debug tools**: network overlay (ping, rollbacks per second), a simulated
  latency/loss toggle, and two-instance local testing.
- **Split-screen**: up to 4 local players, each with their own viewport,
  camera, HUD, and input device. Local players *joining an online match*
  together is a stretch goal.

## 14. Bots

- Bots produce `PlayerInput` like any player, so there's no special-case
  code in the simulation.
- **Behavior**: positional roles (attack / support / defend) with rotation;
  chase, shoot, clear, shadow-defend; go farm a wall combo when low on boost
  and not needed on the ball.
- **Difficulty** comes from reaction delay, aim error, trick risk-taking, and
  boost discipline.
- A dumb ball-chaser bot comes early (Phase 3) just for testing.

## 15. How we'll work & test

- **I build** in this cloud environment: code, scenes, and data. I can run
  Godot headless here for:
  - unit tests (combo scoring, landing rules, repeat penalties);
  - **simulation tests**, e.g. "ride up the wall at cruise speed vs boosted,
    assert boosted air time is ~2x" or "kick at angle X, ball lands in zone Y";
  - **two-instance network tests**: host + client headless, scripted inputs,
    checking that the simulation stays in sync under simulated lag.
- **You playtest** on your PC by pulling the branch and opening it in Godot.
  Feel and fun can only be judged by playing, so your feedback drives the
  tuning.
- Optional: GitHub Actions runs the headless tests on every push.
- ⚠️ **Prerequisite**: this cloud environment's network policy currently
  blocks downloads from github.com, which is where Godot and netfox are
  published. I'll request access when we start Phase 0.

## 16. Roadmap

Each phase ends with something playable and an exit check.

| Phase | Scope | Exit check |
|---|---|---|
| **0. Foundation** (S) | Godot project, folders, addons, input map, fixed-tick loop, greybox arena v0, live tuning panel, test framework | Project opens; a capsule moves on the tick loop; tests run headless |
| **1. Skate feel** (L) | Skater motor (push, carve, powerslide, ollie, charged ollie), ramps & bowl walls, boost, camera. Simulation written inside netfox's rollback loop **from day one** + a two-instance sync spike | Skating is fun with nothing else in the game; boosting up a wall gives clearly bigger air; the sync spike holds at 100 ms simulated lag |
| **2. Tricks & boost loop** (L) | Flips, grabs, spins, grinds, manuals, combos, landing/bail, boost awards, repeat penalty, combo HUD, procedural trick visuals | The trick → boost → bigger trick loop feels rewarding, and you can't farm infinitely |
| **3. Soccer** (M) | Ball, body hits, kick, goals, kickoff, match clock, bumps & knockdowns, ball cam, **local split-screen 1v1**, dumb test bot | A local 1v1 match is fun |
| **4. Online** (L) | Host/join by IP, lobby & team select, prediction/rollback tuning, host-decided events, network debug overlay | 3v3 with friends over the internet feels fair at normal pings |
| **5. Bots** (M) | Real bot AI, difficulty levels, fill empty slots | Bots are fun opponents and passable teammates |
| **6. Steam & friend UX** (M) | GodotSteam lobbies/invites/relay, menus, settings, rebinding | Friends can join with one click, no port forwarding |
| **7. Look & feel** (L, ongoing) | Characters, animation, VFX, audio, arena art, celebrations | It looks and sounds like a game |
| **8. Extras** (backlog) | More arenas, replays, cosmetics, Freeskate/Trick Attack/Training modes, local players in online matches | — |

S/M/L are relative sizes, not time estimates. Online comes after soccer,
but the architecture is built for it from Phase 1, so it gets wired in
rather than retrofitted.

## 17. Risks

| Risk | Mitigation |
|---|---|
| **Skate feel isn't fun.** This is the make-or-break | All of Phase 1 is feel; live tuning panel; you playtest early and often |
| **Ball netcode feels laggy or unfair** | Custom rewindable ball, rollback from day one, sync spike in Phase 1, latency simulation |
| **Trick farming beats soccer, or tricks don't matter** | Boost cap, flattening reward curve, repeat penalty, trick zones near the action, Ball Touch bonus; measure boost earned per minute and time near the ball in playtests |
| **Small skater vs. big ball makes hits inconsistent** | Big ball, generous kick reach, predictable "hit punch" direction |
| **Too many buttons** | Playtest controls early; assist options (auto-grind); simplify if needed |
| **Knockdowns feel unfair online** | Host decides with lag tolerance; conservative threshold; immunity window |
| **Camera chaos during tricks** | Camera never rolls with the board; tested specifically in Phase 1–2 |
| **Scope creep** | Phases with exit checks; extras stay in the backlog until the core is fun |

## 18. Open questions (not blocking, each has my recommendation)

1. **Max team size**: up to 3v3 (recommended), or 4v4 too?
2. **Air boost**: yes but weaker (recommended), or ground-only boost?
3. **Boosted ollie on flat ground**: keep but less efficient than ramps
   (recommended), or ramps only?
4. **Ball vs. ramps**: the ball rolls over low, rounded features and passes
   through rails (recommended), or the ball ignores all trick features?
5. **Knockdown recovery**: get up on the spot after ~2 s (recommended), or
   respawn in your own half?
6. **Name, theme, and setting** of the arena and characters.
7. **Character customization**: none / colors / full cosmetics?

## Appendix: starting tuning values

| Value | Start | Notes |
|---|---|---|
| Sim tick | 60 Hz | fixed |
| Cruise (push) speed | ~10 m/s | |
| Max (boost) speed | ~20 m/s | |
| Knockdown threshold | ~17 m/s closing speed | roughly "boosting" |
| Boost tank / drain | 100 / ~33 per s | ~3 s of full boost |
| Kickoff boost | 33 | |
| Skater gravity | ~15 m/s² | higher than real for snappy arcade feel |
| Ball gravity | ~0.6× skater | floaty |
| Ball diameter | ~2 m | |
| Ball max speed | ~30 m/s | |
| Ollie / charged ollie | ~1.2 m / ~2 m | |
| Bowl wall height | ~6 m | with vert section + coping |
| Clean landing tolerance | ~40° board tilt, ~45° heading | forgiving |
| Kick cooldown | ~0.5 s | |
| Knockdown ragdoll / immunity | ~2 s / ~1.5 s | |
| Match length | 5 min | golden-goal overtime |
