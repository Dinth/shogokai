class_name Fighter
extends CharacterBody3D
## A character: soldier, mech, vehicle, civilian or friend. Idles until it sees
## or hears an enemy, then shoots, sidesteps, hunts, and finally falls.

const UNIT := LevelBuilder.UNIT
const BAD := ["CMC", "CRONIAN", "FALLEN", "UCA_BAD", "STRAGGLER", "ROGUE", "Gabriel", "Baku", "Samantha"]
const GOOD := ["UCA", "SHOGO"]
## Strength when the level file leaves it to the game. A trooper falls to the
## fourth or fifth pistol hit, as in the original; the rest is scaled from that.
const STRENGTH := {"Trooper": 80.0, "Officer": 90.0, "ShockTrooper": 130.0, "EliteTrooper": 110.0, "EliteShockTrooper": 170.0,
	"Civilian1": 40.0, "Civilian2": 40.0, "LittleKid": 30.0, "Andra5": 450.0, "Andra10": 600.0, "Tenma": 700.0, "Akuma": 700.0,
	"Ordog": 800.0, "Enforcer": 800.0, "Predator": 900.0, "Raksha": 900.0, "Assassin": 700.0, "AVC": 700.0, "UhlanA3": 900.0,
	"Ruin150": 500.0, "Rascal": 250.0, "HammerHead": 400.0, "Vigilance": 350.0, "Sparrowhawk": 350.0, "DropShip": 2500.0}
const REACTIONS := ["general_body", "l_shoulder", "r_shoulder", "head_back", "head_side"]
## Seconds after a flinch before the next one. Without it steady fire holds
## somebody still for good, as it did in the original. One of the Repairs.
const RECOVERY := 1.0

enum Mood {IDLE, FIGHT, HUNT, PANIC, DEAD, ORDERS}

## What somebody carries when a message calls them without saying.
const USUAL_ARMS := {"Trooper": 18, "ShockTrooper": 15, "EliteTrooper": 15, "EliteShockTrooper": 14, "Officer": 13, "Kura": 14, "Kathryn": 14,
	"Andra5": 0, "Andra10": 0, "Ordog": 0, "Akuma": 0, "Raksha": 0, "Tenma": 5, "Enforcer": 1, "AVC": 1, "Predator": 6, "Assassin": 3,
	"Ruin150": 5, "Sparrowhawk": 5, "UhlanA3": 6, "Vigilance": 19, "HammerHead": 15, "Rascal": 18, "Samantha": 1, "Baku": 5, "Gabriel": 9}

var view: ModelView
var side := ""
var kind := ""
var arm := Arms.NONE
var machine := false
var drives := false ## a tank or truck: no legs, so it only goes where it points
var health := 80.0
var armour := 0.0
var mood := Mood.IDLE
var target: Node3D
var half := Vector3.ONE
var shots := 0
var _stage: Stage
var _size := 1.0
var _voice := ""
var _sight := 20.0
var _hearing := 10.0
var _aim := 0.05
var _angry := {} ## people who hurt this one, whatever their side
var _gun: ModelView
var _under_way := false ## has walked by order before
var _talking: Sprite3D ## the small mark over the head while a line is spoken
var _yaw := 0.0
var _think := 0.0
var _beat := 0.0
var _burst := 0
var _rounds := PackedFloat32Array()
var _dodge := 0
var _stagger := -RECOVERY
var _seen := Vector3.INF
var _seen_ago := 0.0
var _wait := 0.0
var _drop := 0.0
var _side := 1.0 ## the way round the last obstacle
var _around := 0.0 ## how long to keep to that side
var called := "" ## the name messages use
var orders: Orders
var calm := false ## attacks nobody unless hurt or told to, as tried in the original
var _o: Dictionary
var _told := {}
var _floats := false ## hangs where the level puts it until a fight starts

