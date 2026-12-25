class_name Fragile
extends RefCounted
## What happens when a thing in the level is hit or destroyed: glass, screens,
## crates, doors. The messages it sends are part of many puzzles.

const GLASS := [1, 8] ## kinds of debris that sparkle

var health := 100.0
var armour := 0.0
var middle: Vector3 ## where it is, for level parts whose origin is elsewhere
var _o: Dictionary
var _stage: Stage
var _body: Node3D
var _breaks := true
var _told := 0

func _init(o: Dictionary, stage: Stage, body: Node3D, at: Vector3) -> void:
	_o = o
	_stage = stage
	_body = body
	middle = at
	health = str(o.get("HitPoints", 100.0)).to_float()
	armour = str(o.get("ArmorPoints", o.get("Armor", 0.0))).to_float()
	_breaks = o.get("CanDamage", true) and health > 0.0
	if _breaks:
		body.add_to_group("hurtable")

func hurt(amount: float, by: Node3D) -> void:
	if not _breaks or health <= 0.0 or amount <= 0.0:
		return
	var soaked := minf(armour, amount * 0.5)
	armour -= soaked
	health -= amount - soaked
	if _told < int(maxf(_o.get("DamageTriggerNumSends", 1.0), 1.0)):
		_told += 1
		_stage.events.send(_o.get("DamageTriggerTarget", ""), _o.get("DamageTriggerMessage", ""), by)
	if by is Player:
		_stage.events.send("Sanjuro", _o.get("DamagerMessage", ""))
	if health <= 0.0:
		if _o.get("NeverDestroy", false):
			health = 1.0
		else:
			destroy(by)

func destroy(by: Node3D = null) -> void:
	if not is_instance_valid(_body) or _body.is_queued_for_deletion():
		return
	health = 0.0
	_stage.events.send(_o.get("DeathTriggerTarget", ""), _o.get("DeathTriggerMessage", ""), by)
	if by is Player:
		_stage.events.send("Sanjuro", _o.get("KillerMessage", ""))
	var at := _body.global_transform * middle
	var glass := int(_o.get("DebrisType", 0.0)) in GLASS
	var noise: String = _o.get("DestroySound", "")
	if noise.get_extension() != "":
		_stage.sounds.play(noise, at)
	elif glass:
		_stage.sounds.play("SOUNDS/PROPS/GLASS.WAV", at)
	else:
		_stage.sounds.play_any("SOUNDS/SPECIALFX/GIBS/GENERIC/GIB_", 6, at)
	if _o.get("MaxNumDebris", 1.0) > 0.0:
		_stage.effects.sparks(at, Vector3.UP, Color(0.7, 0.85, 0.95) if glass else Color(0.7, 0.6, 0.45), 5.0)
	if _o.get("CreateExplosion", false):
		var wide := maxf(_o.get("ExplosionSize", 0.0), 150.0) * LevelBuilder.UNIT
		_stage.effects.explosion(at, wide * 0.45, Color(1.0, 0.55, 0.2))
		_stage.blast.call_deferred(at, wide, 100.0, by, null)
	if _o.get("Spawn", "") != "":
		_stage.make_thing(_o["Spawn"], at)
	if _body is CollisionObject3D:
		_body.collision_layer = 0
	_body.queue_free()

## Handles a message. True when it was meant for this.
func receive(order: PackedStringArray, from: Node3D) -> bool:
	match order[0]:
		"destroy": destroy(from)
		"remove": _body.queue_free()
		"damage": hurt(order[1].to_float() if order[1] != "" else health + armour * 2.0, from)
		"candamage": _breaks = order[1].to_upper() == "TRUE"
		_: return false
	return true
