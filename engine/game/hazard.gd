class_name Hazard
extends Region
## Lava, acid, live rails and bottomless pits. The level file says how much each
## one hurts; in the original that is the loss per second. There it only counts
## while the player moves. Here standing still is no protection, but people whom
## the level itself puts into one, like the last boss waiting under the lava, are
## safe until they have been out of it once.

const PULSE := 0.25 ## seconds between two bites

const ANKLES := 0.3 ## wading this deep is safe, so a pillar just under the lava can be used

var damage := 0.0
var bottomless := false
var _wait := 0.0
var _guests := {} ## people placed in here who have not been out yet
var _known := {}

func setup(o: Dictionary, faces: PackedVector3Array) -> void:
	damage = o["Damage"]
	bottomless = o["class"] == "EndlessFall"
	shape(o, faces)

func _physics_process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or not on:
		return
	var bite := delta if bottomless else PULSE # a fast fall must not slip through a pit
	_wait = 0.0 if bottomless else PULSE
	for body: Node3D in get_tree().get_nodes_in_group("player") + get_tree().get_nodes_in_group("people"):
		if body is Player and body.health > 0.0 and touches(body.global_position, body.half_height):
			body.hurt(damage * bite, body.global_position, null)
			if bottomless and body.health <= 0.0:
				body.vanish()
		elif body is Fighter and body.health > 0.0:
			var inside := touches(body.global_position, body.half.y)
			if not _known.has(body):
				_known[body] = true
				if inside:
					_guests[body] = true
			if not inside:
				_guests.erase(body)
			elif not _guests.has(body):
				body.hurt(damage * bite, body.global_position, null)

func touches(at: Vector3, half: float) -> bool:
	return holds(at) or holds(at + Vector3.DOWN * (half - ANKLES))
