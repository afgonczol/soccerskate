# Goal Kickflip: Design & Technical Plan

> Status: **draft v0.13** (Phases 0–4 built: project, tick loop, greybox
> arena, tuning panel, tests; skate feel, ramps, air control, netcode sync
> spike; tricks, grinds, manuals, combos and the boost loop; ball, goals,
> kick, bumps and knockdowns, match rules, split-screen 1v1 and a test bot;
> online play by IP with a lobby, host-confirmed goals and a network
> overlay. A first look pass from Phase 7 came early: §8, §11. After
> playtest 2 the world was rescaled to Rocket League × 2: §6 "Scale". A
> usability pass added synthesized sound (§11), menus and settings from
> Phase 6 (§10), local 1v1–3v3 against bots and Freeskate (§9), player
> stats (§9), on-screen help (§10) and bot roles (§14)).
> "Goal Kickflip" is the working title. Every number in this doc is a
> starting guess, to be tuned in playtests.

## 1. Pitch

Rocket League, but you're a skateboarder on a rocket-powered board. Teams try
to knock a giant ball into the other team's goal in an outdoor concrete
skatepark built like a soccer arena. You can jump and fly straight off the ground
like the cars do, but **boost comes only from landing tricks**, and tricks
launched off ramps pay far more than tricks off flat ground. Boost makes you
faster, and speed into a ramp means more air, which means bigger tricks and
even more boost. The skill is knowing when to farm style and when to go after
the ball.

## 2. Decisions so far

| Topic | Decision |
|---|---|
| Working title | **Goal Kickflip** |
| Platform | PC (Windows first; Linux is cheap to add with Godot) |
| Engine | Godot 4, pinned to **4.7.2**, GDScript with static typing |
| Team size | 1v1, 2v2, **up to 3v3** |
| Multiplayer | Online with friends (one player hosts), local split-screen, bots. **No** public matchmaking or dedicated servers |
| Jump & boost | **Rocket League-style**: jump straight from the ground and boost through the air at full strength |
| Scale | **Rocket League × 2** with the skater as the car: RL's ball, field, goals, speeds, gravity and jumps, with every length doubled, around a normal-sized rider (§6) |
| Ramp incentive | Tricks from a **flat-ground launch earn much less boost** than tricks launched off a ramp. Boosting off a ramp is fine |
| Boost tank | **No hard cap.** Linear up to 100, then **logarithmic** (diminishing returns) |
| Ball interaction | Body hits, a **board whack** on the second jump (RL-style dodge with the board), and a kick button |
| Tricks | Arcade combos: flip, grab, and grind buttons with direction variants, plus manuals to link combos |
| Player contact | Bumps always on; fast/boosted hits cause **very quick knockdowns** (back up on the spot in ~0.5 s) |
| Bails | A bad landing **loses the combo's boost only**. You keep riding with no ragdoll or downtime |
| Visual theme | **Rocket League meets skatepark**: outdoor, concrete, graffiti, with the arcade-sport energy of Rocket League and our own designs (§11) |
| First level | **Urban lot at noon**. More levels (locations) come later |
| Goal | A game to play with friends, not a commercial release (but nothing should rule out Steam later) |

## 3. Core loop

```
skate → launch off a ramp/rail → trick/combo → land clean → +boost
  ↑                                                           ↓
  └── bigger air ← faster into ramps ← spend boost ───────────┤
                                                              ↓
          spend boost on soccer: fly at the ball, shoot, defend, knock down
```

The central tension is that **boost spent on soccer isn't spent on getting
more boost.** You can always jump off the ground and fly at the ball, but
doing that earns almost nothing back. Earning boost means going to the ramps,
and a team that sends someone to farm combos is one player short on the ball.
That trade-off is the game's strategic layer.

## 4. Movement & boost

**Ground**
- **Push** (hold accelerate) up to cruise speed (~28 m/s: a Rocket League car without boost, at our 2× scale). Coasting slowly bleeds speed.
- **Carve** by steering. The board heading turns and velocity follows it,
  since wheels kill most sideways sliding. Turn radius grows with speed.
  *Built as:* the turn rate falls linearly from 4 rad/s at a standstill to
  1.8 at max ground speed: a ~10 m circle at cruise, and at Rocket League's
  top speed × 2 a ~21 m one like RL's (tightened after playtest 2).
- **Powerslide** (brake + steer): a sharp turn that sheds speed. Essential
  for soccer, because you need to turn around fast to chase the ball.
- **Boost**: thrusters on the board's tail push it forward, up to max speed
  (~56 m/s) on the ground. Boost burns ~33 per second, so 100 boost lasts
  ~3 s.
- **Forward is the leading end** (after playtest 2: boosting after a 180
  pushed you backward). Roll tail-first faster than 1 m/s and you're riding
  fakie: the tail leads until you roll nose-first again. Near a standstill
  the last stance holds. Boost, pushing, kicks, the whack's stick
  directions and the slow-speed camera all use the leading end. In the air
  every half spin swaps the ends, so after a 180 the tail leads, and
  landing it leaves you fakie.

**Ramps & walls**
- The board snaps to and follows any rideable surface: ramps, bowl walls,
  quarter pipes.
- **Ramp assist**: curved transitions lose less speed than real physics
  would, so normal speed gives moderate air and boosted speed gives huge air.
  *Built as:* gravity along rideable surfaces is ~12 m/s² instead of the
  13 m/s² in the air, and velocity is rotated onto each new surface angle
  rather than projected, so curves themselves cost no speed. At cruise speed
  you clear the 16 m coping by about 13 m (3.25 s of air); a boosted
  approach reaches the ceiling, as it does in Rocket League. An extra
  "stick" grip keeps the board on humps and lips up to the same speeds as
  before the rescale.
- **Launching**: you leave a surface when it runs out (a kicker lip, the
  coping) or curves away faster than gravity can hold you (a hump at boosted
  speed). Riding slowly sideways across a near-vertical wall drops you off.
- Air height scales with launch speed squared, so doubling your speed into a
  ramp gives about 4x the height. Ramps give you height **without spending
  boost in the air**.
- The arena walls are vert ramps. Ride up, launch straight up off the
  coping, trick, and land back in the ramp.

