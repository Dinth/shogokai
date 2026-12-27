class_name Effects
extends Node3D
## Flashes, tracers, bullet marks, sparks, smoke and explosions. All pictures are
## generated here, except bullet marks, which come from the user's files.

const MAX_MARKS := 60
const MAX_SCORCHES := 24
const RUBBLE := 7 ## pieces thrown by one blast
const MAX_PIECES := 140 ## loose pieces lying about at one time; what breaks after that only sparks
const SHADOWED := 2 ## lights of shots and blasts that throw shadows at one time
const SHADOWS_TO := 35.0 ## metres from the eye beyond which they throw none
const FLASH_HAZE := 40.0 ## how much more of the haze and the smoke a shot or a blast lights, as LevelBuilder.HALO for lamps
const THICK := 4.0 ## how thick a cloud of smoke gets: enough to dim what is behind it
const CLOUDS := 10 ## clouds of smoke that take light, at one time
const FIRES := 6 ## wrecks burning at one time
const SPATTERS := 3 ## pictures of blood on a wall, drawn once

var _materials: MaterialLibrary
var _files: GameFiles
var _marks: Array[Node3D] = []
var light: FloorLight ## the baked light of the level, for what is drawn without it
var pieces := 0 ## loose pieces now in the level
var _mark_materials := {} ## one for each picture of a mark laid as a flat piece
var _mark_sheet: PlaneMesh
var _piece_kinds := {} ## meshes and materials of what breaks off
var _tones := {} ## the main colour of each picture asked about
var _soft: GradientTexture2D
var _star := _draw_star()
var _films := {} ## frames of the animated pictures
var _mark_pictures := {} ## bullet marks and beams
var _bursts := {} ## [process material, mesh] of each kind of burst
var _kept: Array[Material] = [] ## never shown; they keep the shaders loaded
var _scorches: Array[Node3D] = []
var _scorch_look: StandardMaterial3D ## of every flat scorch patch
var _clouds := {} ## [process material, mesh] of each kind of smoke
var _trails := {} ## the smoke of all trails of one size, as one set of particles
var laid := 0 ## puffs of trail smoke so far
var _dice := RandomNumberGenerator.new() ## its own, so what is only for show never changes the luck of a fight
var _rubble: Array = [] ## the mesh, shape and material of a piece, built once
var _ripple: GradientTexture2D
var _warming := false
var casting := 0 ## lights of shots and blasts throwing shadows now
var clouds := 0 ## clouds of smoke that take light, now
var _billows: NoiseTexture3D ## where a cloud of smoke is thick and where thin
var fires := 0 ## wrecks burning now
var _flames := {} ## [process material, mesh] of the flames of each size
var _tongue: Array = [] ## the game's picture of a flame made fit to be added to the view, or null; made once
static var _spatters := {} ## the pictures of blood, drawn once for all levels
var _heat: ShaderMaterial ## hot air that makes the view waver
var _heat_sheet: QuadMesh
static var _burnt: Array[ImageTexture] = [] ## a scorch mark as a picture, and as what it leaves of the light; drawn once

func _init(files: GameFiles, materials: MaterialLibrary) -> void:
	_files = files
	_materials = materials
	_soft = GradientTexture2D.new()
	_soft.fill = GradientTexture2D.FILL_RADIAL
	_soft.fill_from = Vector2(0.5, 0.5)
	_soft.fill_to = Vector2(1.0, 0.5)
	_soft.gradient = Gradient.new()
	_soft.gradient.set_color(0, Color.WHITE)
	_soft.gradient.set_color(1, Color(1, 1, 1, 0))
	_soft.gradient.add_point(0.4, Color(1, 1, 1, 0.45))

## Shows every effect once, out of sight, while the level loads. Otherwise the
## first shot of a fight would make the game stutter.
func warm_up(at: Vector3) -> void:
	_warming = true
	for additive in [true, false]:
		for textured in [true, false]:
			for way in [Vector3.UP, Vector3.ZERO]:
				var keep := _make_burst(Vector3.UP, Color.WHITE, 0.1, 1.0, way, 1.0, 180.0, additive)
				_kept.append(keep[0])
				_kept.append(keep[1].material)
			var m := _glow_material(Color.WHITE, 1.0, additive)
			if textured:
				m.albedo_texture = _star
			m.get_rid()
			_kept.append(m)
	flash(at, Color.WHITE, 0.1)
	tracer(at, at + Vector3.RIGHT, Color.WHITE, 0.01)
	beam(at, at + Vector3.RIGHT, Color.RED, Color.RED)
	sparks(at, Vector3.UP, Color.WHITE)
	blood(at, Vector3.UP)
	for i in SPATTERS: # drawn behind the loading screen, not at the first shot that draws blood
		_mark_pictures["BLOOD%d" % i] = _spatter_picture("BLOOD%d" % i)
	mark(at, Vector3.UP, 0.1)
	explosion(at, 0.5, Color.WHITE)
	explosion(at, 0.5, Color.WHITE, true)
	for look: Dictionary in Looks.table.values():
		muzzle(at, look, false)
		blast(at, 0.5, Color.WHITE, look)
		for kind: String in ["ball", "burst"]:
			if look.has(kind):
				show_picture(look[kind][0], at, 0.1, 0.1)
	bullet_hit(at, Vector3.UP, 10, 0.1)
	_burn(at, Vector3.UP, 0.5)
	_throw_rubble(at, Vector3.UP, 0.5)
	smoke(at, 0.5, 0.5)
	dust(at, 0.5)
	for size: float in [0.5, 1.0]:
		var flames := _flame_kind(size)
		_kept.append(flames[0])
		_kept.append(flames[1].material)
	trail(at, at + Vector3.UP, 0.12)
	trail(at, at + Vector3.UP, 0.4)
	splash(at, 0.5)
	for glass: bool in [false, true]:
		debris(Transform3D(Basis.IDENTITY, at), Vector3.ONE * 0.2, Color.GRAY, glass, 1)
	_warming = false

