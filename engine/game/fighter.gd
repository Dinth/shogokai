class_name Fighter
extends CharacterBody3D
## A character: soldier, mech, vehicle, civilian or friend. Idles until it sees
## or hears an enemy, then shoots, sidesteps, hunts, and finally falls.

const UNIT := LevelBuilder.UNIT
## Shogo's own soldiers and mechs are the player's enemies wherever a level has them: the game's own texts say
## "Shogo troopers are storming the place" and set the task "Defeat Shogo".
const BAD := ["CMC", "CRONIAN", "FALLEN", "UCA_BAD", "STRAGGLER", "ROGUE", "SHOGO", "Gabriel", "Baku", "Samantha"]
const GOOD := ["UCA"]
## Strength when the level file leaves it to the game. A trooper falls to the
## fourth or fifth pistol hit on Normal, as in the original; the rest is scaled
## from that. What the other difficulties make of it is Settings.TOUGH.
const STRENGTH := {"Trooper": 80.0, "Officer": 90.0, "ShockTrooper": 130.0, "EliteTrooper": 110.0, "EliteShockTrooper": 170.0,
	"Civilian1": 40.0, "Civilian2": 40.0, "LittleKid": 30.0, "Andra5": 450.0, "Andra10": 600.0, "Tenma": 700.0, "Akuma": 700.0,
	"Ordog": 800.0, "Enforcer": 800.0, "Predator": 900.0, "Raksha": 900.0, "Assassin": 700.0, "AVC": 700.0, "UhlanA3": 900.0,
	"Ruin150": 500.0, "Rascal": 250.0, "HammerHead": 400.0, "Vigilance": 350.0, "Sparrowhawk": 350.0, "DropShip": 2500.0,
	# No level gives hers. She meets the player three times, twice in a mech and once, in 05_LZ_MINOTAUR, as herself
	# among mechs: there she had a bystander's hundred and fell to the first shot.
	"Samantha": 700.0}