func setup(o: Dictionary, stage: Stage) -> bool:
	_stage = stage
	_o = o
	calm = int(o.get("State", 1.0)) == 0
	called = o.get("Name", "")
	var name_of: String = o["class"]
	side = name_of
	kind = name_of
	for team in ["UCA_BAD", "BYSTANDER"] + BAD + GOOD:
		if name_of.begins_with(team + "_"):
			side = team
			kind = name_of.trim_prefix(team + "_")
			break
	_size = Stage.SMALL if o.get("Small", false) else 5.0 if o.get("Large", false) else 1.0
	arm = int(o.get("WeaponId", USUAL_ARMS.get(kind, Arms.NONE)))
	if arm != Arms.NONE and not Arms.has(arm): # 35_FORTRESS asks for a weapon 7, which has no known model
		arm = USUAL_ARMS.get(kind, Arms.NONE)
	view = _dress(o)
	if view == null:
		return false
	add_child(view)
	view.cue.connect(_on_cue)
	var file_name := String(o.get("Filename", "")).to_lower()
	machine = view.kit.file.nodes.any(func(n: ModelFile.ModelNode) -> bool: return n.name.to_lower() == "turret_node") \
			or file_name.contains("mca") or (side == "UCA" and file_name.contains("player")) \
			or kind in ["Ruin150", "Rascal", "HammerHead", "Vigilance", "Sparrowhawk", "UhlanA3", "Enforcer", "Ordog", "Akuma", "Predator", "DropShip"]
	half = view.dims() * UNIT
	health = o.get("HitPoints", -1.0)
	if health < 0.0:
		health = STRENGTH.get(kind, 700.0 if machine else 100.0)
	armour = maxf(o.get("ArmorPoints", 0.0), 0.0)
	_sight = o.get("VisibleRange", 1000.0) * UNIT
	_hearing = o.get("HearingRange", 500.0) * UNIT
	drives = machine and not view.has("rr")
	_floats = not o.get("MoveToFloor", true)
	_aim = lerpf(0.09, 0.02, clampf(o.get("Marksmanship", 3.0) / 5.0, 0.0, 1.0))
	collision_layer = Stage.PEOPLE
	collision_mask = Stage.WORLD | Stage.PEOPLE | Stage.PLAYERS
	var collider := CollisionShape3D.new()
	collider.shape = _body_shape()
	add_child(collider)
	floor_snap_length = 0.4 * half.y
	add_to_group("people")
	add_to_group("hurtable")
	_hold_gun()
	_find_voice()
	_stage.ready_arm(arm)
	for line: String in ["SETAGG1", "PAIN1", "PAIN2", "PAIN3", "DEATH1", "DEATH2", "DEATH3"]:
		if _voice != "" and _stage.sounds.has(_voice + line + ".WAV"):
			_stage.sounds.stream(_voice + line + ".WAV")
	_idle()
	return true

## Finds the model and the skin for this side. Some levels name files that do
## not exist, so near matches are tried too.
func _dress(o: Dictionary) -> ModelView:
	var file: String = String(o.get("Filename", "")).replace("\\", "/").get_file().get_basename().to_upper()
	var name_up := kind.to_upper()
	var paths := PackedStringArray([o.get("Filename", "")])
	for folder in ["ENEMIES/MCA", "ENEMIES/ONFOOT"] if _stage.mechs and _size == 1.0 else ["ENEMIES/ONFOOT", "ENEMIES/MCA"]:
		for choice in [file, name_up, name_up + "A", name_up + "_MEV"]:
			paths.append("MODELS/%s/%s.ABC" % [folder, choice])
	paths.append("MODELS/CHARACTERS/%s.ABC" % name_up)
	var team := side.trim_suffix("_BAD").to_upper()
	var skins := PackedStringArray([o.get("Skin", "")])
	for choice: String in [name_up, file, file.trim_suffix("A"), name_up.replace("ELITESHOCK", "SHOCK")]:
		for of_team: String in [team, "A", "UCA", "CMC"]:
			skins.append("SKINS/ENEMIES/%s_%s.DTX" % [choice, of_team])
		skins.append("SKINS/CHARACTERS/%s.DTX" % choice)
		skins.append("SKINS/PLAYER/%s_A.DTX" % choice)
		skins.append("SKINS/PLAYER/%s.DTX" % choice)
	if side in GOOD and file in ["ORDOG", "AKUMA", "PREDATOR", "ENFORCER", "SANJURO", "KID"]:
		skins.insert(0, "SKINS/PLAYER/%s_A.DTX" % file)
	for path in paths:
		if path != "" and _stage.has_file(path):
			var made := _stage.make(path, skins, _size)
			var turret := path.get_basename() + "_TURRET.ABC"
			if made and _stage.has_file(turret) and made.bone("turret_node") >= 0:
				var top := _stage.make(turret, skins)
				if top:
					made.attach("turret_node", top)
			return made
	return null