func _glow_material(color: Color, energy: float, additive := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	m.disable_fog = additive # or the haze before it is added once more over the whole square of every spark and flame
	m.albedo_color = Color(color.r * energy, color.g * energy, color.b * energy, 1.0)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _light(at: Vector3, color: Color, energy: float, reach: float, seconds: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = color
	lamp.light_energy = energy
	lamp.omni_range = reach
	live(lamp)
	add_child(lamp)
	lamp.global_position = at
	_cast(lamp)
	var fade := lamp.create_tween()
	fade.tween_property(lamp, "light_energy", 0.0, seconds)
	fade.tween_callback(lamp.queue_free)

## Lets the light of a shot or a blast throw shadows: people and crates stand
## out dark on the wall behind them for as long as it lasts. Each such light
## has the level drawn once more from where it is, so only the first few near
## the eye do, and none at the lowest picture quality.
func _cast(lamp: OmniLight3D) -> void:
	if _warming or casting >= SHADOWED or not Settings.values.get("flash_shadows", true) or Settings.values.quality < 1:
		return
	var eye := get_viewport().get_camera_3d() if is_inside_tree() else null
	if eye and eye.global_position.distance_to(lamp.global_position) > SHADOWS_TO:
		return
	# A blast lies on the ground or the wall it struck, where half of its light would be lost in the surface.
	var by := _surface_near(lamp.global_position, 0.25)
	if by:
		lamp.global_position = by.position + by.normal * 0.25
	lamp.shadow_enabled = true
	lamp.shadow_blur = 2.0
	lamp.light_size = 0.15
	casting += 1
	lamp.tree_exiting.connect(func() -> void: casting -= 1)

## Walls take the light of a shot at full strength, not as one of the baked lamps.
static func live(lamp: OmniLight3D) -> void:
	lamp.light_specular = PulsingLamp.LIVE
	lamp.omni_attenuation = 0.4
	if Settings.values.get("shafts", true):
		lamp.light_volumetric_fog_energy = FLASH_HAZE

func _film(path: String) -> Dictionary:
	if not _films.has(path):
		_films[path] = _materials.film(path) if path != "" and _files.has(path) else {"frames": []}
	return _films[path]

## A picture that always faces the eye and plays its frames once, growing from
## `first` to its full size. Returns null when the user's files lack it.
func show_picture(path: String, at: Vector3, size: float, seconds: float, first := 1.0, tint := Color.WHITE, glows := false, spin := false) -> MeshInstance3D:
	var film := _film(path)
	if film.frames.is_empty():
		return null
	var m := _glow_material(tint, 1.4 if glows else 1.2, glows or film.solid)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.albedo_texture = film.frames[0]
	var card := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	card.mesh = quad
	card.material_override = m
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(card)
	card.global_position = at
	if spin:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
		var eye := get_viewport().get_camera_3d()
		if eye:
			card.global_basis = eye.global_basis * Basis(Vector3.BACK, randf() * TAU)
	if seconds <= 0.0:
		return card
	var life := card.create_tween().set_parallel()
	var last: int = film.frames.size() - 1
	if last > 0:
		life.tween_method(func(i: float) -> void: m.albedo_texture = film.frames[mini(int(i), last)], 0.0, last + 0.99, seconds)
	if first != 1.0:
		card.scale = Vector3.ONE * first
		life.tween_property(card, "scale", Vector3.ONE, seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	life.tween_property(m, "albedo_color:a", 0.0, seconds * 0.4).set_delay(seconds * 0.6)
	life.chain().tween_callback(card.queue_free)
	return card

## The flame and light at a gun's mouth.
func muzzle(at: Vector3, look: Dictionary, near_eye: bool) -> void:
	if look.has("muzzle"):
		var eye := get_viewport().get_camera_3d()
		var size: float = look.muzzle[1]
		if near_eye and eye: # sized by the share of the view it fills
			size *= 2.0 * tan(deg_to_rad(eye.fov) * 0.5) * maxf(-(eye.global_transform.affine_inverse() * at).z, 0.05)
		show_picture(look.muzzle[0], at, size, look.muzzle[2], 1.0, Color.WHITE, true, true)
	if look.has("lamp"):
		_glow(at, look.lamp[0], 5.0, look.lamp[1], 0.0, look.lamp[2], 0.05)

## A place nearer the eye, so a picture is not cut by the wall it stands at.
func _before(at: Vector3, size: float) -> Vector3:
	var eye := get_viewport().get_camera_3d()
	if eye == null:
		return at
	return at.move_toward(eye.global_position, minf(size * 0.5, at.distance_to(eye.global_position) * 0.4))

## A shell of energy or fire that swells and fades.
func _dome(at: Vector3, radius: float, dome: Array) -> void:
	var film := _film(dome[0])
	if film.frames.is_empty():
		return
	var shape := SphereMesh.new()
	shape.radius = 1.0
	shape.height = 2.0
	shape.radial_segments = 48
	shape.rings = 24
	var c: Color = dome[3]
	var m := _glow_material(c, 1.5)
	m.albedo_texture = film.frames[0]
	m.uv1_scale = Vector3(3.0, 1.0, 1.0)
	m.proximity_fade_enabled = true # no hard edge where it meets a wall
	m.proximity_fade_distance = 0.25
	m.albedo_color.a = 0.8
	var shell := MeshInstance3D.new()
	shell.mesh = shape
	shell.material_override = m
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shell)
	shell.global_position = at
	shell.scale = Vector3.ONE * radius * 0.12
	shell.rotation = Vector3(randf_range(-0.4, 0.4), randf() * TAU, 0.0)
	var life := shell.create_tween().set_parallel()
	life.tween_property(shell, "scale", Vector3.ONE * radius, dome[2]).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	life.tween_property(shell, "rotation:y", shell.rotation.y + 1.2, dome[2])
	life.tween_property(m, "albedo_color:a", 0.0, dome[2] * 0.6).set_delay(dome[2] * 0.4)
	life.chain().tween_callback(shell.queue_free)

## A flat ring that races outward over the ground.
func _disc(at: Vector3, disc: Array) -> void:
	var card := show_picture(disc[0], at, disc[1], 0.9, 0.03, Color.WHITE, true)
	if card:
		var m: StandardMaterial3D = card.material_override
		m.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
		card.rotation.x = -PI * 0.5

## A shot bursts: fireball, dome, ring, light and sparks as its weapon has them.
func blast(at: Vector3, radius: float, color: Color, look: Dictionary) -> void:
	if look.has("ring"):
		show_picture(look.ring[0], _before(at, look.ring[1]), look.ring[1], 0.4, 0.15, Color.WHITE, true)
	if look.has("cloud"):
		show_picture(look.cloud[0], _before(at, look.cloud[1]), look.cloud[1], 0.9, 0.5)
		_burst(at, Vector3.UP, Color(0.09, 0.085, 0.08), 14, radius * 0.3, 1.8, radius * 0.4, Vector3.UP * 0.8, 1.0, 180.0, false)
	if look.has("dust"):
		_burst(at, Vector3.UP, Color(0.55, 0.57, 0.55), 12, radius * 0.22, 1.1, radius * 0.5, Vector3.UP * 0.4, 1.0, 180.0, false)
	if look.has("dome"):
		_dome(at, radius * look.dome[1], look.dome)
		for i in range(1, look.get("waves", 1)):
			get_tree().create_timer(i * 0.9, false).timeout.connect(_dome.bind(at, radius * look.dome[1], look.dome))
	if look.has("after"):
		_glow(at, look.after[0], 5.0, look.after[1], 0.15, look.after[2] * 0.6, look.after[2] * 0.4)
	if look.has("disc"):
		_disc(at, look.disc)
	_glow(at, color.lerp(Color.WHITE, 0.4), 5.0, maxf(radius * 1.6, 4.0), 0.05, 0.2, 0.35)
	for one: Color in look.get("sparks", [color.lerp(Color.WHITE, 0.5)]):
		_burst(at, Vector3.UP, one, 22, 0.09, 0.9, radius * 1.6, Vector3.DOWN * 3.0, 4.0)
	aftermath(at, radius * 0.45, look.has("cloud") or look.has("dust"))

## A star of light at a gun's mouth.
func flash(at: Vector3, color: Color, size: float) -> void:
	var eye := get_viewport().get_camera_3d()
	var seen := size * 2.2
	if eye: # close to the eye it would fill the view
		seen = minf(seen, eye.global_position.distance_to(at) * 0.55)
	var star := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * seen * randf_range(0.85, 1.15)
	var m := _glow_material(color.lerp(Color.WHITE, 0.3), 1.6)
	m.albedo_texture = _star
	quad.material = m
	star.mesh = quad
	star.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(star)
	star.global_position = at
	if eye:
		star.global_basis = eye.global_basis * Basis(Vector3.BACK, randf() * TAU)
	var fade := star.create_tween()
	fade.tween_interval(0.03)
	fade.tween_property(m, "albedo_color:a", 0.0, 0.04)
	fade.tween_callback(star.queue_free)
	_light(at, color, 1.5, size * 14.0, 0.09)

static func _draw_star() -> ImageTexture:
	const SIZE := 96
	var picture := Image.create_empty(SIZE, SIZE, true, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var p := (Vector2(x, y) + Vector2.ONE * 0.5) / SIZE * 2.0 - Vector2.ONE
			var ray := pow(absf(cos(p.angle() * 3.0)), 6.0) # six rays
			var reach := 0.32 + 0.66 * ray
			picture.set_pixel(x, y, Color(1, 1, 1, pow(clampf(1.0 - p.length() / reach, 0.0, 1.0), 1.2)))
	picture.generate_mipmaps()
	return ImageTexture.create_from_image(picture)

func tracer(from: Vector3, to: Vector3, color: Color, thick: float, seconds := 0.07) -> void:
	var span := from.distance_to(to)
	if span < 0.1:
		return
	var streak := MeshInstance3D.new()
	var rod := CylinderMesh.new()
	rod.top_radius = thick
	rod.bottom_radius = thick
	rod.height = span
	rod.radial_segments = 6
	streak.mesh = rod
	var m := _glow_material(color, 2.0)
	streak.material_override = m
	streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(streak)
	var y := (to - from) / span
	var x := y.cross(Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT).normalized()
	streak.global_transform = Transform3D(Basis(x, y, x.cross(y)), (from + to) * 0.5)
	var fade := streak.create_tween()
	fade.tween_property(m, "albedo_color:a", 0.0, seconds)
	fade.tween_callback(streak.queue_free)

## A thick see-through beam that hangs in the air, thins out and fades, with a
## light at the gun. Sizes and times are measured in the original.
func beam(from: Vector3, to: Vector3, color: Color, lamp: Color) -> void:
	var span := from.distance_to(to)
	if span < 0.1:
		return
	var rod := CylinderMesh.new()
	rod.top_radius = 0.09
	rod.bottom_radius = 0.09
	rod.height = span
	rod.radial_segments = 16
	rod.rings = 1
	var m := _glow_material(color, 2.2, false)
	m.cull_mode = BaseMaterial3D.CULL_BACK
	m.albedo_color.a = 0.7
	var line := MeshInstance3D.new()
	line.mesh = rod
	line.material_override = m
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(line)
	var y := (to - from) / span
	var x := y.cross(Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT).normalized()
	line.global_transform = Transform3D(Basis(x, y, x.cross(y)), (from + to) * 0.5)
	var fade := line.create_tween().set_parallel()
	fade.tween_property(line, "scale", Vector3(0.02, 1.0, 0.02), 0.4)
	fade.tween_property(m, "albedo_color:a", 0.0, 0.4).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	fade.chain().tween_callback(line.queue_free)
	_glow(from, lamp, 14.0, 3.2, 0.0, 0.13, 0.04)

## Where a beam lands: a pale light that swells and dies, and a burn.
func beam_hit(at: Vector3, normal: Vector3, burns: bool, on: Node3D = null) -> void:
	_glow(at + normal * 0.4, Color(1.0, 0.93, 0.78), 3.0, 5.0, 0.15, 0.28, 0.17)
	if burns:
		mark(at, normal, 0.22, "LASER1", on)

## A light that swells, holds and dies.
func _glow(at: Vector3, color: Color, energy: float, reach: float, swell: float, hold: float, die: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = color
	lamp.light_energy = energy if swell <= 0.0 else 0.0
	lamp.omni_range = reach
	live(lamp)
	add_child(lamp)
	lamp.global_position = at
	_cast(lamp)
	var life := lamp.create_tween()
	if swell > 0.0:
		life.tween_property(lamp, "light_energy", energy, swell)
	life.tween_interval(hold)
	life.tween_property(lamp, "light_energy", 0.0, die)
	life.tween_callback(lamp.queue_free)

func _make_burst(way: Vector3, color: Color, size: float, speed: float, fall: Vector3, energy: float, spread: float, additive: bool) -> Array:
	var how := ParticleProcessMaterial.new()
	how.direction = way
	how.spread = spread
	how.initial_velocity_min = speed * 0.3
	how.initial_velocity_max = speed
	how.gravity = fall
	how.damping_min = speed * 0.5
	how.damping_max = speed
	how.scale_min = 0.5
	how.scale_max = 1.3
	how.angle_max = 360.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color.WHITE)
	ramp.set_color(1, Color(1, 1, 1, 0))
	how.color_ramp = GradientTexture1D.new()
	how.color_ramp.gradient = ramp
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	var m := _glow_material(color, energy, additive)
	m.albedo_texture = _soft
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	quad.material = m
	return [how, quad]

## Particles thrown out once. "weight" is how fast they fall.
func _burst(at: Vector3, way: Vector3, color: Color, count: int, size: float, seconds: float, speed: float, fall: Vector3, energy := 1.0, spread := 180.0, additive := true) -> void:
	var p := GPUParticles3D.new()
	# Each kind of burst is built once and kept: Godot would otherwise throw its
	# shaders away between two shots and build them again.
	var key := [color, size, speed, fall, energy, spread, additive, way.snapped(Vector3.ONE * 0.25)]
	if not _bursts.has(key):
		if _bursts.size() > 300:
			_bursts.clear()
		_bursts[key] = _make_burst(way, color, size, speed, fall, energy, spread, additive)
	p.process_material = _bursts[key][0]
	p.draw_pass_1 = _bursts[key][1]
	p.amount = count
	p.lifetime = seconds
	p.one_shot = true
	p.explosiveness = 1.0
	# As far as the fastest of them can fly: a set whose own box is out of view is not drawn at all.
	var reach := speed * seconds + 0.5 * fall.length() * seconds * seconds + size
	p.visibility_aabb = AABB(Vector3.ONE * -reach, Vector3.ONE * reach * 2.0)
	add_child(p)
	p.global_position = at
	_throw(p)

## Starts particles that are thrown out once, and frees them when the last is
## gone. Switching a new set on does not do that: the engine counts it as running
## already and never says that it finished, so every hit would leave its set behind.
static func _throw(p: GPUParticles3D) -> void:
	p.finished.connect(p.queue_free)
	p.restart()

func sparks(at: Vector3, normal: Vector3, color: Color, size := 1.0) -> void:
	_burst(at, normal, color, 10, 0.03 * size, 0.35, 3.0 * size, Vector3.DOWN * 6.0, 3.0, 55.0)
	_burst(at, normal, Color(0.5, 0.48, 0.45), 4, 0.25 * size, 0.7, 0.6 * size, Vector3.UP * 0.2, 0.5, 40.0, false)

## Where a critical hit lands: a star, sparks flying all round and a moment of
## coloured light. "size" is 1 for a person.
func critical(at: Vector3, size: float, color: Color) -> void:
	flash(at, color, 0.3 * size)
	_burst(at, Vector3.UP, color, 28, 0.045 * size, 0.55, 3.2 * size, Vector3.DOWN * 5.0, 4.0, 180.0)
	_light(at, color, 2.5, 5.0 * size, 0.25)

## Where a bullet lands: a lick of flame, dust, and the hole that suits the surface.
func bullet_hit(at: Vector3, normal: Vector3, kind: int, size: float, burns := true, on: Node3D = null) -> void:
	show_picture("SPRITES/BULLETHOLES/IMPACTFLAME%d.SPR" % randi_range(1, 5), at + normal * 0.06, 0.28, 0.09, 1.0, Color.WHITE, true)
	sparks(at, normal, Color(1.0, 0.8, 0.45), 1.0)
	if burns:
		mark(at, normal, size, Looks.HITS[clampi(kind / 10 - 1, 0, Looks.HITS.size() - 1)] + "1", on)

func blood(at: Vector3, normal: Vector3, size := 1.0) -> void:
	_burst(at, normal, Color(0.5, 0.02, 0.02), 12, 0.08 * size, 0.5, 2.0 * size, Vector3.DOWN * 7.0, 1.0, 60.0, false)

## "on" is what was hit, if that is known: a flat mark goes where it goes.
func mark(at: Vector3, normal: Vector3, size: float, kind := "STONE1", on: Node3D = null) -> void:
	if not _mark_pictures.has(kind):
		var film := _materials.film("SPRITES/BULLETHOLES/%s.SPR" % kind) # some name pictures that were never shipped
		_mark_pictures[kind] = film.frames[0] if film.frames else _materials.picture("SPRITES/BULLETHOLES/STONE1.SPR")
	if _mark_pictures[kind] == null:
		return
	var x := normal.cross(Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT).normalized()
	var turned := Basis(x, normal, x.cross(normal))
	# Without a sun a mark laid over the wall hardly shows: there it is a flat
	# piece, where the wall is flat for all of it. See mark.gdshader.
	var flat: bool = _materials.outdoor.is_empty() and Settings.values.get("impacts", true) and (_warming or _loose(at, normal, turned, size * 0.45).is_empty())
	var d: Node3D
	if _marks.size() >= MAX_MARKS:
		var old: Variant = _marks.pop_front() # it may be gone with the door or the pane it was on
		d = old if is_instance_valid(old) else null
		if d and (flat or not d is Decal):
			d.queue_free()
			d = null
	if d == null and flat:
		if _mark_sheet == null:
			_mark_sheet = PlaneMesh.new()
			_mark_sheet.size = Vector2.ONE
		d = MeshInstance3D.new()
		d.mesh = _mark_sheet
		d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(on if is_instance_valid(on) else self).add_child(d)
	elif d == null:
		d = Decal.new()
		d.cull_mask = 1
		add_child(d)
	_marks.append(d)
	if d is Decal:
		d.texture_albedo = _mark_pictures[kind]
		d.global_transform = Transform3D(turned, at)
		d.size = Vector3(size, 0.12, size)
		return
	if not _mark_materials.has(kind):
		var m := ShaderMaterial.new()
		m.shader = preload("res://engine/game/mark.gdshader")
		m.set_shader_parameter("picture", _mark_pictures[kind])
		_mark_materials[kind] = m
	d.material_override = _mark_materials[kind]
	var lit := light.at(at, true) if light else Color(0.5, 0.5, 0.5)
	var by := MaterialLibrary.BAKED
	d.set_instance_shader_parameter("lit", Vector3(pow(lit.r, 2.2), pow(lit.g, 2.2), pow(lit.b, 2.2)) * by)
	d.global_transform = Transform3D(turned * Basis.from_scale(Vector3(size, 1.0, size)), at + normal * 0.006)

func explosion(at: Vector3, radius: float, color: Color, ring := false) -> void:
	_light(at, color, 12.0, radius * 3.0, 0.45)
	_burst(at, Vector3.UP, color, 26, radius * 0.55, 0.55, radius * 2.2, Vector3.UP, 2.5)
	_burst(at, Vector3.UP, color.lerp(Color.WHITE, 0.5), 20, radius * 0.07, 0.9, radius * 5.0, Vector3.DOWN * 5.0, 5.0)
	if not ring:
		_burst(at, Vector3.UP, Color(0.09, 0.085, 0.08), 14, radius * 0.7, 1.8, radius * 0.9, Vector3.UP * 0.8, 1.0, 180.0, false)
	var shell := MeshInstance3D.new()
	var shape: Mesh
	if ring:
		shape = TorusMesh.new()
		shape.inner_radius = 0.9
		shape.outer_radius = 1.0
	else:
		shape = SphereMesh.new()
		shape.radius = 1.0
		shape.height = 2.0
	shell.mesh = shape
	var m := _glow_material(color, 3.0 if ring else 0.7)
	shell.material_override = m
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shell)
	shell.global_position = at
	if ring:
		var view := get_viewport().get_camera_3d()
		if view and view.global_position.distance_to(at) > 0.1:
			var away := (view.global_position - at).normalized()
			var side := away.cross(Vector3.UP if absf(away.y) < 0.9 else Vector3.RIGHT).normalized()
			shell.global_basis = Basis(side, away, side.cross(away))
	shell.scale = Vector3.ONE * 0.1
	var grow := shell.create_tween().set_parallel()
	grow.tween_property(shell, "scale", Vector3.ONE * radius, 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	grow.tween_property(m, "albedo_color:a", 0.0, 0.3)
	grow.chain().tween_callback(shell.queue_free)
	if not ring:
		_heat_of_blast(at, radius)
	aftermath(at, radius, not ring)

# What a blast leaves behind

## The ground scorched, and the view of anyone near shaken. A blast of fire and
## earth, not one of pure energy, also throws rubble and leaves smoke hanging.
func aftermath(at: Vector3, radius: float, fiery := true) -> void:
	if _warming or not Settings.values.get("aftermath", true):
		return
	var ground := _surface_near(at, radius * 0.6 + 0.3)
	var away: Vector3 = ground.normal if ground else Vector3.ZERO
	if ground:
		_burn(ground.position, away, clampf(radius * 2.0, 0.6, 4.0), ground.collider)
	if fiery:
		_throw_rubble(at + away * 0.15, away, radius)
		smoke(at + away * radius * 0.25, radius)
	for one in get_tree().get_nodes_in_group("player"):
		if one is Player:
			one.shake(1.0 - smoothstep(radius * 1.5, radius * 7.0, one.camera.global_position.distance_to(at)))

## The nearest side of the level itself, the floor before any wall.
func _surface_near(at: Vector3, reach: float) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var best := {}
	var least := INF
	for way: Vector3 in [Vector3.DOWN, Vector3.UP, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + way * reach, 1))
		if hit.is_empty() or not hit.collider is StaticBody3D or hit.collider is Prop:
			continue
		var far: float = at.distance_to(hit.position) * (1.0 if way == Vector3.DOWN else 1.6)
		if far < least:
			least = far
			best = hit
	return best

## A scorch mark. Under a sun it is laid over the ground like a bullet mark, and
## follows every slope. Where the baked light alone lights the level, nothing
## laid over a surface can darken it: there a flat patch just above the surface
## takes light away from what shows through it. It needs flat ground under all
## of it, so by a ledge it is smaller, or left out.
func _burn(at: Vector3, normal: Vector3, size: float, on: Node3D = null) -> void:
	if _burnt.is_empty():
		_burnt = _draw_scorch()
	var flat := _materials.outdoor.is_empty()
	var x := normal.cross(Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT).normalized().rotated(normal, _dice.randf() * TAU)
	var turned := Basis(x, normal, x.cross(normal))
	if flat:
		var found := false
		for share: float in [1.0, 0.7, 0.5, 0.35]:
			var reach := size * share * 0.38
			var loose := _loose(at, normal, turned, reach)
			var place := at
			if not loose.is_empty() and loose.size() < 4: # by a ledge or a wall: move over, away from it
				var off := Vector3.ZERO
				for corner in loose:
					off -= corner
				place = at + off.normalized() * reach
				loose = _loose(place, normal, turned, reach)
			if loose.is_empty():
				at = place
				size *= share
				found = true
				break
		if not found:
			if not _warming:
				return
			size *= 0.35
	var mark: Node3D
	if _scorches.size() >= MAX_SCORCHES:
		var old: Variant = _scorches.pop_front() # it may be gone with what it lay on
		if is_instance_valid(old):
			old.queue_free()
	if flat:
		var patch := MeshInstance3D.new()
		var sheet := PlaneMesh.new()
		sheet.size = Vector2.ONE
		patch.mesh = sheet
		if _scorch_look == null:
			_scorch_look = StandardMaterial3D.new()
			_scorch_look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_scorch_look.blend_mode = BaseMaterial3D.BLEND_MODE_MUL
			_scorch_look.albedo_texture = _burnt[1]
			_scorch_look.disable_fog = true
		patch.material_override = _scorch_look
		patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mark = patch
		# A flat patch stays where it is put. On a door, a lift or what can be shot
		# to pieces it belongs to that, or it would hang in the air once that is gone.
		var carried: bool = is_instance_valid(on) and (on is AnimatableBody3D or on is Breakable)
		(on if carried else self).add_child(mark)
	else:
		var d := Decal.new()
		d.texture_albedo = _burnt[0]
		d.cull_mask = 1
		d.normal_fade = 0.5 # a wall beside a scorched floor stays clean
		mark = d
		add_child(mark)
	_scorches.append(mark)
	if mark is Decal:
		mark.global_transform = Transform3D(turned, at)
		mark.size = Vector3(size, 0.5, size)
	else:
		mark.global_transform = Transform3D(turned * Basis.from_scale(Vector3(size, 1.0, size)), at + normal * 0.012)

## The corners of a patch that have no flat ground under them, as ways from its middle.
func _loose(at: Vector3, normal: Vector3, turned: Basis, reach: float) -> Array[Vector3]:
	var space := get_world_3d().direct_space_state
	var loose: Array[Vector3] = []
	for corner: Vector3 in [turned.x, -turned.x, turned.z, -turned.z]:
		var from := at + normal * 0.1 + corner * reach
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from - normal * 0.2, 1))
		if hit.is_empty() or absf(from.distance_to(hit.position) - 0.1) > 0.03:
			loose.append(corner)
	return loose

