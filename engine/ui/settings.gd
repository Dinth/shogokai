class_name Settings
extends RefCounted
## The player's own choices, kept in a file between games.

static var place := "user://settings.cfg" ## tests use their own file
const QUALITY: PackedStringArray = ["Low", "Medium", "High"]
## Ways to smooth the edges in the picture. TAA is the one the game was tuned with.
const SMOOTHING: PackedStringArray = ["Off", "FXAA", "SMAA", "TAA", "MSAA 2x", "MSAA 4x", "MSAA 8x", "1.5x picture"]
const TAA := 3
## With "Lamp glow" on: how bright a thing must be to shine past its edges, and
## how much. Set by eye so that lamp faces and lit windows do and sand does not.
const GLOW_FROM := 0.35
const GLOW_STRENGTH := 1.0
const LARGER := 7 ## the picture is drawn half as large again and brought down to the screen
## How hard the game is. The original asked before a new game, in these four steps. What each does was measured
## there by playing it, against the troopers of 26_TRAM: a bullet of theirs took about 15, 22, 30 and 43 from
## the player's health and armour, and one of them fell to 2, 4 or 5, 6 to 8 and 9 to 11 pistol shots in the chest.
## HITS is how much of an enemy's hit lands on the player and TOUGH how many times its strength an enemy has,
## both against Normal. Only troopers were measured: mechs, vehicles and the bosses take the same steps here.
const DIFFICULTY: PackedStringArray = ["Easy", "Normal", "Hard", "Madness"]
const HITS := [0.7, 1.0, 1.35, 1.95]
const TOUGH := [0.45, 1.0, 1.6, 2.4]
const NORMAL := 1
## Every choice with what it starts as.
const FIRST := {
	"sound": 100.0, "effects": 100.0, "music": 70.0, ## loudness in percent
	"mouse": 100.0, "invert": false, "view": 90.0, ## degrees across a 4:3 screen
	"fullscreen": false, "vsync": true, "quality": 2, "bright": 100.0,
	"smoothing": TAA, ## which of SMOOTHING
	"bugfixes": true, ## faults of the original game put right, see Repairs
	## What the original never showed, each with its own switch.
	"sharp": true, ## enlarged pictures kept firm, finer grain, a sharpening of the whole view
	"aftermath": true, ## what a blast leaves: a scorched floor, rubble, smoke, a shaken view
	"splashes": true, ## water answers whoever steps in and whatever is shot into it
	"smooth": true, ## model shading worked out from the shapes, see ModelLibrary
	"grounded": true, ## people and things take the room's light smoothly and have a soft shadow under them
	"formed": true, ## a light of their own gives people and things their shape, see Stage.key_at
	"impacts": true, ## hits show on bodies, bullet marks show indoors, what breaks falls to pieces
	"round": true, ## pipes, columns and arches of the levels are lit as round, see Rounding
	"soft_light": true, ## the light stored in the levels is read with a soft curve between its dots
	"flash_shadows": true, ## the light of a shot or a blast throws shadows
	"shafts": true, ## lamps and the sun light the haze, and smoke is a cloud that takes light
	"dust": true, ## dust under feet, smoke from what is badly hit, wrecks that burn, air that wavers over fire
	"glow": true, ## lamps, lit windows, flames and flashes shine a little beyond their edges
	"haze": true, ## far things fade into the sky's colour out of doors; mist lies over water and in pits
	"sun_beams": true, ## the sun's light streams past whatever stands before it
	"enlarged": false, ## the game's pictures drawn four times as large by a program the player fetches, see Enlarger
	## What the original never did in a fight, each with its own switch.
	"hit_places": true, ## where a shot lands decides how much it hurts and how the body gives
	"blast_force": true, ## a blast throws whoever and whatever is near it
	"tactics": true, ## enemies mind their friends, duck and use cover, see Tactics
	"weapon_feel": true, ## a shot kicks the view and the weapon, leaves a streak and widens the aim point; a hit and a kill show and tick; a hit rocks a body and the last one shoves it
	"critical_hits": true, ## now and then a hit strikes far harder and gives health back, as in the original: see Stage
	"trample": true, ## a mech treads down people on foot, as in the original: see Player
	"difficulty": NORMAL, ## which of DIFFICULTY
}
const GRAPHICS: PackedStringArray = ["sharp", "aftermath", "splashes", "smooth", "grounded", "formed", "impacts", "round", "soft_light", "flash_shadows", "shafts", "dust", "glow", "haze", "sun_beams", "enlarged"] ## those on their own page of the menu
const GAMEPLAY: PackedStringArray = ["difficulty", "hit_places", "blast_force", "tactics", "weapon_feel", "critical_hits", "trample"] ## and those on theirs
const BUSES := {"sound": "Master", "effects": "Effects", "music": "Music"}
## What can be put on other keys, in the order the menu lists it.
const ACTIONS := {
	"move_forward": "Forward", "move_back": "Back", "move_left": "Left", "move_right": "Right",
	"jump": "Jump, swim up", "crouch": "Crouch, dive", "walk": "Walk slowly", "objectives": "Read objectives",
	"fire": "Fire", "zoom": "Zoom",
	"last_weapon": "Weapon held before", "weapon_11": "Mech weapon 11", "weapon_12": "Mech weapon 12",
}

