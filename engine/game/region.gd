class_name Region
extends Node
## A closed shape in a level that does something to whoever is inside. Messages
## switch it on and off; one marked hidden in the level file starts switched off.

const STEPS := 7 ## points tried between feet and head

var on := true
var box: AABB
var _faces: PackedVector3Array

func shape(o: Dictionary, faces: PackedVector3Array) -> void:
	on = not o.get("Hidden", false)
	_faces = faces
	box = AABB(faces[0], Vector3.ZERO)
	for p in faces:
		box = box.expand(p)

func receive(message: String, _from: Node3D) -> void:
	for order in Events.orders(message):
		match order[0]:
			"on": on = true
			"off": on = false

## True when any part of an upright body is inside.
func meets(middle: Vector3, half: float) -> bool:
	if not box.intersects(AABB(middle + Vector3.DOWN * half, Vector3(0.001, half * 2.0, 0.001))):
		return false
	for i in STEPS:
		if holds(middle + Vector3.UP * half * lerpf(-0.98, 0.98, i / (STEPS - 1.0))):
			return true
	return false

## A point is inside when a line straight up from it leaves the shape an odd
## number of times.
func holds(at: Vector3) -> bool:
	if not box.has_point(at):
		return false
	var from := at + Vector3(0.0013, 0.0, 0.0017) # never exactly along an edge
	var crossings := 0
	for i in range(0, _faces.size(), 3):
		if Geometry3D.ray_intersects_triangle(from, Vector3.UP, _faces[i], _faces[i + 1], _faces[i + 2]) != null:
			crossings += 1
	return crossings % 2 == 1
