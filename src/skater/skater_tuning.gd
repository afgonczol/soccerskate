class_name SkaterTuning
extends Resource
## Every number that shapes how a skater moves. Starting values come from the
## appendix of docs/DESIGN.md. The live tuning panel (F1) edits these while
## playing, and can save them back to the .tres file.
##
## The world is Rocket League at 2× scale with the skater as the car (DESIGN
## §6): lengths, speeds and accelerations are twice what they'd be at RL's
## size, and times and rates (rad/s) are unscaled. Gravity and the jumps are
## RL's × 2. Sizes of the rider's own body (body radius, board whack) aren't
## scaled.

@export_group("Ground")
## Top speed from pushing alone (m/s).
@export_range(1.0, 80.0, 0.1) var cruise_speed: float = 28.0
## Acceleration while pushing below cruise speed (m/s²).
@export_range(0.0, 80.0, 0.1) var push_accel: float = 18.0
## Speed lost per second when coasting (m/s²).
@export_range(0.0, 20.0, 0.05) var coast_decel: float = 1.6
## Speed lost per second above cruise speed when not boosting (m/s²).
@export_range(0.0, 40.0, 0.1) var overspeed_decel: float = 7.0
## Deceleration from braking in a straight line (m/s²).
@export_range(0.0, 120.0, 0.5) var brake_decel: float = 36.0
## Turn rate at standstill (rad/s).
@export_range(0.0, 10.0, 0.05) var turn_rate_slow: float = 4.0
## Turn rate at max ground speed (rad/s). Lower means a wider turning circle.
## Between the two it's linear in speed: at cruise ~2.9 rad/s (a 10 m
## circle), at Rocket League's top speed × 2 (46 m/s) a 21 m one, like RL's.
@export_range(0.0, 10.0, 0.05) var turn_rate_fast: float = 1.8
## Powerslide (brake + steer) multiplies the turn rate by this.
@export_range(1.0, 5.0, 0.05) var powerslide_turn_mult: float = 2.2
## Speed lost per second while powersliding (m/s²).
@export_range(0.0, 80.0, 0.5) var powerslide_decel: float = 14.0

@export_group("Ramps")
## Gravity along rideable surfaces (m/s²). Lower than air gravity: this is
## the ramp assist that lets normal speed carry you over the coping.
@export_range(0.0, 40.0, 0.1) var slope_gravity: float = 12.0
## How strongly a sideways slope turns the board downhill.
@export_range(0.0, 5.0, 0.05) var slope_turn: float = 0.8
## Below this speed, riding sideways on a near-vertical wall drops you off.
@export_range(0.0, 30.0, 0.1) var wall_min_speed: float = 6.0
## Extra arcade grip over convex curves (m/s²) before the board launches.
## With gravity it holds the board down at up to 42 m/s² (15 + 6 before
## the 2× rescale, × 2), so humps and lips launch at the same speeds as
## before even though air gravity dropped to Rocket League's.
@export_range(0.0, 80.0, 0.5) var stick_accel: float = 29.0

@export_group("Boost")
## Top ground speed while boosting (m/s).
@export_range(1.0, 120.0, 0.1) var max_ground_speed: float = 56.0
## Absolute top speed anywhere (m/s).
@export_range(1.0, 120.0, 0.1) var max_speed: float = 64.0
## Thrust acceleration from boosting (m/s²).
@export_range(0.0, 120.0, 0.5) var boost_accel: float = 56.0
## Boost burned per second while boosting.
@export_range(0.0, 100.0, 0.5) var boost_drain: float = 33.3
## Boost every skater starts with at kickoff.
@export_range(0.0, 100.0, 1.0) var kickoff_boost: float = 33.0

