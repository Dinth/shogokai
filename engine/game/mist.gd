class_name Mist
extends FogVolume
## With "Distance haze and mist" on: a thin mist that lies over a liquid, or
## fills a pit one falls into without end. It shows the light of its place and,
## like smoke, takes a little of the lamps' as well.

const DEEP := 1.8 ## metres it stands over a surface; it thins upwards
const THICK := 0.26 ## at its thickest, right on the surface
const MURK := 0.45 ## at the bottom of a pit
const SHINE := 2.0 ## how much of the light of the floor under it it shows by itself
const PALE := 0.4 ## and the most, so that it is never a white sheet
const LEAST := 2.5 ## metres across below which a surface is a pipe or a tank, not a pool
const DRIFT := 0.7 ## metres it wanders to and fro

static var _wisps: NoiseTexture3D
var _home := Vector3.ZERO
var _clock := 0.0
var _still := false ## murk in a pit stays where it is

static func _noise() -> NoiseTexture3D:
	if _wisps == null:
		_wisps = NoiseTexture3D.new()
		_wisps.width = 48
		_wisps.height = 16
		_wisps.depth = 48
		_wisps.seamless = true
		_wisps.noise = FastNoiseLite.new()
		_wisps.noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_wisps.noise.frequency = 0.12
		_wisps.noise.fractal_octaves = 2
		var wisps := Gradient.new() # clear air between the wisps, not an even veil
		wisps.set_offset(0, 0.38)
		wisps.set_color(0, Color.BLACK)
		wisps.set_offset(1, 0.72)
		wisps.set_color(1, Color.WHITE)
		_wisps.color_ramp = wisps
	return _wisps

## The light of the floors under a box, as a colour of light.
static func _lit(box: AABB, light: FloorLight) -> Color:
	var sum := Color.BLACK
	for x in [0.25, 0.5, 0.75]:
		for z in [0.25, 0.5, 0.75]:
			sum += light.at(Vector3(box.position.x + box.size.x * x, box.end.y + 0.2, box.position.z + box.size.z * z), true)
	return (sum / 9.0).srgb_to_linear()

## Mist over a liquid. False where the liquid is too small to be a pool.
func over(medium: Medium, light: FloorLight) -> bool:
	var box := medium.box
	if minf(box.size.x, box.size.z) < LEAST:
		return false
	shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	size = Vector3(box.size.x, DEEP, box.size.z)
	_home = Vector3(box.get_center().x, box.end.y + DEEP * 0.5, box.get_center().z)
	position = _home
	var m := FogMaterial.new()
	m.density = THICK
	m.height_falloff = 2.2
	m.edge_fade = 0.6
	m.density_texture = _noise()
	m.albedo = Color(0.004, 0.004, 0.004) # the lamps are set to light far thinner air, see LevelBuilder.SHAFT
	var glow := _lit(box, light)
	var gray := glow.get_luminance()
	glow = glow.lerp(Color(gray, gray, gray), 0.6) * Color.WHITE.lerp(medium.tint, 0.2) # pale, whatever the lamps
	glow = Color(glow.r, glow.g, glow.b) * SHINE
	m.emission = glow * minf(1.0, PALE / maxf(glow.get_luminance(), 0.001))
	material = m
	return true

## Murk in a pit without a floor, thicker the deeper one looks.
func within(pit: AABB) -> bool:
	if minf(pit.size.x, pit.size.z) < 1.0 or pit.size.y < 1.0:
		return false
	shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	size = pit.size
	_home = pit.get_center()
	position = _home
	var m := FogMaterial.new()
	m.density = MURK
	m.height_falloff = 3.0 / pit.size.y
	m.edge_fade = 0.05
	m.albedo = Color(0.002, 0.002, 0.002)
	m.emission = Color.BLACK
	material = m
	_still = true
	return true

func _process(delta: float) -> void:
	visible = Settings.values.get("haze", true)
	if not _still:
		_clock += delta
		position = _home + Vector3(sin(_clock * 0.11), 0.0, cos(_clock * 0.083)) * DRIFT
