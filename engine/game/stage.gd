class_name Stage
extends Node3D
## Everything that moves in a level: fills it with props, pickups and people,
## and settles who is hit by what.

signal leaving(level: String, start: String, briefing: String)

const IMPACTS := ["STONE", "METAL", "WOOD", "GLASS", "ENERGY", "STONE", "TERRAIN", "CLOTH", "PLASTIC"] ## sounds of bullets
const OWN_STREAK := 0.6 ## metres before the gun where the streak of the player's own shot begins
const WORLD := 1 ## collision layers
const PEOPLE := 2
const PLAYERS := 4
const SMALL := 0.2 ## a person beside a mech; the original's own "_x5" models confirm it
const CRUMBS := 80
const SURFACES := ["STONE", "METAL", "WOOD", "GLASS", "ENERGY", "BUILDING", "TERRAIN", "CLOTH", "PLASTIC"]
## Properties that messages may set, however they spell them.
const PROPERTIES := {"name": "Name", "weaponid": "WeaponId", "state": "State", "filename": "Filename", "skin": "Skin", "hitpoints": "HitPoints",
	"armorpoints": "ArmorPoints", "visiblerange": "VisibleRange", "marksmanship": "Marksmanship", "small": "Small", "large": "Large",
	"deathtriggertarget": "DeathTriggerTarget", "deathtriggermessage": "DeathTriggerMessage", "scale": "Scale", "solid": "Solid",
	"movetofloor": "MoveToFloor", "candamage": "CanDamage", "maxnumdebris": "MaxNumDebris", "weapontype": "WeaponType", "ammo": "Ammo",
	"spawnitem": "SpawnItem"}
## The light that gives people and things their shape, with "Models shaped by light". ShogoKai's own numbers.
const KEY_FROM := Vector3(0.42, 0.78, 0.46) ## where it stands when no lamp is near: above and a little to one side
const KEY_DIM := 0.5 ## how strong it is there
const KEY_FULL := 1.15 ## and close under a lamp
const KEY_LAMPS := 2.5 ## what the lamps near must weigh together for most of that
const KEY_CONE := 0.15 ## how far past the edge of its cone a lamp that shines one way still counts a little, in the cosine of the angle
const KEY_SIDE := 0.5 ## how far it always leans to that one side, so that nothing is lit straight from above and alike all round
const KEY_UP := 0.25 ## and how far upwards from where the lamps are
const KEY_BESIDE_SUN := 0.5 ## how much a lamp counts in a level that has a sun
const ROOM_COLOUR := 0.9 ## how far the light on a body is held to the colour of the room it stands in, see held()
const ROOM_DARK := 0.04 ## a floor as dark as this has no colour to hold it to,
const ROOM_LIT := 0.16 ## and one as bright as this holds it all the way
const FORCE := 2.0 ## speed a blast gives at its middle: metres a second for each metre it reaches
## With "Critical hits": now and then a pull of the trigger that hits strikes far harder than the weapon does, and
## whoever fired gets some health back. The original had them, with its own line of text and its own sound; how
## often, how hard and how much it gave back is not written down anywhere, so these numbers are ShogoKai's own.
const LUCK := 0.04 ## the player's chance, for each pull that hits an enemy
const ENEMY_LUCK := 0.015 ## and an enemy's against the player
const CRITICAL := 3.0 ## times the usual harm from the player
const ENEMY_CRITICAL := 2.0 ## and from an enemy: it must not kill the healthy outright
const CRITICAL_HEALS := 0.1 ## the share of full health that comes back
const CRITICAL_LINE := 1010 ## "CRITICAL HIT!" in the game's own texts
const CRITICAL_SOUND := "SOUNDS/WEAPONS/CRITICALHIT.WAV"
const VIOLET := Color(0.72, 0.3, 1.0) ## the burst where one lands

var _pitch := RandomNumberGenerator.new() ## its own dice, so the sound of a shot never changes the luck of a fight
var luck := RandomNumberGenerator.new() ## and critical hits theirs, so the switch changes nothing else
var _luck_ready := false
var criticals := 0 ## how many have landed in this level
var models: ModelLibrary
var sounds: SoundBox
var effects: Effects
var light: FloorLight
var body_light: BodyLight ## and what people and things stand in
## True in levels played in a mech.
var mechs := false
var mech := "enforcer" ## which one
var events := Events.new()
var story := Teller.new()
var texts := TextTable.new()
var sky: SkyView
var air: Environment
var music: MusicPlayer
var media: Array[Medium] = []
var mists: Array[Mist] = [] ## over pools and in pits, with "Distance haze and mist"
var ripples: Ripples ## only where there is a liquid
var sun_way := Vector3.ZERO ## towards the sun, where the level has one
const LAMP_SQUARE := 6.0 ## metres along a square of ground in the list of lamps
## The level's lamps by the squares of ground they reach: [place, reach, strength, light], and for a lamp that
## shines one way also [which way, the cosine of half its cone]. The strength is how bright the lamp looks to
## the eye, for the shadows; the light is its colour times how strong it is, for what it lends a body.
var _lamps := {}
var steps := {} ## steps heard on each kind of floor
var counts := {"wired": 0, "people": 0, "props": 0, "charges": 0, "pickups": 0, "skipped": {}}
## Where the player has been, newest last. Hunters follow it round corners.
var trail: PackedVector3Array
var _files: GameFiles
var _materials: MaterialLibrary
var _rhythms := {}
var _parts: Array[Array] = []
var _foot := false

