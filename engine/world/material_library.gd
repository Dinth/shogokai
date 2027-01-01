class_name MaterialLibrary
extends RefCounted
## Builds physically based materials from user-supplied textures at load time.

## Strength of glowing windows, lamps and screens.
const GLOW := 2.0
## Strength of the baked light in levels without a sun, matched to the original.
const BAKED := 2.6
## The same for places under a sun that no cloud shadow darkens: in the sun's shade, and in the sun.
const CLEAR_SHADED := 2.4
const CLEAR_SUNNY := 2.8
## What shiny metal mirrors. Every level names this one as its EnvironmentMap; the original
## multiplies the skin by it where the skin's mask is dark, tried with a black and a white one.
const CHROME := "TEXTURES/CHROME.DTX"
const FALLBACK_SIZE := Vector2(64, 64)
## Texture pixels per second for one unit of a Pan rate. Measured by filming
## cloud drift in the original; the texture coordinates move backwards.
const PAN_SCALE := -0.3

var missing: PackedStringArray
var _files: GameFiles
var _floors := {}
var _images := {}
var _materials := {}
## Set for levels lit by a sun: {texture, strength, size, drift}.
var outdoor := {}
## Materials that change over time: {material, frames, fps, pan, warble}
var animated: Array[Dictionary] = []
## Thin fog over everything: colour, and its share as alpha.
var veil := Color(0, 0, 0, 0)
## Baked light pictures of the whole level.
var light_sheet: Texture2D
var _grain := _noise(false)
var _grain_normal := _noise(true)
## "Enlarged textures", as it stood when the level began to load.
var enlarging := Enlarger.on()
## Textures that were drawn small for want of a large picture: path to true.
var plain := {}
var _drawn_as := {} ## made once for each texture: its picture, its relief and its glow
var _just_shown := ["", null] ## the last large picture read, which is asked for twice running

## What a surface is made of, as stored in its texture: 10 stone, 20 metal,
## 30 wood, 40 glass, 50 energy, 60 building, 70 ground, 80 cloth, 90 plastic.
func floor_kind(path: String) -> int:
	if not _floors.has(path):
		var data := _files.read(path)
		var kind := data.decode_u32(20) if data.size() > 24 else 0
		_floors[path] = kind if kind >= 10 and kind < 100 else 10
	return _floors[path]

## The files call some concrete and brick metal too; their names tell them apart.
func is_metal(path: String) -> bool:
	var name_of := path.replace("\\", "/").get_file().to_lower()
	return floor_kind(path) / 10 == 2 and not ["crete", "uptown", "brick", "stone", "slum", "wood", "tabletop"].any(func(w: String) -> bool: return w in name_of)

var _chrome: Texture2D

func _init(files: GameFiles) -> void:
	_files = files

func texture_size(path: String) -> Vector2:
	var image := _image(path)
	return Vector2(image.get_size()) if image else FALLBACK_SIZE

func material(path: String, flags: int, effect := "", args := "") -> Material:
	var look := flags & (WorldFile.SURFACE_TRANSLUCENT | WorldFile.SURFACE_BRIGHT)
	var clouded := not outdoor.is_empty() and flags & WorldFile.SURFACE_CLOUDED != 0
	var key := "%s|%d|%s|%s|%s" % [path.to_upper(), look, effect.to_lower(), args, clouded]
	if not _materials.has(key):
		var made := _make(path, look, effect, args)
		if made is ShaderMaterial and clouded and effect.to_lower() != "rotate":
			made.set_shader_parameter("cloud_strength", outdoor.strength)
		elif made is ShaderMaterial and not outdoor.is_empty():
			made.set_shader_parameter("shaded", CLEAR_SHADED)
			made.set_shader_parameter("sunny", CLEAR_SUNNY)
		_materials[key] = made
	return _materials[key]

## Unlit variant for the sky diorama, drawn strictly in layer order.
func sky_material(path: String, flags: int, effect: String, args: String, layer: int) -> Material:
	var key := "sky%d|%s|%d|%s|%s" % [layer, path.to_upper(), flags, effect.to_lower(), args]
	if not _materials.has(key):
		var look := flags & WorldFile.SURFACE_TRANSLUCENT
		var made := _make(path, look, effect, args, true)
		if made is StandardMaterial3D:
			var m: StandardMaterial3D = made
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.normal_enabled = false
			m.detail_enabled = false
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.no_depth_test = true
			m.vertex_color_use_as_albedo = true # baked light, for dark silhouettes
			m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
			if look == 0: # solid layers ignore any stored mask
				var image := _shown(path)
				if image:
					var flat: Image = image.duplicate()
					flat.convert(Image.FORMAT_RGB8)
					m.albedo_texture = _texture(flat, true)
		made.render_priority = layer
		_materials[key] = made
	return _materials[key]