const REACTIONS := ["general_body", "l_shoulder", "r_shoulder", "head_back", "head_side"]
## Seconds after a flinch before the next one. Without it steady fire holds
## somebody still for good, as it did in the original. One of the Repairs.
const RECOVERY := 1.0
## How much more or less a shot hurts by where it lands, for people and for
## machines on legs, when the player wants that. Vehicles are the same all over.
const HARM := {"head": [2.0, 1.5], "arm": [0.85, 1.0], "leg": [0.7, 0.8]}
const MARKS := 3 ## hits that show on a body at one time
const MARK_LASTS := 4.0 ## seconds, on the living
const COOLED := 1.2 ## seconds after which a hit glows no more; on the dead a mark grows no older than this
## Who is given this sight or more, in level units, ten times the usual, is meant to watch the whole place and
## sees all round. Gabriel stands with his back to where the player comes in; everybody else sees what is before them.
const WATCHFUL := 10000.0
## What a mech's weapon does to the player on foot, against what it does to another mech. Samantha in
## 27_NEW_MCA and the Ordog in 35_COMMAND fire at somebody a tenth as strong as what their weapons are made for:
## at full strength her second hit killed. So does the tank in the yard of 12_COMM3, whose shell killed outright
## through full health and armour. ShogoKai's own number, like the weapons' harm.
const GIANT_HARM := 0.35
## What a body a fifth the size counts for in a fight among mechs. A small tank's shell did to a mech what a mech's
## own did, and the tank took as many hits as a mech: the three in 01_AMBUSH were worth more than the level's two
## enemy mechs. Its shots do this much to whoever is full size, and a full-size shot does as much more to it.
## ShogoKai's own number.
const SMALL_COUNTS := 0.5
## With "Better weapon feel". A hit rocks the body the way the shot flew: LEAN radians and STEP of half its height
## at the most, gone again in a third of a second. The shot that kills sends it SHOVE metres a second that way.
const LEAN := 0.16
const STEP := 0.12
const LEAN_BACK := 7.0
const SHOVE := 4.5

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
var _rested := 0 ## the shots fired when it last thought about cover
var _rounds := PackedFloat32Array()
var _cried := 0.0 ## seconds until the next cry of pain
var _passing := false ## walks through people and the player, see pass_through
var _held := false ## it broke off its script to fight who shot it, and takes the script up again after
var _opened := 0 ## the shots it had fired when it last turned on somebody: who has not fired since does not come nearer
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
var full := 80.0 ## health at the start
var low := false ## crouched in a fight
var _tactics: Tactics
var _hull: CollisionShape3D
var _hulls: Array = [] ## the body that can be hit, standing and crouched
var _part := "" ## where the shot now being dealt with landed
var _thrown := Vector3.ZERO ## speed a blast gave, on top of its own
var _tint := Color.WHITE ## the room's light on it now, and what it is on the way to
var _tint_goal := Color.WHITE
var _key := Vector3.ZERO ## the light that shapes the body, see Stage.key_at: the way towards it, as long as it is strong
var _key_goal := Vector3.ZERO
var _key_tint := Color.WHITE
var _key_tint_goal := Color.WHITE
var _key_look := 0.0 ## time to the next look for it
var _marks: Array = [] ## hits that still show: [place, way, width, age], in its own space
var _shadow: GroundShadow
var _smokes := 0.0 ## seconds to the next puff of smoke from a machine that is badly hit
var _all_round := false ## notices who is behind as well
var _reel := Vector3.ZERO ## how far hits have rocked the body, in its own space, 1 long at most
var _slides := false ## dead, and still carried along the ground by the shot that killed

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
	full = health
	armour = maxf(o.get("ArmorPoints", 0.0), 0.0)
	_sight = o.get("VisibleRange", 1000.0) * UNIT
	_all_round = o.get("VisibleRange", 1000.0) >= WATCHFUL
	_hearing = o.get("HearingRange", 500.0) * UNIT
	drives = machine and not view.has("rr")
	_floats = not o.get("MoveToFloor", true)
	_aim = lerpf(0.09, 0.02, clampf(o.get("Marksmanship", 3.0) / 5.0, 0.0, 1.0))
	collision_layer = Stage.PEOPLE
	collision_mask = Stage.WORLD | Stage.PEOPLE | Stage.PLAYERS
	_hull = CollisionShape3D.new()
	_hull.shape = _body_shape()
	add_child(_hull)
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
	if side in GOOD and file in ["SANJURO", "KID"]: # mechs wear the colours of their side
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
## on low beams over a ramp, as in the tunnel of 14_MARITROPA1. "tall" is its
## share of the full height, for a body that crouches; the feet stay where they are.
func _body_shape(tall := 1.0) -> ConvexPolygonShape3D:
	var wide := maxf(half.x, half.z)
	var points := PackedVector3Array()
	for ring: Vector2 in [Vector2(1.0, -1.0), Vector2(1.0, 0.7), Vector2(0.5, 1.0)]:
		for i in 16:
			var way := Vector2.from_angle(i * TAU / 16.0) * wide * ring.x
			points.append(Vector3(way.x, half.y * ((ring.y + 1.0) * tall - 1.0), way.y))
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
	_tint = stage.light_at(global_position)
	_tint_goal = _tint
	_light_up(_tint)
	if Settings.values.get("formed", true):
		_find_key(stage)
		_key = _key_goal
		_key_tint = _key_tint_goal
		_shape()
	var wound := Color(0.025, 0.022, 0.02, 1.0) if machine else Color(0.5, 0.02, 0.02, 0.0) # scorched and glowing, or bloody
	for v: ModelView in _views():
		v.body.set_instance_shader_parameter("wound", wound)
	if Settings.values.get("grounded", true) and _shadow == null:
		_shadow = GroundShadow.new()
		add_child(_shadow)
		_shadow.setup(stage, Vector2.ONE * maxf(half.x, half.z) * 3.0, true, 0.72)
		_ground()

func _light_up(color: Color) -> void:
	view.set_light(color)

## Looks where the light is that shapes the body, from the chest.
func _find_key(stage: Stage) -> void:
	var key := stage.key_at(global_position + Vector3.UP * half.y * 0.3)
	_key_goal = key[0]
	_key_tint_goal = key[1]

func _shape() -> void:
	view.set_key(_key, _key_tint)

## The body and what is fixed to it: a turret, a gun.
func _views() -> Array:
	var all: Array = [view]
	for v: Node in view.find_children("*", "Node3D", true, false):
		if v is ModelView:
			all.append(v)
	return all

## Keeps the soft shadow under the feet.
func _ground(delta := 0.0) -> void:
	if _shadow:
		_shadow.follow(global_position + Vector3.DOWN * half.y, global_rotation.y, half.y * 3.0, self, delta, half.y * 2.0)

