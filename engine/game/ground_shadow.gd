class_name GroundShadow
extends Node3D
## A soft shadow on the ground under somebody or something. The light of the
## levels is baked and knows nothing of what stands in them, and only the sun
## and a dozen lamps cast shadows, so most people and things seem to float.
## Under a sun the shadow is laid over the ground like a bullet mark, follows
## every slope and step, and shows only in the shade, where the sun gives none.
## Where the baked light alone lights the level nothing laid over a surface can
## darken it (see Effects._burn): there it is a flat patch just above the ground.
## It reaches away from the lamps of the level, as a shadow does.

const SIZE := 64
const FAR := 45.0 ## metres from the eye at which it is no longer drawn

static var _shapes := {} ## round or not: [picture, material of a patch]

var _stage: Stage
var _mark: Node3D
var _wide := Vector2.ONE
var _most := 0.5
var _shown := 0.0
var _shaded := true
var _look := 0.0 ## time to the next look at the sun and the lamps
var _round := true
var _way := Vector3.ZERO ## which way it reaches from the feet, and how far
var _way_goal := Vector3.ZERO

## "wide" is how far it reaches across and along, "most" how dark its middle is.
func setup(stage: Stage, wide: Vector2, round: bool, most := 0.5) -> void:
	_stage = stage
	_wide = wide
	_most = most
	_round = round
	top_level = true
	if not _shapes.has(round):
		var picture := _draw(round)
		var m := ShaderMaterial.new()
		m.shader = preload("res://engine/game/ground_shadow.gdshader")
		m.set_shader_parameter("shape", picture)
		_shapes[round] = [picture, m]
	if stage.sun_way == Vector3.ZERO:
		var patch := MeshInstance3D.new()
		var sheet := PlaneMesh.new()
		sheet.size = Vector2.ONE
		patch.mesh = sheet
		patch.material_override = _shapes[round][1]
		patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		patch.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		patch.visibility_range_end = FAR
		_mark = patch
	else:
		var d := Decal.new()
		d.texture_albedo = _shapes[round][0]
		d.cull_mask = 1
		d.normal_fade = 0.4 # a wall beside it stays clean
		d.distance_fade_enabled = true
		d.distance_fade_begin = FAR - 10.0
		d.distance_fade_length = 10.0
		_mark = d
	_mark.visible = false
	add_child(_mark)

## Black, clearer towards the edge: a disc for what stands on legs, a soft
## square for what stands on a flat base.
static func _draw(round: bool) -> ImageTexture:
	var image := Image.create(SIZE, SIZE, true, Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var p := (Vector2(x, y) + Vector2.ONE * 0.5) / SIZE * 2.0 - Vector2.ONE
			var cover := 1.0 - smoothstep(0.2, 0.92, p.length())
			if not round:
				cover = (1.0 - smoothstep(0.6, 1.0, absf(p.x))) * (1.0 - smoothstep(0.6, 1.0, absf(p.y)))
			image.set_pixel(x, y, Color(0, 0, 0, cover))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

## Puts the shadow on the ground below the feet, fainter the higher they are
## above it. With no time given it is there at once, as for what never moves.
## "tall" is the height of what throws it, for how far it reaches from a lamp.
func follow(feet: Vector3, yaw: float, reach: float, ignore: Node3D, delta := 0.0, tall := 0.0) -> void:
	var hit := _stage.ray(feet + Vector3.UP * 0.3, feet + Vector3.DOWN * reach, ignore, Stage.WORLD)
	var want := 0.0
	if hit and hit.normal.y > 0.5:
		_look -= delta
		if _look <= 0.0 or delta <= 0.0:
			_look = 0.3
			if _stage.sun_way != Vector3.ZERO:
				_shaded = not _stage.can_see(feet + Vector3.UP * 0.5, feet + Vector3.UP * 0.5 + _stage.sun_way * 300.0)
			_way_goal = _stage.shadow_way(hit.position, tall) if tall > 0.0 and _shaded else Vector3.ZERO
		_way = _way_goal if delta <= 0.0 else _way.lerp(_way_goal, 1.0 - exp(-delta * 5.0))
		if _shaded:
			want = _most * (1.0 - smoothstep(0.3, reach, feet.y - hit.position.y))
		var n: Vector3 = hit.normal
		var along := Basis(Vector3.UP, yaw).x
		var wide := _wide
		var at: Vector3 = hit.position
		var long := _way.length()
		if long > 0.03:
			var away := (_way - n * n.dot(_way)).normalized()
			if _round: # a disc drawn out away from the lamp, its near rim left where it was
				var more := minf(long / _wide.x, 1.1)
				along = away
				wide.x *= 1.0 + more
				at += away * _wide.x * more * 0.5
			else: # what stands on a flat base keeps its shape and is moved a little
				at += away * minf(long, minf(_wide.x, _wide.y) * 0.5) * 0.5
		var x := (along - n * n.dot(along)).normalized()
		var turned := Basis(x, n, x.cross(n))
		if _mark is Decal:
			_mark.global_transform = Transform3D(turned, at)
			_mark.size = Vector3(wide.x, 0.7, wide.y)
		else:
			_mark.global_transform = Transform3D(turned * Basis.from_scale(Vector3(wide.x, 1.0, wide.y)), at + n * 0.015)
	_shown = want if delta <= 0.0 else move_toward(_shown, want, delta * 2.5)
	_mark.visible = _shown > 0.01
	if _mark is Decal:
		_mark.modulate.a = _shown
	else:
		_mark.set_instance_shader_parameter("strength", _shown)
	if delta <= 0.0:
		_mark.reset_physics_interpolation()

func shows() -> bool:
	return _mark.visible