func _hold_gun() -> void:
	_gun = _stage.give_gun(view, arm)

func _find_voice() -> void:
	var team := side.trim_suffix("_BAD").to_upper()
	team = {"SHOGO": "UCA", "CRONIAN": "FALLEN", "STRAGGLER": "FALLEN", "ROGUE": "FALLEN"}.get(team, team)
	var base := kind.to_upper().replace("ELITE", "").replace("SHOCKSHOCK", "SHOCK")
	for folder in ["MAJORCHARACTER/" + kind.to_upper(), "ENEMIES/ONFOOT/%s_%s" % [base, team], "ENEMIES/ONFOOT/" + base, "ENEMIES/MCA/" + base]:
		if _stage.sounds.has(("SOUNDS/%s/PAIN1.WAV" % folder)):
			_voice = "SOUNDS/%s/" % folder
			return

## An upright round body with sloped shoulders. With a flat top its edge would catch
## on low beams over a ramp, as in the tunnel of 14_MARITROPA1.
func _body_shape() -> ConvexPolygonShape3D:
	var wide := maxf(half.x, half.z)
	var points := PackedVector3Array()
	for ring: Vector2 in [Vector2(1.0, -1.0), Vector2(1.0, 0.7), Vector2(0.5, 1.0)]:
		for i in 16:
			var way := Vector2.from_angle(i * TAU / 16.0) * wide * ring.x
			points.append(Vector3(way.x, half.y * ring.y, way.y))
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	return shape

func half_height() -> float:
	return half.y

func settle(stage: Stage) -> void:
	_yaw = global_rotation.y
	global_rotation = Vector3(0.0, _yaw, 0.0)
	if stage.ray(global_position, global_position + Vector3.DOWN * 40.0, self, Stage.WORLD).is_empty():
		_floats = true # a few stand where the level has no floor
	_light_up(stage.light_at(global_position))

func _light_up(color: Color) -> void:
	for v: Node in view.find_children("*", "Node3D", true, false):
		if v is ModelView:
			v.set_light(color)
	view.set_light(color)

func eye() -> Vector3:
	return global_position + Vector3.UP * half.y * 0.7

func say(line: String, count: int, chance := 1.0) -> void:
	if _voice != "" and randf() <= chance:
		var path := "%s%s%d.WAV" % [_voice, line, randi_range(1, count)]
		if _stage.sounds.has(path):
			_stage.sounds.play(path, global_position)

func hates(other: Node3D) -> bool:
	if _angry.has(other):
		return true
	if calm:
		return false
	if other is Player:
		return side in BAD and arm != Arms.NONE
	if other is Fighter:
		return arm != Arms.NONE and (side in BAD and other.side in GOOD or side in GOOD and other.side in BAD)
	return false

## True when neither is the other's enemy. A stray shot between two such people
## starts no fight; one fired on purpose does, because its shooter hates already.
## One of the Repairs: without it anybody turns on whoever hit them.
func _at_peace(other: Node3D) -> bool:
	return Repairs.on() and other is Fighter and not hates(other) and not other.hates(self)