func eye() -> Vector3:
	return eye_at(global_position, low)

## Where the eyes are when the body stands, or crouches, at a place.
func eye_at(place: Vector3, crouched: bool) -> Vector3:
	return place + Vector3.UP * (half.y * 0.7 + (1.7 * (view.dims("cr").y * UNIT - half.y) if crouched else 0.0))

## True for whoever has a pose to crouch in that is lower than standing.
func can_crouch() -> bool:
	return view.has("cr") and view.dims("cr").y < view.dims().y * 0.93

## Down to make a smaller target, or up again. The body that can be hit follows.
func crouch(on: bool, pose := true) -> void:
	if on == low or on and not can_crouch():
		return
	low = on
	if _hulls.is_empty():
		_hulls = [_hull.shape, _body_shape(view.dims("cr").y / view.dims().y)]
	_hull.shape = _hulls[int(on)]
	if pose:
		stand_ready()

## The pose between shots: crouched, aiming, or simply standing.
func stand_ready() -> void:
	if low:
		_act("cr", true)
	elif not _act("sr"):
		_act("ir1", true)

func say(line: String, count: int, chance := 1.0) -> void:
	if _voice != "" and randf() <= chance:
		var path := "%s%s%d.WAV" % [_voice, line, randi_range(1, count)]
		if _stage.sounds.has(path):
			_stage.sounds.play(path, global_position)

func hates(other: Node3D) -> bool:
	return _angry.has(other) or _opposed(other)

## True for whoever is this one's enemy by the side it is on, whatever has passed between them.
func _opposed(other: Node3D) -> bool:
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
	target = null
	_rounds.clear() # what was left of a burst is not fired all at once at whoever comes next
	if _held and orders != null and not orders.over:
		# The fight that broke into a script is over. Whoever else of the enemy
		# stands in sight is dealt with first, then it is on with the script.
		mood = Mood.ORDERS
		_look_around()
		_held = mood == Mood.FIGHT
		return
	_held = false
	mood = Mood.IDLE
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
	var unarmed := arm == Arms.NONE and not machine
	if mood == Mood.IDLE or mood == Mood.ORDERS:
		_tell("Spot", who)
		if unarmed:
			_panic(who)
			return
		say("SETAGG", 5, 0.6)
		_wait = randf_range(0.25, 0.7) # time to react
	elif unarmed: # running already, and still with nothing to fight with
		_panic(who)
		return
	if target != who or mood != Mood.FIGHT:
		_opened = shots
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

## A shot that lands on the body itself, flying along "way". If the player
## wants it, where it lands decides how much it hurts and how the body gives,
## and it leaves a mark for a while.
func struck(amount: float, at: Vector3, by: Node3D, way := Vector3.ZERO) -> void:
	if mood == Mood.DEAD:
		return
	if Settings.values.get("hit_places", true) and not drives:
		_part = part_at(at)
		amount *= HARM.get(_part if _part == "head" else _part.get_slice("_", 1), [1.0, 1.0])[int(machine)]
	if Settings.values.get("impacts", true):
		_mark(at, way if way != Vector3.ZERO else global_position - at)
		if not machine and randf() < 0.6:
			_stage.effects.spatter(at, way)
	var feel: bool = way != Vector3.ZERO and Settings.values.get("weapon_feel", true)
	if feel:
		_rock(way, amount)
	hurt(amount, at, by)
	_part = ""

## A hit rocks the body the way the shot flew, harder the more of its strength
## the shot takes. Only its look moves: where it stands and aims stays the same.
func _rock(way: Vector3, amount: float) -> void:
	var flat := Vector3(way.x, 0.0, way.z)
	if flat.length() < 0.01 or _stage.story.watching():
		return
	var hard := clampf(sqrt(amount / maxf(full, 1.0)), 0.2, 1.0)
	_reel = (_reel + global_basis.inverse() * flat.normalized() * hard).limit_length(1.0)

## Shows how far the body is rocked, and lets it come back.
func _sway(delta: float) -> void:
	if _reel == Vector3.ZERO:
		return
	_reel = _reel.lerp(Vector3.ZERO, 1.0 - exp(-LEAN_BACK * delta))
	if _reel.length() < 0.004:
		_reel = Vector3.ZERO
	var share := 0.5 if machine else 1.0 # a machine is stiff
	view.position.x = _reel.x * STEP * half.y * share
	view.position.z = _reel.z * STEP * half.y * share
	view.rotation.x = _reel.z * LEAN * share
	view.rotation.z = -_reel.x * LEAN * share