@export_group("Air")
## Gravity on skaters (m/s²). Rocket League's 6.5 × 2, the same as the
## ball's, so a skater and the ball fall together.
@export_range(0.0, 60.0, 0.1) var gravity: float = 13.0
## Instant pop away from the surface from an ollie (m/s). Rocket League:
## 2.92 × 2.
@export_range(0.0, 30.0, 0.01) var jump_speed: float = 5.83
## Extra acceleration while jump is held after the pop (m/s²), on top of
## gravity. Rocket League: 14.58 × 2, so a held jump peaks ~4.6 m up after
## ~0.9 s.
@export_range(0.0, 120.0, 0.1) var jump_hold_accel: float = 29.2
## How long holding jump keeps adding height (s).
@export_range(0.0, 0.5, 0.01) var jump_hold_time: float = 0.2
## Pop from the second jump, along the board's up (m/s). Rocket League:
## the same as the first.
@export_range(0.0, 30.0, 0.01) var second_jump_speed: float = 5.83
## The second jump is available this long after leaving the ground (s).
@export_range(0.0, 5.0, 0.05) var second_jump_window: float = 1.5

@export_group("Air control")
## Max pitch rate from the stick (rad/s).
@export_range(0.0, 15.0, 0.1) var air_pitch_rate: float = 5.0
## Max yaw rate from the stick (rad/s).
@export_range(0.0, 15.0, 0.1) var air_yaw_rate: float = 4.5
## Max roll rate with air roll held (rad/s).
@export_range(0.0, 15.0, 0.1) var air_roll_rate: float = 5.5
## How fast rotation speeds up toward the stick's target, and damps when
## the stick is released (rad/s²).
@export_range(0.0, 100.0, 0.5) var air_rot_accel: float = 30.0
## Auto-align: how fast the board turns to meet the landing surface when the
## stick is neutral (rad/s). 0 turns it off.
@export_range(0.0, 15.0, 0.1) var auto_align_rate: float = 3.0
## Auto-align looks this far ahead along the flight path (s).
@export_range(0.0, 2.0, 0.05) var auto_align_lookahead: float = 0.6

@export_group("Landing")
## A landing is clean if the board's up is within this of the surface (deg).
@export_range(0.0, 90.0, 1.0) var land_tilt_tolerance: float = 40.0
## ...and the nose is within this of the travel direction, forward or
## fakie (deg).
@export_range(0.0, 90.0, 1.0) var land_heading_tolerance: float = 45.0

@export_group("Tricks")
## Tricks in an air segment launched from flat ground are worth this
## fraction of a ramp launch's (DESIGN §5).
@export_range(0.0, 1.0, 0.01) var flat_trick_value: float = 0.25
## Boost from landing a 1,000-point combo.
@export_range(0.0, 200.0, 0.5) var combo_boost_scale: float = 40.0
## How combo score turns into boost: boost = scale × (score / 1000)^this.
## Below 1, big combos pay out less per point.
@export_range(0.1, 1.5, 0.01) var combo_boost_exponent: float = 0.6
## A trick done again within this long (s) after its combo banked still
## counts as a repeat.
@export_range(0.0, 20.0, 0.5) var repeat_window: float = 5.0
## Stick pitch is scaled by this while a flip plays or a grab is held, since
## up/down on the stick also picks the trick.
@export_range(0.0, 1.0, 0.01) var trick_pitch_control: float = 0.2
## Landing within this long (s) after letting go of a grab still bails.
@export_range(0.0, 0.5, 0.01) var grab_release_time: float = 0.1
## Points per 180° of spin (yaw).
@export_range(0.0, 1000.0, 10.0) var spin_points: float = 100.0
## Points per full backflip or frontflip (pitch).
@export_range(0.0, 2000.0, 10.0) var body_flip_points: float = 400.0
## Points per full roll.
@export_range(0.0, 2000.0, 10.0) var roll_points: float = 300.0
## A spin this short of the next 180° still counts (deg).
@export_range(0.0, 90.0, 1.0) var spin_tolerance: float = 45.0
## A body flip or roll this short of a full turn still counts (deg).
@export_range(0.0, 120.0, 1.0) var flip_tolerance: float = 50.0