func _idle() -> void:
	mood = Mood.IDLE
	target = null
	for wanted in ["ir1", "ik1", "static_model"]:
		if _act(wanted, true):
			break
	view.player.seek(randf() * maxf(view.length(view.player.current_animation), 0.01))

## Plays a motion and keeps the feet on the ground: lying and crouching motions
## come with a lower box.
func _act(motion: String, looping := false, speed := 1.0) -> bool:
	if not view.has(motion):
		return false
	view.play(motion, looping, 0.15, speed)
	_drop = view.dims(motion).y * UNIT - half.y
	return true

func hear(at: Vector3, by: Node3D) -> void:
	if mood != Mood.IDLE or by == self or global_position.distance_to(at) > _hearing * 2.0:
		return
	if hates(by):
		_notice(by)
	elif arm == Arms.NONE and not machine and _stage.can_see(eye(), at):
		_panic(by)

func _notice(who: Node3D) -> void:
	if mood == Mood.IDLE or mood == Mood.ORDERS:
		_tell("Spot", who)
		if arm == Arms.NONE and not machine:
			_panic(who)
			return
		say("SETAGG", 5, 0.6)
		_wait = randf_range(0.25, 0.7) # time to react
	target = who
	mood = Mood.FIGHT
	_seen = who.global_position
	_seen_ago = 0.0 # or whoever gave up a hunt before would give up this fight at once

func _panic(from: Node3D) -> void:
	if mood != Mood.PANIC:
		say("SETPAN", 3)
	mood = Mood.PANIC
	target = from
	_think = 0.0

func hurt(amount: float, at: Vector3, by: Node3D) -> void:
	if mood == Mood.DEAD:
		return
	var soaked := minf(armour, amount * 0.5)
	armour -= soaked
	health -= amount - soaked
	# Not a prop, a trigger, its own shot or a friend's stray one.
	var somebody := by != self and (by is Player or by is Fighter) and not _at_peace(by)
	if somebody:
		_angry[by] = true
	_tell("Damage", by)
	if by is Player:
		_stage.events.send("Sanjuro", _o.get("DamagerMessage", ""))
	if health <= 0.0:
		_die(at)
		return
	say("PAIN", 3, 0.5)
	if _stagger <= (-RECOVERY if Repairs.on() else 0.0) and randf() < 0.45:
		if _act(REACTIONS.pick_random()):
			_stagger = minf(view.length(view.player.current_animation), 0.6)
	if by == null or mood == Mood.ORDERS and not orders.gives_way:
		return
	if arm == Arms.NONE and not machine:
		_panic(by)
	elif mood != Mood.FIGHT and somebody:
		_notice(by)

func _die(at: Vector3) -> void:
	mood = Mood.DEAD
	if is_instance_valid(_talking):
		_talking.queue_free()
	orders = null
	_tell("Death", target)
	collision_layer = 0
	collision_mask = Stage.WORLD
	remove_from_group("hurtable")
	say("DEATH", 3)
	var falls: Array = range(1, 6).filter(func(i: int) -> bool: return view.has("death%d" % i))
	if machine:
		_stage.effects.explosion(global_position, half.y * 1.6, Color(1.0, 0.6, 0.25))
		_stage.sounds.play_any("SOUNDS/SPECIALFX/GIBS/MCA/EXPLODE_", 2, global_position, 4.0)
	if falls.is_empty():
		queue_free()
	else:
		_act("death%d" % falls.pick_random())
		view.player.animation_finished.connect(func(_m: StringName) -> void: view.player.pause())
	if _gun:
		_gun.visible = false
		if Arms.of(arm).kind != "blade" and _size == 1.0:
			_stage.drop(arm, global_position + (global_position - at).normalized() * Vector3(0.5, 0.0, 0.5))