## The shot that kills sends the body along the ground the way it flew, harder
## the more of its strength the whole pull of the weapon is worth: a load of
## shot counts as one. The heavy and the huge hardly move.
func shove(way: Vector3, amount: float) -> void:
	var flat := Vector3(way.x, 0.0, way.z)
	if mood != Mood.DEAD or not Settings.values.get("weapon_feel", true):
		return
	if _floats or is_queued_for_deletion() or flat.length() < 0.01 or _stage.story.watching():
		return
	var hard := clampf(sqrt(amount / maxf(full, 1.0)), 0.3, 1.0) * (0.15 if _size > 1.0 else 0.25 if drives else 0.5 if machine else 1.0)
	velocity = (flat.normalized() + Vector3.UP * 0.25) * SHOVE * hard
	_slides = true

## The part of the body at a place: head, l_arm, r_arm, l_leg, r_leg, or body
## with the side it was hit from: body_front, body_back.
func part_at(at: Vector3) -> String:
	var up := (at.y - global_position.y + half.y) / maxf(2.0 * (half.y + _drop), 0.01)
	var own := global_transform.affine_inverse() * at
	var side := "l" if own.x < 0.0 else "r"
	if up > 0.82:
		return "head"
	if up < 0.42:
		return side + "_leg"
	if up > 0.6 and absf(own.x) > maxf(half.x, half.z) * 0.45:
		return side + "_arm"
	return "body_front" if own.z < 0.0 else "body_back"

## The motion with which the body gives way where it was hit, if it has one.
func _flinch(at: Vector3) -> String:
	var own := global_transform.affine_inverse() * at
	var up := (at.y - global_position.y + half.y) / maxf(2.0 * (half.y + _drop), 0.01)
	var wanted := "general_body"
	match _part:
		"head": wanted = "head_side" if absf(own.x) > absf(own.z) else "head_back" if own.z < 0.0 else "head_forward"
		"l_arm": wanted = "l_shoulder"
		"r_arm": wanted = "r_shoulder"
		"l_leg": wanted = "l_foot"
		"r_leg": wanted = "r_foot"
		"body_front": wanted = "groin" if up < 0.5 else "general_body"
		"body_back": wanted = "ass" if up < 0.55 else "general_body"
	return wanted if view.has(wanted) else "general_body"

## Remembers a hit so that it shows on the body: see model.gdshader.
func _mark(at: Vector3, way: Vector3) -> void:
	var to_own := global_transform.affine_inverse()
	_marks.append([to_own * at, (to_own.basis * way).normalized(), (0.11 if machine else 0.065) * half.y, 0.0]) # as big as suits the body
	if _marks.size() > MARKS:
		_marks.pop_front()
	_show_marks(0.0)

## Lets the marks of hits fade, and tells every part of the body where they are.
## On the dead they stay.
func _show_marks(delta: float) -> void:
	if _marks.is_empty():
		return
	for one: Array in _marks:
		# On the dead only the glow goes: a mark there never comes to the age at which it fades.
		one[3] = minf(one[3] + delta, maxf(one[3], COOLED)) if mood == Mood.DEAD else one[3] + delta
	if _marks[0][3] > MARK_LASTS:
		_marks.pop_front()
	for v: ModelView in _views():
		var to_own: Transform3D = v.body.global_transform.affine_inverse() * global_transform
		var heat := Vector3.ZERO
		for i in MARKS:
			var place := Vector4.ZERO
			var way := Vector4.ZERO
			if i < _marks.size():
				var at: Vector3 = to_own * _marks[i][0]
				var along: Vector3 = (to_own.basis * _marks[i][1]).normalized()
				place = Vector4(at.x, at.y, at.z, _marks[i][2] * to_own.basis.get_scale().x)
				way = Vector4(along.x, along.y, along.z, 1.0 - smoothstep(MARK_LASTS * 0.6, MARK_LASTS, _marks[i][3]))
				heat[i] = exp(-_marks[i][3] * 6.0)
			v.body.set_instance_shader_parameter("hit_" + "abc"[i], place)
			v.body.set_instance_shader_parameter("way_" + "abc"[i], way)
		v.body.set_instance_shader_parameter("heat", heat)

