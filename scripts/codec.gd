## PS1 codec-style radio call, two-shot: the caller on the left, you on the right. Whoever's
## talking is lit up and their mouth moves; the other one sits dark, listening. The panel stays
## up for the whole exchange and slides away after the last line.
class_name Codec
extends Control

const PORTRAITS := {
	"okabe": ["res://assets/ui/okabe_a.png", "res://assets/ui/okabe_b.png", "MRS. OKABE"],
	"dee": ["res://assets/ui/dee_a.png", "res://assets/ui/dee_b.png", "DEE"],
	# both old radio voices are Gramps now: the old man who runs the tofu shop
	"general": ["res://assets/ui/gramps_a.png", "res://assets/ui/gramps_b.png", "GRAMPS"],
	"captain": ["res://assets/ui/gramps_a.png", "res://assets/ui/gramps_b.png", "GRAMPS"],
	"monkey": ["res://assets/ui/driver_a.png", "res://assets/ui/driver_b.png", "YOU"],
}
const YOU := "monkey"
const W := 262.0
const H := 58.0
const LIT := Color(1, 1, 1)
const DARK := Color(0.22, 0.27, 0.25)

var _queue: Array = []
var _tw: Tween
var _busy := false
var _open := false
var _left: TextureRect            # the caller
var _right: TextureRect           # you
var _name: Label
var _text: Label
var _left_frames: Array[Texture2D] = []
var _right_frames: Array[Texture2D] = []
var _speaking_left := true


func _ready() -> void:
	size = Vector2(W, H)
	scale = Vector2(0.72, 0.72)   # smaller, tucked in the corner
	position = Vector2(_home_x(), -90.0)
	var panel := Panel.new()
	panel.size = Vector2(W, H)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.035, 0.035, 0.85)
	sb.border_color = Color(0.5, 0.52, 0.46, 0.75)
	sb.set_border_width_all(1)
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)
	_left = _portrait(Vector2(5, 5))
	panel.add_child(_left)
	_right = _portrait(Vector2(W - 53, 5))
	panel.add_child(_right)
	_right_frames = [load(PORTRAITS[YOU][0]), load(PORTRAITS[YOU][1])]
	_right.texture = _right_frames[0]
	_left_frames = [load(PORTRAITS["general"][0]), load(PORTRAITS["general"][1])]
	_left.texture = _left_frames[0]
	_name = Label.new()
	_name.position = Vector2(58, 3)
	_name.size = Vector2(W - 116, 12)
	_name.add_theme_font_size_override("font_size", 8)
	_name.add_theme_color_override("font_color", Color(0.78, 0.36, 0.3))   # faded red, like a stamp
	panel.add_child(_name)
	_text = Label.new()
	_text.position = Vector2(58, 15)
	_text.size = Vector2(W - 116, 40)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.add_theme_font_size_override("font_size", 9)
	_text.add_theme_color_override("font_color", Color(0.84, 0.84, 0.8))
	_text.add_theme_constant_override("line_spacing", -2)
	_text.clip_text = true
	panel.add_child(_text)


func _portrait(at: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.position = at
	r.size = Vector2(48, 48)
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.modulate = DARK
	return r


## Top centre, under the route arrow: never over the car, the food or the controls.
func _home_x() -> float:
	var w: float = get_viewport_rect().size.x / InputSetup.ui_scale()
	return w - W * scale.x - 6.0   # top-right corner, out of the way of the road


func _shown_y() -> float:
	return 6.0


func say(who: String, line: String) -> void:
	_queue.append([who, line])
	if not _busy:
		_next()


## Cut in right now (drops whatever was queued): for moments that can't wait their turn.
func interrupt(who: String, line: String) -> void:
	if _tw and _tw.is_valid():
		_tw.kill()
	_queue.clear()
	_queue.append([who, line])
	_next()


func _next() -> void:
	if _queue.is_empty():
		_busy = false
		_open = false
		var out := create_tween()
		_tw = out
		out.tween_property(self, "position:y", -90.0, 0.15)
		return
	_busy = true
	var item: Array = _queue.pop_front()
	var who: String = item[0]
	var info: Array = PORTRAITS[who]
	_speaking_left = who != YOU
	if _speaking_left:
		_left_frames = [load(info[0]), load(info[1])]
	_left.texture = _left_frames[0]
	_right.texture = _right_frames[0]
	_left.modulate = LIT if _speaking_left else DARK
	_right.modulate = DARK if _speaking_left else LIT
	_name.text = info[2]
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if _speaking_left else HORIZONTAL_ALIGNMENT_RIGHT
	_text.text = item[1]
	_text.visible_characters = 0
	position.x = _home_x()
	var tw := create_tween()
	_tw = tw
	if not _open:
		position.y = -90.0
		tw.tween_property(self, "position:y", _shown_y(), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_open = true
	var chars: int = item[1].length()
	tw.tween_method(_type, 0, chars, chars * 0.035)
	tw.tween_interval(2.0)
	tw.tween_callback(_rest)
	tw.tween_callback(_next)


func _rest() -> void:
	_left.texture = _left_frames[0]
	_right.texture = _right_frames[0]


func _type(n: int) -> void:
	_text.visible_characters = n
	var f := (n / 2) % 2   # flap the speaker's mouth while the text types
	if _speaking_left:
		_left.texture = _left_frames[f]
	else:
		_right.texture = _right_frames[f]
