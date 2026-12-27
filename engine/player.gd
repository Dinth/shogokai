class_name Player
extends CharacterBody3D
## First-person walker with two bodies: a person on foot, or a mech.
## Movement is time based, so frame rate cannot change it.

const LOOK := 0.0022
const UNIT := LevelBuilder.UNIT
const STEP := 34.0 * UNIT ## tallest step that can be walked up
const TREAD := 0.1 ## metres beyond a mech's own body within which it treads somebody down
const KEYS := {
	"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
	"jump": [KEY_SPACE], "walk": [KEY_SHIFT], "crouch": [KEY_CTRL, KEY_C], "objectives": [KEY_TAB],
	## A mech carries twelve weapons and the number keys end at ten; the original has no key for these three.
	"last_weapon": [KEY_Q], "weapon_11": [KEY_MINUS], "weapon_12": [KEY_EQUAL],
}
const KICK := 0.016 ## radians the hardest weapon turns the view up by with one shot
const KICK_BACK := 9.0 ## how fast the view comes back, per second
## A mech's heaviest guns, those that kick this hard or harder, punch the view as
## well: the eye is thrown back by so many metres and the view opens by so many
## degrees, and both are back within a quarter of a second.
const PUNCH_FROM := 0.9
const PUNCH_BACK := 0.05
const PUNCH_WIDER := 2.2
const BUTTONS := {"fire": MOUSE_BUTTON_LEFT, "zoom": MOUSE_BUTTON_RIGHT}
const VIEW := 73.74 ## 90 degrees wide on a 4:3 screen, wider on wide screens
## Sizes and speeds in level units, measured by timing and observing play.
## "half" values are half the body height; "eye" is above the body's centre.
const BODIES := {
	"foot": {"half": 45.0, "crouched": 30.8, "eye": 32.5, "crouched_eye": 12.8, "radius": 22.0,
		"run": 397.0, "walk": 143.0, "crouch": 140.0, "creep": 19.0, "jump": 566.0, "gravity": 2000.0},
	"foot7": {"half": 41.0, "crouched": 28.0, "eye": -1.2, "crouched_eye": -21.0, "radius": 20.0,
		"run": 415.0, "walk": 197.0, "crouch": 387.0, "creep": 23.0, "jump": 570.0, "gravity": 2059.0},
	"mech": {"half": 40.0, "crouched": 30.0, "eye": 26.6, "crouched_eye": 6.7, "radius": 22.0,
		"run": 388.0, "walk": 147.0, "crouch": 223.0, "creep": 21.0, "jump": 553.0, "gravity": 1971.0},
	"mech1": {"half": 40.0, "crouched": 30.0, "eye": 26.6, "crouched_eye": 6.7, "radius": 22.0,
		"run": 335.0, "walk": 172.0, "crouch": 248.0, "creep": 22.0, "jump": 553.0, "gravity": 1971.0},
	"mech4": {"half": 40.0, "crouched": 30.0, "eye": 26.6, "crouched_eye": 6.7, "radius": 22.0,
		"run": 402.0, "walk": 138.0, "crouch": 213.0, "creep": 10.0, "jump": 553.0, "gravity": 1971.0},
}

## Under water, measured the same way, in level units per second.
const SWIM := 200.0
const RISE := 225.0
const DIVE := 190.0
const SINK := 24.0 ## speed gained per second while sinking
const SINK_MOST := 100.0
const AFLOAT := 4.0 ## how far the eyes are above the surface. The original keeps them under, and drowns swimmers.
const BREATH := 15.0 ## seconds
const DROWNING := 5.0 ## health lost per second without breath; armour does not help
## The original climbs at 7 to 490 units a second, depending on the frame rate
## and on touching the wall. Here it is always the same.
const CLIMB := 300.0

