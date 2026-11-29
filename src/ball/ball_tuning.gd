class_name BallTuning
extends Resource
## Every number that shapes the ball and how skaters hit and kick it
## (docs/DESIGN.md §6). Edited live in the tuning panel (F1).

@export_group("Ball")
## Ball radius (m). The design calls for a ~2 m ball, taller than a skater.
@export_range(0.3, 3.0, 0.05) var radius: float = 1.0
## Gravity on the ball (m/s²). Rocket League's ball: 6.5.
@export_range(0.0, 40.0, 0.1) var gravity: float = 6.5
## Air drag (fraction of speed lost per second). Rocket League: ~0.03.
@export_range(0.0, 2.0, 0.005) var air_drag: float = 0.03
## Bounciness off the floor and bowl (Rocket League: 0.6).
@export_range(0.0, 1.0, 0.01) var bounce: float = 0.6
## Bounciness off the fence and the ceiling.
@export_range(0.0, 1.0, 0.01) var fence_bounce: float = 0.5
## Impacts slower than this (m/s) don't bounce: the ball just rolls along
## the surface (keeps it from hopping on curved transitions).
@export_range(0.0, 10.0, 0.1) var rest_speed: float = 3.0
## Surface friction on contact, which turns sliding into spin and spin into
## sideways kick on a bounce (Rocket League: μ 0.285, slip limit Y 2.0).
@export_range(0.0, 1.0, 0.005) var surface_friction: float = 0.285
@export_range(0.0, 10.0, 0.1) var friction_slip_limit: float = 2.0
## Top spin rate (rad/s). Rocket League: 6.
@export_range(0.0, 30.0, 0.5) var max_spin: float = 6.0
## Speed lost per second while rolling (m/s²), on top of air drag.
@export_range(0.0, 10.0, 0.05) var roll_decel: float = 0.15
## Top speed (m/s). Rocket League: 60.
@export_range(5.0, 100.0, 0.5) var max_speed: float = 60.0

@export_group("Body hits")
## How many times heavier a skater is than the ball (Rocket League's car is
## 6×). On contact the ball takes the skater's speed along the contact line,
## shared by mass; the skater gives up the rest.
@export_range(0.5, 20.0, 0.1) var skater_mass: float = 6.0
## Bounciness of the ball off a skater (Rocket League: 0).
@export_range(0.0, 1.5, 0.01) var hit_bounce: float = 0.0
## Extra "hit punch" on first contact (Rocket League's extra ball impulse):
## relative speed × this factor, from the skater's center toward the ball's.
## The factor falls from slow to medium to fast hits.
@export_range(0.0, 2.0, 0.01) var punch_slow: float = 0.65
@export_range(0.0, 2.0, 0.01) var punch_medium: float = 0.55
@export_range(0.0, 2.0, 0.01) var punch_fast: float = 0.30
## Relative speeds (m/s) for the medium and fast factors; the punch stops
## growing past the fast one.
@export_range(1.0, 60.0, 0.5) var punch_medium_speed: float = 23.0
@export_range(1.0, 100.0, 0.5) var punch_fast_speed: float = 46.0
## The punch's direction is flattened vertically by this, so hits drive the
## ball low and hard instead of popping it up (Rocket League: 0.35).
@export_range(0.0, 1.0, 0.01) var punch_up_scale: float = 0.35
## ...and its component along the skater's nose is kept at this fraction
## (Rocket League: 0.65), so it favors the line of centers sideways.
@export_range(0.0, 1.0, 0.01) var punch_forward_scale: float = 0.65

@export_group("Kick")
## How far past the skater's front the ball's surface can be and still be
## kicked (m).
@export_range(0.0, 4.0, 0.05) var kick_reach: float = 1.4
## Kick speed from standing (m/s).
@export_range(0.0, 60.0, 0.5) var kick_power: float = 17.0
## Extra kick speed per m/s the skater is moving.
@export_range(0.0, 3.0, 0.01) var kick_power_per_speed: float = 0.75
## Built-in lift (deg above the heading).
@export_range(-30.0, 80.0, 1.0) var kick_lift: float = 10.0
## Stick left/right turns the kick up to this far (deg).
@export_range(0.0, 90.0, 1.0) var kick_aim_angle: float = 40.0
## Stick up/down adds or removes up to this much lift (deg).
@export_range(0.0, 60.0, 1.0) var kick_aim_lift: float = 20.0