## A burnt patch: darkest in the middle, ragged at the edge.
static func _draw_scorch() -> Array[ImageTexture]:
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 1.0
	var image := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	var left := Image.create(128, 128, false, Image.FORMAT_RGB8)
	for y in 128:
		for x in 128:
			var p := Vector2(x - 63.5, y - 63.5) / 64.0
			var far := p.length()
			var way := p / maxf(far, 0.001)
			var edge := 0.72 + 0.26 * noise.get_noise_2d(way.x * 1.6, way.y * 1.6)
			var blotch := 0.8 + 0.2 * noise.get_noise_2d(x * 0.09 + 40.0, y * 0.09)
			var cover := clampf((1.0 - smoothstep(edge * 0.4, edge, far)) * blotch * 0.95, 0.0, 1.0)
			image.set_pixel(x, y, Color(0.02, 0.018, 0.015, cover))
			var light := lerpf(1.0, 0.06, cover)
			left.set_pixel(x, y, Color(light, light, light))
	image.generate_mipmaps()
	left.generate_mipmaps()
	return [ImageTexture.create_from_image(image), ImageTexture.create_from_image(left)]

## Pieces that fly from a blast, strike the level, lie a while and are gone.
func _throw_rubble(at: Vector3, away: Vector3, radius: float) -> void:
	if _rubble.is_empty():
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.16, 0.15, 0.14)
		m.roughness = 0.95
		m.emission_enabled = true # the levels are lit by their baked light, which a loose piece has none of
		m.emission = Color(0.035, 0.033, 0.03)
		var box := BoxMesh.new()
		box.size = Vector3.ONE
		box.material = m
		var shape := BoxShape3D.new()
		shape.size = Vector3.ONE * 0.09
		_rubble = [box, shape, m]
	var big := clampf(radius * 0.07, 0.04, 0.16)
	for i in RUBBLE:
		var piece := RigidBody3D.new()
		piece.collision_layer = 0 # nothing meets it; it meets only the level
		piece.collision_mask = 1
		piece.continuous_cd = true # small and fast: or it falls through a floor between two moments
		var look := MeshInstance3D.new()
		look.mesh = _rubble[0]
		look.scale = Vector3(_dice.randf_range(0.5, 1.5), _dice.randf_range(0.4, 1.0), _dice.randf_range(0.5, 1.3)) * big
		look.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		piece.add_child(look)
		var solid := CollisionShape3D.new()
		solid.shape = _rubble[1]
		piece.add_child(solid)
		var any := Vector3(_dice.randf_range(-1.0, 1.0), _dice.randf_range(-1.0, 1.0), _dice.randf_range(-1.0, 1.0))
		piece.linear_velocity = (away * 0.7 + any + Vector3.UP * 0.7).normalized() * _dice.randf_range(2.0, 5.0) * clampf(radius, 0.7, 1.6)
		piece.angular_velocity = any * 14.0
		add_child(piece)
		piece.global_position = at + any * 0.1
		piece.reset_physics_interpolation()
		var end := piece.create_tween()
		end.tween_interval(_dice.randf_range(3.5, 5.5))
		end.tween_property(look, "scale", Vector3.ZERO, 0.4)
		end.tween_callback(piece.queue_free)