var body: Dictionary = BODIES.foot
var breath := BREATH
var swimming := false
var climbing := false
var _liquid: Medium
var _ladder: Medium
var _push := Vector3.ZERO
var _weightless := false
var _let_go := 0.0 ## time until a ladder can be held again
var _stroke := 0.0
var _choke := 0.0
var half_height := 0.9
var flying := false
static var may_fly := false ## F lets go of the ground: only when the game was started with --fly, for looking round a level
var camera := Camera3D.new()
## 1 when standing, 0 when fully crouched.
var stance := 1.0
var _shape := CylinderShape3D.new()
var _collider := CollisionShape3D.new()
var _camera_lag := 0.0
## Set when the level is played; without them this is only a walker.
var stage: Stage
var arsenal: Arsenal
var hud: Hud
var health := 100.0
var armour := 50.0
var most := 100.0
var keys := {} ## things picked up that open locks
var _stride := 0.0
var _paces := Vector2(0.35, 0.53) ## seconds between steps, running and walking
var _fallen := 0.0
var _gone := false ## lost in a pit
var _hurt_quiet := 0.0
var _shake := 0.0 ## how hard a blast is shaking the view, 1 at most
var _dice := RandomNumberGenerator.new() ## the shaking has its own, so it never changes the luck of a fight
var _blown := 0.0 ## seconds for which a blast's throw is still carrying the body through the air
var _kick := Vector2.ZERO ## what shots have turned the view by, up and aside, and it has yet to come back from
var _punch := 0.0 ## metres a heavy gun has thrown the eye back by
var _skipped := false ## the jump key ended a scene and is still down: that press is not a jump as well

## Hands the player health, weapons and a display.
func arm(for_stage: Stage, mech: bool) -> void:
	stage = for_stage
	most = 1000.0 if mech else 100.0
	health = most
	armour = 1000.0 if mech else 50.0
	add_to_group("hurtable")
	collision_layer = Stage.PLAYERS
	collision_mask = Stage.WORLD | Stage.PEOPLE
	arsenal = Arsenal.new()
	camera.add_child(arsenal)
	stage.events.add("Sanjuro", self)
	stage.story.refresh.call_deferred()
	if mech:
		var kit := stage.models.kit("MODELS/PLAYER/%s.ABC" % stage.mech.to_upper())
		for i in 2:
			var motion := kit.file.find(["RR", "WR"][i]) if kit else null
			var beats := 0
			for cue in motion.cues if motion else PackedStringArray():
				beats += int(cue.to_upper().begins_with("FOO"))
			if beats > 0:
				_paces[i] = motion.seconds / beats
	arsenal.setup(stage, self, mech)
	hud = Hud.new()
	hud.player = self
	add_child(hud)
	stage.ready_effects(global_position + Vector3.DOWN * 30.0)

## Damage is shared between body and armour, as in the original.
func hurt(amount: float, _at: Vector3, by: Node3D) -> void:
	if health <= 0.0 or stage.story.watching(): # nobody is hurt while they cannot act
		return
	if by is Fighter: # as hard as the player chose the game to be
		amount *= Settings.hits()
	var soaked := minf(armour, amount * 0.5)
	armour -= soaked
	_lose(amount - soaked)

## "quiet" is for harm that comes a little with every step and has its own
## signs, as drowning has: no flash of the view and no cry for each of them.
func _lose(amount: float, quiet := false) -> void:
	health = maxf(health - amount, 0.0)
	if not quiet:
		hud.pain(clampf(amount / most * 3.0, 0.08, 0.4))
	var voice := "SOUNDS/PLAYER/MECH/" if most >= 1000.0 else "SOUNDS/PLAYER/ONFOOT/"
	if health <= 0.0:
		stage.sounds.play_any(voice + "DEATH", 2)
		remove_from_group("hurtable")
		collision_layer = 0
	elif not quiet and _hurt_quiet <= 0.0:
		_hurt_quiet = 0.4
		stage.sounds.play_any(voice + "PAIN", 2, Vector3.INF, -4.0)

