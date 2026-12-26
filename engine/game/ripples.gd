class_name Ripples
extends Node
## Makes the water of a level answer: spray and rings where someone goes in,
## rings round whoever wades, spray where a shot or a blast strikes the surface.
## A level without liquids has none of this.

const EVERY := 0.5 ## seconds between the rings of someone wading

var _stage: Stage
var _liquids: Array[Medium] = []
var _wet := {} ## who is in a liquid, with the seconds until their next ring

func setup(stage: Stage) -> void:
	_stage = stage
	for one in stage.media:
		if one.kind == "liquid":
			_liquids.append(one)

func _on() -> bool:
	return Settings.values.get("splashes", true)

## The liquid a body stands or swims in, the highest of them.
func _around(middle: Vector3, half: float) -> Medium:
	var found: Medium
	for one in _liquids:
		if one.on and one.meets(middle, half) and (found == null or one.top() > found.top()):
			found = one
	return found

func _physics_process(delta: float) -> void:
	if not _on():
		_wet.clear()
		return
	for body: Variant in _wet.keys():
		if not is_instance_valid(body):
			_wet.erase(body)
	for body: Node3D in get_tree().get_nodes_in_group("hurtable"):
		var half := 0.0
		var wide := 0.0
		if body is Fighter:
			half = body.half.y
			wide = maxf(body.half.x, body.half.z)
		elif body is Player:
			half = body.half_height
			wide = body.body.radius * LevelBuilder.UNIT
		else:
			continue
		var liquid := _around(body.global_position, half)
		if liquid == null:
			_wet.erase(body)
			continue
		var at := Vector3(body.global_position.x, liquid.top(), body.global_position.z)
		var size := clampf(wide * 3.0, 0.6, 4.0)
		if not _wet.has(body):
			_wet[body] = EVERY
			if body.global_position.y + half > liquid.top(): # it came through the surface
				_stage.effects.splash(at, size * clampf(0.7 - body.velocity.y * 0.12, 0.7, 1.6), liquid.tint)
		elif body.global_position.y + half > liquid.top() and Vector2(body.velocity.x, body.velocity.z).length() > 0.8:
			_wet[body] -= delta
			if _wet[body] <= 0.0:
				_wet[body] = EVERY
				_stage.effects.rings(at, size * 0.7, liquid.tint, 1)

## A shot that flew from one place to the other: spray where it went through a surface.
func cross(from: Vector3, to: Vector3, size: float) -> void:
	if not _on():
		return
	for one in _liquids:
		var top := one.top()
		if not one.on or (from.y - top) * (to.y - top) >= 0.0:
			continue
		var at := from.lerp(to, (from.y - top) / (from.y - to.y))
		if one.holds(at + Vector3.DOWN * 0.03):
			_stage.effects.splash(at, size, one.tint)

## A blast at the surface or just under it throws the water up.
func burst(at: Vector3, radius: float) -> void:
	if not _on():
		return
	for one in _liquids:
		var top := one.top()
		if one.on and at.y > top - radius and at.y < top + radius * 0.5 and one.holds(Vector3(at.x, top - 0.03, at.z)):
			_stage.effects.splash(Vector3(at.x, top, at.z), clampf(radius * 1.2, 1.0, 5.0), one.tint)