## Pieces of something that broke, thrown from all over the room it took up:
## "place" is its middle and the way it stood, "room" half its size, "tone" its
## colour. Glass falls as clear shards. They lie a while and are gone.
func debris(place: Transform3D, room: Vector3, tone: Color, glass: bool, count: int) -> void:
	if not _warming and (not Settings.values.get("impacts", true) or pieces + count > MAX_PIECES):
		return
	var floor_light := light.at(place.origin, true) if light else Color(0.5, 0.5, 0.5)
	var level := Stage.STEADY + Stage.FROM_FLOOR * (floor_light.r + floor_light.g + floor_light.b) / 3.0
	var sunless := _materials.outdoor.is_empty() # lit by the baked light, which a loose piece has none of
	var m: Material
	if glass or not sunless:
		var plain := StandardMaterial3D.new()
		if glass:
			plain.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			plain.albedo_color = Color(0.8, 0.92, 0.96, 0.45)
			plain.roughness = 0.08
			tone = Color(0.3, 0.36, 0.38)
		else:
			plain.albedo_color = Color(tone.r * level, tone.g * level, tone.b * level)
			plain.roughness = 0.9
		if sunless:
			plain.emission_enabled = true
			plain.emission = Color(tone.r * level, tone.g * level, tone.b * level)
			plain.emission_energy_multiplier = MaterialLibrary.BAKED
		m = plain
	else: # see piece.gdshader
		var own := ShaderMaterial.new()
		own.shader = preload("res://engine/game/piece.gdshader")
		own.set_shader_parameter("tone", Color(tone.r * level, tone.g * level, tone.b * level))
		own.set_shader_parameter("glow", MaterialLibrary.BAKED)
		m = own
	if not _piece_kinds.has("box"):
		var box := BoxMesh.new()
		box.size = Vector3.ONE
		_piece_kinds["box"] = box
	var big := clampf(minf(room.x, minf(room.y, room.z)) * 0.6 + maxf(room.x, maxf(room.y, room.z)) * 0.12, 0.04, 0.3)
	var shape := BoxShape3D.new()
	shape.size = Vector3.ONE * maxf(big * (0.35 if glass else 0.7), 0.06)
	for i in count:
		var piece := RigidBody3D.new()
		piece.collision_layer = 0 # nothing meets it; it meets only the level
		piece.collision_mask = 1
		piece.continuous_cd = true # small and fast: or it falls through a floor between two moments
		var look := MeshInstance3D.new()
		look.mesh = _piece_kinds["box"]
		look.material_override = m
		look.scale = (Vector3(_dice.randf_range(0.6, 1.4), 0.07, _dice.randf_range(0.4, 1.0)) if glass else Vector3(_dice.randf_range(0.5, 1.4), _dice.randf_range(0.4, 1.0), _dice.randf_range(0.5, 1.2))) * big
		look.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		piece.add_child(look)
		var solid := CollisionShape3D.new()
		solid.shape = shape
		piece.add_child(solid)
		var where := Vector3(_dice.randf_range(-1.0, 1.0), _dice.randf_range(-1.0, 1.0), _dice.randf_range(-1.0, 1.0))
		var out := (place.basis * where + Vector3.UP * 0.6).normalized()
		piece.linear_velocity = out * _dice.randf_range(0.6, 2.6 if glass else 3.4)
		piece.angular_velocity = where * 9.0
		add_child(piece)
		piece.global_transform = Transform3D(Basis.from_euler(where * PI), place * (where * room * 0.85))
		piece.reset_physics_interpolation()
		pieces += 1
		piece.tree_exited.connect(func() -> void: pieces -= 1)
		var end := piece.create_tween()
		end.tween_interval(_dice.randf_range(5.0, 8.0))
		end.tween_property(look, "scale", Vector3.ZERO, 0.4)
		end.tween_callback(piece.queue_free)