## Swallowed by a pit: the view goes dark before the bottom of the level shows.
func vanish() -> void:
	_gone = true
	hud.darken()

## Picks something up. False leaves it lying there.
func take(gift: Pickup) -> bool:
	if stage == null or health <= 0.0:
		return false
	var took := false
	if gift.arm >= 0:
		took = arsenal.add(gift.arm, gift.ammo)
		if took:
			hud.tell(Arms.of(gift.arm).name)
			stage.sounds.play("SOUNDS/POWERUPS/WEAPON_MCA.WAV" if Arms.of(gift.arm).mech else "SOUNDS/POWERUPS/WEAPON_ONFOOT.WAV")
	elif gift.value != "":
		if gift.value in ["health", "both"] and health < most:
			health = minf(health + gift.amount, most)
			took = true
		if gift.value in ["armour", "both"] and armour < most * 2.0 and (most >= 1000.0 or armour < 200.0):
			armour = minf(armour + gift.amount, 2000.0 if most >= 1000.0 else 200.0)
			took = true
		if took:
			hud.tell("%s +%d" % ["Armor" if gift.value == "armour" else "Energy" if most >= 1000.0 else "Health", int(gift.amount)])
			stage.sounds.play("SOUNDS/POWERUPS/%s.WAV" % gift.kind.get_slice("_", 0).to_upper())
	else:
		took = true
		if gift.key != "":
			keys[gift.key] = true
		stage.events.send(gift.sends[0], gift.sends[1], self)
		hud.tell(gift.title)
		stage.sounds.play("SOUNDS/POWERUPS/INV.WAV")
	return took

func receive(message: String, _from: Node3D) -> void:
	for order in Events.orders(message):
		match order[0]:
			"playsound", "playsounds": stage.sounds.play(order[1])
			"music":
				if stage.music: # "music level 2"
					stage.music.set_mood(order[1].get_slice(" ", 1).to_int())
			"faceobject":
				var thing := stage.events.find(order[1])
				if thing:
					var way := thing.global_position - global_position
					rotation.y = atan2(-way.x, -way.z)
			"destroy": hurt(health + armour * 2.0 + 1.0, global_position, null)
			"damage": hurt(order[1].to_float(), global_position, null)
			_:
				if order[0].get_slice("_", 1).is_valid_int(): # a gift, such as FirstAid_50
					stage.make_thing(order[0], global_position)

## What goes along to the next level.
func pack() -> Dictionary:
	return {"mech": most >= 1000.0, "health": health, "armour": armour, "owned": arsenal.owned.duplicate(), "held": arsenal.held, "last": arsenal.last}

## "bag" is what came out of the last level. "left" is what each body had when it was last used, by "mech" and
## "foot": the mech's weapons are still the mech's after a walk through a base, and the other way round. Levels
## count on it: Baku waits on the lift of 36_ELEVATOR, where no weapon lies, and nothing but two guns lies in the
## last level of all. Only weapons and rounds wait like that; whoever changes body starts whole.
func unpack(bag: Dictionary, left := {}) -> void:
	var mech := most >= 1000.0
	if not bag.is_empty() and bag.mech == mech:
		health = maxf(bag.health, most * 0.25)
		armour = bag.armour
		arsenal.owned = bag.owned.duplicate()
		arsenal.carry_on(bag.held, bag.get("last", -1))
		return
	var mine: Dictionary = left.get("mech" if mech else "foot", {})
	if mine.is_empty():
		return
	var start: Dictionary = arsenal.owned.duplicate() # a fresh body is not handed fewer rounds than it starts with
	arsenal.owned = mine.owned.duplicate()
	for id: int in start:
		if start[id] > 0:
			arsenal.owned[id] = maxi(arsenal.owned.get(id, 0), start[id])
	arsenal.carry_on(mine.held, mine.get("last", -1))

