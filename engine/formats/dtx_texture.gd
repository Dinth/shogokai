class_name DtxTexture
extends RefCounted
## Decodes 8-bit palettised textures, with an optional 4-bit alpha mask.

const HEADER := 44
const PALETTE := 1024
const MIPS := 4
## Header bit for textures with glowing parts. Those parts use the last ten
## palette slots: every flagged texture in the original data does.
const GLOWS := 1
const FIRST_GLOWING_SLOT := 246

## Returns null when the layout is not one we have verified.
static func decode(data: PackedByteArray) -> Image:
	if data.size() < HEADER + PALETTE or data.decode_u32(0) != 0 or data.decode_s32(4) != -2:
		return null
	var w := data.decode_u16(8)
	var h := data.decode_u16(10)
	if w == 0 or h == 0:
		return null
	var pixels := HEADER + PALETTE
	var chain := 0
	for m in MIPS:
		chain += maxi(1, w >> m) * maxi(1, h >> m)
	if data.size() < pixels + chain:
		return null
	var rgba := PackedInt32Array()
	rgba.resize(256)
	for i in 256:
		var p := HEADER + i * 4 # stored as A, R, G, B
		rgba[i] = data[p + 1] | data[p + 2] << 8 | data[p + 3] << 16
	var mask := pixels + chain
	var has_mask := data.size() >= mask + (w * h + 1) / 2
	var out := PackedInt32Array()
	out.resize(w * h)
	for i in w * h:
		var alpha := 255
		if has_mask:
			alpha = (data[mask + (i >> 1)] >> ((i & 1) * 4) & 15) * 17
		out[i] = rgba[data[pixels + i]] | alpha << 24
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, out.to_byte_array())

## The glowing pixels on black, or null when the texture has none.
static func decode_glow(data: PackedByteArray) -> Image:
	if data.size() < HEADER + PALETTE or data.decode_u32(16) & GLOWS == 0:
		return null
	var image := decode(data)
	if image == null:
		return null
	var pixels := image.get_data()
	var any := false
	for i in image.get_width() * image.get_height():
		if data[HEADER + PALETTE + i] < FIRST_GLOWING_SLOT:
			pixels.encode_u32(i * 4, 0xff000000)
		else:
			any = true
	return Image.create_from_data(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8, pixels) if any else null

## Where the texture glows: white there and clear elsewhere, or null when it
## glows nowhere.
static func glow_places(data: PackedByteArray) -> Image:
	if data.size() < HEADER + PALETTE or data.decode_u32(16) & GLOWS == 0:
		return null
	var w := data.decode_u16(8)
	var h := data.decode_u16(10)
	if w == 0 or h == 0 or data.size() < HEADER + PALETTE + w * h:
		return null
	var places := PackedInt32Array()
	places.resize(w * h)
	var any := false
	for i in w * h:
		if data[HEADER + PALETTE + i] >= FIRST_GLOWING_SLOT:
			places[i] = -1
			any = true
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, places.to_byte_array()) if any else null
