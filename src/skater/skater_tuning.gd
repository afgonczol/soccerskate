class_name SkaterTuning
extends Resource
## Every number that shapes how a skater moves. Starting values come from the
## appendix of docs/DESIGN.md. The live tuning panel (F1) edits these while
## playing, and can save them back to the .tres file.

@export_group("Ground")
## Top speed from pushing alone (m/s).
@export_range(1.0, 30.0, 0.1) var cruise_speed: float = 10.0
## Acceleration while pushing below cruise speed (m/s²).
@export_range(0.0, 40.0, 0.1) var push_accel: float = 9.0
## Speed lost per second when coasting (m/s²).
@export_range(0.0, 10.0, 0.05) var coast_decel: float = 0.8
## Speed lost per second above cruise speed when not boosting (m/s²).
@export_range(0.0, 20.0, 0.1) var overspeed_decel: float = 2.5
## Deceleration from braking in a straight line (m/s²).
@export_range(0.0, 60.0, 0.5) var brake_decel: float = 18.0
## Turn rate at standstill (rad/s).
@export_range(0.0, 10.0, 0.05) var turn_rate_slow: float = 3.2
## Turn rate at max ground speed (rad/s). Lower means a wider turning circle.
@export_range(0.0, 10.0, 0.05) var turn_rate_fast: float = 1.3

@export_group("Boost")
## Top ground speed while boosting (m/s).
@export_range(1.0, 40.0, 0.1) var max_ground_speed: float = 20.0
## Absolute top speed anywhere (m/s).
@export_range(1.0, 50.0, 0.1) var max_speed: float = 23.0
## Thrust acceleration from boosting (m/s²).
@export_range(0.0, 60.0, 0.5) var boost_accel: float = 20.0
## Boost burned per second while boosting.
@export_range(0.0, 100.0, 0.5) var boost_drain: float = 33.3
## Boost every skater starts with at kickoff.
@export_range(0.0, 100.0, 1.0) var kickoff_boost: float = 33.0

@export_group("Air")
## Gravity on skaters (m/s²). Higher than real for snappy arcade feel.
@export_range(0.0, 40.0, 0.1) var gravity: float = 15.0
## Instant upward speed from an ollie (m/s).
@export_range(0.0, 20.0, 0.1) var jump_speed: float = 6.0
## Extra upward acceleration while jump is held after the pop (m/s²).
@export_range(0.0, 60.0, 0.5) var jump_hold_accel: float = 15.0
## How long holding jump keeps adding height (s).
@export_range(0.0, 0.5, 0.01) var jump_hold_time: float = 0.2
## Upward speed from the second jump (m/s).
@export_range(0.0, 20.0, 0.1) var second_jump_speed: float = 6.0
## The second jump is available this long after leaving the ground (s).
@export_range(0.0, 5.0, 0.05) var second_jump_window: float = 1.5
