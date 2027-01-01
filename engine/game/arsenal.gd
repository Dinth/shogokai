class_name Arsenal
extends Node3D
## The weapons the player carries, and the one held in view.

const FOOT_ORDER := [20, 13, 14, 18, 15, 16, 17, 19, 21] ## the original's number keys
const MECH_ORDER := [10, 0, 1, 2, 3, 4, 5, 6, 8, 9, 11, 12]

const HAND_KEY := 0.55 ## how much of the light that shapes a body the weapon in view takes: it is pale, and close to the eye

var held := -1
var last := -1 ## the one held before, for the key that swaps back
var owned := {} ## weapon number to rounds left
var order: Array = FOOT_ORDER
var view: ModelView
var shots := 0
var _stage: Stage
var _player: CharacterBody3D
var _next := -1
var _state := "none" ## raise, ready, fire, lower
var _clock := 0.0
var _length := 0.0
var _rounds := PackedFloat32Array()
var _swing := 0
var _was_held := false
var _sway := Vector2.ZERO
var _tips: Array = []
var _skin: ShaderMaterial ## the material of the skin, which the weapon in view draws with a copy of
var _lit := Color.BLACK ## the flash of a shot on the gun itself
var _lit_for := 0.0
var _key := Vector3.ZERO ## the light that shapes the weapon, see Stage.key_at: that of the place the player stands in
var _key_goal := Vector3.ZERO
var _key_tint := Color.WHITE
var _key_look := 0.0 ## time to the next look for it
var _idle := 0.0 ## when the hands next move by themselves
var jolt := 0.0 ## how far a shot has thrown the weapon back, 1 at most
var bloom := 0.0 ## how far firing has opened the aim point, 1 at most

## Rounds a mech sets out with. 01_AMBUSH has nothing to pick up and takes sixty good hits; the level files'
## own pickups hold 100 and 200. ShogoKai's own number.
const MECH_ROUNDS := 200

func setup(stage: Stage, player: CharacterBody3D, mech: bool) -> void:
	_stage = stage
	_player = player
	order = MECH_ORDER if mech else FOOT_ORDER
	owned = {10: -1, 0: MECH_ROUNDS} if mech else {20: -1, 13: 50}
	choose(0 if mech else 13)

func give_all() -> void:
	for id: int in order:
		owned[id] = Arms.of(id).get("most", -1)

## Adds a weapon or its rounds. False when there is no room for more.
func add(id: int, rounds: int) -> bool:
	if not id in order:
		return false
	var most: int = Arms.of(id).get("most", -1)
	if owned.has(id) and (most < 0 or owned[id] >= most):
		return false
	var fresh := not owned.has(id)
	owned[id] = mini(owned.get(id, 0) + rounds, most) if most > 0 else -1
	if fresh and _state != "fire":
		choose(id)
	return true

func rounds() -> int:
	return owned.get(held, -1)

func choose(id: int) -> void:
	if not owned.has(id) or id == held or id == _next:
		return
	_next = id
	if view == null:
		_raise()
	elif _state != "fire":
		_lower()

## What was held when the last level ended is in the hands from the start: the
## weapon every level begins with is not shown first and then put away. "before"
## is the one the swap key goes back to.
func carry_on(id: int, before: int) -> void:
	if owned.has(id) and id != held:
		_next = id
		_raise()
	if owned.has(before) and before != held:
		last = before

func step(by: int) -> void:
	var have := order.filter(func(id: int) -> bool: return owned.has(id))
	var from := have.find(_next if _next >= 0 else held)
	choose(have[posmod(from + by, have.size())])

func _lower() -> void:
	_state = "lower"
	_clock = 0.0
	_length = view.length("deselect")
	view.play("deselect", false, 0.05)