## A flash of light over the whole body, gone in a moment.
func _flash(amount: float) -> void:
	for v: ModelView in _views():
		v.set_flash(amount)

## A blast throws the body: "way" with a speed in metres a second. Heavy things
## are moved less, and what hangs in its place not at all.
func push(way: Vector3, speed: float) -> void:
	if _floats or speed <= 0.0:
		return
	# Whoever plays a part in a scene, or follows orders nothing may disturb, stays on the way the level gave.
	if _stage.story.watching() or mood == Mood.ORDERS and orders != null and not orders.gives_way:
		return
	speed *= 0.2 if _size > 1.0 else 0.35 if drives else 0.7 if machine else 1.0
	var gain := way * speed
	gain.y = maxf(gain.y, speed * 0.4) # off the ground, or the floor holds it
	if mood == Mood.DEAD:
		velocity = gain * 0.8
		return
	_thrown = (_thrown + gain).limit_length(16.0) # two blasts at once throw further than one
	if speed > 2.5 and _stagger <= (-RECOVERY if Repairs.on() else 0.0): # no shooting while flying
		_stagger = 0.4
		_act("general_body")

## True when this is a small body and "who" a full-size one beside it: a mech, the player's or another.
func _towers(who: Node3D) -> bool:
	return _size < 1.0 and (who is Player and _stage.mechs or who is Fighter and who._size >= 1.0)

## True for somebody a mech treads down: a person on foot beside it, still alive.
func underfoot() -> bool:
	return _size < 1.0 and not machine and mood != Mood.DEAD

## Trodden down by a mech. Nobody a fifth its size lives through that.
func crushed(by: Node3D) -> void:
	if mood == Mood.DEAD:
		return
	_stage.sounds.play_any("SOUNDS/SPECIALFX/GIBS/HUMAN/GIB_", 5, global_position, 2.0)
	if Settings.values.get("impacts", true):
		for way: Vector3 in [Vector3.DOWN, global_basis.x + Vector3.DOWN, -global_basis.x + Vector3.DOWN]:
			_stage.effects.spatter(global_position + Vector3.UP * 0.3, way)
	hurt(((health + armour) * 2.0 + 1.0) * _tough(by), global_position, by)

## How many times its strength this one has against whoever hits it, by how hard the game was chosen to be: the
## player's enemies take that much more of anybody's fire, or less on Easy. Health and armour stay the numbers
## the level gives, so the choice counts at once, and what a script or a hazard does stays what the level says.
func _tough(by: Node3D) -> float:
	return Settings.tough() if side in BAD and (by is Player or by is Fighter) else 1.0

func hurt(amount: float, at: Vector3, by: Node3D) -> void:
	if mood == Mood.DEAD:
		return
	if _towers(by):
		amount /= SMALL_COUNTS
	amount /= _tough(by)
	if Settings.values.get("impacts", true):
		create_tween().tween_method(_flash, 0.35, 0.0, 0.14)
	var soaked := minf(armour, amount * 0.5)
	armour -= soaked
	health -= amount - soaked
	# Not a prop, a trigger, its own shot or a friend's stray one.
	var somebody := by != self and (by is Player or by is Fighter) and not _at_peace(by)
	var foe := somebody and _opposed(by) # an enemy by its side: a friend's stray shot breaks into no script
	if somebody:
		_angry[by] = true
	_tell("Damage", by)
	if by is Player:
		_stage.events.send("Sanjuro", _o.get("DamagerMessage", ""))
		if by.hud and Settings.values.get("weapon_feel", true):
			by.hud.struck(health <= 0.0)
	if health <= 0.0:
		_die(at)
		return
	if _cried <= 0.0: # one cry for a load of shot, not one for each pellet
		_cried = 0.4
		say("PAIN", 3, 0.5)
	if _stagger <= (-RECOVERY if Repairs.on() else 0.0) and randf() < (0.8 if _part == "head" else 0.45):
		if _act(_flinch(at) if _part != "" else REACTIONS.pick_random()):
			_stagger = minf(view.length(view.player.current_animation), 0.6)
	if by == null:
		return
	if mood == Mood.ORDERS and not orders.gives_way:
		# A script is followed whatever goes on beside the way. But nobody with a
		# weapon lets an enemy shoot it down on that way: it turns on the enemy,
		# and takes the script up again where it left it once that is settled.
		# Not in a scene that is being watched, where everybody plays a part.
		if not foe or arm == Arms.NONE or _stage.story.watching():
			return
		_held = true
		_rally(by)
	elif _held and foe and not _stage.story.watching(): # still under fire: a friend that has gone on with its script comes back
		_rally(by)
	if arm == Arms.NONE and not machine:
		_panic(by)
	elif mood != Mood.FIGHT and somebody:
		_notice(by)

