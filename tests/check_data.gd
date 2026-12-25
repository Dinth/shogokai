extends SceneTree
## Usage: godot --headless --path shogokai -s tests/check_data.gd -- <game folder> <output folder>

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var files := GameFiles.new()
	for archive in ["SHOGO.REZ", "SOUND.REZ"]:
		print(archive, " mount: ", error_string(files.mount_archive(args[0].path_join(archive))))
	for ext in ["DTX", "ABC", "SPR", "DAT", "WAV"]:
		print(ext, ": ", files.list(ext).size())
	var paths := files.list("DTX")
	var good := 0
	var masked: Array[Image] = []
	var plain: Array[Image] = []
	var failed: Array[String] = []
	var began := Time.get_ticks_msec()
	for path in paths:
		var image := DtxTexture.decode(files.read(path))
		if image == null:
			failed.append(path)
			continue
		good += 1
		if image.get_width() == 128 and image.get_height() == 128:
			var group := masked if image.detect_alpha() != Image.ALPHA_NONE else plain
			group.append(image)
	print("decoded ", good, "/", paths.size(), " in ", Time.get_ticks_msec() - began, " ms")
	print("not decoded: ", failed.size())
	for path in failed.slice(0, 6):
		print("  ", path, " ", files.read(path).slice(0, 48).hex_encode())
	var sheet := Image.create(1024, 512, false, Image.FORMAT_RGBA8)
	sheet.fill(Color.MAGENTA)
	for row in 4:
		var group := plain if row < 2 else masked
		for col in 8:
			var n := row % 2 * 8 + col
			if n < group.size():
				var pick := group[n * group.size() / 16]
				sheet.blend_rect(pick, Rect2i(0, 0, 128, 128), Vector2i(col * 128, row * 128))
	print("sheet: ", error_string(sheet.save_png(args[1].path_join("dtx_sheet.png"))))
	quit(0 if good > 0 else 1)