func setup(files: GameFiles, builder: LevelBuilder, world: WorldFile, sound_files: GameFiles) -> void:
	_files = files
	_materials = builder.materials
	mechs = builder.spawn_body.begins_with("mech")
	if mechs:
		mech = Player.mech_for_mode(builder.start.get("PlayerMode", 2.0))
	models = ModelLibrary.new(files, _materials)
	light = FloorLight.new(world, {})
	body_light = BodyLight.new(world)
	sounds = SoundBox.new(sound_files)
	add_child(sounds)
	effects = Effects.new(files, _materials)
	effects.light = light
	effects.body_light = body_light
	add_child(effects)
	for one: Node in builder.get_children():
		if one is DirectionalLight3D:
			sun_way = one.basis.z
		elif one is OmniLight3D or one is SpotLight3D:
			var reach: float = one.get_param(Light3D.PARAM_RANGE)
			var lamp := [one.position, reach, one.light_energy * one.light_color.get_luminance(), one.light_color * one.light_energy]
			if one is SpotLight3D:
				lamp.append_array([-one.basis.z.normalized(), cos(deg_to_rad(one.spot_angle))])
			for x in range(floori((one.position.x - reach) / LAMP_SQUARE), floori((one.position.x + reach) / LAMP_SQUARE) + 1):
				for z in range(floori((one.position.z - reach) / LAMP_SQUARE), floori((one.position.z + reach) / LAMP_SQUARE) + 1):
					_lamps.get_or_add(Vector2i(x, z), []).append(lamp)
	texts.parse(files.read("CRES.DLL"))
	_parts = builder.parts
	for place: Array in builder.hazards:
		var hazard := Hazard.new()
		hazard.setup(place[0], place[1])
		add_child(hazard)
		events.add(place[0].get("Name", ""), hazard)
	for place: Array in builder.media:
		var medium := Medium.new()
		medium.setup(place[0], place[1])
		add_child(medium)
		media.append(medium)
		events.add(place[0].get("Name", ""), medium)
	if media.any(func(m: Medium) -> bool: return m.kind == "liquid"):
		ripples = Ripples.new()
		add_child(ripples)
		ripples.setup(self)
	_add_mist(builder)
	air = builder.air
	sky = builder.sky_view
	add_child(events)
	add_child(story)
	story.setup(self)

## "Distance haze and mist": mist over every pool, and murk in the pits that
## have no floor, where the level's air does not hide that already.
func _add_mist(builder: LevelBuilder) -> void:
	var places: Array[Mist] = []
	var pools: Array[AABB] = []
	for medium in media:
		# two liquids in one place, as some levels have them, share one mist
		if medium.kind == "liquid" and not pools.any(func(pool: AABB) -> bool: return pool.intersection(medium.box).get_volume() > medium.box.get_volume() * 0.5):
			pools.append(medium.box)
			var one := Mist.new()
			places.append(one if one.over(medium, light) else null)
			if places[-1] == null:
				one.free()
	if not builder.stats.has("mist"):
		for one in get_children():
			if one is Hazard and one.bottomless:
				var murk := Mist.new()
				places.append(murk if murk.within(one.box) else null)
				if places[-1] == null:
					murk.free()
	for one in places:
		if one:
			add_child(one)
			mists.append(one)

## A model with the first skin that exists.
func make(path: String, skins: PackedStringArray, scale_by := 1.0) -> ModelView:
	if path == "":
		return null
	for skin in skins:
		if _files.has(skin):
			return models.make(path, skin, scale_by)
	return models.make(path, "", scale_by)

func has_file(path: String) -> bool:
	return _files.has(path)

func strip(path: String) -> Dictionary:
	return _materials.strip(path)

func picture(path: String) -> Texture2D:
	return _materials.picture(path)

func read(path: String) -> PackedByteArray:
	return _files.read(path)

func player() -> Player:
	for one: Node in get_tree().get_nodes_in_group("player"):
		if one is Player:
			return one
	return null