## Those who follow a script close by, with a weapon and the same enemy, break
## off with the one that was shot: a squad on its way is not shot down one by
## one while the others run on. They hear it as far as they hear a shot.
func _rally(against: Node3D) -> void:
	for other: Node3D in get_tree().get_nodes_in_group("people"):
		var friend := other as Fighter
		if friend == null or friend == self or friend.mood != Mood.ORDERS or friend.orders == null or friend.orders.gives_way:
			continue
		if friend.arm == Arms.NONE or _opposed(friend) or not friend._opposed(against):
			continue
		if global_position.distance_to(friend.global_position) > friend._hearing * 2.0:
			continue
		friend._held = true
		friend._notice(against)

## A machine that is badly hit smokes and throws a spark now and then.
func _smoulder(delta: float) -> void:
	_smokes -= delta
	if _smokes > 0.0 or not Settings.values.get("dust", true):
		return
	_smokes = randf_range(0.35, 0.7)
	var eye := get_viewport().get_camera_3d()
	if eye and eye.global_position.distance_to(global_position) > 60.0:
		return
	var at := global_position + Vector3(randf_range(-0.4, 0.4) * half.x, randf_range(0.1, 0.7) * half.y, randf_range(-0.4, 0.4) * half.z)
	_stage.effects.smoke(at + Vector3.UP * half.y * 0.5, clampf(half.y * 0.9, 0.5, 2.0), 1.8, false, 0.36)
	if randf() < 0.5: # and now and then a lick of flame, which shows in the dark
		_stage.effects.sparks(at, Vector3.UP, Color(1.0, 0.7, 0.3), 1.5)
		_stage.effects.show_picture("SPRITES/BULLETHOLES/IMPACTFLAME%d.SPR" % randi_range(1, 5), at + Vector3.UP * half.y * 0.3, clampf(half.y * 0.7, 0.35, 1.4), 0.3, 0.6, Color.WHITE, true)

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
		_stage.effects.fire(null if falls.is_empty() else self, global_position + Vector3.DOWN * half.y * 0.5, half.y * 0.5)
	if falls.is_empty():
		queue_free()
	else:
		_act("death%d" % falls.pick_random())
		view.player.animation_finished.connect(func(_m: StringName) -> void: view.player.pause())
	if _gun:
		_gun.visible = false
		if Arms.of(arm).kind != "blade" and _size == 1.0:
			_stage.drop(arm, global_position + (global_position - at).normalized() * Vector3(0.5, 0.0, 0.5))
	# What the level says it leaves: first aid, armour, and twice the man who sat in the mech, on whose death the
	# last level's end hangs.
	if str(_o.get("SpawnItem", "")).strip_edges() != "":
		_stage.make_thing(_o["SpawnItem"], global_position, Basis(Vector3.UP, global_rotation.y))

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
			if (_all_round or ahead > 0.2 or gap < _hearing * 0.3) and _stage.can_see(eye(), other.global_position):
				nearest = gap
				_notice(other)