func _raise() -> void:
	if view:
		view.queue_free()
	if held >= 0 and held != _next:
		last = held
	held = _next
	_next = -1
	view = _stage.make(Arms.view_model(held), PackedStringArray([Arms.view_skin(held)]))
	if view == null:
		_state = "ready"
		return
	view.body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_skin = view.body.material_override
	view.body.material_override = _skin.duplicate()
	view.body.material_override.set_shader_parameter("in_hand", true)
	add_child(view)
	var at: Vector3 = Arms.of(held).get("at", Vector3(1.0, -2.5, 6.0))
	view.position = Vector3(at.x, at.y, -at.z) * LevelBuilder.UNIT
	view.cue.connect(_on_cue)
	_tips = view.tips("select", Arms.of(held).get("twin", false))
	view.play("select", false, 0.0)
	_state = "raise"
	_clock = 0.0
	_length = view.length("select")

## Gives the weapon in view the pictures its skin has by now. It draws with a
## copy of the skin's material, which a change to the skin does not reach: a
## skin enlarged while the level loaded would stay small in the hand.
func redress() -> void:
	if view == null or _skin == null:
		return
	for part in MaterialLibrary.DRESS:
		(view.body.material_override as ShaderMaterial).set_shader_parameter(part, _skin.get_shader_parameter(part))

func _on_cue(text: String) -> void:
	if text.begins_with("SOUND_KEY "):
		_stage.sounds.play("SOUNDS/WEAPONS/%s.WAV" % text.trim_prefix("SOUND_KEY ").strip_edges())

func update(delta: float, trigger: bool, dead: bool) -> void:
	visible = not dead and not _stage.story.watching()
	if dead:
		return
	_clock += delta
	match _state:
		"raise":
			if _clock >= _length:
				_rest()
		"lower":
			if _clock >= _length:
				_raise()
		"fire":
			while _rounds.size() > 0 and _clock >= _rounds[0]:
				_rounds.remove_at(0)
				_shoot()
			if _clock >= _length:
				# Time left over counts, so the rate is the same at any frame rate.
				var over := _clock - _length
				if _next >= 0:
					_lower()
				elif trigger and rounds() != 0:
					_pull(over)
				else:
					_rest()
		"ready":
			if _next >= 0:
				_lower() if view else _raise()
			elif trigger and rounds() == 0:
				if not _was_held:
					_stage.sounds.play(Arms.sound(held, "EMPTY"))
			elif trigger:
				_pull(0.0)
			elif view and _clock > _idle:
				var motion := "idle_1" if randf() < 0.6 else "idle_2"
				view.play(motion, false, 0.3)
				_clock = 0.0
				_idle = view.length(motion) + randf_range(4.0, 9.0)
	_was_held = trigger

func _rest() -> void:
	_state = "ready"
	_clock = 0.0
	_idle = randf_range(4.0, 9.0)

func _pull(over: float) -> void:
	var choices: Array = ["fire", "fire2", "fire3"].filter(func(m: String) -> bool: return view != null and view.has(m))
	var motion: String = choices[_swing % choices.size()] if not choices.is_empty() else "fire"
	var tempo := _stage.rhythm(held)
	if choices.size() > 1:
		tempo = _tempo(motion)
	_swing += 1
	_rounds = tempo.times.duplicate()
	_length = tempo.length
	_clock = over
	_state = "fire"
	if view:
		view.play(motion, false, 0.0)

func _tempo(motion: String) -> Dictionary:
	var a := view.kit.file.find(motion)
	var times := PackedFloat32Array()
	for i in a.times.size():
		if a.cues[i].to_upper().begins_with("FIRE_KEY"):
			times.append(minf(a.times[i], a.seconds))
	return {"length": maxf(a.seconds, 0.07), "times": times if not times.is_empty() else PackedFloat32Array([0.0])}

func _shoot() -> void:
	if rounds() == 0:
		return
	if owned[held] > 0:
		owned[held] -= 1
	shots += 1
	var eye: Transform3D = _player.camera.global_transform
	var tip := muzzle()
	_stage.fire(held, eye.origin, -eye.basis.z, tip, _player)
	var hard := Arms.kick(held)
	if hard > 0.0 and Settings.values.get("weapon_feel", true):
		jolt = minf(jolt + hard, 1.0)
		bloom = minf(bloom + 0.25 + hard * 0.5, 1.0)
		if _player.has_method("recoil"):
			_player.recoil(hard) # after the shot has left: it flies where the aim was
			if Arms.of(held).mech and hard >= Player.PUNCH_FROM:
				_player.punch(hard)
	if not Arms.of(held).get("quiet", false) and Arms.of(held).kind != "blade":
		_stage.noise(eye.origin, _player)
		_eject(eye)