## Fills the level with everything its file lists, then starts what is running
## from the beginning.
func populate(world: WorldFile) -> void:
	for part: Array in _parts:
		var body: Node3D = part[0]
		var o: Dictionary = part[1]
		if body is SlidingDoor or o["class"] in ["DestructableDoor", "DestructableRotatingDoor"] or body is Spinner and o.has("HitPoints"):
			body.bind(o, self, part[2])
		events.add(o.get("Name", ""), body)
	events.add_paths(world.objects)
	var keys := {}
	for o in world.objects:
		if o["class"] == "Key":
			keys.get_or_add(String(o["Name"]).to_lower(), o) # the first of two with one name counts
	var starting := []
	for o in world.objects:
		var thing: Node
		match o["class"]:
			"Trigger", "TransmissionTrigger", "ObjectiveTrigger", "ExitTrigger", "DialogTrigger": thing = TriggerBox.new()
			"Camera": thing = CutCamera.new()
			"Sound", "TriggerSound": thing = SoundSpot.new()
			"Spawner": thing = Spawner.new()
			"ParticleSystem": thing = ParticleSpot.new()
			"ScaleSprite", "Sprite": thing = Flare.new()
			"PolyGrid": thing = Banner.new()
			"ClientLightFX", "SineWaveLightFX", "Flicker1WaveLightFX", "GlowingLight": thing = PulsingLamp.new()
			"KeyFramer":
				var mover := KeyMover.new()
				if mover.setup(o, self, keys):
					add_child(mover)
					events.add(o["Name"], mover)
					starting.append(mover)
					counts.wired += 1
				else:
					mover.free()
				continue
			_:
				if Events.holds(o.get("ActivateCondition", "")):
					put(o, LevelBuilder.to_godot(o["Pos"]), LevelBuilder.to_basis(o["Rotation"]))
				continue
		if not thing.setup(o, self):
			thing.free()
			continue
		add_child(thing)
		thing.global_transform = Transform3D(LevelBuilder.to_basis(o["Rotation"]), LevelBuilder.to_godot(o["Pos"]))
		events.add(o.get("Name", ""), thing)
		counts.wired += 1
		if thing.has_method("begin_if_active"):
			starting.append(thing)
	for thing: Node in starting:
		thing.begin_if_active()

## Places a person, prop or pickup. Null when its files are missing.
func put(o: Dictionary, at: Vector3, turned := Basis.IDENTITY) -> Node3D:
	var kind: String = o["class"]
	var thing: Node3D
	var group := ""
	if o.has("VisibleRange") and kind != "Prop":
		thing = Fighter.new()
		group = "people"
	elif kind in ["Prop", "DropShip", "GlassProp"] and o.get("Filename", "") != "" and o.get("Visible", true):
		thing = Prop.new()
		group = "props"
	elif kind == "Prop" and o.get("Filename", "") == "" and o.get("Name", "") != "" and Arms.has(Charge.weapon(o)):
		thing = Charge.new()
		group = "charges"
	elif kind != "Prop" and (o.has("RespawnTime") or kind == "InventoryItem"):
		thing = Pickup.new()
		group = "pickups"
	else:
		return null
	if not thing.setup(o, self):
		thing.free()
		var name_of: String = kind + " " + o.get("Filename", "")
		counts.skipped[name_of] = counts.skipped.get(name_of, 0) + 1
		return null
	add_child(thing)
	thing.global_transform = Transform3D(turned, at)
	events.add(o.get("Name", ""), thing)
	counts[group] += 1
	if o.get("MoveToFloor", false) and thing.has_method("half_height"):
		thing.global_position = floor_below(at, thing) + Vector3.UP * thing.half_height()
	if thing.has_method("settle"):
		thing.settle(self)
	else:
		light_up(thing.view, thing.global_position)
	if thing is Prop:
		thing.ground()
	return thing

## Makes what a message asks for, such as "CMC_Trooper Name joe;WeaponId 14".
func make_thing(message: String, at: Vector3, turned := Basis.IDENTITY) -> Node3D:
	var words := message.strip_edges().split(" ", false, 1)
	if words.is_empty():
		return null
	var kind := words[0].trim_suffix(";")
	if kind == "UCA_BAD_ShockTroope": # one level cuts the name short
		kind += "r"
	var o := {"class": kind, "MoveToFloor": true}
	if kind == "Prop":
		o["MoveToFloor"] = false
	elif kind.begins_with("Ultra") or kind.ends_with("Powerup") or kind.get_slice("_", 1).is_valid_int():
		o["RespawnTime"] = 0.0
		if kind.ends_with("Powerup"):
			o["WeaponType"] = float(Arms.named(kind))
	else:
		o.merge({"VisibleRange": 2000.0, "HearingRange": 1000.0, "HitPoints": -1.0, "ArmorPoints": -1.0, "Marksmanship": 3.0})
	for order in Events.orders(words[1] if words.size() > 1 else ""):
		var value := order[1].replace("\"", "").strip_edges()
		var name_of: String = PROPERTIES.get(order[0], order[0])
		if value.to_upper() in ["TRUE", "FALSE"]:
			o[name_of] = value.to_upper() == "TRUE"
		elif name_of in ["Scale", "TintColor"]:
			var parts := value.split_floats(" ", false)
			if parts.size() >= 3:
				o[name_of] = Vector3(parts[0], parts[1], parts[2])
		elif value.is_valid_float() and name_of != "Name":
			o[name_of] = value.to_float()
		else:
			o[name_of] = value
	# A crate may name the weapon by number, "WeaponPowerup Ammo 10; WeaponType 14", and say how many rounds lie
	# with it. Only where it does not say is the number ours.
	if kind.ends_with("Powerup") and not o.has("Ammo"):
		o["Ammo"] = maxf(Arms.of(int(o["WeaponType"])).get("most", 40) * 0.2, 1.0)
	return put(o, at, turned)