func _physics_process(delta: float) -> void:
	view.position.y = move_toward(view.position.y, _drop, delta * half.y * 3.0)
	if mood != Mood.FIGHT and (low or _tactics != null and _tactics.busy()): # the fight is over: up, and out of hiding
		if _tactics:
			_tactics.forget()
		crouch(false, false)
	_sway(delta)
	if mood == Mood.DEAD:
		velocity.y -= 25.0 * delta
		var down := is_on_floor() and velocity.y <= 0.0
		if _slides and down and Vector2(velocity.x, velocity.z).length() < 0.4: # the shove of the last shot is spent
			_slides = false
		if not down or _slides: # falling, thrown by a blast, or still sliding
			var rubs := 0.88 if down else 0.95
			velocity.x *= rubs
			velocity.z *= rubs
			Steps.slide(self)
			_ground(delta)
		if not _marks.is_empty() and _marks[-1][3] < COOLED:
			_show_marks(delta)
		return
	if _passing and mood != Mood.ORDERS: # the script that let it through a crowd was broken off
		pass_through(false)
	_show_marks(delta)
	if machine and health < full * 0.35:
		_smoulder(delta)
	_think -= delta
	_stagger -= delta
	_cried -= delta
	_wait -= delta
	_around -= delta
	var wish := Vector3.ZERO
	match mood:
		Mood.IDLE:
			if _think <= 0.0:
				_think = randf_range(0.2, 0.35)
				_look_around()
			if mood == Mood.IDLE and (_floats or is_on_floor()) and _thrown == Vector3.ZERO and _tint == _tint_goal and _key == _key_goal and _key_tint == _key_tint_goal:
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
	var flying := _thrown != Vector3.ZERO
	if flying: # a blast's push comes on top and wears off, fast on the ground
		velocity += Vector3(_thrown.x, 0.0, _thrown.z)
		var rubs := 3.0 if _thrown.y > 0.0 or not is_on_floor() else 14.0
		if _thrown.y > 0.0:
			velocity.y = _thrown.y
		_thrown = Vector3(_thrown.x, 0.0, _thrown.z).move_toward(Vector3.ZERO, rubs * delta)
	var falling := 0.0 if is_on_floor() else velocity.y
	if wish == Vector3.ZERO or not is_on_floor() or Steps.climb(self, delta, Player.STEP * (0.5 if _size < 1.0 else 1.0)) <= 0.0:
		Steps.slide(self)
	if falling < -5.0 and is_on_floor() and not _floats: # down hard: dust
		_stage.effects.dust(global_position + Vector3.DOWN * half.y, clampf(half.y, 0.5, 2.5))
	if wish != Vector3.ZERO or flying:
		_tint_goal = _stage.light_at(global_position)
		if not Settings.values.get("grounded", true): # at once, in steps, as the room's light is stored
			_tint = _tint_goal
			_light_up(_tint)
	if _tint != _tint_goal:
		var next := _tint.lerp(_tint_goal, 1.0 - exp(-7.0 * delta))
		_tint = next if absf(next.r - _tint_goal.r) + absf(next.g - _tint_goal.g) + absf(next.b - _tint_goal.b) > 0.004 else _tint_goal
		_light_up(_tint)
	if (wish != Vector3.ZERO or flying) and Settings.values.get("formed", true):
		_key_look -= delta
		if _key_look <= 0.0: # a few times a second, and not all at once: it asks what stands between it and the lamps
			_key_look = 0.2 + 0.01 * (get_instance_id() % 10)
			_find_key(_stage)
	if _key != _key_goal or _key_tint != _key_tint_goal: # it swings round slowly, as one walks past a lamp
		var part := 1.0 - exp(-4.0 * delta)
		_key = _key.lerp(_key_goal, part) if _key.distance_to(_key_goal) > 0.01 else _key_goal
		_key_tint = _key_tint.lerp(_key_tint_goal, part) if absf(_key_tint.r - _key_tint_goal.r) + absf(_key_tint.g - _key_tint_goal.g) + absf(_key_tint.b - _key_tint_goal.b) > 0.01 else _key_tint_goal
		_shape()
	_ground(delta)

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
		elif _tactics and _tactics.hiding: # out of sight on purpose: the enemy is not lost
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
	var wise := _wise()
	if wise:
		var going := wise.step(delta)
		if going != Vector3.INF:
			return going
	var blade: bool = Arms.of(arm).get("kind", "") == "blade"
	var close: float = Arms.of(arm).get("reach", 1200.0) * UNIT * 0.7
	if blade: # a blade is swung from the edge of the body: a giant cannot bring its middle that near
		close = maxf(close, _touching(target) + 0.6)
	else:
		close = _sight * 0.8
	# Whoever is shot from further away than it would open fire shoots back from
	# where it stands: the original's bosses could be picked off from afar. It
	# does not stay there, though. Once it has fired, it comes nearer between its
	# bursts, until it is as near as it likes to fight.
	var far_shot: bool = not blade and gap > close and _angry.has(target) and Repairs.on()
	if gap > close and not far_shot:
		var nearer := _way_to(target.global_position, target)
		if blade or nearer != Vector3.ZERO:
			_act("rr", true)
			return nearer * _speed()
		# No way to come closer, by a ledge or behind a rail: with a gun, that is
		# near enough. It would run on the spot for ever and never fire.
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
			if low:
				_act("cr", true)
			else:
				_act("sr") if not machine or view.has("sr") else false
		else:
			_burst = maxi(1, roundi(randf_range(0.5, 1.0) / tempo.length))
			_wait = randf_range(0.6, 1.6)
			_dodge = 0 if drives else [-1, 0, 1].pick_random() # the original's tanks stand still and fire
			if wise and shots > _rested: # only who has fired takes cover: nobody opens a fight by hiding
				_rested = shots
				wise.rest()
	if far_shot and shots > _opened and _wait > 0.0 and _rounds.is_empty():
		var nearer := _way_to(target.global_position, target)
		if nearer != Vector3.ZERO:
			_act("rr", true)
			return nearer * _speed()
	if _wait > 0.0 and _rounds.is_empty() and wise and wise.stuck(): # no room to step clear of a friend: past them
		_act("rr", true)
		return _way_to(target.global_position, target) * _speed()
	if _wait > 0.0 and _dodge != 0 and _rounds.is_empty():
		var aside := global_basis.x * _dodge
		# Who thinks does not step to where the enemy is out of sight.
		if _open(aside) and (wise == null or _stage.can_see(eye() + aside * maxf(half.x * 2.0, 0.6), target.global_position)):
			_act("rslr" if _dodge < 0 else "rsrr", true)
			return aside * _speed() * 0.7
		_dodge = 0
	if view.player.current_animation in ["rr", "rslr", "rsrr"]:
		stand_ready()
	return Vector3.ZERO

