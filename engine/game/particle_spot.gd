class_name ParticleSpot
extends GPUParticles3D
## Steam, smoke, sparks and bubbles that a level lists. What each number does was
## worked out by changing it and counting particles in the original.

const WIDTH := 0.0075 ## level units across for each unit of "ParticleRadius"
const BURST := 0.2 ## a burst holds what gathered since the last one, at most this many seconds' worth
const STEADY := 0.05 ## a shorter wait than this is no wait at all

var _every := 0.0 ## longest wait between bursts, 0 when it never stops
var _next := 0.0
var _since := 0.0
var _rate := 0.0
var _owed := 0.0 ## the original drops fractions, so its rarest sparks never show
var sent := 0 ## particles sent in bursts, for tests
var _on := false

func setup(o: Dictionary, stage: Stage) -> bool:
	var picture := stage.picture(o.get("TextureName", ""))
	if picture == null:
		return false
	var unit := LevelBuilder.UNIT
	var smoke: bool = o["TextureName"].to_lower().contains("smoke")
	var rate: float = o["ParticlesPerSecond"]
	var wait: float = o["BurstWait"]
	lifetime = maxf(o["ParticleLifetime"], 0.1)
	_rate = rate
	if wait > STEADY:
		_every = wait
	# Room for the bursts that can be alive together, or for a steady stream.
	amount = maxi(ceili(rate * BURST * (lifetime / wait * 2.0 + 3.0) if _every > 0.0 else rate * lifetime), 1)
	var slow: float = o["MinimumVelocity"] * unit
	var fast: float = maxf(o["MaximumVelocity"] * unit, slow)
	var aside: float = o["VelocityOffset"] * unit
	var how := ParticleProcessMaterial.new()
	how.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	how.emission_box_extents = Vector3.ONE * maxf(o["EmissionRadius"] * unit, 0.001)
	how.direction = Vector3.UP
	how.spread = rad_to_deg(atan2(aside, maxf((slow + fast) * 0.5, 0.001)))
	how.initial_velocity_min = slow
	how.initial_velocity_max = fast
	how.gravity = Vector3.UP * o["ParticleGravity"] * unit
	var colors := Gradient.new() # each particle gets its own mix of the two
	colors.set_color(0, LevelBuilder._color(o["Color1"]))
	colors.set_color(1, LevelBuilder._color(o["Color2"]))
	how.color_initial_ramp = GradientTexture1D.new()
	how.color_initial_ramp.gradient = colors
	var life := Gradient.new() # out softly instead of all at once
	life.set_color(0, Color.WHITE)
	life.set_color(1, Color(1, 1, 1, 0))
	life.add_point(0.65, Color.WHITE)
	how.color_ramp = GradientTexture1D.new()
	how.color_ramp.gradient = life
	if smoke: # spreads and turns while it rises
		var grow := Curve.new()
		grow.max_value = 2.0
		grow.add_point(Vector2(0.0, 0.7))
		grow.add_point(Vector2(1.0, 1.6))
		how.scale_curve = CurveTexture.new()
		how.scale_curve.curve = grow
		how.angle_max = 360.0
		how.angular_velocity_min = -20.0
		how.angular_velocity_max = 20.0
	process_material = how
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * o["ParticleRadius"] * WIDTH * unit
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.albedo_texture = picture
	if smoke: # no hard line where it meets a wall
		m.proximity_fade_enabled = true
		m.proximity_fade_distance = quad.size.x
	else: # bright enough to glow
		m.albedo_color = Color(2.0, 2.0, 2.0)
	quad.material = m
	draw_pass_1 = quad
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fall: float = 0.5 * how.gravity.y * lifetime * lifetime
	var reach: float = how.emission_box_extents.x + aside * lifetime + quad.size.x
	var room := AABB(Vector3.ONE * -reach, Vector3.ONE * reach * 2.0)
	visibility_aabb = room.expand(Vector3.UP * (fast * lifetime + maxf(fall, 0.0))).expand(Vector3.UP * minf(fall, 0.0)).merge(room)
	if basis != Basis.IDENTITY or o["Rotation"] != Vector3.ZERO:
		visibility_aabb = AABB(Vector3.ONE * -1.0, Vector3.ONE * 2.0).grow(visibility_aabb.size.length())
	emitting = false
	_on = o["StartOn"]
	if _on and _every == 0.0:
		preprocess = lifetime # steam that has always been there
	return true

func begin_if_active() -> void:
	emitting = _on and _every == 0.0

func receive(message: String, _from: Node3D) -> void:
	for order in Events.orders(message):
		match order[0]:
			"on", "start":
				preprocess = 0.0
				_switch(true)
			"off", "stop": _switch(false)
			"trigger", "toggle": _switch(not _on)
			"destroy", "remove": queue_free()

func running() -> bool:
	return _on

func _switch(on: bool) -> void:
	if on == _on:
		return
	_on = on
	_next = 0.0
	emitting = on and _every == 0.0

func _process(delta: float) -> void:
	if _every == 0.0 or not _on:
		return
	_since += delta
	if _since < _next:
		return
	_owed += _rate * minf(_since, BURST)
	_since = 0.0
	_next = randf() * _every # any moment up to the wait, as seen in the original
	while _owed >= 1.0:
		_owed -= 1.0
		sent += 1
		emit_particle(Transform3D.IDENTITY, Vector3.ZERO, Color.WHITE, Color.WHITE, 0)