static var values: Dictionary = FIRST.duplicate()
static var keys := {} ## action to InputEvent, only for those the player changed
static var _lent := {} ## choices changed for this run only: each with what is saved in its place
static var _air: Environment

## How much of an enemy's hit lands on the player, by the difficulty chosen.
static func hits() -> float:
	return HITS[clampi(int(values.get("difficulty", NORMAL)), 0, HITS.size() - 1)]

## How many times its strength an enemy of the player has, by the difficulty chosen.
static func tough() -> float:
	return TOUGH[clampi(int(values.get("difficulty", NORMAL)), 0, TOUGH.size() - 1)]

## Settings and progress from before the project was called ShogoKai.
static func _bring_along() -> void:
	var old := OS.get_data_dir().path_join("godot/app_userdata/Meridian")
	for one in ["settings.cfg", "progress.cfg"]:
		if not FileAccess.file_exists("user://" + one) and FileAccess.file_exists(old.path_join(one)):
			DirAccess.copy_absolute(old.path_join(one), ProjectSettings.globalize_path("user://" + one))

static func open() -> void:
	_bring_along()
	values = FIRST.duplicate()
	keys = {}
	_lent = {}
	var file := ConfigFile.new()
	if file.load(place) == OK:
		for id: String in FIRST:
			var value: Variant = file.get_value("settings", id, FIRST[id])
			if typeof(value) == typeof(FIRST[id]):
				values[id] = value
		values.quality = clampi(values.quality, 0, QUALITY.size() - 1)
		values.smoothing = clampi(values.smoothing, 0, SMOOTHING.size() - 1)
		values.difficulty = clampi(values.difficulty, 0, DIFFICULTY.size() - 1)
		for action: String in ACTIONS:
			var code: Variant = file.get_value("keys", action, 0)
			if code is int and code != 0:
				keys[action] = _event(code)
	for action: String in ACTIONS:
		_bind(action)
	for id: String in BUSES:
		if AudioServer.get_bus_index(BUSES[id]) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, BUSES[id])
		_loudness(id)
	show_sharpness()
	show_smoothing()

static func save() -> void:
	var file := ConfigFile.new()
	for id: String in values:
		file.set_value("settings", id, _lent.get(id, values[id]))
	for action: String in keys:
		file.set_value("keys", action, _code(keys[action]))
	file.save(place)

## Changes one choice for this run of the game: it counts at once, and what
## the player chose before is what is saved. An option given when the game was
## started is not the player's choice. A choice made after it counts as one.
static func lend(id: String, value: Variant) -> void:
	var saved: Variant = _lent.get(id, values[id])
	put(id, value)
	_lent[id] = saved