## Puts a weapon in somebody's hand.
func give_gun(view: ModelView, arm: int) -> ModelView:
	if not Arms.has(arm) or view.bone("GUN_HAND") < 0:
		return null
	var gun := make(Arms.hand_model(arm), Arms.hand_skins(arm))
	if gun:
		var box := gun.kit.file.high - gun.kit.file.low
		gun.scale = Vector3.ONE * (Arms.of(arm).get("hand", 42.0) / box[box.max_axis_index()])
		view.attach("GUN_HAND", gun)
	return gun

## The player's own body, seen only in scenes of the story.
func player_figure(whose: Player) -> ModelView:
	var name_of := "SANJURO"
	if mechs:
		name_of = mech.to_upper()
	elif whose.body == Player.BODIES.foot7:
		name_of = "KID"
	# A mech wears the blue and red of its side, all four of them, as filmed in the original.
	var figure := make("MODELS/PLAYER/%s.ABC" % name_of, PackedStringArray(["SKINS/ENEMIES/%s_UCA.DTX" % name_of, "SKINS/PLAYER/%s_A.DTX" % name_of, "SKINS/PLAYER/%s.DTX" % name_of]))
	if figure:
		add_child(figure)
		give_gun(figure, whose.arsenal.held if whose.arsenal.held >= 0 else 13)
	return figure

## One step, sounding like what it lands on.
func footstep(at: Vector3, half: float, who: String, ignore: Node3D, volume: float, wet := false) -> void:
	if wet:
		_foot = not _foot
		sounds.play("SOUNDS/PLAYER/FOOTSTEPS/%sWATER1%s.WAV" % [who, "A" if _foot else "B"], at + Vector3.DOWN * half, volume, 25.0)
		return
	var hit := ray(at, at + Vector3.DOWN * (half + 0.6), ignore, WORLD)
	if hit.is_empty():
		return
	var kind := surface(hit)
	_foot = not _foot
	steps[kind] = steps.get(kind, 0) + 1
	var name_of: String = SURFACES[clampi(kind / 10 - 1, 0, SURFACES.size() - 1)]
	if who == "M" and name_of in ["STONE", "WOOD", "BUILDING", "TERRAIN"]: # a mech's foot raises dust
		effects.dust(hit.position, 1.3)
	for number: int in [2 if kind % 10 > 0 else 1, 1]:
		var path := "SOUNDS/PLAYER/FOOTSTEPS/%s%s%d%s.WAV" % [who, name_of, number, "A" if _foot else "B"]
		if sounds.has(path):
			sounds.play(path, at + Vector3.DOWN * half, volume, 25.0)
			return

## What was hit: 10 stone, 20 metal and so on, see material_library.gd.
func surface(hit: Dictionary) -> int:
	if hit.collider.has_meta(&"floors"):
		var floors: PackedByteArray = hit.collider.get_meta(&"floors")
		if hit.face_index >= 0 and hit.face_index < floors.size():
			return floors[hit.face_index]
	return 10

## The light on a thing standing somewhere, see BodyLight: the original's own
## rule. It adds up the lamps in reach and does not mind walls, so among lamps of
## many colours, or beside a room with other lamps, a body is lit white in a room
## whose walls are red. With "Models shaped by light" the light is held to the
## colour of the room, see held().
func light_at(place: Vector3) -> Color:
	var here := body_light.at(place)
	if not Settings.values.get("formed", true):
		return here
	return held(here, light.at(place, Settings.values.get("grounded", true)))

## A body's light "here", held to the colour of the baked light on the floor it
## stands on: the lamps threw that with the walls in their way, so it is the
## colour the room really has. Of each colour the body's light keeps no more,
## beside its strongest, than the floor's light has of it: white light in a red
## room turns red, and a light that agrees with the room, or a coloured lamp over
## a white floor, stays as it is. How bright the light is does not change.
static func held(here: Color, floor_light: Color) -> Color:
	var top := maxf(floor_light.r, maxf(floor_light.g, floor_light.b))
	if top <= ROOM_DARK:
		return here
	var most := maxf(here.r, maxf(here.g, here.b))
	var by := ROOM_COLOUR * smoothstep(ROOM_DARK, ROOM_LIT, top)
	return Color(minf(here.r, most * lerpf(1.0, floor_light.r / top, by)), minf(here.g, most * lerpf(1.0, floor_light.g / top, by)),
			minf(here.b, most * lerpf(1.0, floor_light.b / top, by)))

## The colour of a light without how bright it is. White for none at all.
static func hue(of: Color) -> Color:
	var top := maxf(of.r, maxf(of.g, of.b))
	return Color(of.r / top, of.g / top, of.b / top) if top > 0.001 else Color.WHITE