**Air (Rocket League-style)**
- **Jump (ollie)**: pops instantly when pressed (no wind-up, so it's
  responsive for soccer). Holding it a little longer gives a higher pop.
  Works anywhere, including flat ground. *Built as:* Rocket League's jump
  × 2: a 5.83 m/s pop plus 29.2 m/s² while held for up to 0.2 s, under
  13 m/s² gravity. A tap peaks at 1.4 m; a held jump peaks at 4.7 m after
  0.9 s; a held jump plus an immediate double jump peaks at 9.9 m.
- **Second jump**: one extra pop in the air within ~1.5 s of leaving the
  ground, like the cars' double jump.
- **Board whack** (second jump with the stick tilted, added after the first
  playtest): the rider grabs the board by the tail and swings it in the
  stick's direction, like a Rocket League dodge that uses the board. It
  gives a 12 m/s burst that way with no upward pop, and turns the board to
  face the new direction of travel (forward or fakie), so a side whack
  still lands clean. For 0.4 s the board's sweet spot (0.8 m out in the
  swing direction, 0.75 m radius) hits the ball once, as if the skater were
  moving 28 m/s faster. Air control is off mid-swing. A whack hit in the
  air is a Ball Touch. Landing mid-swing is fine. A neutral second jump is
  still a plain double jump.
- **Air boost at full strength**: the thrusters push you where the board's
  leading end points. Jump plus boost from flat ground lets you fly straight at the
  ball.
- **Air control**: the stick pitches and yaws you. Holding the air-roll
  button turns left/right into roll. This is how you aim aerials, and the
  same rotation scores as spins and body flips (§5). Pitch is relative to
  the leading end, so pulling back lifts the end you boost toward even when
  fakie. Which end that is gets latched while the stick pitches, so spinning
  past 90° mid-flip doesn't reverse the flip.
- **Landing is forgiving (arcade)**: an auto-align assist rotates the board
  toward the landing surface. A landing is clean if the board is within ~40°
  of the surface, the heading is within ~45° of travel (forward or fakie),
  and no flip/grab animation is still playing. A bad landing instantly
  rights you on your wheels; you just lose the combo.

## 5. Tricks, combos & boost

**Trick types (v1)**

| Input | Trick | Notes |
|---|---|---|
| Flip button + direction | 4 flip tricks + 1 neutral (kickflip, heelflip, shove-it, …) | Fixed duration; landing mid-flip = bail |
| Grab button + direction | 4 grabs + 1 neutral | Hold to keep grabbing for more points |
| Air rotation (stick) | **Spins** (yaw 180/360/540/…) and **body flips** (a full pitch rotation: backflip/frontflip) | Counted from your actual rotation, so aerial maneuvers can score too |
| Grind button near rail/coping | Grinds, with stick choosing variant | Balance meter that gets harder over time |
| Grind button on flat ground | Manual | Balance meter; **links combos** across landings |
| Kick touching the ball mid-combo | **Ball Touch** | Big multiplier. Ties soccer into tricks |

Trick names are standard skating vocabulary. Tricks are data files
(Godot Resources), so adding or tuning one doesn't require code changes.

**Launch type (the ramp incentive)**
- Every time you leave the ground, the game records how you launched:
  - **Ramp launch**: you left a ramp, bowl wall, kicker, or spine, or came
    off a rail/coping. Tricks are worth **full value**. Jumping or boosting
    off a ramp still counts as a ramp launch.
  - **Flat launch**: you jumped off flat ground. Tricks in that air segment
    are worth **~25%** (tunable).
- A combo that spans several air segments (linked by manuals or grinds)
  weights each segment by its own launch type. Grinds and manuals always
  count at full value.
- Effect: you can always jump and fly straight off the ground to make a play,
  but the boost economy rewards using the park.

**Combo rules**
- A combo continues while you're airborne, grinding, or manualing, and ends
  when you touch down normally.
- Combo score = sum of trick points × number of tricks in the combo.
- **Repeat penalty**: the same trick repeated in a combo, or within the last
  few seconds, is worth less each time (×0.75, ×0.5, …). This prevents
  spamming one trick.
- **Clean landing** turns the combo score into boost. The conversion flattens
  out for very big scores, because the multiplier makes scores grow very
  fast: a single trick gives a little, a decent combo about half a tank, a
  huge combo two tanks' worth or more (doubled after the first playtest).
- **Bail** (bad landing or failed balance meter): combo lost, no boost. You
  keep rolling.
- **Style goal**: scoring off a Ball Touch mid-combo gets a banner and a
  boost bonus. This is pure flair and the goal still counts as 1.

*Built as (Phase 2):*
- **Trick list**: flips (neutral Kickflip, right Heelflip, down Pop
  Shove-It, left Varial Kickflip, up Impossible), grabs (Method, Nosegrab,
  Tailgrab, Indy, Melon), grinds (50-50, Nosegrind, 5-0, Boardslide,
  Lipslide) and manuals (Manual, Nose Manual), one `.tres` each under
  `data/tricks/`, listed in `trick_book.tres`. Spins (100 per 180°), body
  flips (400 per turn) and rolls (300 per turn) are counted from real air
  rotation, with ~45°/50° of leeway.
- **Grabs** score 100 plus 150 per second held (up to 3 s); landing while
  holding one, or within 0.1 s of letting go, is a bail.
- **Up/down on the stick picks the trick but also pitches the board**, so
  while a flip plays or a grab is held, stick pitch is damped to 20%
  (tunable). Without this, holding down for a Tailgrab pitched the landing
  into a bail. Yaw is untouched, so grab + spin works.
- **Grinds**: hold grind within ~2 m of a rail (even from 1.2 m below, to
  hop onto ledges) moving at least 6 m/s along it. The board slides along
  the rail keeping its speed (boost works), until you jump off, run off the
  end, slow down, or lose balance. Rails have no colliders.
- **Manuals**: land holding grind, or press grind on the ground. No pushing
  while manualing (on a keyboard, W/S are the balance).
- **Balance meter** (grinds and manuals): an inverted pendulum that starts
  slightly off center and grows less stable the longer you hold. The stick
  (left/right on grinds, up/down on manuals) pushes it; counter by pressing
  against the lean. Past either end is a bail.
