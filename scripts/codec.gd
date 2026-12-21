## PS1 codec-style radio call: portrait slides in, text types out, mouth flaps, slides away.
class_name Codec
extends Control

const PORTRAITS := {
	"okabe": ["res://assets/ui/okabe_a.png", "res://assets/ui/okabe_b.png", "MRS. OKABE"],
	"dee": ["res://assets/ui/dee_a.png", "res://assets/ui/dee_b.png", "DEE"],
	# both old radio voices are Gramps now: the old man who runs the tofu shop
	"general": ["res://assets/ui/gramps_a.png", "res://assets/ui/gramps_b.png", "GRAMPS"],
	"captain": ["res://assets/ui/gramps_a.png", "res://assets/ui/gramps_b.png", "GRAMPS"],
	"monkey": ["res://assets/ui/driver_a.png", "res://assets/ui/driver_b.png", "YOU"],   # placeholder driver (monkey art: monkey_a/b.png)
}

var _queue: Array = []
var _tw: Tween
var _busy := false
var _face: TextureRect
var _name: Label
var _text: Label
var _frames: Array[Texture2D] = []


func _ready() -> void:
	position = Vector2(-200, 178)
	var panel := Panel.new()
	panel.size = Vector2(192, 58)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.035, 0.035, 0.82)
	sb.border_color = Color(0.5, 0.52, 0.46, 0.75)
	sb.set_border_width_all(1)
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)
	_face = TextureRect.new()
	_face.position = Vector2(5, 5)
	_face.size = Vector2(48, 48)
	_face.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE   # portraits can be 48 or 64 px
	_face.stretch_mode = TextureRect.STRETCH_SCALE
	panel.add_child(_face)
	_name = Label.new()
	_name.position = Vector2(58, 3)
	_name.add_theme_font_size_override("font_size", 8)
	_name.add_theme_color_override("font_color", Color(0.78, 0.36, 0.3))   # faded red, like a stamp
	panel.add_child(_name)
	_text = Label.new()
	_text.position = Vector2(58, 15)
	_text.size = Vector2(130, 40)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.add_theme_font_size_override("font_size", 9)
	_text.add_theme_color_override("font_color", Color(0.84, 0.84, 0.8))
	_text.add_theme_constant_override("line_spacing", -2)
	_text.clip_text = true   # never spill out of the box, whatever the resolution
	panel.add_child(_text)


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
		return
	_busy = true
	var item: Array = _queue.pop_front()
	var info: Array = PORTRAITS[item[0]]
	_frames = [load(info[0]), load(info[1])]
	_face.texture = _frames[0]
	_name.text = info[2]
	_text.text = item[1]
	_text.visible_characters = 0
	var tw := create_tween()
	_tw = tw
	tw.tween_property(self, "position:x", 8.0, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var chars: int = item[1].length()
	tw.tween_method(_type, 0, chars, chars * 0.035)
	tw.tween_interval(2.2)
	tw.tween_callback(func(): _face.texture = _frames[0])
	tw.tween_property(self, "position:x", -200.0, 0.15)
	tw.tween_callback(_next)


func _type(n: int) -> void:
	_text.visible_characters = n
	_face.texture = _frames[(n / 2) % 2]   # flap the mouth while text types