## True for bars, grids and leaves: nearly every spot is either there or not.
static func _cut_out(image: Image) -> bool:
	var clear := 0
	var between := 0
	for y in image.get_height():
		for x in image.get_width():
			var a := image.get_pixel(x, y).a
			clear += 1 if a < 0.1 else 0
			between += 1 if a >= 0.1 and a <= 0.9 else 0
	var all := image.get_width() * image.get_height()
	return clear > all / 10 and between < all / 4

func average_color(path: String) -> Color:
	var image := _image(path)
	if image == null:
		return Color.BLACK
	var sum := Color(0, 0, 0, 0)
	var count := 0
	for y in range(0, image.get_height(), 4):
		for x in range(0, image.get_width(), 4):
			sum += image.get_pixel(x, y)
			count += 1
	sum /= count
	return Color(sum.r, sum.g, sum.b)

## The average of a see-through picture as (red, green, blue, cover), with the
## colours already weakened by how much each spot covers.
func average_cover(path: String) -> Color:
	var image := _image(path)
	if image == null:
		return Color(0, 0, 0, 0)
	var sum := Color(0, 0, 0, 0)
	var count := 0
	for y in range(0, image.get_height(), 4):
		for x in range(0, image.get_width(), 4):
			var c := image.get_pixel(x, y)
			sum += Color(c.r * c.a, c.g * c.a, c.b * c.a, c.a)
			count += 1
	return sum / count

func advance(seconds: float) -> void:
	for a in animated:
		var frame: Texture2D = a.frames[int(seconds * a.fps) % a.frames.size()] if a.frames.size() > 1 else null
		if a.material is ShaderMaterial:
			var lit: ShaderMaterial = a.material
			if frame and lit.get_shader_parameter("image") != frame:
				lit.set_shader_parameter("image", frame)
			if a.pan != Vector2.ZERO:
				lit.set_shader_parameter("shift", (a.pan * seconds).posmod(1.0))
			elif a.warble != Vector2.ZERO:
				var sway: Vector2 = a.warble * sin(seconds * TAU * 0.5)
				lit.set_shader_parameter("stretch", Vector2.ONE + sway)
				lit.set_shader_parameter("shift", -sway * 0.5)
			continue
		var m: StandardMaterial3D = a.material
		if frame:
			if m.albedo_texture != frame:
				m.albedo_texture = frame
				if m.emission_enabled:
					m.emission_texture = frame
		if a.pan != Vector2.ZERO:
			var shift: Vector2 = (a.pan * seconds).posmod(1.0)
			m.uv1_offset = Vector3(shift.x, shift.y, 0.0)
		elif a.warble != Vector2.ZERO:
			var swell: Vector2 = a.warble * sin(seconds * TAU * 0.5)
			m.uv1_scale = Vector3(1.0 + swell.x, 1.0 + swell.y, 1.0)
			m.uv1_offset = Vector3(-swell.x, -swell.y, 0.0) * 0.5

func _animate(m: Material, path: String, effect: String, args: String, in_sky: bool) -> void:
	var entry := {"material": m, "frames": [], "fps": 1.0, "pan": Vector2.ZERO, "warble": Vector2.ZERO}
	if path.to_upper().ends_with(".SPR"):
		var strip := _sprite(path)
		entry.fps = maxf(strip.fps, 1.0)
		if strip.frames.size() > 1:
			for name: String in strip.frames:
				if _image(name):
					entry.frames.append(_picture(name, in_sky))
	var words := args.to_lower().split(" ", false)
	match effect.to_lower():
		"pan":
			if words.size() >= 2:
				entry.pan = Vector2(words[0].to_float(), words[1].to_float()) * PAN_SCALE / texture_size(path)
		"warble": # "center" gives amounts; other forms are not understood yet
			entry.warble = Vector2(0.03, 0.03)
			if words.size() >= 3 and words[0] == "center":
				entry.warble = Vector2(words[1].to_float(), words[2].to_float())
	if entry.frames.size() > 1 or entry.pan != Vector2.ZERO or entry.warble != Vector2.ZERO:
		animated.append(entry)

func _sprite(path: String) -> Dictionary:
	var d := _files.read(path)
	var strip := {"fps": 1.0, "frames": PackedStringArray()}
	if d.size() < 22:
		return strip
	strip.fps = float(d.decode_u32(4))
	strip.frames = pictures_of(_files, path)
	return strip