## The main colour of a picture, for the pieces of whatever wears it.
func tone(picture: Texture2D) -> Color:
	if picture == null:
		return Color(0.4, 0.37, 0.33)
	if not _tones.has(picture):
		var found := Color(0.4, 0.37, 0.33)
		var image := picture.get_image()
		if image and not image.is_empty():
			if image.is_compressed():
				image.decompress()
			image.convert(Image.FORMAT_RGB8)
			image.resize(4, 4, Image.INTERPOLATE_LANCZOS)
			found = Color(0, 0, 0)
			for i in 16:
				found += image.get_pixel(i % 4, i / 4) / 16.0
			found.a = 1.0
		_tones[picture] = found
	return _tones[picture]

## A blast throws the loose pieces that lie near it.
func blow(at: Vector3, radius: float, force: float) -> void:
	for one: Node in get_children():
		if one is RigidBody3D and not one.is_queued_for_deletion():
			var away: Vector3 = one.global_position - at
			if away.length() < radius:
				one.sleeping = false
				one.linear_velocity += (away.normalized() + Vector3.UP * 0.6).normalized() * force * (1.0 - away.length() / radius)

## Smoke that hangs where something burnt, drifting up and thinning out.
## "cloud" is for smoke that may take light; a row of small puffs does without.
## "shade" is how pale it is: what a blast leaves is black, and what leaks from
## a machine that still stands is paler, or nobody would see it in a dark hall.
func smoke(at: Vector3, size: float, seconds := 4.5, cloud := true, shade := 0.2) -> void:
	var p := GPUParticles3D.new()
	var kind := _cloud(maxf(snappedf(size, 0.25), 0.25), false, shade)
	p.process_material = kind[0]
	p.draw_pass_1 = kind[1]
	p.amount = 9
	p.lifetime = seconds
	p.one_shot = true
	p.explosiveness = 0.7 # the last of it rises when the first is thinning
	var reach := size * (0.4 * seconds + 1.5) + 0.15 * seconds * seconds # how far it drifts, see _cloud
	p.visibility_aabb = AABB(Vector3.ONE * -reach, Vector3.ONE * reach * 2.0)
	add_child(p)
	p.global_position = at
	_throw(p)
	if cloud:
		_cloud_of_smoke(at, size, seconds)