func _look_around() -> void:
	var nearest := INF
	for group in ["player", "people"]:
		for other: Node3D in get_tree().get_nodes_in_group(group):
			if other == self or not hates(other) or other.health <= 0.0:
				continue
			var gap := global_position.distance_to(other.global_position)
			if gap > minf(_sight, nearest):
				continue
			var ahead := (-global_basis.z).dot((other.global_position - global_position).normalized())
			if (ahead > 0.2 or gap < _hearing * 0.3) and _stage.can_see(eye(), other.global_position):
				nearest = gap
				_notice(other)

func _physics_process(delta: float) -> void:
	view.position.y = move_toward(view.position.y, _drop, delta * half.y * 3.0)
	if mood == Mood.DEAD:
		velocity.y -= 25.0 * delta
		if not is_on_floor():
			velocity.x *= 0.95
			velocity.z *= 0.95
			Steps.slide(self)
		return
	_think -= delta
	_stagger -= delta
	_wait -= delta
	_around -= delta
	var wish := Vector3.ZERO
	match mood:
		Mood.IDLE:
			if _think <= 0.0:
				_think = randf_range(0.2, 0.35)
				_look_around()
			if mood == Mood.IDLE and (_floats or is_on_floor()):
				return
		Mood.FIGHT:
			wish = _fight(delta)
		Mood.HUNT:
			wish = _hunt()
		Mood.PANIC:
			wish = _flee()
		Mood.ORDERS:
			wish = orders.step(delta)
			if is_queued_for_deletion():
				return
	global_rotation.y = lerp_angle(global_rotation.y, _yaw, 1.0 - exp(-9.0 * delta))
	if drives and wish != Vector3.ZERO:
		wish = _drive(wish)
	velocity = Vector3(wish.x, velocity.y - 40.0 * delta if not is_on_floor() else -0.5, wish.z)
	if wish == Vector3.ZERO or not is_on_floor() or Steps.climb(self, delta, Player.STEP * (0.5 if _size < 1.0 else 1.0)) <= 0.0:
		Steps.slide(self)
	if wish != Vector3.ZERO:
		_light_up(_stage.light_at(global_position))

func _face(at: Vector3) -> void:
	var way := at - global_position
	if Vector2(way.x, way.z).length() > 0.05:
		_yaw = atan2(-way.x, -way.z)

## Measured in films of the original: mechs and small tanks in the opening of the
## first level, people on foot in 13_NEW_MCA and the epilogue. A mech's walk is a guess.
func _speed(slow := false) -> float:
	if machine and _size < 1.0:
		return 130.0 * UNIT
	if machine:
		return (95.0 if slow else 288.0) * UNIT
	return (175.0 if slow else 187.0) * UNIT * (0.45 if _size < 1.0 else 1.0)

## Seconds from an order to the first step, measured in the same films. Only
## somebody's first order takes that long; the next ones are followed at once.
func set_off() -> float:
	if _under_way:
		return 0.0
	_under_way = true
	return 1.6 if machine else 0.85

## Turns a wish to go somewhere into driving: the hull swings round first and the
## vehicle only rolls the way it points, never sideways.
func _drive(wish: Vector3) -> Vector3:
	_yaw = atan2(-wish.x, -wish.z)
	var nose := -global_basis.z
	nose = Vector3(nose.x, 0.0, nose.z).normalized()
	var along := nose.dot(wish.normalized())
	return nose * wish.length() * along if along > 0.8 else Vector3.ZERO