## The light that gives a body somewhere its shape, the key: [the way towards it,
## as long as the light is strong, its colour]. It stands where the lamps of the
## level are that shine on the place, the strong and the near ones first, as the
## shadow on the ground reaches away from them, and above the place between two
## alike, and it has their colour: a blue lamp counts as much as a white one, and
## lights blue. With none in sight it has the colour of the light round the place,
## see light_at, and comes from above and one side.
## Under a sun the sun itself is the key, see model.gdshader, and this one is only
## the lamps near, or the open sky above for whoever stands in the shade.
func key_at(place: Vector3) -> Array:
	var near := [] # [weight, lamp, light]
	for lamp: Array in _lamps.get(Vector2i(floori(place.x / LAMP_SQUARE), floori(place.z / LAMP_SQUARE)), []):
		var far: float = lamp[0].distance_to(place)
		if far >= lamp[1]:
			continue
		var shine: Color = lamp[3] if lamp.size() > 3 else Color.WHITE * lamp[2]
		var weight: float = maxf(shine.r, maxf(shine.g, shine.b)) * (1.0 - far / lamp[1]) * (1.0 - far / lamp[1])
		if lamp.size() > 5: # nothing beside or behind a lamp that shines one way
			var within: float = lamp[4].dot(lamp[0].direction_to(place))
			weight *= smoothstep(lamp[5] - KEY_CONE, lamp[5], within)
		if weight > 0.05:
			near.append([weight, lamp, shine])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var sum := Vector3.ZERO
	var color := Color.BLACK
	var weights := 0.0
	for one: Array in near.slice(0, 4):
		var from: Vector3 = one[1][0]
		# Lamps sit in their fittings: the last half metre to them is not looked at.
		if not can_see(place, from.move_toward(place, minf(0.5, from.distance_to(place) * 0.5))):
			continue
		sum += place.direction_to(from) * one[0]
		var shade: Color = one[2] / maxf(maxf(one[2].r, one[2].g), maxf(one[2].b, 0.001))
		color += shade * one[0]
		weights += one[0]
	var sure := 1.0 - exp(-weights / KEY_LAMPS)
	var about := hue(light_at(place)) # the colour of the light round the place
	var way := KEY_FROM.normalized()
	var strength := lerpf(KEY_DIM, KEY_FULL, sure)
	if sun_way != Vector3.ZERO:
		way = (Vector3.UP + sun_way * 0.6).normalized()
		strength = (0.0 if in_sun(place) else KEY_DIM) + KEY_FULL * KEY_BESIDE_SUN * sure
	if weights > 0.0:
		# Where lamps all round cancel one another, what is left of their ways points up.
		var from_lamps := (sum / weights + Vector3.UP * KEY_UP).normalized()
		way = (way * (1.0 - sure) + (from_lamps + Vector3(KEY_FROM.x, 0.0, KEY_FROM.z).normalized() * KEY_SIDE).normalized() * sure).normalized()
		color = about.lerp(color / maxf(maxf(color.r, color.g), maxf(color.b, 0.001)), sure) # the room's only as far as it is the light from above
	color = Color(color.r, color.g, color.b) if weights > 0.0 else about
	way.y = maxf(way.y, 0.2) # a lamp on the floor lights nobody from below
	return [way.normalized() * strength, color]

## Lights a model that stands somewhere and stays there: the room's light, and the key.
func light_up(view: ModelView, place: Vector3) -> void:
	view.set_light(light_at(place))
	if Settings.values.get("formed", true):
		var key := key_at(place)
		view.set_key(key[0], key[1])

## Prepares sounds and pictures of a fight before it starts.
func ready_effects(at: Vector3) -> void:
	effects.warm_up(at)
	for surface in ["STONE", "FLESH"]:
		for i in range(1, 6):
			var path := "SOUNDS/WEAPONS/IMPACTS/%s/IMPACT%d.WAV" % [surface, i]
			if sounds.has(path):
				sounds.stream(path)

func floor_below(at: Vector3, ignore: Node3D = null) -> Vector3:
	var hit := ray(at + Vector3.UP * 0.05, at + Vector3.DOWN * 40.0, ignore, WORLD)
	return hit.position if hit else at

func ray(from: Vector3, to: Vector3, ignore: Node3D = null, mask := WORLD | PEOPLE | PLAYERS) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, mask)
	if ignore is CollisionObject3D:
		q.exclude = [ignore.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)

func can_see(from: Vector3, to: Vector3) -> bool:
	return ray(from, to, null, WORLD).is_empty()

## True where the level's sun shines on a place: nothing stands between the two
## but the sky, which is a wall of the level like any other.
func in_sun(place: Vector3) -> bool:
	if sun_way == Vector3.ZERO:
		return false
	var hit := ray(place, place + sun_way * 300.0, null, WORLD)
	if hit.is_empty():
		return true
	var skies: PackedByteArray = hit.collider.get_meta(&"skies", PackedByteArray())
	return hit.face_index >= 0 and hit.face_index < skies.size() and skies[hit.face_index] != 0