@export_group("Grinds & manuals")
## Holding grind snaps you onto a rail within this distance (m).
@export_range(0.0, 6.0, 0.05) var grind_snap_radius: float = 2.0
## ...even from this far below it (m), so you can hop up onto ledges.
@export_range(0.0, 4.0, 0.05) var grind_snap_below: float = 1.2
## Speed along the rail needed to lock on, and below half of which you
## slide off (m/s).
@export_range(0.0, 30.0, 0.1) var grind_min_speed: float = 6.0
## Speed lost per second while grinding (m/s²).
@export_range(0.0, 40.0, 0.1) var grind_decel: float = 2.0
## After leaving a rail you can't lock onto one again for this long (s).
@export_range(0.0, 2.0, 0.05) var grind_cooldown: float = 0.35
## Jumping off the coping also pushes you this fast back over the bowl (m/s).
@export_range(0.0, 30.0, 0.1) var grind_exit_push: float = 6.0
## Balance meter (grinds and manuals): how far off center it starts.
@export_range(0.0, 0.9, 0.01) var balance_start: float = 0.1
## How hard the balance falls away from center (1/s²). Like an inverted
## pendulum: the further off, the faster it goes.
@export_range(0.0, 40.0, 0.1) var balance_instability: float = 5.0
## The instability grows by this fraction per second held.
@export_range(0.0, 2.0, 0.01) var balance_growth: float = 0.15
## How hard full stick pushes the balance back (1/s²).
@export_range(0.0, 40.0, 0.1) var balance_control: float = 9.0
## Damping on the balance's motion (1/s).
@export_range(0.0, 20.0, 0.1) var balance_damping: float = 2.0

@export_group("Soccer & contact")
## How long after pressing kick it can still connect (s).
@export_range(0.0, 0.5, 0.01) var kick_window: float = 0.15
## Time between kicks (s).
@export_range(0.0, 3.0, 0.05) var kick_cooldown: float = 0.5
## Radius of the skater's body for hits and bumps (m).
@export_range(0.1, 1.5, 0.01) var body_radius: float = 0.45
## Bounciness of skater-on-skater bumps.
@export_range(0.0, 1.0, 0.01) var bump_bounce: float = 0.3
## Closing speed (m/s) above which a bump knocks the slower skater down.
@export_range(0.0, 120.0, 0.5) var knockdown_speed: float = 48.0
## Time off the board after a knockdown (s). The design caps it at 1 s.
@export_range(0.0, 1.0, 0.05) var knockdown_time: float = 0.5
## Knockdown immunity after getting back up (s).
@export_range(0.0, 3.0, 0.05) var knockdown_immunity: float = 1.0
## How fast a knocked-down skater slides to a stop (m/s²).
@export_range(0.0, 120.0, 0.5) var knockdown_decel: float = 36.0
## Points for a Ball Touch (kicking the ball mid-combo).
@export_range(0.0, 2000.0, 10.0) var ball_touch_points: float = 250.0
## A Ball Touch also counts as this many extra tricks in the multiplier.
@export_range(0, 10) var ball_touch_bonus: int = 2
## Boost bonus for scoring off your own Ball Touch (a style goal).
@export_range(0.0, 100.0, 1.0) var style_goal_boost: float = 25.0

@export_group("Board whack")
## Second jump with the stick tilted at least this far is a board whack
## instead of a double jump.
@export_range(0.0, 1.0, 0.05) var whack_stick: float = 0.5
## Dodge-style burst of speed in the stick's direction (m/s).
@export_range(0.0, 40.0, 0.1) var whack_dodge_speed: float = 12.0
## How long the swing lasts (s).
@export_range(0.05, 1.5, 0.01) var whack_time: float = 0.4
## The board hits the ball as if the skater were this much faster (m/s).
@export_range(0.0, 80.0, 0.5) var whack_swing_speed: float = 28.0
## The board's sweet spot: how far out in the swing direction (m) and how
## big it is (m).
@export_range(0.0, 3.0, 0.05) var whack_reach: float = 0.8
@export_range(0.1, 2.0, 0.05) var whack_radius: float = 0.75