## Who thinks about friends and cover in a fight: whoever shoots and has legs,
## while the player wants enemies to.
func _wise() -> Tactics:
	if not Settings.values.get("tactics", true) or drives or Arms.of(arm).get("kind", "blade") == "blade":
		if _tactics:
			_tactics.forget()
			crouch(false)
		return null
	if _tactics == null:
		_tactics = Tactics.new(self, _stage)
	return _tactics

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
	var wise := _wise()
	if wise and wise.friend_between(start, target): # no shot through a friend: aside, and again from there
		_rounds.clear()
		_burst = maxi(_burst, 1)
		_wait = 0.45
		_dodge = wise.clear_side()
		return
	if wise:
		wise.fired()
	shots += 1
	var harm := 0.5
	if not _stage.mechs and target is Player and (_size > 1.0 or Arms.of(arm).get("mech", false)):
		harm *= GIANT_HARM
	elif _towers(target):
		harm *= SMALL_COUNTS
	_stage.fire(arm, start, (target.global_position - start).normalized(), from + way * 0.4 * _size, self, harm, _aim)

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
		if _passing: # what the script before this one allowed ends with it
			pass_through(false)
		orders = Orders.new(self, _stage, message)
		_held = false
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
		# Nobody's doing, as far as the one hit can tell: whoever walked into the
		# trigger that sent this did not fire, and is not told of a kill.
		"destroy": hurt(health + armour * 2.0 + 1.0, global_position, null)
		"damage": hurt(order[1].to_float(), global_position, null)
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
	_held = false
	if mood == Mood.DEAD:
		return
	if state in ["idle", "aggressive", "defensive"]:
		calm = state == "idle"
	var foe: Node3D = aim if aim else _stage.player()
	# "Retreating" is asked of one man in the whole game, by a trigger called "panic": the pilot who climbs out of
	# the last mech of 37_GABRIEL, whom the player is then told to stomp on. He runs.
	if state in ["panicked", "retreating"]:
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
	_passing = on
	collision_mask = Stage.WORLD if on else Stage.WORLD | Stage.PEOPLE | Stage.PLAYERS

## A lift takes along whoever stands on it.
func lift_by(rise: float) -> void:
	global_position.y += rise
	_ground()

func carry_to(place: Transform3D) -> void:
	_floats = true
	global_position = place.origin
	_yaw = place.basis.get_euler().y
	global_rotation.y = _yaw
	_ground()

func _on_cue(text: String) -> void:
	if text.to_upper().begins_with("FOO"): # some files say FOOSTEP
		_stage.footstep(global_position, half.y, "M" if machine and _size >= 1.0 else "F", self, -8.0)
