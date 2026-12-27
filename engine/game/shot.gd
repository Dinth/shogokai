class_name Shot
extends Node3D
## A flying projectile. It checks its whole path each step, so it cannot pass
## through a thin wall whatever its speed.

const HIDDEN := 1.6 ## metres flown before it shows: closer it would fill the view

var _stage: Stage
var _arm: Dictionary
var _id: int
var _owner: Node3D
var _speed: Vector3
var _age := 0.0
var _flown := 0.0 ## metres, for showing it once it is clear of the view
var _harm := 1.0
var _stuck := false
var _target: Node3D
var _smokes := 0.0 ## size of the smoke a rocket or a shell draws behind it

func launch(stage: Stage, id: int, from: Vector3, way: Vector3, by: Node3D, harm: float) -> void:
	_stage = stage
	_id = id
	_arm = Arms.of(id)
	_owner = by
	_harm = harm
	_speed = way * _arm.speed * LevelBuilder.UNIT
	stage.add_child(self)
	visible = not by is Player
	global_position = from
	if _arm.has("drop"):
		_speed.y += _arm.speed * 0.15 * LevelBuilder.UNIT
	var glows := false
	if _arm.has("shell"):
		var view := stage.models.make("MODELS/PV_WEAPONS/%s.ABC" % _arm.shell, "SKINS/WEAPONS/%s.DTX" % _arm.shell_skin, 4.0)
		if view:
			view.set_flash(0.6)
			add_child(view)
		_smokes = 0.4 if _arm.mech else 0.12
	var look := Looks.of(id)
	if look.has("ball") and look.ball[0] != "":
		var card := stage.effects.show_picture(look.ball[0], from, look.ball[1], 0.0, 1.0, look.ball[2] if look.ball.size() > 2 else Color.WHITE, true)
		if card:
			card.reparent(self)
			card.position = Vector3.ZERO
			glows = true
	if not glows and not _arm.has("shell"):
		var ball := MeshInstance3D.new()
		ball.mesh = SphereMesh.new()
		ball.mesh.radius = 0.09
		ball.mesh.height = 0.18
		ball.material_override = stage.effects._glow_material(_arm.color, 4.0)
		ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ball)
	var lamp := OmniLight3D.new()
	lamp.light_color = look.get("lamp_ball", _arm.color)
	lamp.light_energy = 2.5
	lamp.omni_range = 5.0
	Effects.live(lamp)
	add_child(lamp)
	if _arm.get("seek", false):
		_target = stage.nearest_in_view(from, way, by)
	_point()

func _point() -> void:
	if _speed.length() > 0.01 and absf(_speed.normalized().y) < 0.99:
		look_at(global_position + _speed)

func _physics_process(delta: float) -> void:
	_age += delta
	visible = visible or _flown > HIDDEN
	if not is_instance_valid(_owner):
		_owner = null # the shooter may be gone before the shot lands
	if _arm.has("fuse") and _age > _arm.fuse or _age > 8.0:
		_burst(global_position, null)
		return
	if _stuck:
		return
	if _arm.has("drop"):
		_speed.y -= _arm.drop * LevelBuilder.UNIT * delta
	if is_instance_valid(_target) and _target.health <= 0.0:
		_target = null # it flies on straight: the dead are not chased into the ground
	if is_instance_valid(_target) and _age > 0.15:
		var want := (_target.global_position - global_position).normalized()
		_speed = _speed.move_toward(want * _speed.length(), _speed.length() * 2.5 * delta).normalized() * _speed.length()
	var to := global_position + _speed * delta
	var hit := _stage.ray(global_position, to, _owner)
	if _stage.ripples:
		_stage.ripples.cross(global_position, hit.position if hit else to, 1.2 if _arm.mech else 0.5)
	if _smokes > 0.0 and visible:
		_stage.effects.trail(global_position, hit.position if hit else to, _smokes)
	if hit.is_empty():
		_flown += global_position.distance_to(to)
		global_position = to
		_point()
		return
	global_position = hit.position + hit.normal * 0.03
	visible = true # whatever lands or bounces is no longer before the eye: a mine laid at one's feet shows
	var struck: Node3D = hit.collider
	if _arm.has("fuse") and not (struck is Fighter or struck is Player): # bounces until its time is up
		if _arm.get("sticks", false): # a mine holds on where it lands
			_stage.sounds.play(Arms.sound(_id, "THUD"), global_position)
			_speed = Vector3.ZERO
			_stuck = true
			return
		_speed = _speed.bounce(hit.normal) * 0.45
		if _speed.length() > 0.8:
			_stage.sounds.play(Arms.sound(_id, "BOUNCE1"), global_position)
		return
	_burst(hit.position + hit.normal * 0.05, struck)

func _burst(at: Vector3, struck: Node3D) -> void:
	go_off(_stage, _id, at, _harm, _owner, struck, _speed.normalized())
	queue_free()

## What a weapon's shot does where it bursts. Hidden explosives do the same.
static func go_off(stage: Stage, id: int, at: Vector3, harm: float, by: Node3D, struck: Node3D, way := Vector3.ZERO) -> void:
	var arm := Arms.of(id)
	var radius: float = arm.get("blast", 0.0) * LevelBuilder.UNIT
	if struck and struck.has_method("hurt"):
		var lucky := stage.fights(by, struck) and stage.critical(by, id)
		stage.land(struck, Stage.harm_of(arm.damage * harm, by, lucky), at, by, way)
		if lucky:
			stage.crown(by, struck, at)
	stage.sounds.play(Arms.sound(id, "IMPACT"), at, 3.0)
	if radius > 0.0:
		stage.blast(at, radius, arm.damage * harm, by, struck)
		if stage.ripples:
			stage.ripples.burst(at, radius * 0.45)
		var look := Looks.of(id)
		if look.is_empty():
			stage.effects.explosion(at, radius * 0.45, arm.color, arm.get("ring", false))
		else:
			stage.effects.blast(at, radius, arm.color, look)
		if look.has("glare"):
			stage.glare(at, look.glare)
			for i in range(1, look.get("waves", 1)):
				stage.get_tree().create_timer(i * 0.9, false).timeout.connect(stage.glare.bind(at, Color(look.glare, look.glare.a * 0.6)))