func _fight(delta: float) -> Vector3:
	if not is_instance_valid(target) or target.health <= 0.0:
		_idle()
		return Vector3.ZERO
	var gap := global_position.distance_to(target.global_position)
	if _think <= 0.0:
		_think = randf_range(0.12, 0.2)
		if _stage.can_see(eye(), target.global_position):
			_seen = target.global_position
			_seen_ago = 0.0
		else:
			_seen_ago += 0.16
	if _seen_ago > 0.5:
		mood = Mood.HUNT
		_tell("LostTarget", target)
		return Vector3.ZERO
	_face(target.global_position)
	if _stagger > 0.0:
		return Vector3.ZERO
	var blade: bool = Arms.of(arm).get("kind", "") == "blade"
	var close: float = Arms.of(arm).get("reach", 1200.0) * UNIT * 0.7
	if blade: # a blade is swung from the edge of the body: a giant cannot bring its middle that near
		close = maxf(close, _touching(target) + 0.6)
	else:
		# Whoever is shot from further away than it would open fire shoots back from
		# where it stands. The original's bosses could be picked off from afar.
		close = INF if _angry.has(target) and Repairs.on() else _sight * 0.8
	if gap > close:
		_act("rr", true)
		return _way_to(target.global_position, target) * _speed()
	if not Arms.has(arm):
		return Vector3.ZERO
	# Rounds leave in the weapon's own rhythm, in bursts with a pause between.
	_beat += delta
	while _rounds.size() > 0 and _beat >= _rounds[0]:
		_rounds.remove_at(0)
		_shoot()
	var tempo := _stage.rhythm(arm)
	if _wait <= 0.0 and _beat >= tempo.length and Arms.has(arm):
		if _burst > 0:
			_burst -= 1
			_beat = 0.0
			_rounds = tempo.times.duplicate()
			_act("sr") if not machine or view.has("sr") else false
		else:
			_burst = maxi(1, roundi(randf_range(0.5, 1.0) / tempo.length))
			_wait = randf_range(0.6, 1.6)
			_dodge = 0 if drives else [-1, 0, 1].pick_random() # the original's tanks stand still and fire
	if _wait > 0.0 and _dodge != 0 and _rounds.is_empty():
		var aside := global_basis.x * _dodge
		if _open(aside):
			_act("rslr" if _dodge < 0 else "rsrr", true)
			return aside * _speed() * 0.7
		_dodge = 0
	if view.player.current_animation in ["rr", "rslr", "rsrr"]:
		_act("sr") if view.has("sr") else _act("ir1", true)
	return Vector3.ZERO

func _shoot() -> void:
	if not is_instance_valid(target):
		return
	var from := eye()
	if _gun:
		from = _gun.global_position
	elif not machine:
		from = global_position + Vector3.UP * half.y * 0.4
	var way := (target.global_position - from).normalized()
	# A muzzle poking through a wall must not shoot through it.
	var start := eye() - global_basis.z * half.z
	if Arms.of(arm).get("kind", "") == "blade": # swung at the height of whoever it is meant for
		start.y = clampf(target.global_position.y, global_position.y - half.y * 0.7, global_position.y + half.y * 0.7)
	shots += 1
	_stage.fire(arm, start, (target.global_position - start).normalized(), from + way * 0.4 * _size, self, 0.5, _aim)

## How far apart the middles of this body and another are when the two touch.
func _touching(other: Node3D) -> float:
	var wide := 0.0
	var tall := 0.0
	if other is Fighter:
		wide = maxf(other.half.x, other.half.z)
		tall = other.half.y
	elif other is Player:
		wide = other.body.radius * UNIT
		tall = other.half_height
	var up := minf(absf(other.global_position.y - global_position.y), half.y + tall)
	return Vector2(maxf(half.x, half.z) + wide, up).length()

## True when there is ground to stand on and no wall that way. Whoever is being
## walked up to is not in the way.
func _open(way: Vector3, goal: Node3D = null) -> bool:
	var step := way * maxf(half.x * 2.0, 0.6)
	var met := KinematicCollision3D.new()
	if test_move(global_transform.translated(Vector3.UP * 0.1), step, met) and (goal == null or met.get_collider() != goal):
		return false
	return not _stage.ray(global_position + step, global_position + step + Vector3.DOWN * (half.y + 1.5), self, Stage.WORLD).is_empty()