## Which way the shadow of something falls that stands at "feet" and is "tall"
## metres high, and how long it is: away from the lamps of the level that shine
## on it, the strong and the near ones first. Nothing straight under a lamp,
## between two alike, or where none is in sight.
func shadow_way(feet: Vector3, tall: float) -> Vector3:
	var head := feet + Vector3.UP * tall * 0.7
	var near := [] # [weight, lamp]
	for lamp: Array in _lamps.get(Vector2i(floori(feet.x / LAMP_SQUARE), floori(feet.z / LAMP_SQUARE)), []):
		var from: Vector3 = lamp[0]
		var far := from.distance_to(head)
		if far >= lamp[1] or from.y < feet.y + tall * 0.5: # what shines from below throws no shadow on the ground
			continue
		var weight: float = lamp[2] * (1.0 - far / lamp[1]) * (1.0 - far / lamp[1])
		if weight > 0.05:
			near.append([weight, lamp])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var sum := Vector3.ZERO
	var weights := 0.0
	for one: Array in near.slice(0, 4):
		var from: Vector3 = one[1][0]
		# Lamps sit in their fittings: the last half metre to them is not looked at.
		if not can_see(head, from.move_toward(head, minf(0.5, from.distance_to(head) * 0.5))):
			continue
		var flat := Vector3(feet.x - from.x, 0.0, feet.z - from.z)
		var above := from.y - feet.y - tall
		var long := tall * 2.5 if above < 0.05 else minf(tall * flat.length() / above, tall * 2.5)
		sum += flat.normalized() * long * one[0]
		weights += one[0]
	return sum / weights if weights > 0.0 else Vector3.ZERO

## Loads what a weapon needs, so the first shot does not make the game stutter.
func ready_arm(id: int) -> void:
	if not Arms.has(id) or _rhythms.has(id):
		return
	rhythm(id)
	for name in ["FIRE", "IMPACT"]:
		if sounds.has(Arms.sound(id, name)):
			sounds.stream(Arms.sound(id, name))
	if Arms.of(id).has("shell"):
		models.kit("MODELS/PV_WEAPONS/%s.ABC" % Arms.of(id).shell)

## When a weapon's rounds leave during one firing animation.
func rhythm(id: int) -> Dictionary:
	if not _rhythms.has(id):
		var beat := {"length": 0.5, "times": PackedFloat32Array([0.0])}
		var kit := models.kit(Arms.view_model(id))
		var motion := kit.file.find("Fire") if kit else null
		if motion:
			beat.length = maxf(motion.seconds, 0.07)
			var times := PackedFloat32Array()
			for i in motion.times.size():
				if motion.cues[i].to_upper().begins_with("FIRE_KEY"):
					times.append(minf(motion.times[i], beat.length))
			if not times.is_empty():
				beat.times = times
		_rhythms[id] = beat
	return _rhythms[id]

