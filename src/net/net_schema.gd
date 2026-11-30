class_name NetSchema
extends RefCounted
## Compact, lossless wire formats for rollback state (docs/DESIGN.md §13).
## netfox sends every property as a generic Variant by default; this picks a
## tighter serializer per property from its type instead. Nothing is
## rounded: Vector3 and Transform3D are 32-bit floats in Godot already, and
## GDScript floats keep all 64 bits, so peers restore exactly what the host
## simulated.


## A schema for [param node]'s [param properties] (":name" paths on the
## node itself), from the types of their current values.
static func for_state(node: Object, properties: Array[String]) -> Dictionary:
	var schema := {}
	for path in properties:
		var value: Variant = node.get(path.trim_prefix(":"))
		match typeof(value):
			TYPE_TRANSFORM3D:
				schema[path] = NetworkSchemas.transform3f32()
			TYPE_VECTOR3:
				schema[path] = NetworkSchemas.vec3f32()
			TYPE_BOOL:
				schema[path] = NetworkSchemas.bool8()
			TYPE_INT:
				schema[path] = NetworkSchemas.int32()
			TYPE_FLOAT:
				schema[path] = NetworkSchemas.float64()
	return schema
