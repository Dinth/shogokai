class_name GameFiles
extends RefCounted
## Layered file lookup. Layers mounted later win, so mods override base data.

var _layers: Array = []
## What somebody worked out from a file and wants to keep for as long as these
## files are open, under a name of its own choosing: see Enlarger.name_in.
var memo := {}

func mount_archive(path: String) -> Error:
	var archive := RezArchive.new()
	var err := archive.open(path)
	if err == OK:
		_layers.append(archive)
	return err

func mount_folder(path: String) -> Error:
	var index := {}
	var err := _index_folder(path, "", index)
	if err == OK:
		_layers.append(index)
	return err

func read(path: String) -> PackedByteArray:
	var key := path.replace("\\", "/").to_upper()
	for i in range(_layers.size() - 1, -1, -1):
		var layer: Variant = _layers[i]
		if layer is RezArchive and layer.entries.has(key):
			return layer.read(key)
		if layer is Dictionary and layer.has(key):
			return FileAccess.get_file_as_bytes(layer[key])
	return PackedByteArray()

func has(path: String) -> bool:
	var key := path.replace("\\", "/").to_upper()
	return _layers.any(func(layer: Variant) -> bool:
		return layer.entries.has(key) if layer is RezArchive else layer.has(key))

func list(extension: String) -> PackedStringArray:
	var found := {}
	for layer: Variant in _layers:
		var keys: Array = layer.entries.keys() if layer is RezArchive else layer.keys()
		for key: String in keys:
			if key.get_extension() == extension.to_upper():
				found[key] = true
	return PackedStringArray(found.keys())

func _index_folder(root: String, relative: String, index: Dictionary) -> Error:
	var dir := DirAccess.open(root.path_join(relative))
	if dir == null:
		return DirAccess.get_open_error()
	for file in dir.get_files():
		index[relative.path_join(file).to_upper()] = root.path_join(relative).path_join(file)
	for folder in dir.get_directories():
		var err := _index_folder(root, relative.path_join(folder), index)
		if err != OK:
			return err
	return OK