## Changes one choice. It counts at once.
static func put(id: String, value: Variant) -> void:
	_lent.erase(id)
	values[id] = value
	if BUSES.has(id):
		_loudness(id)
	elif id in ["fullscreen", "vsync"]:
		show_window()
	elif id in ["sharp", "soft_light"]:
		show_sharpness()
	elif id == "smoothing":
		show_smoothing()
	elif _air:
		show_picture(_air)

static func _loudness(id: String) -> void:
	var bus := AudioServer.get_bus_index(BUSES[id])
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(values[id] / 100.0, 0.0001)))
	AudioServer.set_bus_mute(bus, values[id] <= 0.0)

## How far the view turns for each step of the mouse, sideways and up.
static func turn() -> Vector2:
	var by: float = Player.LOOK * values.mouse / 100.0
	return Vector2(by, -by if values.invert else by)

## Height of the view in degrees. The slider counts as the original did: across a 4:3 screen.
static func view() -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(values.view) * 0.5) * 0.75))

# Keys

## Keys are kept as positive numbers and mouse buttons as negative ones.
static func _event(code: int) -> InputEvent:
	if code < 0:
		var button := InputEventMouseButton.new()
		button.button_index = -code as MouseButton
		return button
	var key := InputEventKey.new()
	key.physical_keycode = code as Key
	return key

static func _code(event: InputEvent) -> int:
	return -event.button_index if event is InputEventMouseButton else event.physical_keycode

static func _bind(action: String) -> void:
	if not InputMap.has_action(action):
		return
	InputMap.action_erase_events(action)
	if keys.has(action):
		InputMap.action_add_event(action, keys[action])
	else:
		for code: int in Player.first_keys(action):
			InputMap.action_add_event(action, _event(code))

## Puts an action on a key or button and takes that key away from any other action.
## Returns false for what the game itself needs.
static func rebind(action: String, event: InputEvent) -> bool:
	var wanted := 0
	if event is InputEventKey:
		wanted = event.physical_keycode
		if wanted in [0, KEY_ESCAPE, KEY_ENTER] or wanted >= KEY_0 and wanted <= KEY_9:
			return false
	elif event is InputEventMouseButton:
		wanted = -event.button_index
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			return false
	else:
		return false
	for other: String in ACTIONS:
		if other == action:
			continue
		for had in InputMap.action_get_events(other):
			if _code(had) == wanted:
				InputMap.action_erase_event(other, had)
				if InputMap.action_get_events(other).is_empty(): # swap, so nothing is left without a key
					keys[other] = InputMap.action_get_events(action)[0]
					InputMap.action_add_event(other, keys[other])
				else:
					keys[other] = InputMap.action_get_events(other)[0]
	keys[action] = _event(wanted)
	_bind(action)
	return true

static func reset_keys() -> void:
	keys = {}
	for action: String in ACTIONS:
		_bind(action)

static func key_name(action: String) -> String:
	var names: PackedStringArray = []
	for event in InputMap.action_get_events(action):
		if event is InputEventMouseButton:
			names.append({1: "Left mouse", 2: "Right mouse", 3: "Middle mouse"}.get(event.button_index, "Mouse %d" % event.button_index))
		else:
			var label := DisplayServer.keyboard_get_label_from_physical(event.physical_keycode) if DisplayServer.get_name() != "headless" else event.physical_keycode as Key
			names.append(OS.get_keycode_string(label if label != 0 else event.physical_keycode))
	return " or ".join(names)

# Picture

static func show_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var now := DisplayServer.window_get_mode()
	var full := now in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	if values.fullscreen != full: # leave the window alone when nothing changes
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if values.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if values.vsync else DisplayServer.VSYNC_DISABLED)