## A mech treads down the people on foot in its way, who are a fifth its size, if the player wants that. The
## original's own orders speak of it: "Stomp on that little maggot". Without it the mech climbs over them as over
## a stone and they live. It is done before the step, so that nobody is first climbed.
func _trample(delta: float) -> void:
	if not stage.mechs or not Settings.values.get("trample", true):
		return
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var falls := velocity.y < -1.0 and not is_on_floor()
	if flat.length() < 0.5 and not falls: # who stands still treads on nobody
		return
	var feet := global_position.y - half_height
	for one: Node in get_tree().get_nodes_in_group("people"):
		var who := one as Fighter
		if who == null or not who.underfoot():
			continue
		var top: float = who.global_position.y + who.half.y
		if who.global_position.y - who.half.y > feet + half_height or top < feet - TREAD + minf(velocity.y, 0.0) * delta: # not about its legs
			continue
		var gap := who.global_position - global_position
		gap.y = 0.0
		var reach: float = _shape.radius + maxf(who.half.x, who.half.z) + TREAD + flat.length() * delta
		if gap.length() >= reach or not (falls or gap.length() < _shape.radius or flat.dot(gap) > 0.0):
			continue
		var level := Vector3(global_position.x, who.global_position.y, global_position.z)
		if stage.ray(level, who.global_position, self, Stage.WORLD).is_empty(): # not through a wall or a rail
			who.crushed(self)

func _walk_sounds(delta: float) -> void:
	var fast := Vector2(velocity.x, velocity.z).length()
	if stage == null or swimming or not is_on_floor() or fast < 0.8:
		_stride = 0.1
		return
	_stride -= delta
	if _stride <= 0.0:
		var running: bool = fast > (body.walk + body.run) * 0.5 * UNIT
		_stride = _paces.x if running else _paces.y
		stage.footstep(global_position, half_height, "M" if most >= 1000.0 else "K" if body == BODIES.foot7 else "F", self, -6.0 if running else -14.0, _liquid != null)

func _run_arms(delta: float) -> void:
	_hurt_quiet -= delta
	var dead := health <= 0.0
	if dead:
		_fallen += delta
		camera.position.y = lerpf(camera.position.y, -half_height * 0.8, 1.0 - exp(-4.0 * _fallen))
		camera.rotation.z = lerpf(camera.rotation.z, 0.6, 1.0 - exp(-4.0 * delta))
		if _fallen > 1.0 and Input.is_action_just_pressed("fire"):
			get_tree().reload_current_scene.call_deferred()
	else:
		stage.leave_crumb(global_position)
	arsenal.update(delta, Input.is_action_pressed("fire") and not stage.story.watching(), dead)
	var closer: float = Arms.of(arsenal.held).get("zoom", 1.0) if Input.is_action_pressed("zoom") and not dead else 1.0
	camera.fov = lerpf(camera.fov, rad_to_deg(2.0 * atan(tan(deg_to_rad(Settings.view()) * 0.5) / closer)), 1.0 - exp(-14.0 * delta))

static func register_actions() -> void:
	for action: String in KEYS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for code: Key in KEYS[action]:
			var key := InputEventKey.new()
			key.physical_keycode = code
			InputMap.action_add_event(action, key)
	for action: String in BUTTONS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		var button := InputEventMouseButton.new()
		button.button_index = BUTTONS[action]
		InputMap.action_add_event(action, button)

## The keys an action starts with; mouse buttons are negative.
static func first_keys(action: String) -> Array:
	return [-BUTTONS[action]] if BUTTONS.has(action) else KEYS[action]

## Level start points say who the player is. Modes 0 and 7 are on foot. In mode 6
## it is the mech chosen before; the Ordog and the Enforcer move alike.
static func body_for_mode(mode: float) -> String:
	return {"": "foot7" if roundi(mode) == 7 else "foot", "predator": "mech1", "akuma": "mech4"}.get(mech_for_mode(mode), "mech")