func _make(path: String, look: int, effect: String, args: String, in_sky := false) -> Material:
	if effect.to_lower() == "rotate" and _image(path):
		var spin := ShaderMaterial.new()
		spin.shader = preload("res://engine/world/spin.gdshader")
		spin.set_shader_parameter("image", _picture(path, in_sky))
		spin.set_shader_parameter("glow", 1.5 if look & WorldFile.SURFACE_BRIGHT else 0.0)
		return spin
	# Everything takes the baked light, moving pictures too, except what shines.
	var glowing := look & WorldFile.SURFACE_BRIGHT != 0
	if not in_sky and _image(path) and (not glowing or look & WorldFile.SURFACE_TRANSLUCENT):
		var lit := _make_baked(path)
		if look & WorldFile.SURFACE_TRANSLUCENT:
			lit.shader = preload("res://engine/world/baked_clear.gdshader")
			if _image(path).detect_alpha() == Image.ALPHA_NONE: # plain glass
				lit.set_shader_parameter("opacity", 0.5)
				lit.set_shader_parameter("polish", 1.0)
			elif _cut_out(_image(path)):
				lit.set_shader_parameter("keep", 0.7)
			if glowing: # as bright as a fully lit wall
				lit.set_shader_parameter("bright", 2.6 if outdoor.is_empty() else 1.5)
		_animate(lit, path, effect, args, false)
		return lit
	var m := StandardMaterial3D.new()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.roughness = 0.82
	var image := _image(path)
	if image == null:
		m.albedo_color = Color(0.5, 0.5, 0.5)
	else:
		var texture := _picture(path, in_sky)
		m.albedo_texture = texture
		if not in_sky: # the sky is drawn without relief, so none is worked out for it
			m.normal_enabled = true
			m.normal_scale = 1.0
			m.normal_texture = _relief_of(path)
		if look & WorldFile.SURFACE_BRIGHT:
			m.emission_enabled = true
			m.emission_texture = texture
			m.emission_energy_multiplier = 1.5
		elif not in_sky:
			var glow := _glow(path)
			if glow:
				m.emission_enabled = true
				m.emission_texture = glow
				m.emission_energy_multiplier = GLOW
	if look == 0: # generated fine grain, so surfaces stay crisp up close
		m.detail_enabled = true
		m.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
		m.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
		m.detail_albedo = _grain
		m.detail_normal = _grain_normal
		m.uv2_triplanar = true
		m.uv2_world_triplanar = true
		m.uv2_scale = Vector3.ONE * 0.6
	if look & WorldFile.SURFACE_TRANSLUCENT:
		if image and image.detect_alpha() != Image.ALPHA_NONE:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		else:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color.a = 0.5
		m.roughness = 0.2
		if not in_sky: # glass is often a single sheet; cloud boxes have other clouds outside
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_animate(m, path, effect, args, in_sky)
	return m

## The surface of a liquid. Lava lights itself.
func surface_material(path: String, tint: Color, glows: bool) -> Material:
	var image := _image(path)
	if image == null:
		return null
	var m := StandardMaterial3D.new()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.albedo_texture = _picture(path, false)
	m.albedo_color = tint
	m.cull_mode = BaseMaterial3D.CULL_DISABLED # also seen from below
	m.roughness = 0.2
	if glows:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if tint.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_animate(m, path, "warble", "center 0.02 0.02", false)
	return m