## One pull of the trigger. Returns the bodies that were hit at once.
func fire(id: int, eye: Vector3, way: Vector3, muzzle: Vector3, by: Node3D, harm := 1.0, loose := 0.0) -> Array[Node3D]:
	var arm := Arms.of(id)
	var struck: Array[Node3D] = []
	if arm.is_empty():
		return struck
	var feel: bool = by is Player and Settings.values.get("weapon_feel", true)
	# The same sound many times a second is a drone: each shot a touch higher or lower.
	sounds.play(Arms.sound(id, "FIRE"), muzzle, 0.0, 60.0, _pitch.randf_range(0.96, 1.04) if feel else 1.0)
	if arm.kind == "shot":
		var shot := Shot.new()
		shot.launch(self, id, eye, scatter(way, loose), by, harm)
		_flash(id, muzzle, by)
		return struck
	var reach: float = arm.get("reach", 20000.0) * LevelBuilder.UNIT
	if arm.kind == "ray" and not arm.get("quiet", false) and not arm.has("beam"):
		_flash(id, muzzle, by)
	var rolled := false
	var lucky := false
	var crowned: Node3D
	var crowned_at := Vector3.ZERO
	for i in arm.get("pellets", 1):
		var to := eye + scatter(way, arm.get("spread", 0.0) + loose) * reach
		var hit := ray(eye, to, by)
		var end: Vector3 = hit.position if hit else to
		if ripples and arm.kind != "blade":
			ripples.cross(eye, end, 0.8 if arm.mech else 0.35)
		if arm.has("beam"):
			var start := muzzle
			if by is Player: # it leaves below the eye, so it does not fill the view
				var down: Vector3 = -by.camera.global_basis.y
				start = eye + way * minf(2.0, eye.distance_to(end) * 0.5) + down * 0.36 + by.camera.global_basis.x * 0.1
			effects.beam(start, end, arm.beam, arm.color)
			if by is Player:
				by.arsenal.light_up(arm.color, 2.0, 0.13)
			if hit:
				effects.beam_hit(hit.position, hit.normal, hit.collider is StaticBody3D and not hit.collider is Prop, hit.collider)
				sounds.play(Arms.sound(id, "IMPACT"), hit.position)
		elif arm.kind == "ray" and not arm.get("quiet", false) and not by is Player: # shots of others show their path
			effects.tracer(muzzle, end, arm.color, 0.005)
		elif arm.kind == "ray" and not arm.get("quiet", false) and feel and muzzle.distance_to(end) > OWN_STREAK * 2.0:
			# The player's own, from a little way before the gun: at the mouth it would fill the view.
			effects.tracer(muzzle + (end - muzzle).normalized() * OWN_STREAK, end, arm.color, 0.008 if arm.mech else 0.0028, 0.09)
		if hit.is_empty():
			continue
		var body: Node3D = hit.collider
		if body.has_method("hurt"):
			struck.append(body)
			var fought := fights(by, body)
			if fought and not rolled: # once for a pull, however many pellets it has
				rolled = true
				lucky = critical(by, id)
			var worth := harm_of(arm.damage * harm, by, lucky and fought)
			land(body, worth, hit.position, by, (end - eye).normalized(), worth * arm.get("pellets", 1))
			if lucky and fought and crowned == null:
				crowned = body
				crowned_at = hit.position
		if body is Fighter and body.machine and not arm.has("beam") and Settings.values.get("impacts", true):
			effects.sparks(hit.position, hit.normal, Color(1.0, 0.85, 0.5), 2.2) # armour answers with a shower of them
		if body is Fighter and not body.machine:
			effects.blood(hit.position, hit.normal)
			if i == 0:
				sounds.play_any("SOUNDS/WEAPONS/IMPACTS/FLESH/IMPACT", 5, hit.position, -4.0)
		elif not body is Player and not arm.has("beam"):
			var kind := 20 if body is Fighter else surface(hit) # only a machine comes here: its armour rings as metal
			var look := Looks.of(id)
			effects.bullet_hit(hit.position, hit.normal, kind, 0.35 if arm.mech else 0.16, body is StaticBody3D and not body is Prop and not arm.get("quiet", false), body)
			if look.has("burst") and i % 2 == 0:
				effects.show_picture(look.burst[0], effects._before(hit.position, look.burst[1]), look.burst[1], 0.8, 0.5)
			if i == 0:
				sounds.play_any("SOUNDS/WEAPONS/IMPACTS/%s/IMPACT" % IMPACTS[clampi(kind / 10 - 1, 0, IMPACTS.size() - 1)], 5, hit.position, -6.0)
	if not struck.is_empty() and arm.kind == "blade":
		sounds.play(Arms.sound(id, "IMPACT"), eye)
	if crowned:
		crown(by, crowned, crowned_at)
	return struck

## True when a hit of "by" on "body" is one in a fight the player is in: the
## player's on an enemy, or an enemy's on the player. Only those can be critical.
func fights(by: Node3D, body: Node3D) -> bool:
	if not is_instance_valid(by) or not is_instance_valid(body) or story.watching():
		return false
	if by is Player and body is Fighter:
		return body.mood != Fighter.Mood.DEAD and body.hates(by)
	return by is Fighter and body is Player and body.health > 0.0

## Throws the dice for one pull of a weapon by somebody in such a fight.
func critical(by: Node3D, id: int) -> bool:
	if not Settings.values.get("critical_hits", true) or Arms.of(id).get("quiet", false):
		return false
	if not _luck_ready: # from the game's own dice, so that a test that sets those knows what comes
		_luck_ready = true
		luck.seed = randi()
	return luck.randf() < (LUCK if by is Player else ENEMY_LUCK)

## What a hit is worth: more when it is a critical one.
static func harm_of(amount: float, by: Node3D, lucky: bool) -> float:
	return amount * ((CRITICAL if by is Player else ENEMY_CRITICAL) if lucky else 1.0)

## A shot or a blade lands on somebody, flying along "way". "whole" is what the
## whole pull of the weapon is worth when this is one pellet of several: whoever
## falls to it is shoved by all of it, with "Better weapon feel".
func land(body: Node3D, amount: float, at: Vector3, by: Node3D, way: Vector3, whole := 0.0) -> void:
	if not body is Fighter:
		body.hurt(amount, at, by)
		return
	var lived: bool = body.mood != Fighter.Mood.DEAD
	body.struck(amount, at, by, way)
	if lived:
		body.shove(way, maxf(whole, amount))

## What a critical hit brings besides its harm: health for whoever fired, the
## original's sound, a violet burst where it landed, and for the player the
## original's line, or a jolt when it was the player who took it.
func crown(by: Node3D, body: Node3D, at: Vector3) -> void:
	criticals += 1
	if is_instance_valid(by) and by.health > 0.0:
		var full: float = by.most if by is Player else by.full
		by.health = maxf(by.health, minf(by.health + full * CRITICAL_HEALS, full))
	sounds.play(CRITICAL_SOUND)
	effects.critical(at, 2.4 if mechs else 1.0, VIOLET)
	if by is Player and by.hud:
		var line := texts.line(CRITICAL_LINE)
		by.hud.tell(line if line != "" else "CRITICAL HIT!", 1.6)
		if Settings.values.get("weapon_feel", true):
			by.hud.critical()
	elif body is Player and body.hud:
		body.hud.pain(0.25)
		body.shake(0.5)

