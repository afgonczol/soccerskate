class_name SkaterTuning
extends Resource
## Every number that shapes how a skater moves. Starting values come from the
## appendix of docs/DESIGN.md. The live tuning panel (F1) edits these while
## playing, and can save them back to the .tres file.

@export_group("Ground")
## Top speed from pushing alone (m/s).
@export_range(1.0, 40.0, 0.1) var cruise_speed: float = 14.0
## Acceleration while pushing below cruise speed (m/s²).
@export_range(0.0, 40.0, 0.1) var push_accel: float = 9.0
## Speed lost per second when coasting (m/s²).
@export_range(0.0, 10.0, 0.05) var coast_decel: float = 0.8
## Speed lost per second above cruise speed when not boosting (m/s²).
@export_range(0.0, 20.0, 0.1) var overspeed_decel: float = 3.5
## Deceleration from braking in a straight line (m/s²).
@export_range(0.0, 60.0, 0.5) var brake_decel: float = 18.0
## Turn rate at standstill (rad/s).
@export_range(0.0, 10.0, 0.05) var turn_rate_slow: float = 3.2
## Turn rate at max ground speed (rad/s). Lower means a wider turning circle.
@export_range(0.0, 10.0, 0.05) var turn_rate_fast: float = 1.3
## Powerslide (brake + steer) multiplies the turn rate by this.
@export_range(1.0, 5.0, 0.05) var powerslide_turn_mult: float = 2.2
## Speed lost per second while powersliding (m/s²).
@export_range(0.0, 40.0, 0.5) var powerslide_decel: float = 7.0

@export_group("Ramps")
## Gravity along rideable surfaces (m/s²). Lower than air gravity: this is
## the ramp assist that lets normal speed carry you over the coping.
@export_range(0.0, 30.0, 0.1) var slope_gravity: float = 6.0
## How strongly a sideways slope turns the board downhill.
@export_range(0.0, 5.0, 0.05) var slope_turn: float = 0.8
## Below this speed, riding sideways on a near-vertical wall drops you off.
@export_range(0.0, 15.0, 0.1) var wall_min_speed: float = 3.0
## Extra arcade grip over convex curves (m/s²) before the board launches.
@export_range(0.0, 40.0, 0.5) var stick_accel: float = 6.0

@export_group("Boost")
## Top ground speed while boosting (m/s).
@export_range(1.0, 60.0, 0.1) var max_ground_speed: float = 28.0
## Absolute top speed anywhere (m/s).
@export_range(1.0, 60.0, 0.1) var max_speed: float = 32.0
## Thrust acceleration from boosting (m/s²).
@export_range(0.0, 60.0, 0.5) var boost_accel: float = 28.0
## Boost burned per second while boosting.
@export_range(0.0, 100.0, 0.5) var boost_drain: float = 33.3
## Boost every skater starts with at kickoff.
@export_range(0.0, 100.0, 1.0) var kickoff_boost: float = 33.0

@export_group("Air")
## Gravity on skaters (m/s²). Higher than real for snappy arcade feel.
@export_range(0.0, 40.0, 0.1) var gravity: float = 15.0
## Instant pop away from the surface from an ollie (m/s).
@export_range(0.0, 20.0, 0.1) var jump_speed: float = 6.0
## Extra acceleration while jump is held after the pop (m/s²).
@export_range(0.0, 60.0, 0.5) var jump_hold_accel: float = 15.0
## How long holding jump keeps adding height (s).
@export_range(0.0, 0.5, 0.01) var jump_hold_time: float = 0.2
## Pop from the second jump, along the board's up (m/s).
@export_range(0.0, 20.0, 0.1) var second_jump_speed: float = 6.0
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