## With "Light shafts and smoke" on, smoke is also a cloud in the air of the
## level: it dims what lies behind it, and a lamp, a shot or a blast near it
## lights it up from inside, which no flat picture of smoke can show. The haze
## of the level is far thinner than smoke and its lamps are set to light that
## (see LevelBuilder.HALO), so the cloud itself takes very little of the light.
func _cloud_of_smoke(at: Vector3, size: float, seconds: float) -> void:
	if _warming or clouds >= CLOUDS or not Settings.values.get("shafts", true) or Settings.values.quality < 1:
		return
	if _billows == null:
		_billows = NoiseTexture3D.new()
		_billows.width = 32
		_billows.height = 32
		_billows.depth = 32
		_billows.seamless = true
		_billows.noise = FastNoiseLite.new()
		_billows.noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_billows.noise.frequency = 0.05
		_billows.noise.fractal_octaves = 3
	var cloud := FogVolume.new()
	cloud.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	cloud.size = Vector3.ONE * maxf(size, 0.4) * 0.8
	cloud.rotation = Vector3(_dice.randf() * TAU, _dice.randf() * TAU, 0.0) # no two alike
	var m := FogMaterial.new()
	m.density = 0.0
	m.albedo = Color(0.004, 0.004, 0.004)
	m.emission = Color(0.004, 0.004, 0.004)
	m.edge_fade = 0.9
	m.density_texture = _billows
	cloud.material = m
	add_child(cloud)
	cloud.global_position = at
	clouds += 1
	cloud.tree_exiting.connect(func() -> void: clouds -= 1)
	var life := cloud.create_tween().set_parallel()
	life.tween_property(m, "density", THICK, 0.35) # the thickest of it; most of a cloud is far thinner
	life.tween_property(cloud, "size", cloud.size * 2.2, seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	life.tween_property(cloud, "global_position", at + Vector3.UP * (0.35 * seconds), seconds)
	life.tween_property(m, "density", 0.0, seconds * 0.6).set_delay(seconds * 0.4)
	life.chain().tween_callback(cloud.queue_free)

# Dust, fire and hot air: "Dust, wrecks and heat"

## Dust thrown up from the ground where feet come down hard on it: a jump's
## end, or a mech's every step. As bright as the ground there is lit.
func dust(at: Vector3, size: float) -> void:
	if not Settings.values.get("dust", true):
		return
	var lit := 0.75
	if light and _materials.outdoor.is_empty():
		lit = snappedf(clampf(light.at(at, true).get_luminance() * 1.4, 0.15, 1.0), 0.2) # few kinds of burst, see _burst
	_burst(at + Vector3.UP * 0.08 * size, Vector3.UP, Color(0.46, 0.42, 0.37) * lit, 7, snappedf(0.55 * size, 0.1), 0.9, snappedf(1.5 * size, 0.25), Vector3.UP * 0.3, 1.0, 82.0, false)

## A wreck that burns for a while: flames, a flickering light, smoke going up
## and the air wavering over it. "on" is the wreck, if it stays; the fire goes
## where it goes. "size" is about half the wreck's height.
func fire(on: Node3D, at: Vector3, size: float, seconds := 12.0) -> void:
	if _warming or fires >= FIRES or not Settings.values.get("dust", true):
		return
	size = clampf(snappedf(size, 0.25), 0.25, 2.5)
	var hearth := Node3D.new()
	(on if is_instance_valid(on) else self).add_child(hearth)
	hearth.global_position = at
	fires += 1
	hearth.tree_exiting.connect(func() -> void: fires -= 1)
	var flames := GPUParticles3D.new()
	var kind := _flame_kind(size)
	flames.process_material = kind[0]
	flames.draw_pass_1 = kind[1]
	flames.amount = 32
	flames.lifetime = 0.7
	flames.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hearth.add_child(flames)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.55, 0.2)
	lamp.omni_range = size * 5.0
	lamp.light_energy = 0.0
	live(lamp)
	hearth.add_child(lamp)
	lamp.position = Vector3.UP * size * 0.6
	var air := _hot_air(hearth, Vector3.UP * size * 1.3, size * 3.2)
	_cloud_of_smoke(at + Vector3.UP * size, size * 1.5, minf(seconds, 8.0))
	var life := hearth.create_tween()
	# It flickers as long as it burns, and lets a puff of smoke go now and then.
	var beats := int(seconds / 0.45)
	for i in beats:
		var left := 1.0 - float(i) / beats
		life.tween_property(lamp, "light_energy", _dice.randf_range(1.6, 3.0) * minf(left * 3.0, 1.0), 0.2)
		life.tween_property(lamp, "light_energy", _dice.randf_range(1.0, 1.8) * minf(left * 3.0, 1.0), 0.25)
		if i % 2 == 1: # every beat of it would stand over the flames as one black ball
			life.tween_callback(func() -> void: smoke(hearth.global_position + Vector3.UP * size * 1.1, size * 0.6, 2.2, false))
	life.tween_callback(func() -> void: flames.emitting = false)
	life.tween_property(lamp, "light_energy", 0.0, 0.8)
	life.parallel().tween_method(func(by: float) -> void: air.set_instance_shader_parameter("strength", by), 1.0, 0.0, 0.8)
	life.tween_callback(hearth.queue_free)