- **Boost conversion**: `boost = 40 × (score / 1000)^0.6` (doubled from 20
  after the first playtest). A single ramp kickflip pays ~10, a kickflip +
  50-50 + grab line ~45, a 20,000 combo ~240 before the overcharge curve.
- **Repeat penalty** counts the same trick earlier in the combo and in
  combos banked within the last 5 s. Spins frontside and backside are
  different tricks.

**Boost tank: no hard cap, diminishing returns above 100**
- Up to 100, boost is gained 1:1.
- Above 100, gains are **logarithmic**: each extra point earned is worth less
  the more you already have. Formula, with "earned" being the total you would
  have without the curve:
  `boost = 100 + 50 × ln(1 + (earned − 100) / 50)`
- Example: sitting at 100 and earning 100 more puts you at ~155. Another 100
  gets you to ~180, another 100 to ~197.
- Spending is always linear (~33 per second), so overcharge simply means more
  seconds of boost.
- HUD: the meter fills to 100, then shows overcharge as a glowing second
  layer with the exact number.

## 6. Ball & soccer

- **Big ball**, 3.65 m across (twice a skater's height), for readability
  and consistent hits.
- **Floaty and bouncy**: Rocket League's gravity (the same for the ball and
  the skaters), lively bounces, rolls up and down the bowl walls.
- **Custom physics, not a Godot RigidBody**, for arcade tuning and because
  online rollback needs to rewind and re-simulate it (see §12).
- **Body hits**: contact pushes the ball based on relative speed plus an
  extra "hit punch" aimed from the skater's center toward the ball's center,
  so hits feel predictable. Faster or boosted means harder. Aerial hits work
  the same way.
- **Kick** (dedicated button): short, generous reach in front of the skater
  and a ~0.5 s cooldown. Aim follows the stick, or your heading if the stick
  is neutral, with built-in lift. Power scales with your speed. Works in the
  air (volleys). A mid-combo kick counts as a Ball Touch trick.
- Goal is scored when the ball fully crosses the goal line.

**Scale: Rocket League × 2** (after playtest 2, which said the ball felt
too small next to RL's). The arena and the 2 m ball were already RL-sized in
meters (RL's units are centimeters: its ball is 1.83 m across, its field
82 × 102 m). The rider was the problem: an RL car's roof is only 0.56 m off
the ground (Octane hitbox 1.18 × 0.84 × 0.36 m), and a rider is 1.8 m tall.
So the whole soccer world was half-size next to the player, and the chase
camera, which has to clear the rider's head, looked down on the ball
instead of up at it.

The fix keeps the rider normal-sized and doubles everything else: every
Rocket League length, speed and acceleration × 2 (ball, field, goals,
ceiling, car and ball speeds, gravity, jumps), while times, angles, spin
rates and mass ratios stay RL's. Time is unchanged, so a jump takes as long
as RL's and crossing the field at cruise takes as long as in RL. Skatepark
pieces (kickers, rails, ledges, the bowl) doubled with it. In units of
ball diameters (BD):

| | Rocket League | Before | Now |
|---|---|---|---|
| Ball height ÷ player height | 3.3 (1.83 m ÷ 0.56 m roof) | 1.1 | 2.0 |
| Goal mouth | 9.8 × 3.5 BD | 7 × 2.25 BD | 9.8 × 3.5 BD |
| Field | 45 × 56 BD | 41 × 51 BD | 45 × 56 BD |
| Ground-hit launch | pops up (the car hits below center) | flat (dead center) | 10–12° up |
| Player vs ball gravity | the same | 2.3× the ball's | the same |
| Camera height vs ball top | below (1.17 vs 1.83 m) | above (2.4 vs 2 m) | below (3.0 vs 3.65 m) |
| Sense of speed (cruise ÷ camera height) | 12 /s | 5.8 /s | 9.3 /s |

×2 is where three things line up: the camera can sit above the rider's
head and still be under the ball's top like RL's; the ball's center is
above a grounded rider's shoulders, so body hits pop it up a little like a
car's; and the ball is twice the rider's height. Matching RL's height ratio
exactly (×3.3) would need a 340 m field and a 46 m/s cruise.

*Built as (Phase 3, Rocket League numbers after the first playtest, × 2
after the second):* `Ball` is a CharacterBody3D moved with
`move_and_collide` (radius 1.825 m). Its constants are Rocket League's in
meters, with lengths, speeds and accelerations × 2:
- gravity 13 m/s² and air drag 0.03/s;
- top speed 120 m/s;
- restitution 0.6 (0.5 off the fence);
- surface friction μ 0.285 with slip limit 2.0, which turns sliding into
  spin (up to 6 rad/s) and spin into a sideways kick on the bounce, so
  backspin checks a bounce and topspin runs on.

Impacts under 6 m/s don't bounce, so it rolls up the curved transitions
instead of hopping off each facet. A ball spinning at the 6 rad/s cap rolls
at 11 m/s; faster than that it slides.

A skater's body is a capsule along the board's up (0.35–1.45 m, radius
0.45). Hits use Rocket League's car-ball model:
- the skater is 6× the ball's mass, so along the contact normal (no
  bounce) the ball takes about 6/7 of the closing speed and the skater
  loses the rest;
- on first contact only, the ball also gets a punch of relative speed ×
  0.65 (up to 10 m/s) → 0.55 (46 m/s) → 0.30 (92 m/s and up), aimed from
  the skater's center to the ball's;
- that punch is flattened vertically (×0.35) and keeps 65% of its
  along-the-nose part, so hits drive the ball low and hard.

