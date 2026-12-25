class_name Charge
extends Node3D
## A prop without a model: a hidden gun that shoots when it is told to "Fire",
## or a hidden explosive that goes off like its weapon's shot when destroyed.

var _o: Dictionary
var _stage: Stage

func setup(o: Dictionary, stage: Stage) -> bool:
	_o = o
	_stage = stage
	return Arms.has(weapon(o))

func settle(_stage_again: Stage) -> void:
	pass

func receive(message: String, _from: Node3D) -> void:
	for order in Events.orders(message):
		match order[0]:
			"fire": shoot(_o, _stage, self, null)
			"destroy": go_off()
			"remove": queue_free()

func go_off() -> void:
	if is_queued_for_deletion():
		return
	if _o.get("CreateExplosion", false):
		Shot.go_off(_stage, weapon(_o), global_position, 1.0, null, null)
	_stage.events.send(_o.get("DeathTriggerTarget", ""), _o.get("DeathTriggerMessage", ""))
	queue_free()

static func weapon(o: Dictionary) -> int:
	return int(o.get("WeaponId", Arms.NONE))

## Fires a prop's weapon the way the prop points.
static func shoot(o: Dictionary, stage: Stage, from: Node3D, body: Node3D) -> void:
	if Arms.has(weapon(o)):
		stage.fire(weapon(o), from.global_position, -from.global_basis.z, from.global_position, body)