## What makes flames of a size: bright and yellow where they start, red and
## thin where they end.
func _flame_kind(size: float) -> Array:
	if _flames.has(size):
		return _flames[size]
	var how := ParticleProcessMaterial.new()
	how.direction = Vector3.UP
	how.spread = 22.0
	how.initial_velocity_min = size * 0.8
	how.initial_velocity_max = size * 1.9
	how.gravity = Vector3.UP * 1.2
	# The game's own picture of a flame, where the files have it: tongues that
	# stand upright. Without it, soft round ones turned any way.
	if _tongue.is_empty(): # every size of fire has the same picture: cleaning it anew for each held the game up in a fight
		var film := _film("SPRITES/IMPACTFLAME.SPR")
		_tongue = [_clean_flame(film.frames[mini(1, film.frames.size() - 1)]) if not film.frames.is_empty() and film.solid else null]
	var tongue: Texture2D = _tongue[0]
	how.angle_min = -25.0 if tongue else 0.0
	how.angle_max = 25.0 if tongue else 360.0
	how.scale_min = 0.6
	how.scale_max = 1.2
	how.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	how.emission_sphere_radius = size * 0.4
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(1.0, 0.25))
	how.scale_curve = CurveTexture.new()
	how.scale_curve.curve = shrink
	var ramp := Gradient.new()
	if tongue: # the picture has the colours of a flame; what is added to the view fades by going dark
		ramp.set_color(0, Color(0.0, 0.0, 0.0, 1.0))
		ramp.set_color(1, Color(0.0, 0.0, 0.0, 1.0))
		ramp.add_point(0.15, Color(1.0, 0.95, 0.85, 1.0))
		ramp.add_point(0.6, Color(0.8, 0.45, 0.3, 1.0))
	else:
		ramp.set_color(0, Color(1.0, 0.75, 0.3, 0.0))
		ramp.set_color(1, Color(0.3, 0.05, 0.02, 0.0))
		ramp.add_point(0.15, Color(1.0, 0.5, 0.12, 0.85))
		ramp.add_point(0.6, Color(0.8, 0.16, 0.03, 0.45))
	how.color_ramp = GradientTexture1D.new()
	how.color_ramp.gradient = ramp
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size * (1.1 if tongue else 0.42) # many small tongues: a few large ones run together into one pale ball
	var m := _glow_material(Color.WHITE, 0.9 if tongue else 0.6)
	m.albedo_texture = tongue if tongue else _soft
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	quad.material = m
	_flames[size] = [how, quad]
	return _flames[size]

## A picture that is added to the view shows its whole square if what is black
## in it is not quite black, and thirty laid over one another show it well.
## This makes the dark of it black, and the rim of it too.
static func _clean_flame(picture: Texture2D) -> Texture2D:
	var image := picture.get_image()
	if image == null:
		return null
	if image.is_compressed():
		image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	var size := image.get_size()
	for y in size.y:
		for x in size.x:
			var c := image.get_pixel(x, y)
			var rim := 1.0 - smoothstep(0.38, 0.5, (Vector2(x + 0.5, y + 0.5) / Vector2(size) - Vector2.ONE * 0.5).length())
			var keep := smoothstep(0.06, 0.2, maxf(c.r, maxf(c.g, c.b))) * rim
			image.set_pixel(x, y, Color(c.r * keep, c.g * keep, c.b * keep, 1.0))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

## Air that wavers over something hot, for as long as it is left there.
func _hot_air(on: Node3D, at: Vector3, size: float) -> MeshInstance3D:
	if _heat == null:
		var waves := NoiseTexture2D.new()
		waves.width = 64
		waves.height = 64
		waves.seamless = true
		waves.noise = FastNoiseLite.new()
		waves.noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		waves.noise.frequency = 0.06
		_heat = ShaderMaterial.new()
		_heat.shader = preload("res://engine/game/heat.gdshader")
		_heat.set_shader_parameter("wobble", waves)
		_heat.render_priority = -1
		_heat_sheet = QuadMesh.new()
	var air := MeshInstance3D.new()
	air.mesh = _heat_sheet
	air.material_override = _heat
	air.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	air.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	air.visibility_range_end = 40.0
	on.add_child(air)
	air.position = at
	air.scale = Vector3.ONE * size
	return air

## The air over a fresh blast wavers for a moment.
func _heat_of_blast(at: Vector3, radius: float) -> void:
	if _warming and _heat != null or not Settings.values.get("dust", true):
		return
	var air := _hot_air(self, Vector3.ZERO, radius * 2.6)
	air.global_position = at + Vector3.UP * radius * 0.7
	var life := air.create_tween()
	life.tween_method(func(by: float) -> void: air.set_instance_shader_parameter("strength", by), 0.0, 1.0, 0.25)
	life.tween_method(func(by: float) -> void: air.set_instance_shader_parameter("strength", by), 1.0, 0.0, 2.4)
	life.tween_callback(air.queue_free)

## Blood on the wall or the floor behind somebody who is shot, where one is
## within reach of it. The pictures are drawn here.
func spatter(at: Vector3, way: Vector3) -> void:
	if way == Vector3.ZERO:
		return
	var from := at + way.normalized() * 0.2
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + (way.normalized() + Vector3.DOWN * 0.25) * 2.6, 1))
	if hit.is_empty() or not hit.collider is StaticBody3D or hit.collider is Prop:
		return
	var kind := "BLOOD%d" % _dice.randi_range(0, SPATTERS - 1)
	if not _mark_pictures.has(kind):
		_mark_pictures[kind] = _spatter_picture(kind)
	# As large as the wall is flat round it: a mark over an edge is laid on as
	# the engine lays marks, and that hardly shows without a sun (see mark()).
	var size := _dice.randf_range(0.8, 1.3)
	var n: Vector3 = hit.normal
	var x := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	var turned := Basis(x, n, x.cross(n))
	for smaller in 3:
		if _loose(hit.position, n, turned, size * 0.45).is_empty():
			break
		size *= 0.7
	mark(hit.position, n, size, kind, hit.collider)

## One of the pictures of blood. They are the same in every level, and drawing
## one takes long enough to be felt, so each is drawn once and kept.
static func _spatter_picture(kind: String) -> ImageTexture:
	if not _spatters.has(kind):
		_spatters[kind] = _draw_spatter(kind.hash())
	return _spatters[kind]