## Tells the shaders and the sharpening of the whole view whether "sharp" is on.
static func show_sharpness() -> void:
	RenderingServer.global_shader_parameter_set(&"crisp", 1.0 if values.sharp else 0.0)
	RenderingServer.global_shader_parameter_set(&"soft_light", 1.0 if values.soft_light else 0.0)
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	var pass_over := tree.root.get_node_or_null(^"Sharpening")
	if pass_over == null and values.sharp and DisplayServer.get_name() != "headless":
		tree.root.add_child.call_deferred(sharpening())
	elif pass_over:
		pass_over.visible = values.sharp

## Smooths the edges in a view the way the player chose: the game's own view
## when none is given.
static func show_smoothing(view: Viewport = null) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if view == null and tree:
		view = tree.root
	if view == null:
		return
	var way: int = values.smoothing
	view.use_taa = way == TAA
	view.screen_space_aa = [Viewport.SCREEN_SPACE_AA_DISABLED, Viewport.SCREEN_SPACE_AA_FXAA, Viewport.SCREEN_SPACE_AA_SMAA][way if way < 3 else 0]
	view.msaa_3d = {4: Viewport.MSAA_2X, 5: Viewport.MSAA_4X, 6: Viewport.MSAA_8X}.get(way, Viewport.MSAA_DISABLED)
	view.scaling_3d_scale = _scale()
	var pass_over := view.get_node_or_null(^"Sharpening")
	if pass_over:
		(pass_over.get_child(0).material as ShaderMaterial).set_shader_parameter("amount", _sharpening())

## How many dots a view is drawn with. Menus, the display in play and all that
## is written are laid out on a screen of 1600 by 900 dots and stretched to the
## real one (see project.godot), so a view's own count of them is not its size.
static func dots(view: Viewport) -> Vector2i:
	return Vector2i((view.get_visible_rect().size * view.get_stretch_transform().get_scale()).round())

## How large the level is drawn, as a share of the screen.
static func _scale() -> float:
	return [0.75, 1.0, 1.0][values.quality] * (1.5 if values.smoothing == LARGER else 1.0)

## How much the finished view is sharpened: most where the smoothing softens
## what lies between the edges as well.
static func _sharpening() -> float:
	return 0.45 if values.smoothing == TAA else 0.35 if values.smoothing == 1 else 0.25

## A pass over the finished view of the level, below everything written or drawn
## on top of it. Smoothing the edges, as the picture needs, also softens what
## lies between them; this gives that back.
static func sharpening() -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.name = "Sharpening"
	layer.layer = -1
	var all := ColorRect.new()
	all.set_anchors_preset(Control.PRESET_FULL_RECT)
	all.mouse_filter = Control.MOUSE_FILTER_IGNORE
	all.material = ShaderMaterial.new()
	all.material.shader = preload("res://engine/ui/sharpen.gdshader")
	all.material.set_shader_parameter("amount", _sharpening())
	layer.add_child(all)
	return layer

## High is the full picture. Medium leaves out the costly light bounces, Low also
## the haze, mirror images and corner shadows, and draws fewer dots.
static func show_picture(air: Environment) -> void:
	_air = air
	var level: int = values.quality
	air.sdfgi_enabled = level >= 2
	air.ssil_enabled = level >= 2
	air.ssr_enabled = level >= 1
	air.ssao_enabled = level >= 1
	air.volumetric_fog_enabled = level >= 1
	# "Lamp glow": what shines brightest in the view spreads a little past its edges.
	var glow: bool = values.get("glow", true)
	air.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE if glow else Environment.GLOW_BLEND_MODE_SOFTLIGHT
	air.glow_hdr_threshold = GLOW_FROM if glow else 1.0
	air.glow_intensity = GLOW_STRENGTH if glow else 0.8
	air.adjustment_enabled = values.bright != 100.0
	air.adjustment_brightness = values.bright / 100.0
	RenderingServer.directional_shadow_atlas_set_size([2048, 4096, 8192][level], true)
	var soft: int = [RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][level]
	RenderingServer.directional_soft_shadow_filter_set_quality(soft)
	RenderingServer.positional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][level])
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root:
		tree.root.scaling_3d_scale = _scale()
		tree.root.positional_shadow_atlas_size = [2048, 4096, 8192][level]