## Where the barrel ends in the current pose.
func muzzle() -> Vector3:
	if view == null or _tips.is_empty():
		return global_transform * Vector3(0.1, -0.1, -0.5)
	var tip: Array = _tips[_swing % _tips.size()]
	var place: Vector3 = view.bones.global_transform * view.bones.get_bone_global_pose(tip[0]) * tip[1]
	# Weapons are drawn at their own angle of view: move the point to where it is seen.
	var camera: Camera3D = _player.camera
	var seen := camera.global_transform.affine_inverse() * place
	var wider := tan(deg_to_rad(camera.fov) * 0.5) / tan(deg_to_rad(67.3) * 0.5)
	return camera.global_transform * Vector3(seen.x * wider, seen.y * wider, seen.z)

## A shot throws its colour on the gun. In the original each colour channel grows
## by up to twice the light's own.
func light_up(color: Color, strength: float, seconds: float) -> void:
	_lit = color * strength
	_lit_for = seconds

func _eject(eye: Transform3D) -> void:
	var name: String = Arms.of(held).file.to_upper()
	name = {"COLT45": "COLT_SHELL", "SHOTGUN": "SHOTGUNSHELL", "ASSAULTRIFLE": "ASSAULT_SHELL", "SNIPERRIFLE": "SNIPER_SHELL"}.get(name, name + "_SHELL")
	var path := "MODELS/PV_WEAPONS/%s.ABC" % name
	if not _stage.has_file(path):
		return
	var shell := _stage.make(path, PackedStringArray(["SKINS/WEAPONS/%s.DTX" % name]))
	if shell:
		var size := shell.kit.file.high - shell.kit.file.low
		shell.scale = Vector3.ONE * (1.4 if Arms.of(held).mech else 0.9) / size[size.max_axis_index()]
		shell.set_light(_stage.light_at(_player.global_position))
		shell.set_key(_key, _key_tint)
		_stage.effects.casing(shell, eye * Vector3(0.12, -0.08, -0.35), eye.basis * Vector3(1.4, 1.6, -0.2) + _player.velocity, 9.8)

func _process(delta: float) -> void:
	if _stage == null or view == null:
		return
	var pace := Vector2(_player.velocity.x, _player.velocity.z).length() if _player.is_on_floor() else 0.0
	var phase := Time.get_ticks_msec() * 0.009
	var want := Vector2(sin(phase) * 0.004, -absf(cos(phase)) * 0.004) * clampf(pace / 8.0, 0.0, 1.0)
	_sway = _sway.lerp(want, 1.0 - exp(-10.0 * delta))
	jolt *= exp(-13.0 * delta)
	bloom *= exp(-6.0 * delta)
	# Back towards the shoulder and the mouth of it up, on top of the motion the files give.
	position = Vector3(_sway.x, _sway.y + jolt * 0.006, jolt * 0.035)
	rotation.x = jolt * 0.05
	var light := _stage.light_at(_player.global_position)
	_lit_for -= delta
	if _lit_for > 0.0:
		for i in 3: # as bright on screen as in the original
			light[i] *= pow(1.0 + _lit[i] * 0.33, 2.2)
	view.set_light(light)
	if Settings.values.get("formed", true):
		_key_look -= delta
		if _key_look <= 0.0:
			_key_look = 0.25
			var key := _stage.key_at(_player.global_position)
			_key_goal = key[0] * HAND_KEY
			_key_tint = key[1]
		_key = _key.lerp(_key_goal, 1.0 - exp(-4.0 * delta))
		view.set_key(_key, _key_tint)