func _make_baked(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://engine/world/baked.gdshader")
	m.set_shader_parameter("image", _picture(path, false))
	m.set_shader_parameter("relief", _relief_of(path))
	m.set_shader_parameter("grain", _grain)
	m.set_shader_parameter("light_sheet", light_sheet)
	m.set_shader_parameter("veil", Vector4(veil.r, veil.g, veil.b, veil.a))
	m.set_shader_parameter("glow_map", _glow(path))
	m.set_shader_parameter("glow", GLOW)
	m.set_shader_parameter("metal", 1.0 if is_metal(path) else 0.0)
	_place_in_light(m)
	return m

## Every picture of a sprite, or the one plain picture: {"fps", "frames"}.
func strip(path: String) -> Dictionary:
	var found := {"fps": 1.0, "frames": []}
	var names := PackedStringArray([path])
	if path.to_upper().ends_with(".SPR"):
		var sprite := _sprite(path)
		found.fps = sprite.fps
		names = sprite.frames
	for name in names:
		name = Repairs.picture(name)
		var one := _plain(name) if _files.has(name) else null
		if one:
			found.frames.append(one)
	return found

## A plain texture from the user's files, or null.
func picture(path: String) -> Texture2D:
	return _plain(path)

## A texture's own small picture as the files hold it, made once however many
## ask for it: every lamp of a kind has the same glow, and a level has hundreds.
func _plain(path: String) -> ImageTexture:
	var key := "plain|" + path.to_upper()
	if not _drawn_as.has(key):
		var image := _image(path)
		_drawn_as[key] = _texture(image, false) if image else null
	return _drawn_as[key]

## All pictures of an animated one, and how many it shows each second.
func film(path: String) -> Dictionary:
	var strip := _sprite(path) if path.to_upper().ends_with(".SPR") else {"fps": 1.0, "frames": PackedStringArray([path])}
	var frames: Array[Texture2D] = []
	for name: String in strip.frames:
		if _files.has(name) and picture(name):
			frames.append(picture(name))
	return {"fps": strip.fps, "frames": frames, "solid": strip.frames.size() > 0 and _image(strip.frames[0]) != null and _image(strip.frames[0]).detect_alpha() == Image.ALPHA_NONE}

## Material for characters, weapons and props.
func model_material(path: String) -> Material:
	var key := "model|" + path.replace("\\", "/").to_upper()
	if _materials.has(key):
		return _materials[key]
	var m := ShaderMaterial.new()
	m.shader = preload("res://engine/models/model.gdshader")
	if path != "" and _image(path):
		_dress(m, path)
	if _chrome == null and _image(CHROME):
		_chrome = _texture(_image(CHROME), false)
	if _chrome:
		m.set_shader_parameter("chrome", _chrome)
	m.set_shader_parameter("veil", Vector4(veil.r, veil.g, veil.b, veil.a))
	m.set_shader_parameter("formed", Settings.values.get("formed", true)) # "Models shaped by light", see Stage.key_at
	if outdoor.is_empty():
		m.set_shader_parameter("baked_glow", BAKED)
	else: # no cloud darkens a body: the light in BodyLight is all it has
		m.set_shader_parameter("shaded", CLEAR_SHADED)
		m.set_shader_parameter("sunny", CLEAR_SUNNY)
	_materials[key] = m
	return m

## Settings shared by everything that takes the baked light.
func _place_in_light(m: ShaderMaterial) -> void:
	if outdoor.is_empty():
		m.set_shader_parameter("baked_glow", BAKED)
		return
	if not outdoor.get("cloudy", true):
		m.set_shader_parameter("shaded", CLEAR_SHADED)
		m.set_shader_parameter("sunny", CLEAR_SUNNY)
	var cover := _image(outdoor.texture) if outdoor.texture != "" else null
	if cover:
		m.set_shader_parameter("clouds", _texture(cover, false))
		m.set_shader_parameter("cloud_size", cover.get_width() * outdoor.size)
		m.set_shader_parameter("cloud_drift", outdoor.drift)

## What a model's material shows of its skin. Whoever draws with a copy of
## such a material passes these on when the skin changes, see Arsenal.redress.
const DRESS: PackedStringArray = ["image", "relief", "glow_map"]

func _dress(m: ShaderMaterial, path: String) -> void:
	m.set_shader_parameter("image", _picture(path, false))
	m.set_shader_parameter("relief", _relief_of(path))
	m.set_shader_parameter("glow_map", _glow(path))

## Gives the characters, weapons and props that were drawn small their large
## pictures, once those are made. Done behind the loading screen.
func refresh() -> void:
	for path: String in plain.keys():
		var large := Enlarger.keeps(_files, _source(path))
		var key := "model|" + path.replace("\\", "/").to_upper()
		if not large:
			continue
		plain.erase(path)
		_just_shown = ["", null]
		for kind: String in ["picture|", "sky|", "relief|", "glow|"]:
			_drawn_as.erase(kind + path.to_upper())
		if _materials.has(key):
			_dress(_materials[key], path)

## Surface relief estimated from brightness; no new artwork is involved. An
## enlarged picture has gentler steps from dot to dot, and is read as steeply.
static func _relief(image: Image, steep := 1.5) -> ImageTexture:
	var relief: Image = image.duplicate()
	relief.convert(Image.FORMAT_RGBA8)
	relief.bump_map_to_normal_map(steep)
	relief.generate_mipmaps()
	return ImageTexture.create_from_image(relief)

## The file a texture's picture is read from: an animated one stands for its first picture.
func _source(path: String) -> String:
	if path.to_upper().ends_with(".SPR"):
		var strip := _sprite(path)
		if strip.frames.size() > 0:
			return strip.frames[0]
	return path

## The pictures a texture name stands for: itself, or every picture of an animated one.
static func pictures_of(files: GameFiles, path: String) -> PackedStringArray:
	if not path.to_upper().ends_with(".SPR"):
		return PackedStringArray([path])
	var d := files.read(path)
	var frames := PackedStringArray()
	var pos := 20
	for i in (d.decode_u32(0) if d.size() >= 22 else 0):
		if pos + 2 > d.size() or pos + 2 + d.decode_u16(pos) > d.size():
			break
		frames.append(d.slice(pos + 2, pos + 2 + d.decode_u16(pos)).get_string_from_ascii())
		pos += 2 + d.decode_u16(pos)
	return frames

## The picture as it is drawn: the large one when "Enlarged textures" keeps
## one, else the one in the game's files. Sizes are always told by the latter.
func _shown(path: String) -> Image:
	var image := _image(path)
	if image == null or not enlarging:
		return image
	if _just_shown[0] == path:
		return _just_shown[1]
	var source := _source(path)
	var data := _files.read(source)
	var large := Enlarger.fetch(data, false, Enlarger.name_in(_files, source))
	if large == null and Enlarger.worth(data):
		plain[path] = true
	_just_shown = [path, large if large else image]
	return _just_shown[1]

func _picture(path: String, in_sky: bool) -> ImageTexture:
	var key := ("sky|" if in_sky else "picture|") + path.to_upper()
	if not _drawn_as.has(key):
		_drawn_as[key] = _texture(_shown(path), in_sky)
	return _drawn_as[key]

func _relief_of(path: String) -> ImageTexture:
	var key := "relief|" + path.to_upper()
	if not _drawn_as.has(key):
		var image := _shown(path)
		_drawn_as[key] = _relief(image, 1.5 * image.get_width() / _image(path).get_width())
	return _drawn_as[key]

## A texture with mipmaps. Sky textures are stored so that the renderer reads
## plain screen colours, which lets the layers blend as they did in the original.
static func _texture(image: Image, in_sky: bool) -> ImageTexture:
	var copy: Image = image.duplicate()
	if in_sky:
		if copy.get_format() != Image.FORMAT_RGB8:
			copy.convert(Image.FORMAT_RGBA8)
		copy.linear_to_srgb()
	copy.generate_mipmaps()
	return ImageTexture.create_from_image(copy)

static func _noise(as_normal: bool) -> NoiseTexture2D:
	var source := FastNoiseLite.new()
	source.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	source.frequency = 0.02
	source.fractal_octaves = 6
	source.fractal_gain = 0.65
	var texture := NoiseTexture2D.new()
	texture.width = 1024
	texture.height = 1024
	texture.seamless = true
	texture.generate_mipmaps = true
	texture.noise = source
	texture.as_normal_map = as_normal
	texture.bump_strength = 6.0
	if not as_normal:
		var ramp := Gradient.new()
		ramp.set_color(0, Color(0.62, 0.62, 0.62))
		ramp.set_color(1, Color.WHITE)
		texture.color_ramp = ramp
	return texture

## The glowing parts of a still texture, or null.
func _glow(path: String) -> ImageTexture:
	if path.to_upper().ends_with(".SPR"):
		return null
	var key := "glow|" + path.to_upper()
	if not _drawn_as.has(key):
		var data := _files.read(path)
		var glow := Enlarger.fetch(data, true, Enlarger.name_in(_files, path)) if enlarging else null
		if glow == null:
			glow = DtxTexture.decode_glow(data)
		if glow:
			glow.generate_mipmaps()
		_drawn_as[key] = ImageTexture.create_from_image(glow) if glow else null
	return _drawn_as[key]

func _image(path: String) -> Image:
	var key := path.to_upper()
	if not _images.has(key):
		var source := path
		if key.ends_with(".SPR"): # the first frame sets size and relief
			var strip := _sprite(path)
			if strip.frames.size() > 0:
				source = strip.frames[0]
		_images[key] = DtxTexture.decode(_files.read(source))
		if _images[key] == null:
			missing.append(path)
			# The original draws a lost picture as plain white under the baked light.
			if key.replace("\\", "/").begins_with("TEXTURES/"):
				_images[key] = Image.create(8, 8, true, Image.FORMAT_RGB8)
				_images[key].fill(Color.WHITE)
	return _images[key]