## Straight towards a place, sliding round what is in the way. Whoever starts on
## one side keeps to it for a while, or they would turn back and forth for ever.
func _way_to(place: Vector3, goal: Node3D = null) -> Vector3:
	var flat := Vector3(place.x - global_position.x, 0.0, place.z - global_position.z)
	if flat.length() < half.x * 1.2:
		return Vector3.ZERO
	var ahead := flat.normalized()
	var turns := [0.0, 0.6, -0.6, 1.2, -1.2, 1.9, -1.9, 2.5, -2.5]
	if _around > 0.0:
		turns = [0.0, 0.6, 1.2, 1.9, 2.5, -0.6, -1.2, -1.9, -2.5]
	for turn: float in turns:
		var way := ahead.rotated(Vector3.UP, turn * _side)
		if _open(way, goal):
			if turn != 0.0:
				_side *= signf(turn)
				_around = 1.5
			return way
	return Vector3.ZERO

func _hunt() -> Vector3:
	if not is_instance_valid(target) or target.health <= 0.0:
		_idle()
		return Vector3.ZERO
	_seen_ago += get_physics_process_delta_time()
	if _think <= 0.0:
		_think = 0.2
		if _stage.can_see(eye(), target.global_position):
			_seen_ago = 0.0
			mood = Mood.FIGHT
			return Vector3.ZERO
		if target is Player: # the newest footprint in view leads round corners
			for i in range(_stage.trail.size() - 1, -1, -1):
				if _stage.can_see(eye(), _stage.trail[i]):
					_seen = _stage.trail[i]
					break
	var way := _way_to(_seen)
	if way == Vector3.ZERO or _seen_ago > 15.0:
		if _seen_ago > 6.0:
			_idle()
		else:
			_act("ir1", true)
		return Vector3.ZERO
	_face(global_position + way)
	_act("rr", true)
	return way * _speed()

func _flee() -> Vector3:
	_seen_ago += get_physics_process_delta_time()
	if _think <= 0.0:
		_think = randf_range(0.5, 1.1)
		var from := target.global_position if is_instance_valid(target) else global_position + global_basis.z
		var best := Vector3.ZERO
		var score := -INF
		for i in 8:
			var way := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 8.0 + randf() * 0.5)
			var worth := way.dot((global_position - from).normalized()) + randf() * 0.7
			if worth > score and _open(way):
				score = worth
				best = way
		_seen = best
		if _seen_ago > 12.0:
			_seen_ago = 0.0
			_idle()
			return Vector3.ZERO
	if _seen == Vector3.ZERO or _seen == Vector3.INF or not _open(_seen):
		_act("cr") if view.has("cr") else _act("ir1", true)
		return Vector3.ZERO
	_face(global_position + _seen)
	_act("rr", true)
	return _seen * _speed()

# Messages

## Sends one of this person's own messages: when hurt, killed, or on seeing or
## losing an enemy. Each is sent only as often as the level file allows.
func _tell(what: String, who: Node3D) -> void:
	var times: int = _told.get(what, 0)
	if times < int(maxf(_o.get(what + "TriggerNumSends", 1.0), 1.0)):
		_told[what] = times + 1
		_stage.events.send(_o.get(what + "TriggerTarget", ""), _o.get(what + "TriggerMessage", ""), who if is_instance_valid(who) else null)

func receive(message: String, from: Node3D) -> void:
	if mood == Mood.DEAD:
		return
	var list := Events.orders(message)
	if not list.is_empty() and list[0][0] == "script":
		orders = Orders.new(self, _stage, message)
		mood = Mood.ORDERS
		_floats = false
		_rounds.clear()
		return
	for order in list:
		obey(order, from)

## The original marks who is talking: an exclamation mark over people and a bolt
## over mechs, for as long as the line lasts. Size and height were measured there.
func _show_talking(line: String) -> void:
	if is_instance_valid(_talking):
		_talking.free()
	var sound := _stage.sounds.stream(line)
	var picture := _stage.picture("SPRITETEXTURES/EXCLMCH.DTX" if machine else "SPRITETEXTURES/EXCLHMN.DTX")
	if sound == null or picture == null:
		return
	_talking = Sprite3D.new()
	_talking.texture = picture
	_talking.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_talking.pixel_size = (0.24 if machine else 0.36) * UNIT * _size
	_talking.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_talking)
	_talking.position.y = half.y + (12.0 if machine else 18.0) * UNIT * _size
	_talking.create_tween().tween_callback(_talking.queue_free).set_delay(sound.get_length())