## The mech of a start point, or "" on foot. The exits to levels with four start
## points tell the story which mech was taken, and so give away their numbers.
static func mech_for_mode(mode: float) -> String:
	if roundi(mode) in [0, 7]:
		return ""
	var known: String = {1: "predator", 2: "enforcer", 3: "ordog", 4: "akuma"}.get(roundi(mode), "")
	if known == "":
		for one: String in Events.MECHS:
			if Events.story.get(one, "") == "TRUE":
				return one
	return known if known != "" else "enforcer" # what the original gives when nothing was chosen

func setup(start: Transform3D, kind: String) -> void:
	body = BODIES[kind]
	half_height = body.half * UNIT
	add_to_group("player")
	_shape.radius = body.radius * UNIT
	_collider.shape = _shape
	add_child(_collider)
	camera.fov = Settings.view()
	camera.near = 0.03
	camera.far = 1000.0
	add_child(camera)
	_apply_stance(1.0)
	floor_snap_length = STEP
	floor_max_angle = deg_to_rad(50.0)
	position = start.origin
	rotation.y = start.basis.get_euler().y

## Changes height while keeping the feet where they are.
func _apply_stance(value: float) -> void:
	stance = value
	var half := lerpf(body.crouched, body.half, stance) * UNIT
	_shape.height = half * 2.0
	_collider.position.y = half - half_height
	_place_camera()

func _place_camera() -> void:
	camera.position.y = _collider.position.y + lerpf(body.crouched_eye, body.eye, stance) * UNIT + _camera_lag
	camera.position.z = _punch

## A shot kicks the view up and a touch aside, harder for a heavier weapon
## ("hard" is 0 to 1). The view comes back by as much as it was kicked, so the
## aim ends where it was unless the mouse moved it.
func recoil(hard: float) -> void:
	if health <= 0.0 or stage and stage.story.watching():
		return
	var up := KICK * hard * _dice.randf_range(0.85, 1.15)
	var aside := KICK * hard * _dice.randf_range(-0.35, 0.35)
	up = minf(up, 1.5 - camera.rotation.x) # no further than straight up
	camera.rotation.x += up
	rotate_y(aside)
	_kick += Vector2(up, aside)
	if hard >= 0.6:
		shake(hard * 0.22) # a cannon rattles the frame as well

## The punch of a mech's heaviest guns, "hard" as for recoil. The view's width
## finds its own way back, as it does after zooming.
func punch(hard: float) -> void:
	if health <= 0.0 or stage and stage.story.watching():
		return
	_punch = PUNCH_BACK * hard
	camera.fov += PUNCH_WIDER * hard

func _settle_kick(delta: float) -> void:
	_punch = 0.0 if _punch < 0.0005 else _punch * exp(-16.0 * delta)
	if _kick == Vector2.ZERO:
		return
	var back := _kick * (1.0 - exp(-KICK_BACK * delta))
	if _kick.length() < 0.0002:
		back = _kick
	camera.rotation.x = clampf(camera.rotation.x - back.x, -1.5, 1.5)
	rotate_y(-back.y)
	_kick -= back

## A blast nearby shakes the view for a moment.
func shake(amount: float) -> void:
	_shake = maxf(_shake, clampf(amount, 0.0, 1.0))

## A blast throws the body: "way" with a speed in metres a second, less for a
## mech. In the air the throw carries on; on the ground the feet stop it.
func push(way: Vector3, speed: float) -> void:
	if health <= 0.0 or flying or speed <= 0.0 or stage and stage.story.watching():
		return
	speed *= 0.6 if most >= 1000.0 else 1.0
	var gain := way * speed
	gain.y = maxf(gain.y, speed * 0.4) # off the ground, or the floor holds on
	velocity += gain
	_blown = 0.7

