class_name BallTuning
extends Resource
## Every number that shapes the ball and how skaters hit and kick it
## (docs/DESIGN.md §6). Edited live in the tuning panel (F1).

@export_group("Ball")
## Ball radius (m). The design calls for a ~2 m ball, taller than a skater.
@export_range(0.3, 3.0, 0.05) var radius: float = 1.0
## Gravity on the ball (m/s²), ~0.6× a skater's, so it floats.
@export_range(0.0, 40.0, 0.1) var gravity: float = 9.0
## Air drag (fraction of speed lost per second).
@export_range(0.0, 2.0, 0.01) var air_drag: float = 0.03
## Bounciness off the floor and bowl (0 dead, 1 perfectly elastic).
@export_range(0.0, 1.0, 0.01) var bounce: float = 0.62
## Bounciness off the fence and the ceiling.
@export_range(0.0, 1.0, 0.01) var fence_bounce: float = 0.5
## Impacts slower than this (m/s) don't bounce: the ball just rolls along
## the surface (keeps it from hopping on curved transitions).
@export_range(0.0, 10.0, 0.1) var rest_speed: float = 3.0
## Speed lost per second while rolling (m/s²).
@export_range(0.0, 10.0, 0.05) var roll_decel: float = 0.9
## Top speed (m/s).
@export_range(5.0, 80.0, 0.5) var max_speed: float = 40.0

@export_group("Body hits")
## Bounciness of the ball off a skater's body.
@export_range(0.0, 1.5, 0.01) var hit_bounce: float = 0.4
## Extra "hit punch": per m/s of closing speed, this much more speed along
## the line from the skater's center to the ball's, so hits go where you
## expect.
@export_range(0.0, 3.0, 0.01) var hit_punch: float = 0.55
## Minimum punch for any touch (m/s).
@export_range(0.0, 10.0, 0.1) var hit_punch_min: float = 2.0
## Fraction of the closing speed the skater loses on a hit.
@export_range(0.0, 1.0, 0.01) var hit_skater_slowdown: float = 0.25

@export_group("Kick")
## How far past the skater's front the ball's surface can be and still be
## kicked (m).
@export_range(0.0, 4.0, 0.05) var kick_reach: float = 1.4
## Kick speed from standing (m/s).
@export_range(0.0, 60.0, 0.5) var kick_power: float = 17.0
## Extra kick speed per m/s the skater is moving.
@export_range(0.0, 3.0, 0.01) var kick_power_per_speed: float = 0.75
## Built-in lift (deg above the heading).
@export_range(-30.0, 80.0, 1.0) var kick_lift: float = 18.0
## Stick left/right turns the kick up to this far (deg).
@export_range(0.0, 90.0, 1.0) var kick_aim_angle: float = 40.0
## Stick up/down adds or removes up to this much lift (deg).
@export_range(0.0, 60.0, 1.0) var kick_aim_lift: float = 20.0
