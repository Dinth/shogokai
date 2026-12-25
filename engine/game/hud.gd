class_name Hud
extends CanvasLayer
## Health, armour, rounds, aim point and messages. Drawn here, no pictures.

const INK := Color(0.72, 0.9, 1.0)
const PLATE := Color(0.03, 0.07, 0.16, 0.72)
const EDGE := Color(0.25, 0.6, 1.0, 0.8)

var player: Player
var _board := Control.new()
var dive := DiveView.new()
var _message := ""
var _message_left := 0.0
var _pain := 0.0
var _glare := Color(1, 1, 1, 0)
var _shine := ColorRect.new()
var _hit := 0.0
var _dark := 0.0
var _darkening := false

func _ready() -> void:
	add_child(dive)
	_shine.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shine.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shine.material = CanvasItemMaterial.new()
	_shine.material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_shine.visible = false
	add_child(_shine)
	_board.set_anchors_preset(Control.PRESET_FULL_RECT)
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.draw.connect(_draw_board)
	add_child(_board)

func tell(text: String, seconds := 2.5) -> void:
	_message = text
	_message_left = seconds

func pain(amount: float) -> void:
	_pain = clampf(_pain + amount, 0.0, 0.55)

## A burst close by lights up the view for a moment.
func glare(color: Color) -> void:
	if color.a > _glare.a:
		_glare = color

func darken() -> void:
	_darkening = true

func struck() -> void:
	_hit = 0.12

func _process(delta: float) -> void:
	_pain = move_toward(_pain, 0.0, delta * 0.7)
	_glare.a = move_toward(_glare.a, 0.0, delta * 0.6)
	_shine.color = Color(_glare.r * _glare.a, _glare.g * _glare.a, _glare.b * _glare.a)
	_shine.visible = _glare.a > 0.0
	_hit -= delta
	if _darkening:
		_dark = move_toward(_dark, 1.0, delta * 5.0)
	_message_left -= delta
	_board.queue_redraw()

func _plate(at: Vector2, label: String, value: String, low := false) -> void:
	var font := ThemeDB.fallback_font
	var box := Rect2(at, Vector2(118, 50))
	_board.draw_rect(box, PLATE)
	_board.draw_rect(Rect2(at, Vector2(3, 50)), Color(1.0, 0.35, 0.25) if low else EDGE)
	_board.draw_string(font, at + Vector2(14, 31), value, HORIZONTAL_ALIGNMENT_LEFT, 96, 28, Color(1.0, 0.45, 0.35) if low else INK)
	_board.draw_string(font, at + Vector2(14, 45), label, HORIZONTAL_ALIGNMENT_LEFT, 96, 11, EDGE)

func _draw_board() -> void:
	if player == null or player.arsenal == null:
		return
	var size := _board.size
	var font := ThemeDB.fallback_font
	if _pain > 0.0:
		_board.draw_rect(Rect2(Vector2.ZERO, size), Color(0.8, 0.0, 0.0, _pain))
	if player.health <= 0.0:
		_board.draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.0, _dark))
		_board.draw_rect(Rect2(Vector2.ZERO, size), Color(0.25, 0.0, 0.0, 0.45))
		_board.draw_string(font, Vector2(0, size.y * 0.45), "YOU FELL", HORIZONTAL_ALIGNMENT_CENTER, size.x, 54, Color.WHITE)
		_board.draw_string(font, Vector2(0, size.y * 0.45 + 40), "Press fire to start the level again", HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, INK)
		return
	var mech := player.most >= 1000.0
	_plate(Vector2(24, size.y - 74), "ENERGY" if mech else "HEALTH", str(ceili(player.health)), player.health < player.most * 0.25)
	_plate(Vector2(152, size.y - 74), "ARMOR", str(ceili(player.armour)))
	if player.breath < Player.BREATH:
		var left := player.breath / Player.BREATH
		var tube := Rect2(Vector2(size.x - 40, size.y - 190), Vector2(14, 80))
		_board.draw_rect(tube, PLATE)
		_board.draw_rect(Rect2(tube.position + Vector2(0, 80.0 * (1.0 - left)), Vector2(14, 80.0 * left)), Color(1.0, 0.25, 0.2).lerp(EDGE, left))
		_board.draw_rect(tube, INK if left > 0.0 else Color(1.0, 0.35, 0.25), false, 1.5)
	var arms := player.arsenal
	if arms.held >= 0:
		if arms.rounds() >= 0:
			_plate(Vector2(size.x - 142, size.y - 74), "AMMUNITION", str(arms.rounds()), arms.rounds() == 0)
		_board.draw_string(font, Vector2(size.x - 424, size.y - 84), Arms.of(arms.held).name, HORIZONTAL_ALIGNMENT_RIGHT, 400, 16, INK)
	var middle := size * 0.5
	var ink := Color(1.0, 0.4, 0.3) if _hit > 0.0 else Color(INK, 0.85)
	for way: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		_board.draw_line(middle + way * 5.0, middle + way * 12.0, ink, 2.0)
	if _message_left > 0.0:
		_board.draw_string(font, Vector2(0, size.y * 0.78), _message, HORIZONTAL_ALIGNMENT_CENTER, size.x, 22, Color(INK, clampf(_message_left, 0.0, 1.0)))
