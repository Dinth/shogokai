class_name Teller
extends CanvasLayer
## Tells the story: scenes with their black bars, messages from friends,
## objectives and choices.

const INK := Hud.INK
const LINE := 21.0
const BAR := 1.0 / 6.0 ## height of each bar, measured in the original

var objectives := {} ## number to true when completed
var said: PackedStringArray ## every message, for tests
var scenes := 0
var _stage: Stage
var _board := Control.new()
var _cameras: Array[CutCamera] = []
var _texts: Array = [] ## waiting messages as [picture, name, text]
var _text_left := 0.0
var _choices := []
var _note := ""
var _note_left := 0.0
var _figure: ModelView
var _pictures := {}

func setup(stage: Stage) -> void:
	_stage = stage
	layer = 2
	_board.set_anchors_preset(Control.PRESET_FULL_RECT)
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.draw.connect(_draw_board)
	add_child(_board)

# Scenes

func watching() -> bool:
	return not _cameras.is_empty()

func begin(camera: CutCamera) -> void:
	_cameras.erase(camera)
	_cameras.append(camera)
	scenes += 1
	_show(camera)

func finish(camera: CutCamera) -> void:
	if not camera in _cameras:
		return
	var was_on := _cameras[-1] == camera
	_cameras.erase(camera)
	if was_on:
		_show(_cameras[-1] if not _cameras.is_empty() else null)

## Hides the hands and panels of a player who arrives while a scene runs.
func refresh() -> void:
	if watching():
		_show(_cameras[-1])

## Leaves the scene at once. What it set in motion carries on.
func skip() -> void:
	_cameras.clear()
	_show(null)

func _show(camera: CutCamera) -> void:
	var player: Player = _stage.player()
	var view: Camera3D = camera if camera else player.camera if player else null
	if view == null:
		return
	view.reset_physics_interpolation()
	view.make_current()
	if _stage.sky:
		_stage.sky.follow = view
	if player == null or player.arsenal == null:
		return
	if player.arsenal:
		player.arsenal.visible = camera == null
		player.hud.visible = camera == null
	if camera and _figure == null:
		_figure = _stage.player_figure(player)
	if _figure:
		_figure.visible = camera != null
		if camera:
			_figure.play("ir1", true)
			_figure.set_light(_stage.light_at(player.global_position))

# Words

func transmit(picture: String, text: String) -> void:
	if text == "":
		return
	said.append(text)
	_texts.append([_portrait(picture), text])
	if _texts.size() == 1:
		_text_left = _reading_time(text)
		_stage.sounds.play("SOUNDS/INTERFACE/TRANSMISSION.WAV")

## Long enough to read; the original keeps a short message about five seconds.
static func _reading_time(text: String) -> float:
	return clampf(text.length() * 0.06, 5.0, 14.0)

func _portrait(picture: String) -> Texture2D:
	if picture != "" and not _pictures.has(picture):
		var image := PcxImage.decode(_stage.read("INTERFACE/TRANPIX/" + picture.get_file()))
		if image:
			image.convert(Image.FORMAT_RGBA8)
			for y in image.get_height(): # pure blue marks what is see-through
				for x in image.get_width():
					if image.get_pixel(x, y).is_equal_approx(Color.BLUE):
						image.set_pixel(x, y, Color.TRANSPARENT)
		_pictures[picture] = ImageTexture.create_from_image(image) if image else null
	return _pictures.get(picture)

func note(text: String) -> void:
	if text != "":
		said.append(text)
		_note = text
		_note_left = 2.5

func change(add: String, done: String, remove: String) -> void:
	var fresh := false
	for id in add.split_floats(" ", false):
		if id > 0.0 and not objectives.has(int(id)):
			objectives[int(id)] = false
			fresh = true
	for id in done.split_floats(" ", false):
		if id > 0.0 and objectives.get(int(id), true) == false:
			objectives[int(id)] = true
			note("Objective completed")
	for id in remove.split_floats(" ", false):
		objectives.erase(int(id))
	if fresh:
		note("New objective - hold %s to read" % Settings.key_name("objectives"))

func ask(choices: Array) -> void:
	_choices = choices

func asking() -> bool:
	return not _choices.is_empty()

func answer(number: int) -> void:
	if number >= 1 and number <= _choices.size():
		var choice: Array = _choices[number - 1]
		_choices = []
		_stage.events.send(choice[1], choice[2])

func _process(delta: float) -> void:
	if not watching(): # a note waits until the scene is over
		_note_left -= delta
	if not _texts.is_empty():
		_text_left -= delta
		if _text_left <= 0.0:
			_texts.pop_front()
			if not _texts.is_empty():
				_text_left = _reading_time(_texts[0][1])
	_board.queue_redraw()

func _physics_process(_delta: float) -> void:
	if watching() and _figure:
		var player: Player = _stage.player()
		if player:
			var tall := _figure.dims("ir1").y * LevelBuilder.UNIT
			_figure.global_transform = Transform3D(player.global_basis, player.global_position + Vector3.UP * (tall - player.half_height))

func _draw_board() -> void:
	var size := _board.size
	var font := ThemeDB.fallback_font
	if watching():
		_board.draw_rect(Rect2(0, 0, size.x, size.y * BAR), Color.BLACK)
		_board.draw_rect(Rect2(0, size.y * (1.0 - BAR), size.x, size.y * BAR + 1.0), Color.BLACK)
	if not _texts.is_empty():
		var words: Array = _texts[0]
		var at := Vector2(24, 20)
		if words[0]: # a face on the left, and the name along the top
			var big: Vector2 = words[0].get_size() * (80.0 / words[0].get_height())
			_board.draw_texture_rect(words[0], Rect2(at, big), false)
			at += Vector2(92, 24)
		_board.draw_multiline_string(font, at + Vector2(0, 16), words[1], HORIZONTAL_ALIGNMENT_LEFT, 560, 18, 6, INK)
	if _note_left > 0.0 and not watching():
		_board.draw_string(font, Vector2(0, size.y * 0.72), _note, HORIZONTAL_ALIGNMENT_CENTER, size.x, 22, Color(INK, clampf(_note_left, 0.0, 1.0)))
	if asking():
		var top := size.y * 0.5 - _choices.size() * 20.0
		_board.draw_rect(Rect2(size.x * 0.15, top - 34, size.x * 0.7, _choices.size() * 40.0 + 40), Hud.PLATE)
		for i in _choices.size():
			_board.draw_string(font, Vector2(size.x * 0.17, top + i * 40.0), "%d  %s" % [i + 1, _choices[i][0]], HORIZONTAL_ALIGNMENT_LEFT, size.x * 0.66, 20, INK)
	elif Input.is_action_pressed("objectives") and not objectives.is_empty():
		var tall := objectives.size() * 28.0 + 56.0
		_board.draw_rect(Rect2(size.x * 0.2, size.y * 0.25, size.x * 0.6, tall), Hud.PLATE)
		var y := size.y * 0.25 + 32.0
		_board.draw_string(font, Vector2(size.x * 0.22, y), "OBJECTIVES", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Hud.EDGE)
		for id: int in objectives:
			y += 28.0
			var mark := "done   " if objectives[id] else "open   "
			_board.draw_string(font, Vector2(size.x * 0.22, y), mark + _stage.texts.line(id), HORIZONTAL_ALIGNMENT_LEFT, size.x * 0.56, 18, Color(INK, 0.5) if objectives[id] else INK)
