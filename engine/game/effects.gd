class_name Effects
extends Node3D
## Flashes, tracers, bullet marks, sparks, smoke and explosions. All pictures are
## generated here, except bullet marks, which come from the user's files.

const MAX_MARKS := 60

var _materials: MaterialLibrary
var _files: GameFiles
var _marks: Array[Decal] = []
var _soft: GradientTexture2D
var _star := _draw_star()
var _films := {} ## frames of the animated pictures
var _mark_pictures := {} ## bullet marks and beams
var _bursts := {} ## [process material, mesh] of each kind of burst
var _kept: Array[Material] = [] ## never shown; they keep the shaders loaded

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

func _glow_material(color: Color, energy: float, additive := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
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
	var fade := lamp.create_tween()
	fade.tween_property(lamp, "light_energy", 0.0, seconds)
	fade.tween_callback(lamp.queue_free)

## Walls take the light of a shot at full strength, not as one of the baked lamps.
static func live(lamp: OmniLight3D) -> void:
	lamp.light_specular = PulsingLamp.LIVE
	lamp.omni_attenuation = 0.4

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
func beam_hit(at: Vector3, normal: Vector3, burns: bool) -> void:
	_glow(at + normal * 0.4, Color(1.0, 0.93, 0.78), 3.0, 5.0, 0.15, 0.28, 0.17)
	if burns:
		mark(at, normal, 0.22, "LASER1")

## A light that swells, holds and dies.
func _glow(at: Vector3, color: Color, energy: float, reach: float, swell: float, hold: float, die: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = color
	lamp.light_energy = energy if swell <= 0.0 else 0.0
	lamp.omni_range = reach
	live(lamp)
	add_child(lamp)
	lamp.global_position = at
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
	p.finished.connect(p.queue_free)
	add_child(p)
	p.global_position = at
	p.emitting = true

func sparks(at: Vector3, normal: Vector3, color: Color, size := 1.0) -> void:
	_burst(at, normal, color, 10, 0.03 * size, 0.35, 3.0 * size, Vector3.DOWN * 6.0, 3.0, 55.0)
	_burst(at, normal, Color(0.5, 0.48, 0.45), 4, 0.25 * size, 0.7, 0.6 * size, Vector3.UP * 0.2, 0.5, 40.0, false)

## Where a bullet lands: a lick of flame, dust, and the hole that suits the surface.
func bullet_hit(at: Vector3, normal: Vector3, kind: int, size: float, burns := true) -> void:
	show_picture("SPRITES/BULLETHOLES/IMPACTFLAME%d.SPR" % randi_range(1, 5), at + normal * 0.06, 0.28, 0.09, 1.0, Color.WHITE, true)
	sparks(at, normal, Color(1.0, 0.8, 0.45), 1.0)
	if burns:
		mark(at, normal, size, Looks.HITS[clampi(kind / 10 - 1, 0, Looks.HITS.size() - 1)] + "1")

func blood(at: Vector3, normal: Vector3, size := 1.0) -> void:
	_burst(at, normal, Color(0.5, 0.02, 0.02), 12, 0.08 * size, 0.5, 2.0 * size, Vector3.DOWN * 7.0, 1.0, 60.0, false)

func mark(at: Vector3, normal: Vector3, size: float, kind := "STONE1") -> void:
	if not _mark_pictures.has(kind):
		var film := _materials.film("SPRITES/BULLETHOLES/%s.SPR" % kind) # some name pictures that were never shipped
		_mark_pictures[kind] = film.frames[0] if film.frames else _materials.picture("SPRITES/BULLETHOLES/STONE1.SPR")
	if _mark_pictures[kind] == null:
		return
	var d: Decal
	if _marks.size() >= MAX_MARKS:
		d = _marks.pop_front()
	else:
		d = Decal.new()
		add_child(d)
	_marks.append(d)
	d.texture_albedo = _mark_pictures[kind]
	d.size = Vector3(size, 0.12, size)
	d.cull_mask = 1
	var x := normal.cross(Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT).normalized()
	d.global_transform = Transform3D(Basis(x, normal, x.cross(normal)), at)
	d.size = Vector3(size, 0.12, size)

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