## A splash of blood: one blot with a ragged rim and drops thrown out of it.
static func _draw_spatter(luck: int) -> ImageTexture:
	var dice := RandomNumberGenerator.new()
	dice.seed = luck
	var side := 64
	var blots := [] # [middle, reach]
	for i in 5:
		blots.append([Vector2(0.5, 0.5) + Vector2(dice.randf_range(-0.12, 0.12), dice.randf_range(-0.12, 0.12)), dice.randf_range(0.18, 0.3)])
	var out := Vector2.RIGHT.rotated(dice.randf() * TAU)
	for i in 16:
		var far := dice.randf_range(0.3, 0.46)
		blots.append([Vector2(0.5, 0.5) + out.rotated(dice.randf_range(-1.3, 1.3)) * far, dice.randf_range(0.03, 0.08) * (1.2 - far)])
	var image := Image.create(side, side, true, Image.FORMAT_RGBA8)
	for y in side:
		for x in side:
			var p := (Vector2(x, y) + Vector2.ONE * 0.5) / side
			var cover := 0.0
			for blot: Array in blots:
				cover = maxf(cover, 1.0 - smoothstep(blot[1] * 0.75, blot[1], p.distance_to(blot[0])))
			image.set_pixel(x, y, Color(0.36, 0.014, 0.014, cover * 0.92))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

## Smoke left along the way something flew in one step, a rocket for one.
## Laid puff by puff: a rocket covers most of a metre between two pictures, and
## smoke let out once a picture would hang in the air as a row of dots.
func trail(from: Vector3, to: Vector3, size: float) -> void:
	if not Settings.values.get("aftermath", true):
		return
	size = maxf(snappedf(size, 0.02), 0.02)
	if not _trails.has(size):
		var p := GPUParticles3D.new()
		var kind := _cloud(size, true)
		p.process_material = kind[0]
		p.draw_pass_1 = kind[1]
		p.amount = 1024
		p.lifetime = 1.1
		p.emitting = false
		p.visibility_aabb = AABB(-Vector3.ONE * 4000.0, Vector3.ONE * 8000.0) # the smoke lies all over the level
		add_child(p)
		_trails[size] = p
	var p: GPUParticles3D = _trails[size]
	var puffs := clampi(ceili(from.distance_to(to) / (size * 1.6)), 1, 12)
	laid += puffs
	for i in puffs:
		var at := from.lerp(to, (i + _dice.randf()) / puffs)
		p.emit_particle(Transform3D(Basis.IDENTITY, at), Vector3.ZERO, Color.WHITE, Color.WHITE, GPUParticles3D.EMIT_FLAG_POSITION)

## What makes a kind of smoke: thin and short for a trail, heavy and slow otherwise.
func _cloud(size: float, thin: bool, shade := 0.2) -> Array:
	var key := [size, thin, shade]
	if _clouds.has(key):
		return _clouds[key]
	var how := ParticleProcessMaterial.new()
	how.direction = Vector3.UP
	how.spread = 180.0 if thin else 40.0
	how.initial_velocity_min = 0.05 if thin else 0.1 * size
	how.initial_velocity_max = 0.3 if thin else 0.4 * size
	how.gravity = Vector3.UP * (0.4 if thin else 0.3)
	how.damping_min = 0.1
	how.damping_max = 0.4
	how.angle_max = 360.0
	how.angular_velocity_min = -25.0
	how.angular_velocity_max = 25.0
	how.scale_min = 0.7
	how.scale_max = 1.2
	if not thin:
		how.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		how.emission_sphere_radius = size * 0.25
	var swell := Curve.new()
	swell.add_point(Vector2(0.0, 0.35))
	swell.add_point(Vector2(1.0, 1.0))
	how.scale_curve = CurveTexture.new()
	how.scale_curve.curve = swell
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0.75 if thin else 0.0))
	ramp.set_color(1, Color(1, 1, 1, 0))
	if not thin:
		ramp.add_point(0.15, Color(1, 1, 1, 0.38 if shade <= 0.2 else 0.55))
	how.color_ramp = GradientTexture1D.new()
	how.color_ramp.gradient = ramp
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size * (3.5 if thin else 0.65)
	var m := _glow_material(Color(0.5, 0.49, 0.48) if thin else Color(shade, shade * 0.975, shade * 0.95), 1.0, false)
	m.albedo_texture = _soft
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	quad.material = m
	_clouds[key] = [how, quad]
	return _clouds[key]

# Water

## Water thrown up where something goes in, and rings spreading from the spot.
## "at" lies on the surface.
func splash(at: Vector3, size: float, tint := Color(0.6, 0.8, 0.9)) -> void:
	if not Settings.values.get("splashes", true):
		return
	size = maxf(snappedf(size, 0.2), 0.2) # a few sizes, each built once
	var pale := tint.lerp(Color.WHITE, 0.65)
	_burst(at, Vector3.UP, pale, 18, snappedf(0.07 * size, 0.01), 0.75, snappedf(4.5 * sqrt(size), 0.5), Vector3.DOWN * 9.0, 1.0, 24.0, false)
	_burst(at, Vector3.UP, pale, 6, snappedf(0.5 * size, 0.05), 0.45, snappedf(1.6 * size, 0.2), Vector3.DOWN * 3.0, 0.7, 60.0, false)
	rings(at, size, tint)

## Rings alone, as round someone wading.
func rings(at: Vector3, size: float, tint := Color(0.6, 0.8, 0.9), count := 2) -> void:
	if not Settings.values.get("splashes", true):
		return
	if _ripple == null:
		_ripple = GradientTexture2D.new()
		_ripple.fill = GradientTexture2D.FILL_RADIAL
		_ripple.fill_from = Vector2(0.5, 0.5)
		_ripple.fill_to = Vector2(1.0, 0.5)
		_ripple.gradient = Gradient.new()
		_ripple.gradient.set_color(0, Color(1, 1, 1, 0))
		_ripple.gradient.set_color(1, Color(1, 1, 1, 0))
		_ripple.gradient.add_point(0.78, Color(1, 1, 1, 0))
		_ripple.gradient.add_point(0.9, Color(1, 1, 1, 1))
		_ripple.gradient.add_point(0.96, Color(1, 1, 1, 0.25))
	for i in count:
		var ring := MeshInstance3D.new()
		var flat := PlaneMesh.new()
		flat.size = Vector2.ONE * 2.0
		ring.mesh = flat
		var m := _glow_material(tint.lerp(Color.WHITE, 0.5), 1.0, false)
		m.albedo_texture = _ripple
		m.albedo_color.a = 0.0
		m.render_priority = 1 # over the water it lies on
		ring.material_override = m
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)
		ring.global_position = at + Vector3.UP * 0.015
		ring.scale = Vector3.ONE * size * 0.25
		var grow := ring.create_tween() # unseen until its turn comes
		grow.tween_interval(i * 0.28)
		grow.tween_property(ring, "scale", Vector3.ONE * size * (1.6 + i * 0.3), 1.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		grow.parallel().tween_property(m, "albedo_color:a", 0.0, 1.3).from(0.4).set_ease(Tween.EASE_IN)
		grow.tween_callback(ring.queue_free)

## A spent casing that drops and rolls to rest.
func casing(view: ModelView, at: Vector3, push: Vector3, fall: float) -> void:
	add_child(view)
	view.global_position = at
	var ground := at.y - 1.5
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 10.0, 1))
	if hit:
		ground = hit.position.y + 0.01
	var seconds := (push.y + sqrt(maxf(push.y * push.y + 2.0 * fall * (at.y - ground), 0.0))) / fall
	var move := view.create_tween()
	move.tween_method(func(t: float) -> void:
		view.global_position = at + push * t + Vector3.DOWN * fall * 0.5 * t * t
		view.rotation = Vector3(t * 14.0, t * 9.0, 0.0), 0.0, seconds, seconds)
	move.tween_interval(4.0)
	move.tween_callback(view.queue_free)