The ball's center (1.825 m up) is above a grounded rider's shoulders, so
ground hits lift it 10–12°. Measured: a 28 m/s hit sends a resting ball off
at 39 m/s, a 46 m/s hit at 61 m/s. The kick connects up to
0.15 s after the press, reaching 2.8 m past the body. Its power is
34 m/s + 0.75× skater speed with 10° of lift (18° flew over the goal once
gravity dropped). Stick left/right turns it up
to 40°; in the air, stick up/down adds or removes up to 20° of lift (on the
ground, a keyboard's W would otherwise loft every kick). All numbers are in
`BallTuning` (F1).

## 7. Player contact

- **Bumps**: skaters collide and push each other based on relative speed.
- **Knockdown**: hitting someone above a speed threshold (roughly
  boosting near max speed) knocks them off their board. They tumble in the
  direction of the hit and **get back up on the spot in ~0.5 s** (tunable,
  1 s at most), followed by ~1 s of knockdown immunity.
- The downtime is tiny on purpose. The real cost is **lost momentum** (you
  get up slow) and the **lost combo**. The boost already in your tank stays.
- The tumble is **visual only**. While knocked down, the player doesn't
  affect the ball. This keeps it simple and fair online.

*Built as (Phase 3):* bumps trade speed along the line between the two
bodies (restitution 0.3). At 48 m/s closing speed or more, whoever was
moving into the hit less goes down: they lose the combo and slide to a stop
in the hit's direction (36 m/s²), with no control for 0.5 s and then 1 s of
immunity. Grounded skaters keep only the part of a bump along their nose,
since wheels kill sideways motion.
## 8. Arena (v1: Urban Lot, sized for 3v3)

**First level: Urban Lot at noon.** A concrete skatepark built into a lot
between city buildings: brick and glass walls around it, fire escapes,
rooftop spectators, billboards, and graffiti everywhere. Noon light means
bright, even lighting with short shadows, which keeps the ball, players,
and ramp shapes easy to read.

**Built for more levels.** Each level is split into two layers:
- a **gameplay layout** (floor, bowl walls, goals, trick features, surface
  tags), which affects play;
- a **scenery layer** (buildings, props, graffiti, lighting, sky), which is
  purely visual.

All levels share the same field size, goals, and bowl walls, so matches
stay fair and skills carry over. Levels differ in their trick features and
scenery.

*Built as (first look pass):* the bowl is **sunk into a city block**, so
street level is at the coping. Around the deck: a paved plaza with
stepped bleachers on both sidelines (team-colored seats and a ~1,800-fan
crowd), big screens behind each goal, floodlight towers at the corners;
then a ring road, a row of brick walk-ups with fire escapes, water towers
and rooftop billboards, and glass towers and a hazy skyline behind. All of
it is generated from a seed by `UrbanScenery`, with no colliders.

**Layout**

- **Floor** 164 × 205 m wall to wall: a Rocket League field × 2 (§6
  "Scale"; it was 60 × 84, then RL's 82 × 102 after the first playtest). Mirror-symmetric so neither team has
  better trick features.
- **Perimeter = concrete bowl walls**: a curved transition into a short
  vert section, 16 m tall (an 8 m transition, then vert that clears the
  goal mouth), with grindable metal **coping** along the lip.
  Above that, a tall fence (chain-link or clear panels) keeps the ball and
  players in, and the ball bounces off it. The arena is open to the sky, so
  the ceiling (41 m up, Rocket League's × 2; cruise speed off the coping
  stays under it, a boosted launch reaches it) is an invisible barrier
  that flashes briefly when something hits it. The fence isn't rideable:
  the bowl is the skate surface and the coping is the grind line. Corners are rounded bowl
  corners, good for carving lines.
- **Goals** are set into the end walls at floor level (35.7 × 12.86 m,
  Rocket League's × 2). The wall above the goal is still rideable.
  *Built as:* mouths cut through the transition and part of the vert, so
  the vert and coping above stay. Each goal is a 17.6 m deep box with a rideable floor and
  glowing trim in the defending team's color. Caps close the cut ends of
  the transition.
- **Sideline trick zones**: kickers, ledges, rails, and a spine near
  midfield on each side. These are where you farm combos, close to the
  action but out of the main ball lanes.
- **Mostly flat center** so ball play stays readable, with one or two low,
  rounded features (for example a hump at midfield) that launch both ball
  and skaters.
- **Rails and thin features are skater-only collision**, so the ball passes
  through instead of making weird bounces.
- Every surface is tagged **ramp** or **flat** for the launch-type rule (§5).
- *Built so far:* each sideline has two kickers facing each other, a
  24 m flat rail at 1.2 m between them (kicker → rail is the classic line),
  and a 28 m grind ledge (0.9 m, rideable top, steel edges) nearer
  midfield. Kickers are 2 m tall at the lip and the midfield humps 1.6 m;
  all of it doubled with the rest of the world (§6). Rocket League's
  gravity makes airs ~2.3× longer for the world's size than before, so the
  kickers sit 59 m from midfield (the lip 40 m before the rail): a kicker
  launch at cruise speed lands on the middle of the rail, and ~25–31 m/s
  lands somewhere on it. The coping is a grind line all the way around.
- Built as modular greybox pieces first, with rails as editable curves
  (Path3D), so layouts are fast to iterate.

## 9. Match rules & modes

- 1v1, 2v2, 3v3 (arena tuned for 3v3). Bots can fill any slot.
- 5-minute matches, golden-goal overtime.
- Kickoff: countdown, symmetric spawn positions, everyone starts with 33 boost.
- Goal → ~3 s celebration (goal explosion) → kickoff. (Goal replays are a later extra.)
- HUD: score, clock, boost meter with overcharge, combo display (trick list,
  score, multiplier, ramp/flat launch indicator), landed/bailed feedback.
- **Later modes**: Freeskate (no ball, trick practice), Trick Attack (score
  contest), Training (ball and aerial drills).

*Built as (Phase 3):* `SoccerMatch` ticks after the skaters and the ball and
holds the score, clock, phase (kickoff, playing, goal, ended), overtime
flag and style-goal result, all as rollback state. Kickoff spots are 58 m
from midfield, 20 m apart, mirror-symmetric. On a goal the ball explodes
and everyone can keep riding for 3 s. When the clock runs out tied, golden
goal starts: the clock counts up and the next goal wins. Ball Touch is a
trick worth 250 that also counts as 2 extra tricks in the multiplier.
Scoring within 3 s of your own Ball Touch is a style goal, worth +25
boost. Split-screen uses top/bottom views, each with its own camera, HUD
and input device: two joypads, or keyboard plus a joypad.

*Built as (usability pass):*
- **Local games** (`LocalSetup`, the title menu's Play screen): a match
  from 1v1 to 3v3 with bots in every open slot, 2/3/5/10 minutes, and
  split-screen versus (player 2 on team B) or co-op (on your team; a 1v1
  becomes a 2v2). F4 still turns split-screen on mid-game.
- **Freeskate** (`SoccerMatch.free_play`): no kickoff and no clock; after
  a goal only the ball comes back to center. Options: a ball or none,
  and unlimited boost. R puts everyone back at the start. The scoreboard
  button shows the trick list instead: every trick, how to do it, and a
  check for each one landed this session.
- **Stats** (`MatchStats`, rollback state in `SoccerMatch.stats`, so every
  peer ends up with the host's): goals, assists (a teammate's touch within
  6 s before the scorer's), shots (a touch that puts the ball on target,
  following its flight for 3.5 s with gravity), saves (a touch that takes
  it off target for your own goal, within 2 s and 50 m of going in), and the trick
  side: combos landed, best combo and boost earned from tricks. An own
  goal credits nobody. The scoreboard (hold Tab / View) shows them and
  comes up at full time with an MVP (goals 100, assists and saves 50,
  shots 20). This is also the measurement §17 asks for: boost earned from
  tricks per player per match.
- **GOAL banner** names the scorer and the assist.

## 10. Controls (first draft, all rebindable)

| Action | Controller (Xbox layout) | Keyboard + mouse |
|---|---|---|
| Steer / trick direction | Left stick | WASD |
| Air pitch & yaw (aim, spins, body flips) | Left stick (in the air) | WASD (in the air) |
| Push / accelerate | RT | W |
| Brake / powerslide | LT | S (+ A/D) |
| Air roll (hold, in the air) | LT | Left Ctrl |
| Jump / ollie (tap again in the air = second jump) | A | Space |
| Flip trick (+ stick direction) | X | Q (+ WASD) |
| Grab trick (+ stick direction, hold) | Y | E (+ WASD) |
| Grind (hold near a rail) / manual (hold on landing) | B | F |
| Kick (stick aims) | LB | Left mouse |
| Boost | RB | Shift or right mouse |
| Camera / ball cam toggle | Right stick / R3 | Mouse / C |

Controller-first. That's a lot of buttons, so watch for overload in
playtests. A fallback is an "auto-grind" assist option.

*Built as (usability pass, early Phase 6 menus):* pause is its own action
(Esc / Menu button) and the scoreboard is Tab / View. They used to be
Godot's `ui_cancel`, which includes the gamepad's B, so grinding with a
controller dropped a local match back to the title. Restart is R on the
keyboard and in the pause menu, no longer on the gamepad's View button,
so a stray press can't reset a match. The pause menu pauses local games
(online it holds your input at zero instead) and has Settings and a
Controls screen that reads the real bindings. **Rebinding**: pick a
binding there and press a key, mouse button, gamepad button, trigger or
stick direction; it replaces that action's bindings for that kind of
device and is saved with the settings. Menus work with a gamepad.
**Settings** (`user://settings.cfg`): effects, crowd and menu volume;
camera field of view, distance, height (kept above the look point) and
swivel speed; ball cam at kickoff; button hints, ball marker, name tags;
fullscreen (F11), v-sync and an FPS readout. **On-screen help**: button
hints for the current device in the bottom-left (grind near a rail, flip
and grab in the air, kick in reach, how to balance, where boost comes
from) that retire once you've done each a few times; an arrow at the
screen edge toward the ball when it's out of view; name tags over other
skaters, with teammates' boost.

## 11. Camera, art, audio

- **Camera**: third-person chase that **stays level with the horizon**
  during flips, spins, and aerials (it never rolls with the board). Ball-cam
  toggle. FOV widens at high speed so speed reads on screen. *Built as:*
  Rocket League's default camera (2.7 m back, 1 m up, tilted down 3–5°)
  at our 2× scale, but raised to 3 m so a ball straight ahead sits above
  the rider's head instead of behind it: 5.6 m back, 3 m up, ~4° down.
  *Ball cam*, from Rocket League's decompiled camera code
  (`CameraState_BallCam_TA`): the camera orbits a point above the rider
  and turns onto the ball at 8.6/s. It keeps the normal tilt until the
  ball is 22° above or below, then tilts toward it, reaching 80% of the
  ball's angle by 44°. The orbit point also rises with the ball's angle
  (up to ~1.6 m). Under a high ball the camera drops to the floor and
  looks up. Within 4 m of directly overhead the heading holds rather than
  spinning. *Walls*: like RL, the camera never pulls in for walls. The
  bowl is one-sided, so from behind it is see-through. The camera only
  stays 0.2 m above the floor and, above street level, at most 2.5 m out
  past the fence (over the deck, short of the bleachers). The fence and
  its posts fade within ~2–6 m of the camera, like RL's see-through
  goalposts. `tools/cam_capture.gd` screenshots the hard spots (near
  walls, ball overhead, at the coping, in the goal).
- **Visual theme: Rocket League meets skatepark.** An **outdoor concrete
  skatepark** under open sky: smooth bowls, worn concrete, metal coping and
  rails, chain-link fences, and **graffiti** on the walls and ramps. On top
  of that, the arcade-sport energy of Rocket League: bright team colors,
  painted field lines and goal boxes on the concrete, glowing goals, big
  goal explosions, and team-colored boost trails from rocket-powered boards.
  Stylized, chunky characters. Spectators can watch from bleachers and
  rooftops around the park.
- **Graffiti as a team-color system**: each team's half carries tags and
  murals in its color, so you can tell at a glance which end you're facing.
  Idea to try: goal explosions spray team-colored paint splats across the
  concrete that fade over the next few seconds.
- **Our own identity**: arena designs, team colors, characters, logos,
  effects, and assets are all original. We match the vibe without copying
  anything.
- **Tricks are mostly procedural**: board rotations driven by curves, plus a
  few key character poses. This keeps animation cost low and is a good fit
  for networking (§12).
- **Big readable VFX**: boost trails, trick name popups, landing bursts that
  scale with the boost earned, an overcharge glow, knockdown impacts.
- **Asset path**: greybox (capsules and boxes) → free CC0 packs (e.g. Kenney,
  Quaternius) → custom art only if we want it.
- *Built so far (first look pass, all procedural, no downloaded assets):*
  shader concrete (pours, saw-cut joints, grime, rubber marks, team-colored
  pool tiles under the coping), painted field markings, a painted noon sky
  with clouds, chain-link cage with stadium netting above, graffiti decals
  in team colors, a stylized rider (procedural pose: crouch on landings,
  lean into carves, tuck in the air) on a deck with kicktails and rocket
  nozzles, boost flames, exhaust and trail, landing and powerslide dust,
  and a boost gauge.
- **Performance budget** (Intel iGPU laptop at 1600×900, on battery): the
  scene costs ~14 ms of GPU per frame, against ~11 ms for the greybox.
  Measured costs that led to cuts: glow ~9.5 ms, SSAO ~6 ms, an omni light
  ~5 ms even at zero energy (the boost light is only on while boosting),
  SMAA ~2.4 ms over FXAA, and a 4096 shadow map with higher soft-shadow
  quality ~6 ms. Revisit with a graphics setting for stronger GPUs.
- Audio comes later: wheel roll by surface, pop/flip/grind sounds, boost
  thrusters, crowd, outdoor city ambience, music.
  *Built as (usability pass):* every sound is synthesized from noise,
  oscillators, filters and envelopes in code (`SfxSynth`, recipes in
  `Sfx`), built on a worker thread at startup (~1 s) with no audio files.
  Skaters (`SkaterAudio`): wheel roll whose pitch and level follow speed,
  grind scrape, boost roar, wind for the skater you follow, and one-shots
  for pops, double jumps, whacks, landings (bigger after long airs), bails,
  flips and grabs, grind lock-on, kicks, knockdowns and a chime when a
  combo pays boost (higher for bigger payouts). The ball thumps on hits
  (louder for harder ones) and bounces. The match (`MatchAudio`): crowd
  murmur that swells when the ball nears a goal, countdown beeps and go,
  goal horn and cheer (confirmed goals only online), the full-time
  whistle. Buses: SFX, Crowd, UI. The body of each impact sits above
  ~150 Hz so it carries on laptop speakers. No music yet.

## 12. Technical architecture

**Core rule: split simulation from presentation.**

- **Simulation** runs at a fixed **60 Hz tick** and is driven only by
  `state + inputs`. It includes the skater motor, trick state machine,
  combos, boost, ball, contact, and match rules. It never depends on frame
  rate or animations. It must be **re-runnable** for any past tick, which is
  required for online rollback.
- **Presentation** covers models, animation, tumbles, VFX, audio, camera,
  and HUD. It reads simulation state and interpolates between ticks.

**One input type for everything.** A `PlayerInput` struct (steer, push,
brake, air roll, jump, flip, grab, grind, kick, boost) can come from a local
device, the network, a bot brain, or a replay file. The simulation doesn't
know or care which, so split-screen, online, bots, and replays all use the
same code path.

**Data-driven tuning.** Trick definitions and a `SkaterTuning` resource hold
the numbers, and an in-game debug panel edits them live while playing. Most
"feel" work becomes number tweaking instead of code changes.

**Addons**
- [netfox](https://github.com/foxssake/netfox): rollback/prediction netcode
  framework for Godot.
- GodotSteam (Phase 6): Steam lobbies, friend invites, NAT relay.
- [GUT](https://github.com/bitwes/Gut): automated tests (unit + headless
  simulation), also run by GitHub Actions on every push and PR.

**Planned layout**
```
project.godot
addons/            netfox, (later) godotsteam, test framework
src/
  core/            tick loop, PlayerInput, match state & rules
  skater/          motor, air control, trick system, combo/boost, tuning
  ball/            ball physics & hit/kick resolution
  arena/           modular pieces, rails (Path3D), surface tags, arena scenes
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
    smoothing to hide corrections. Aerials are the hardest case, so they
    get specific lag testing.
- This is why the ball uses custom physics: Godot's built-in rigid bodies
  can't easily be rewound and re-simulated.
- **Phase 1 sync spike** (`tools/run_sync_spike.sh`, two headless instances
  with bot inputs through a delay/loss proxy, 2% loss): the client's own
  skater matches the host *exactly* at both ~100 ms and ~200 ms round trip,
  so the simulation is deterministic across peers. The remote skater,
  predicted by repeating its last input, is off by 6 cm p95 at 100 ms
  (22 cm at 200 ms), with brief ~0.4–0.75 m spikes when a jump or boost
  starts. Those spikes are what visual smoothing will need to hide.
  Re-run after the ×2 rescale (input broadcast on): own skater still
  exact; remote 2 cm p95 at 100 ms and 23 cm at 200 ms, same 0.4–0.75 m
  spikes.
- **The host decides discrete events**: goals, knockdowns, and boost awards.
  Clients may show boost gains right away, but **goals are only shown once
  the host confirms**, to avoid phantom goals.
- **Targets**: playable at ≤120 ms round-trip and 2% packet loss.
- **Debug tools**: network overlay (ping, rollbacks per second), a simulated
  latency/loss toggle, and two-instance local testing.
- **Split-screen**: up to 4 local players, each with their own viewport,
  camera, HUD, and input device. Local players *joining an online match*
  together is a stretch goal.

*Built as (Phase 4):*
- **Session and lobby.** `Net` (an autoload) hosts or joins over ENet,
  6 players max. The host owns the lobby (`Lobby`): joins are balanced
  across teams, players can switch if there's room, and the host picks the
  team size (1v1–3v3) and whether bots fill empty slots. Starting turns the
  lobby into a line-up, team A then team B, humans then bots. Every peer
  builds the match from that same line-up, so node names and skater
  indices agree everywhere. Joining mid-match isn't supported yet; a player
  who leaves mid-match is taken over by a bot on the host.
- **Authority.** The host owns all simulation state. Each player owns their
  skater's input, and the host owns bot input. Inputs are broadcast (via the
  host), so every peer predicts remote skaters by repeating their last
  input. netfox re-simulates input-less nodes (ball, match) on every
  rewound tick, in tree order after the skaters, so a late input that
  changes a hit also changes the ball.
- **Host-confirmed goals** (`MatchEvents`). The host keeps the match
  result for each recent tick and confirms a goal once it has every remote
  player's input up to that tick, then tells everyone. Scoreboards and goal
  explosions only use confirmed goals, and the ball stays visible through
  an unconfirmed one. In testing at 100 ms round trip, a client's
  prediction flickered goal → no goal → goal over three ticks; it showed
  exactly one goal, ~130 ms after first predicting it.
- **Smoothing** (`NetSmoother`). When a rewind moves a remote skater or the
  ball, it's drawn from where it was and eases onto the corrected position
  (half-life 80 ms). Jumps over 8 m for skaters and 16 m for the ball are
  treated as teleports (kickoff resets), since a mispredicted hit at
  RL × 2 speeds can put the ball 12 m off.
- **Wire format.** State goes out with lossless compact serializers
  (`NetSchema`: f32 vectors and transforms, int32, bool, float64), within
  1200-byte packets.
- **Host cost.** netfox sends the host's state to every client for every
  rewound tick, and that serialization dominated the host's frame.
  A small patch to the bundled netfox (`rollback/sync_tail_ticks`, marked
  "Goal Kickflip patch") sends only the ticks clients can use: the newest
  one, plus the newest final tick for each input. Host rollback time
  dropped ~40%.
- **Lag tools.** The join screen's "Test lag" runs the client through a local
  lag simulator (`LatencyProxy`). F2 shows ping, packet loss, each remote
  player's input lag (host), rollback work and recent correction sizes.
  `tools/run_net_match.sh` plays a real match with several headless
  instances and compares them (CI runs a short one).
- **Measured** (3v3 with 3 humans, all bots driving, +50 ms each way,
  2% loss, three instances on one laptop, at RL × 2 scale):

  | | p95 | max |
  |---|---|---|
  | Own skater, as shown vs. host | exact | 1.8–6.3 m |
  | Other skaters | 17–18 cm | 4.8–7 m |
  | Ball | exact | 11.6–12.6 m |

  The maximums are single moments where a remote player's bump or hit
  arrived late; that's what the smoothing hides. Both goals in the run were
  confirmed on every scoreboard exactly as on the host. Rollback cost per
  frame, median / p95: clients ~5 / 11 ms; host ~9 / 17 ms.
- **Known risk: host CPU.** Each extra client costs the host about 1 ms per
  re-simulated tick it sends, mostly netfox handling ~300 state properties
  one by one. With 5 human clients at high ping a laptop host would drop
  frames. Next step if playtests show it: pack each body's state into one
  property (cuts netfox's per-property work ~40×, at the cost of
  bandwidth), or move to Steam relay first (Phase 6) and measure there.

## 14. Bots

- Bots produce `PlayerInput` like any player, so there's no special-case
  code in the simulation.
- **Behavior**: positional roles (attack / support / defend) with rotation;
  chase, shoot, clear, shadow-defend; go farm a wall combo when low on boost
  and not needed on the ball. Aerials come in later difficulty levels.
- **Difficulty** comes from reaction delay, aim error, aerial ability,
  trick risk-taking, and boost discipline.
- A dumb ball-chaser bot comes early (Phase 3) just for testing.
  *Built as:* `BallChaser.decide()` is a pure function of state. It steers
  for a point behind the ball (relative to the goal it's attacking),
  powerslides when facing away, boosts on long straights, jumps for high
  balls and kicks when the ball is in reach. It scores on an empty net in
  a few seconds. *Roles (usability pass):* with teammates only the one
  closest to the ball goes for it (humans count, so bots leave you the
  ball; an attacker keeps it until a teammate is 30% closer). The next
  holds a support spot 62% of the way back from the ball to its own goal,
  the third plays goalie just out from the goal mouth. A ball that comes
  within ~10 m gets cleared. No tricks or boost farming yet.

## 15. How we'll work & test

- **I build** in this cloud environment: code, scenes, and data. I can run
  Godot headless here for:
  - unit tests (combo scoring, launch-type weighting, overcharge curve,
    landing rules, repeat penalties);
  - **simulation tests**, e.g. "ride up the wall at cruise speed vs boosted,
    assert boosted air time is ~2x", "the same trick scores 4x the points
    off a ramp as off a flat launch", or "kick at angle X, ball lands in zone Y";
  - **two-instance network tests**: host + client headless, scripted inputs,
    checking that the simulation stays in sync under simulated lag.
- **You playtest** on your PC by pulling the branch and opening it in Godot.
  Feel and fun can only be judged by playing, so your feedback drives the
  tuning.
- Optional: GitHub Actions runs the headless tests on every push.
- **Where Godot runs**: on your laptop (Godot 4.7.2), where I can run the
  headless tests and also launch the game with rendering to capture
  screenshots (`tools/capture.gd`) to check visuals.

## 16. Roadmap

Each phase ends with something playable and an exit check.

| Phase | Scope | Exit check |
|---|---|---|
| **0. Foundation** (S) | Godot project, folders, addons, input map, fixed-tick loop, greybox arena v0, live tuning panel, test framework | Project opens; a capsule moves on the tick loop; tests run headless |
| **1. Skate feel** (L) | Skater motor (push, carve, powerslide), ramps & bowl walls, jump + second jump, ground & air boost, air control, camera. Simulation written inside netfox's rollback loop **from day one** + a two-instance sync spike | Skating and flying are fun with nothing else in the game; boosting up a wall gives clearly bigger air; the sync spike holds at 100 ms simulated lag |
| **2. Tricks & boost loop** (L) | Flips, grabs, spins, body flips, grinds, manuals, combos, landing/bail, launch-type weighting, boost awards with overcharge curve, repeat penalty, combo HUD, procedural trick visuals | The trick → boost → bigger trick loop feels rewarding; ramps clearly beat flat-ground farming; overcharge feels worth having |
| **3. Soccer** (M) | Ball, body hits, aerial hits, kick, goals, kickoff, match clock, bumps & knockdowns, ball cam, **local split-screen 1v1**, dumb test bot | A local 1v1 match is fun |
| **4. Online** (L) | Host/join by IP, lobby & team select, prediction/rollback tuning, host-decided events, network debug overlay | 3v3 with friends over the internet feels fair at normal pings |
| **5. Bots** (M) | Real bot AI, difficulty levels, fill empty slots | Bots are fun opponents and passable teammates |
| **6. Steam & friend UX** (M) | GodotSteam lobbies/invites/relay, menus, settings, rebinding | Friends can join with one click, no port forwarding |
| **7. Look & feel** (L, ongoing) | Skatepark arena art and graffiti, characters, animation, VFX, goal explosions, audio | It looks and sounds like a game |
| **8. Extras** (backlog) | More levels (new locations), replays, cosmetics, Freeskate/Trick Attack/Training modes, local players in online matches | — |

S/M/L are relative sizes, not time estimates. Online comes after soccer,
but the architecture is built for it from Phase 1, so it gets wired in
rather than retrofitted.

## 17. Risks

| Risk | Mitigation |
|---|---|
| **Skate feel isn't fun.** This is the make-or-break | All of Phase 1 is feel; live tuning panel; you playtest early and often |
| **Flying off the ground makes ramps pointless** | Flat-launch penalty (tunable), ramps give height without spending boost; track ramp vs flat launches in playtests |
| **Host can't keep up with rollback for many clients** | Measured per-client cost; netfox patch to send fewer states; packing state into fewer properties is the next lever (§13) |
| **Ball netcode feels laggy or unfair** | Custom rewindable ball, rollback from day one, sync spike in Phase 1, latency simulation, specific aerial lag tests |
| **Trick farming beats soccer, or tricks don't matter** | Logarithmic overcharge, flattening combo conversion, repeat penalty, trick zones near the action, Ball Touch bonus; measure boost earned per minute and time near the ball |
| **Air control and trick directions share the stick** | Standard arcade-skate convention; playtest; options like damping rotation while a flip/grab plays |
| **Small skater vs. big ball makes hits inconsistent** | Big ball, generous kick reach, predictable "hit punch" direction |
| **Too many buttons** | Playtest controls early; assist options (auto-grind); simplify if needed |
| **Knockdowns feel unfair online** | Host decides with lag tolerance; conservative threshold; very short downtime; immunity window |
| **Camera chaos during tricks and aerials** | Camera never rolls with the board; tested specifically in Phases 1–2 |
| **Scope creep** | Phases with exit checks; extras stay in the backlog until the core is fun |

## 18. Resolved questions & placeholders

**Resolved**
1. **Ball vs. ramps**: the ball rolls over low, rounded features and passes
   through rails and other thin features.
2. **Dodge on the second jump**: revisited after the first playtest. A
   tilted second jump is a board whack: an RL-style dodge where the rider
   swings the board at the ball (§4). The kick stays as the easy option.
3. **Riding above the coping**: not allowed. The fence isn't rideable.
4. **What changes between levels**: same field size, goals, and bowl walls
   everywhere; levels vary trick features and scenery.

**Placeholders (decide during the art pass, Phase 7)**
5. **Team colors**: two placeholder colors until the art pass. They live
   in two places that must match: the `team_a_color` / `team_b_color` shader
   globals in `project.godot` and `Palette` in `src/presentation/`.
6. **Character customization**: color choices only to start; more
   cosmetics are a backlog extra.

## Appendix: starting tuning values

| Value | Start | Notes |
|---|---|---|
| Sim tick | 60 Hz | fixed |
| World scale | Rocket League × 2 | lengths, speeds and accelerations; times and rates unscaled (§6) |
| Cruise (push) speed | ~28 m/s | RL's 14 × 2 (14 before playtest 2, 10 before playtest 1) |
| Max ground (boost) speed | ~56 m/s | 2× cruise; absolute cap ~64 m/s |
| Boost drain | ~33 per s | ~3 s per 100 |
| Boost overcharge curve | `100 + 50 × ln(1 + (earned − 100)/50)` | linear below 100 |
| Flat-launch trick value | ~25% | ramp launch = 100% |
| Kickoff boost | 33 | |
| Jump | 5.83 m/s pop, +29.2 m/s² held for up to 0.2 s | RL × 2: 4.7 m high after 0.9 s; double jump 9.9 m |
| Second jump window | ~1.5 s after leaving the ground | |
| Skater gravity | 13 m/s² | RL × 2, the same as the ball's (was 15 for a snappier feel) |
| Gravity along ramps | ~12 m/s² | the ramp assist |
| Grip over convex curves | 29 m/s² + gravity | holds humps and lips to the same speeds as before the rescale |
| Air rotation | pitch 5, yaw 4.5, roll 5.5 rad/s | reached in ~0.2 s, damps the same way |
| Ball gravity | 13 m/s² | RL × 2; skaters fall the same |
| Ball diameter | 3.65 m | RL × 2, about twice a rider's height |
| Ball max speed | 120 m/s | RL × 2 |
| Ball bounce / friction | restitution 0.6, μ 0.285, max spin 6 rad/s | Rocket League |
| Field / goal | 164 × 205 m / 35.7 × 12.86 × 17.6 m | RL × 2 |
| Bowl wall height / ceiling | 16 m / 41 m | 8 m transition + vert + coping; ceiling RL × 2 |
| Clean landing tolerance | ~40° board tilt, ~45° heading | forgiving |
| Combo → boost | 40 × (score / 1000)^0.6 | flattens big combos; doubled after playtest 1 |
| Repeat penalty | ×1, ×0.75, ×0.5, ×0.25, ×0.1 | window 5 s |
| Grind snap | 2 m, from ≥ 6 m/s along the rail | |
| Trick pitch damping | 20% | while a flip/grab plays |
| Kick cooldown | ~0.5 s | window 0.15 s, reach 2.8 m |
| Kick power | 34 m/s + 0.75 × skater speed | 10° lift |
| Body hit | mass 6:1, punch 0.65→0.55→0.30 × relative speed | Rocket League's extra impulse; ×0.35 vertical |
| Board whack | +12 m/s dodge, hits as if +28 m/s, 0.4 s | second jump with the stick tilted |
| Knockdown threshold | ~48 m/s closing speed | roughly "boosting" |
| Knockdown get-up / immunity | ~0.5 s / ~1 s | get-up ≤ 1 s |
| Match length | 5 min | golden-goal overtime |
