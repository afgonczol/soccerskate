extends Node3D
## Sandbox: one local skater in the Urban Lot, running on netfox's 60 Hz tick
## loop with the default offline multiplayer peer.

@export var spawn_point: NodePath = ^"UrbanLot/Spawns/B0"

@onready var skater: Skater = $Skater


func _ready() -> void:
	skater.reset_to(_spawn_transform())
	NetworkTime.start()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"reset_skater"):
		skater.request_reset(_spawn_transform())
		get_viewport().set_input_as_handled()


func _spawn_transform() -> Transform3D:
	var marker := get_node_or_null(spawn_point) as Node3D
	return marker.global_transform if marker else Transform3D.IDENTITY