## The view rolls about the line of sight and the picture shifts a touch, which
## jolts the weapon in hand. The camera itself stays where it is and points
## where it did, so the aim does not move.
func _shudder(delta: float) -> void:
	if _shake <= 0.0 or health <= 0.0:
		return
	_shake = maxf(_shake - delta * 2.4, 0.0)
	var by := _shake * _shake
	camera.rotation.z = _dice.randf_range(-1.0, 1.0) * 0.04 * by
	camera.h_offset = _dice.randf_range(-1.0, 1.0) * 0.008 * by
	camera.v_offset = _dice.randf_range(-1.0, 1.0) * 0.008 * by

func _update_stance(delta: float) -> void:
	var target := 0.0 if Input.is_action_pressed("crouch") and not swimming and not climbing else 1.0
	var next := move_toward(stance, target, delta / 0.15)
	if next > stance: # stand up only as far as the ceiling allows
		var rise: float = 2.0 * (body.half - body.crouched) * UNIT * (next - stance)
		if test_move(global_transform, Vector3.UP * (rise + 0.02)):
			return
	if next != stance:
		_apply_stance(next)

func _climb_step(delta: float) -> bool:
	var rise := Steps.climb(self, delta, STEP)
	if rise != 0.0:
		_camera_lag -= rise # the view glides up instead of jumping
		_place_camera() # in this step: a step later the eye would have jumped up with the body and back
	return rise > 0.0

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not (stage and stage.story.watching()):
		# As far as the mouse itself moved: the other count is in the dots menus
		# are laid out in, and on a large screen those are stretched.
		var turn := Settings.turn()
		rotate_y(-event.screen_relative.x * turn.x)
		camera.rotation.x = clampf(camera.rotation.x - event.screen_relative.y * turn.y, -1.5, 1.5)
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if arsenal and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			if not stage.story.watching():
				arsenal.step(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		else:
			_choose_by(event)
	elif event is InputEventKey and event.pressed and not event.echo:
		if stage and stage.story.watching() and event.physical_keycode in [KEY_SPACE, KEY_ENTER]:
			stage.story.skip()
			_skipped = event.is_action("jump")
			return
		if stage and stage.story.asking() and event.physical_keycode in [KEY_1, KEY_2, KEY_3]:
			stage.story.answer(event.physical_keycode - KEY_0)
			return
		if stage and stage.story.watching(): # a scene is watched: no other key does anything
			return
		if _choose_by(event):
			return
		match event.physical_keycode:
			KEY_F:
				if may_fly:
					flying = not flying
			KEY_0, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9:
				var slot := posmod(event.physical_keycode - KEY_1, 10)
				if arsenal and slot < arsenal.order.size(): # on foot there are nine, so 0 picks nothing
					arsenal.choose(arsenal.order[slot])

## The weapon keys that are not numbers: the weapon held before, and a mech's
## eleventh and twelfth. True when the key or button was one of them.
func _choose_by(event: InputEvent) -> bool:
	if arsenal == null or stage.story.watching():
		return false
	if event.is_action("last_weapon"):
		arsenal.choose(arsenal.last)
		return true
	for slot: int in [10, 11]:
		if event.is_action("weapon_%d" % (slot + 1)):
			if slot < arsenal.order.size():
				arsenal.choose(arsenal.order[slot])
			return true
	return false

## Finds out what the player is in: water, wind, a ladder's reach, no weight.
func _feel() -> void:
	var dry := _liquid == null
	_liquid = null
	_ladder = null
	_push = Vector3.ZERO
	_weightless = false
	for one in stage.media:
		if not one.on:
			continue
		if one.kind == "ladder":
			if _let_go <= 0.0 and one.in_reach(global_position, half_height, _shape.radius):
				_ladder = one
		elif one.meets(global_position, half_height):
			_push += one.push
			if one.kind == "liquid" and (_liquid == null or one.top() > _liquid.top()):
				_liquid = one
			_weightless = _weightless or one.kind == "weightless"
	swimming = _liquid != null and global_position.y <= _floats_at() + 0.04
	if dry and _liquid and velocity.y < -2.0:
		stage.sounds.play_any("SOUNDS/PLAYER/SPLASH", 2)

## Height of the body's centre with the eyes just out of the water. The eyes of
## the body standing: by those of a crouching one, water that reaches the chest
## would turn crouching into swimming, swimming stands up, and so on for ever.
func _floats_at() -> float:
	return _liquid.top() + (AFLOAT - body.eye) * UNIT

## Counts the breath down with the eyes under water. A mech carries its own air.
func _breathe(delta: float) -> void:
	var under: Medium = _liquid if _liquid and _liquid.holds(camera.global_position) else null
	hud.dive.dip(under, stage.air)
	if under == null or most >= 1000.0:
		breath = move_toward(breath, BREATH, delta * BREATH)
		return
	breath = maxf(breath - delta, 0.0)
	if breath > 0.0 or health <= 0.0 or stage.story.watching():
		return
	_choke -= delta
	if _choke <= 0.0:
		_choke = 1.6
		hud.pain(0.14) # a pulse, so the way out can still be seen
		stage.sounds.play("SOUNDS/PLAYER/ONFOOT/CHOKE.WAV")
	_lose(DROWNING * delta, true)

func _swim(delta: float, wish: Vector3) -> void:
	var way := camera.global_basis * wish * SWIM * UNIT * (0.5 if Input.is_action_pressed("walk") else 1.0)
	var top := _floats_at()
	if _jumps():
		way.y = RISE * UNIT
	elif Input.is_action_pressed("crouch"):
		way.y = -DIVE * UNIT
	elif absf(way.y) < 0.4:
		way.y = 0.0 if top - global_position.y < 0.08 else maxf(minf(velocity.y, 0.0) - SINK * UNIT * delta, -SINK_MOST * UNIT)
	velocity = velocity.move_toward(way, body.run * UNIT * 6.0 * delta) + _push * delta
	if _jumps() and top - global_position.y < 0.1 and is_on_wall():
		velocity.y = body.jump * UNIT # out over the edge
	elif global_position.y + velocity.y * delta > top:
		velocity.y = minf(velocity.y, maxf(top - global_position.y, 0.0) / delta)
	elif is_on_floor() and _climb_step(delta):
		return
	_stroke -= delta
	if _stroke <= 0.0 and wish != Vector3.ZERO:
		_stroke = 1.1
		stage.sounds.play("SOUNDS/PLAYER/ONFOOT/SWIM.WAV", Vector3.INF, -8.0)
	Steps.slide(self)

## Climbs a ladder in reach. Walking at it or holding jump goes up, looking down
## while walking, crouching or walking back goes down, turning round and walking
## lets go, jumping while turned away leaps off, otherwise the player holds on.
func _hold_ladder(wish: Vector3) -> bool:
	var into := global_position.clamp(_ladder.box.position, _ladder.box.end) - global_position
	into.y = 0.0
	if into.length() < 0.05: # standing in it
		into = -global_basis.z
	into = into.normalized()
	var along := (global_basis * wish).dot(into)
	var down := camera.rotation.x < -0.6
	var up := _jumps() or along > 0.3 and not down
	var leaves := along < -0.3 and into.dot(global_basis.z) > 0.0 # turned round and walking off
	if Input.is_action_just_pressed("jump") and wish != Vector3.ZERO and along < 0.3 and into.dot(global_basis.z) > -0.3:
		_let_go = 0.35
		velocity = (global_basis * wish * body.run + Vector3.UP * body.jump) * UNIT
		return false
	if (is_on_floor() or leaves) and not up:
		return false
	var rate := 0.0
	if up:
		rate = CLIMB
	elif Input.is_action_pressed("crouch") or absf(along) > 0.3:
		rate = -CLIMB
	var aside: Vector3 = global_basis.x * wish.x * body.walk
	if up and is_on_ceiling():
		_dodge(into)
	velocity = (aside - into * aside.dot(into) + into * (60.0 if along > 0.3 else 0.0) + Vector3.UP * rate) * UNIT
	return true

## Shifts a climber sideways when only an edge blocks the way up.
func _dodge(into: Vector3) -> void:
	var side := into.cross(Vector3.UP)
	for far: float in [0.06, 0.15, 0.3, 0.45, 0.6]:
		for way: Vector3 in [-into, side, -side, (side - into).normalized(), (-side - into).normalized()]:
			var beside := global_transform.translated(way * far)
			if not test_move(global_transform, way * far) and not test_move(beside, Vector3.UP * 0.25):
				global_position = beside.origin + Vector3.UP * 0.1
				return

## True while the jump key is held, unless that press was the one that ended a scene.
func _jumps() -> bool:
	return Input.is_action_pressed("jump") and not _skipped

func _physics_process(delta: float) -> void:
	_skipped = _skipped and Input.is_action_pressed("jump")
	_update_stance(delta)
	_camera_lag *= exp(-12.0 * delta)
	_place_camera()
	_shudder(delta)
	_settle_kick(delta)
	if stage:
		_run_arms(delta)
		_let_go -= delta
		_feel()
		_breathe(delta)
		if health <= 0.0 or stage.story.watching():
			velocity = Vector3.ZERO if _gone else Vector3(0.0, velocity.y - body.gravity * UNIT * delta, 0.0)
			Steps.slide(self)
			return
	_walk_sounds(delta)
	var wish := Vector3(
		Input.get_axis("move_left", "move_right"), 0.0, Input.get_axis("move_forward", "move_back")).limit_length()
	var slow := Input.is_action_pressed("walk")
	var speed: float = lerpf(body.creep if slow else body.crouch, body.walk if slow else body.run, stance) * UNIT
	if flying:
		position += camera.global_basis * wish * speed * 2.0 * delta
		velocity = Vector3.ZERO
		return
	climbing = _ladder != null and _hold_ladder(wish)
	if climbing:
		Steps.slide(self)
		return
	if swimming:
		_swim(delta, wish)
		return
	if _liquid:
		speed *= 0.5
	var grounded := is_on_floor()
	if _weightless and not grounded:
		if wish != Vector3.ZERO:
			velocity = velocity.move_toward(camera.global_basis * wish * body.walk * UNIT, body.run * UNIT * delta)
		velocity += _push * delta
		Steps.slide(self)
		return
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	_blown = 0.0 if grounded and _blown < 0.6 else _blown - delta # landed, or still in the air
	if _blown > 0.0 and (not grounded or _blown > 0.6): # the first moment the feet are still down
		pass # thrown: the legs have nothing to push against
	elif grounded or wish != Vector3.ZERO or _push.x == 0.0 and _push.z == 0.0: # wind carries whoever hangs in it
		flat = flat.move_toward(global_basis * wish * speed, body.run * UNIT * (12.0 if grounded else 3.0) * delta)
	velocity = Vector3(flat.x, velocity.y - body.gravity * UNIT * delta, flat.z) + _push * delta
	if stage:
		_trample(delta)
	if grounded and _jumps():
		velocity.y = body.jump * UNIT
	elif grounded and _climb_step(delta):
		velocity = Vector3.DOWN * 0.1 # settle on the step, then carry on
		Steps.slide(self)
		velocity = flat
		return
	var before := global_position.y
	var falling := velocity.y
	Steps.slide(self)
	if not grounded and is_on_floor() and falling < -3.0 and stage: # down from a jump or a fall: dust
		stage.effects.dust(global_position + Vector3.DOWN * half_height, 1.6 if most >= 1000.0 else 0.6)
	if grounded and is_on_floor() and before - global_position.y > 0.12:
		_camera_lag += before - global_position.y # glide down steps too
		_place_camera()
