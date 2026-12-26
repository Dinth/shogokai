class_name Pickup
extends Node3D
## A weapon, ammunition, health or armour lying in the level.

## What each kind gives: [player value, amount]. Names carry the amounts.
## The names are in lower case: a gift asked for by a message arrives that way.
const GIVES := {"firstaid": "health", "bodyarmor": "armour", "powersurge": "health", "armorrepair": "armour",
	"ultrahealth": "health", "ultrapowersurge": "health", "ultrashield": "armour", "ultrarestore": "both"}
const LONG_GUN := 56.0 ## length of a gun lying in a level, measured

var kind: String
var title := "" ## what the player is told, for things without a value
var arm := -1
var ammo := 0
var value := ""
var amount := 0.0
var respawn := 0.0
var dropped := false ## left by somebody who fell, not put there by the level
var key := "" ## the name doors ask for
var sends := ["", ""]
var view: ModelView
var reach := 0.8
var _clock := 0.0
var _hidden := 0.0
var _rest: Vector3
var _stage: Stage
var _shadow: GroundShadow
var _flying := false ## thrown by a blast and not yet down

## Works out what a level object is. Returns false when it is not a pickup.
func setup(o: Dictionary, stage: Stage) -> bool:
	kind = o["class"]
	respawn = o.get("RespawnTime", 0.0)
	var model := ""
	var skins := PackedStringArray()
	var size := 1.0
	if kind.ends_with("Powerup") and o.has("WeaponType"):
		arm = Arms.named(kind)
		if arm < 0: # the plain class names its weapon by number
			arm = int(o["WeaponType"])
		if not Arms.has(arm):
			return false
		ammo = int(o.get("Ammo", 10.0))
		model = Arms.hand_model(arm)
		skins = Arms.hand_skins(arm)
	elif kind == "InventoryItem" or kind == "Cat":
		model = o.get("Filename", "")
		key = String(o.get("Name", "")).to_lower()
		sends = [o.get("PickupTriggerTarget", ""), o.get("PickupTriggerMessage", "")]
		title = model.replace("\\", "/").get_file().get_basename().capitalize()
		skins = PackedStringArray([o.get("Skin", "")])
	else:
		var start := kind.get_slice("_", 0).to_lower()
		value = GIVES.get(start, "")
		amount = kind.get_slice("_", 1).to_float() if kind.contains("_") else 100.0
		if start in ["ultrapowersurge", "ultrashield", "ultrarestore"]:
			amount = 1000.0 if stage.mechs else 100.0
		model = "MODELS/POWERUPS/%s.ABC" % kind
		skins = PackedStringArray(["SKINS/POWERUPS/%s_A.DTX" % kind])
	view = stage.make(model, skins)
	if view == null:
		return false
	if arm >= 0:
		var file := view.kit.file
		var longest := (file.high - file.low)[(file.high - file.low).max_axis_index()]
		size = LONG_GUN * (0.4 if arm == 13 else 1.0) / longest
		view.scale = Vector3.ONE * size
	add_child(view)
	return true

func settle(stage: Stage) -> void:
	_stage = stage
	_rest = stage.floor_below(global_position) + Vector3.UP * 19.0 * LevelBuilder.UNIT
	view.set_light(stage.light_at(global_position))
	global_position = _rest
	if dropped:
		# A blast can throw it. What the level put there keeps its place: a key
		# thrown out of reach would end the game.
		add_to_group("loose")
	if Settings.values.get("grounded", true):
		if _shadow == null:
			_shadow = GroundShadow.new()
			add_child(_shadow)
			_shadow.setup(stage, Vector2.ONE * 0.75, true, 0.4)
		_shadow.follow(global_position, 0.0, 1.5, null)

## A blast throws it a little way, in an arc, to where it comes to rest again.
func push(way: Vector3, speed: float) -> void:
	if _stage == null or speed < 1.0 or _flying:
		return
	var far := Vector3(way.x, 0.0, way.z) * speed * 0.3
	var wall := _stage.ray(global_position, global_position + far, null, Stage.WORLD)
	if wall:
		far = far.limit_length(maxf(global_position.distance_to(wall.position) - 0.4, 0.0))
	var from := global_position
	var to := _stage.floor_below(from + far) + Vector3.UP * 19.0 * LevelBuilder.UNIT
	if absf(to.y - from.y) > 3.0: # over an edge: it stays
		return
	_flying = true
	var high := clampf(speed * 0.08, 0.2, 1.0)
	var flight := create_tween()
	flight.tween_method(func(t: float) -> void:
		global_position = from.lerp(to, t) + Vector3.UP * high * 4.0 * t * (1.0 - t)
		if _shadow:
			_shadow.follow(global_position, 0.0, 3.0, null), 0.0, 1.0, 0.35 + high * 0.4)
	flight.tween_callback(func() -> void:
		_flying = false
		_rest = to
		view.set_light(_stage.light_at(to)))

func _process(delta: float) -> void:
	_clock += delta
	view.rotation.y = _clock * 1.6
	view.position.y = sin(_clock * 2.4) * 0.05
	view.set_flash(0.08 + 0.08 * sin(_clock * 4.0))
	if _hidden > 0.0:
		_hidden -= delta
		visible = _hidden <= 0.0
		if _shadow:
			_shadow.visible = visible

func _physics_process(_delta: float) -> void:
	if not visible:
		return
	for body: Node3D in get_tree().get_nodes_in_group("player"):
		if not body is Player:
			continue
		var away := body.global_position - global_position
		if Vector2(away.x, away.z).length() < reach + body.body.radius * LevelBuilder.UNIT and absf(away.y) < body.half_height + 0.8 and body.take(self):
			if respawn > 0.0:
				_hidden = respawn
				visible = false
				if _shadow:
					_shadow.visible = false
			else:
				queue_free()
			return