## The flash of a shot, in its weapon's own look where it has one.
func _flash(id: int, muzzle: Vector3, by: Node3D) -> void:
	var look := Looks.of(id)
	if look.is_empty():
		effects.flash(muzzle, Arms.of(id).color, 0.12)
	else:
		effects.muzzle(muzzle, look, by is Player)
		if by is Player and by.arsenal and look.has("lamp"):
			by.arsenal.light_up(look.lamp[0], look.get("hand", 1.0), look.lamp[2])

## Light in the eyes of a player near a burst.
func glare(at: Vector3, color: Color) -> void:
	for one in get_tree().get_nodes_in_group("player"):
		if one is Player and one.hud:
			var eye: Vector3 = one.camera.global_position
			var share := 1.0 - smoothstep(8.0, 32.0, eye.distance_to(at))
			if share <= 0.0:
				continue
			# A burst is wide: a pillar in between does not hide its light.
			var near_it := at.move_toward(eye, minf(1.0, eye.distance_to(at) * 0.5))
			var aside := (at - eye).cross(Vector3.UP).normalized() * 1.5
			for spot: Vector3 in [near_it, near_it + aside, near_it - aside, near_it + Vector3.UP * 1.5]:
				if can_see(eye, spot):
					one.hud.glare(Color(color, color.a * share))
					break

static func scatter(way: Vector3, amount: float) -> Vector3:
	if amount <= 0.0:
		return way
	var side := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
	var turn := randf() * TAU
	var off := sqrt(randf()) * amount
	return (way + side * cos(turn) * off + side.cross(way) * sin(turn) * off).normalized()

## Hurts everything near a blast that is not behind cover, less at the edge,
## and throws it, if the player wants blasts to have force.
func blast(at: Vector3, radius: float, damage: float, by: Node3D, spared: Node3D) -> void:
	var force := clampf(radius * FORCE, 4.0, 14.0) if Settings.values.get("blast_force", true) else 0.0
	for thing: Node3D in get_tree().get_nodes_in_group("hurtable"):
		if thing.is_queued_for_deletion() or thing == spared and force <= 0.0:
			continue
		if thing == by and by is Fighter and Repairs.on(): # the original's bosses blew themselves up with their own rockets
			continue
		var place: Vector3 = thing.middle() if thing.has_method("middle") else thing.global_position
		var away := place.distance_to(at)
		# Its own body must not count as cover: the way leads to its middle.
		if away < radius and (thing is Breakable or ray(at, place, thing, WORLD).is_empty()):
			if thing != spared: # whatever the shot struck has been hurt by it already
				thing.hurt(damage * (1.0 - away / radius), at, by)
			if force > 0.0 and thing.has_method("push"):
				thing.push(_thrown_way(at, place), force * (1.0 - away / radius))
	if force <= 0.0:
		return
	effects.blow(at, radius, force)
	for group: String in ["people", "loose"]: # the dead, and what lies about
		for thing: Node3D in get_tree().get_nodes_in_group(group):
			if thing.is_queued_for_deletion() or thing.is_in_group("hurtable"):
				continue
			var away := thing.global_position.distance_to(at)
			if away < radius and ray(at, thing.global_position, thing, WORLD).is_empty():
				thing.push(_thrown_way(at, thing.global_position), force * (1.0 - away / radius))

## The way a blast throws something: away from it and a little up, so that it
## leaves the ground.
static func _thrown_way(at: Vector3, place: Vector3) -> Vector3:
	var away := place - at
	if away.length() < 0.05:
		away = Vector3.UP
	return (away.normalized() + Vector3.UP * 0.5).normalized()

func nearest_in_view(from: Vector3, way: Vector3, by: Node3D) -> Node3D:
	var best: Node3D
	var score := 0.94
	for thing: Node3D in get_tree().get_nodes_in_group("people"):
		if thing == by or thing.health <= 0.0 or (by is Fighter and not by.hates(thing)):
			continue
		var fit := way.dot((thing.global_position - from).normalized())
		if fit > score and can_see(from, thing.global_position):
			score = fit
			best = thing
	return best

## A loud noise wakes everyone near.
func noise(at: Vector3, by: Node3D) -> void:
	for thing: Fighter in get_tree().get_nodes_in_group("people"):
		thing.hear(at, by)

func leave_crumb(at: Vector3) -> void:
	if trail.is_empty() or trail[-1].distance_to(at) > 1.0:
		trail.append(at)
		if trail.size() > CRUMBS:
			trail.remove_at(0)

func drop(id: int, at: Vector3) -> void:
	var gift := Pickup.new()
	if gift.setup({"class": "WeaponPowerup", "WeaponType": float(id), "Ammo": maxf(Arms.of(id).ammo * 0.4, 1.0)}, self):
		gift.dropped = true
		add_child(gift)
		gift.global_position = at
		gift.settle(self)
	else:
		gift.free()
