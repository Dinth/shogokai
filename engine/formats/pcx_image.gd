class_name PcxImage
extends RefCounted
## Decodes 256-colour PCX pictures, a publicly documented format.

static func decode(data: PackedByteArray) -> Image:
	if data.size() < 128 + 769 or data[0] != 10 or data[3] != 8 or data[65] != 1:
		return null
	var wide := data.decode_u16(8) - data.decode_u16(4) + 1
	var high := data.decode_u16(10) - data.decode_u16(6) + 1
	var stride := data.decode_u16(66)
	var colours := data.size() - 768
	var at := 128
	# A damaged header may claim any size. Two bytes of the file give 63 dots at
	# most, so a picture cannot be larger than its file allows.
	if wide < 1 or high < 1 or wide > Image.MAX_WIDTH or high > Image.MAX_HEIGHT or wide * high > (colours - at) * 32:
		return null
	var picture := Image.create_empty(wide, high, false, Image.FORMAT_RGBA8)
	for y in high:
		var x := 0
		while x < stride and at < colours:
			var value := data[at]
			var run := 1
			at += 1
			if value >= 192: # a repeat count, then the colour
				run = value & 63
				value = data[at]
				at += 1
			var c := colours + value * 3
			for i in run:
				if x < wide:
					picture.set_pixel(x, y, Color8(data[c], data[c + 1], data[c + 2]))
				x += 1
	return picture