func obey(order: PackedStringArray, from: Node3D) -> void:
	match order[0]:
		"playsound", "playsounds":
			_stage.sounds.play(order[1], global_position, 3.0, 80.0)
			_show_talking(order[1])
		"faceobject":
			var thing := _stage.events.find(order[1])
			if thing:
				face(thing.global_position)
		"destroy": hurt(health + armour * 2.0 + 1.0, global_position, from)
		"damage": hurt(order[1].to_float(), global_position, from)
		"remove": queue_free()
		"changeweapon", "weaponid":
			if _gun:
				_gun.queue_free()
				_gun = null
			arm = int(order[1]) if order[1].is_valid_float() else -1
			if arm != Arms.NONE and not Arms.has(arm): # as in setup: the usual weapon for an unknown number
				arm = USUAL_ARMS.get(kind, Arms.NONE)
			_stage.ready_arm(arm)
			_hold_gun()
		"setstate", "setsate", "state": released(null, order[1].to_lower())
		"target":
			var aim := _stage.events.find(order[1])
			if (aim is Player or aim is Fighter) and hates(aim): # anything else would be shot at for ever
				_notice(aim)
		"playanimation": perform(order[1].to_lower(), false)
		"hitpoints": health = order[1].to_float()

## The end of a script: hostile people go for their target.
func released(aim: Node3D, state: String) -> void:
	orders = null
	if mood == Mood.DEAD:
		return
	if state in ["idle", "aggressive", "defensive"]:
		calm = state == "idle"
	var foe: Node3D = aim if aim else _stage.player()
	if state == "panicked":
		_panic(foe)
		return
	if aim and state == "aggressive" and arm != Arms.NONE:
		_angry[aim] = true
	mood = Mood.IDLE
	if aim and hates(aim) and aim.health > 0.0:
		_notice(aim)
		return
	if aim:
		face(aim.global_position)
	if not view.player.is_playing() or view.player.current_animation in ["rr", "wr", "rk", "wk", ""]:
		_idle()

func face(place: Vector3) -> void:
	_face(place)

func pace(fast: bool) -> float:
	return _speed(not fast)

## The walking or running motion that suits what is in the hands.
func stride(fast: bool) -> void:
	var choices := ["rr", "rk", "wr"] if fast else ["wr", "wk", "rr"]
	if arm == Arms.NONE:
		choices = ["rk", "rr", "wk"] if fast else ["wk", "wr", "rk"]
	for motion: String in choices:
		if _act(motion, true):
			return

func stand() -> void:
	if not view.player.is_playing() or view.player.current_animation in ["rr", "wr", "rk", "wk"]:
		for motion in ["ir1", "ik1", "static_model"]:
			if _act(motion, true):
				return

## Plays a motion once, or for good. Returns how long that takes.
func perform(motion: String, looping: bool) -> float:
	if not _act(motion, looping):
		return 0.0
	return 0.0 if looping else view.length(motion)

## Lets somebody who is stuck in a crowd walk through it.
func pass_through(on: bool) -> void:
	collision_mask = Stage.WORLD if on else Stage.WORLD | Stage.PEOPLE | Stage.PLAYERS

## A lift takes along whoever stands on it.
func lift_by(rise: float) -> void:
	global_position.y += rise

func carry_to(place: Transform3D) -> void:
	_floats = true
	global_position = place.origin
	_yaw = place.basis.get_euler().y
	global_rotation.y = _yaw

func _on_cue(text: String) -> void:
	if text.to_upper().begins_with("FOO"): # some files say FOOSTEP
		_stage.footstep(global_position, half.y, "M" if machine and _size >= 1.0 else "F", self, -8.0)
