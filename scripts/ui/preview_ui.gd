class_name PreviewUI
extends Control
## 预览 HUD + 触屏操控：左上标题、底部视角名、桌面提示；触屏时显示摇杆/视角按钮/升降/巡游按钮。

var cam: PreviewCamera
var touch_mode := false
var show_hud := true
var title := "VOXEL BATTLEFIELD"
var subtitle := "MC 风格大战场 · 192×192×48 · 自由飞行预览"

var _pointers: Dictionary = {}
var _look := Vector2.ZERO
var _move := Vector2.ZERO
var _alt := 0.0
var _held := {"up": false, "down": false}
var _pressed := {"tour": false, "view": false}
var _stick_active := false
var _stick_center := Vector2.ZERO
var _stick_knob := Vector2.ZERO
var _stick_id := -999
var _f_cjk: Font
var _f_cjk_light: Font
var _f_label: Font
var _f_label_bold: Font
var _sb: StyleBoxFlat
var _sb_chip: StyleBoxFlat


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_f_cjk = Fonts.cjk(600)
	_f_cjk_light = Fonts.cjk(400)
	_f_label = Fonts.latin("label", 500)
	_f_label_bold = Fonts.latin("label", 700)
	_sb = StyleBoxFlat.new()
	_sb.bg_color = Color(0.025, 0.038, 0.052, 0.62)
	_sb.border_color = Color(0.60, 0.70, 0.78, 0.30)
	_sb.set_border_width_all(1)
	_sb.set_corner_radius_all(8)
	_sb_chip = StyleBoxFlat.new()
	_sb_chip.bg_color = Color(0.025, 0.038, 0.052, 0.66)
	_sb_chip.border_color = Color(1.0, 0.62, 0.28, 0.55)
	_sb_chip.set_border_width_all(1)
	_sb_chip.set_corner_radius_all(10)


func get_look() -> Vector2:
	if not touch_mode:
		return Vector2.ZERO
	var d := _look
	_look = Vector2.ZERO
	return d


func get_move() -> Vector2:
	return _move if touch_mode else Vector2.ZERO


func get_alt() -> float:
	if not touch_mode:
		return 0.0
	var v := 0.0
	if bool(_held["up"]):
		v += 1.0
	if bool(_held["down"]):
		v -= 1.0
	return v


func has_manual_input() -> bool:
	return _look.length() > 0.1 or _move.length() > 0.05 or _stick_active or bool(_held["up"]) or bool(_held["down"])


func consume(action: String) -> bool:
	var v := bool(_pressed.get(action, false))
	_pressed[action] = false
	return v


func _defs() -> Array:
	var w := size.x
	var h := size.y
	return [
		{"id": "up", "label": "上升", "r": 52.0, "pos": Vector2(w - 118.0, h - 318.0), "mode": "hold", "accent": Color(0.55, 0.82, 0.96)},
		{"id": "down", "label": "下降", "r": 52.0, "pos": Vector2(w - 236.0, h - 300.0), "mode": "hold", "accent": Color(0.55, 0.82, 0.96)},
		{"id": "tour", "label": "巡游", "r": 54.0, "pos": Vector2(w - 122.0, h - 168.0), "mode": "tap", "accent": Color(1.0, 0.62, 0.28)},
		{"id": "view", "label": "视角", "r": 54.0, "pos": Vector2(w - 258.0, h - 150.0), "mode": "tap", "accent": Color(0.84, 0.90, 0.93)},
	]


func _hit_button(pos: Vector2) -> String:
	for d in _defs():
		if pos.distance_to(d["pos"]) <= float(d["r"]) * 1.12:
			return str(d["id"])
	return ""


func _input(event: InputEvent) -> void:
	if not touch_mode or cam == null:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_pointer_down(event.index, event.position)
		else:
			_pointer_up(event.index)
	elif event is InputEventScreenDrag:
		_pointer_move(event.index, event.position, event.relative)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_pointer_down(-1, event.position)
			else:
				_pointer_up(-1)
	elif event is InputEventMouseMotion:
		if _pointers.has(-1):
			_pointer_move(-1, event.position, event.relative)


func _pointer_down(id: int, pos: Vector2) -> void:
	var bid := _hit_button(pos)
	if bid != "":
		_pointers[id] = {"kind": "button", "button": bid}
		if bid == "up" or bid == "down":
			_held[bid] = true
		else:
			_pressed[bid] = true
		return
	if pos.x < size.x * 0.45 and pos.y > size.y * 0.28 and not _stick_active:
		_pointers[id] = {"kind": "stick"}
		_stick_active = true
		_stick_id = id
		_stick_center = Vector2(clampf(pos.x, 124.0, size.x * 0.4), clampf(pos.y, size.y * 0.35, size.y - 136.0))
		_stick_knob = _stick_center
		_move = Vector2.ZERO
		return
	_pointers[id] = {"kind": "look"}


func _pointer_move(id: int, pos: Vector2, relative: Vector2) -> void:
	if not _pointers.has(id):
		return
	var p: Dictionary = _pointers[id]
	if str(p["kind"]) == "stick" and id == _stick_id:
		var v := pos - _stick_center
		if v.length() > 78.0:
			v = v.normalized() * 78.0
		_stick_knob = _stick_center + v
		_move = Vector2(v.x, -v.y) / 78.0
	elif str(p["kind"]) == "look":
		_look += relative


func _pointer_up(id: int) -> void:
	if not _pointers.has(id):
		return
	var p: Dictionary = _pointers[id]
	if str(p["kind"]) == "button":
		var bid := str(p["button"])
		if bid == "up" or bid == "down":
			_held[bid] = false
	elif str(p["kind"]) == "stick" and id == _stick_id:
		_stick_active = false
		_stick_id = -999
		_move = Vector2.ZERO
	_pointers.erase(id)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if not show_hud:
		return
	var w := size.x
	var h := size.y
	# ---- 左上标题 ----
	draw_style_box(_sb, Rect2(30.0, 28.0, 560.0, 100.0))
	draw_string(_f_label_bold, Vector2(50.0, 62.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(1.0, 0.62, 0.28))
	draw_string(_f_cjk_light, Vector2(50.0, 100.0), subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(0.86, 0.90, 0.93, 0.9))
	# ---- 右上：视角名 + 巡游状态 ----
	if cam != null:
		var vname := str(cam.views[cam.idx]["name"]) if cam.idx >= 0 and cam.idx < cam.views.size() else ""
		var tw := _f_cjk.get_string_size(vname, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		draw_style_box(_sb_chip, Rect2(w - 40.0 - tw - 48.0, 28.0, tw + 48.0, 48.0))
		draw_string(_f_cjk, Vector2(w - 40.0 - tw - 24.0, 60.0), vname, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.95, 0.97, 0.98))
		if cam.tour_active:
			var tt := "自动巡游中 · 拖动或按键接管"
			var tww := _f_cjk.get_string_size(tt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
			draw_style_box(_sb_chip, Rect2((w - tww - 44.0) * 0.5, 142.0, tww + 44.0, 42.0))
			draw_string(_f_cjk, Vector2((w - tww) * 0.5, 170.0), tt, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1.0, 0.78, 0.52))
	# ---- 底部提示 ----
	if touch_mode:
		_draw_touch(w, h)
	else:
		draw_style_box(_sb, Rect2(30.0, h - 30.0 - 64.0, 780.0, 64.0))
		draw_string(_f_cjk_light, Vector2(48.0, h - 30.0 - 26.0), "WASD 飞行 · Space/Shift 升降 · 鼠标视角 · 1-6 视角 · T 自动巡游 · ESC 释放鼠标", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.80, 0.86, 0.90))


func _draw_touch(w: float, h: float) -> void:
	# 摇杆
	var base_c := _stick_center if _stick_active else Vector2(178.0, h - 214.0)
	var base_a := 0.62 if _stick_active else 0.30
	draw_circle(base_c, 112.0, Color(0.03, 0.045, 0.06, 0.30 * base_a * 2.0))
	draw_arc(base_c, 112.0, 0.0, TAU, 56, Color(0.82, 0.88, 0.92, 0.42 * base_a * 2.0), 2.5, true)
	draw_arc(base_c, 112.0 * 0.34, 0.0, TAU, 32, Color(0.82, 0.88, 0.92, 0.16), 1.5, true)
	var knob_c := _stick_knob if _stick_active else base_c
	draw_circle(knob_c, 46.0, Color(0.08, 0.11, 0.14, 0.62 if _stick_active else 0.26))
	draw_arc(knob_c, 46.0, 0.0, TAU, 40, Color(1.0, 0.62, 0.28, 0.78 if _stick_active else 0.30), 2.5, true)
	draw_circle(knob_c, 12.0, Color(1.0, 0.62, 0.28, 0.55 if _stick_active else 0.22))
	if not _stick_active:
		_text_center("飞行", base_c + Vector2(0.0, 74.0), 20, Color(0.85, 0.9, 0.93, 0.45))
	# 按钮
	for d in _defs():
		var c: Vector2 = d["pos"]
		var r: float = float(d["r"])
		var bid := str(d["id"])
		var accent: Color = d["accent"]
		var on := false
		if bid == "up" or bid == "down":
			on = bool(_held[bid])
		elif bid == "tour":
			on = cam != null and cam.tour_active
		var fill := Color(0.03, 0.045, 0.06, 0.42)
		if on:
			fill = Color(accent.r, accent.g, accent.b, 0.30)
		draw_circle(c, r, fill)
		draw_arc(c, r, 0.0, TAU, 48, Color(accent.r, accent.g, accent.b, 0.85 if on else 0.50), 3.0 if on else 2.2, true)
		_text_center(str(d["label"]), c, 25, Color(0.96, 0.97, 0.98, 0.95 if on else 0.86))


func _text_center(text: String, center: Vector2, font_size: int, color: Color) -> void:
	var sz := _f_cjk.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var ascent := _f_cjk.get_ascent(font_size)
	var descent := _f_cjk.get_descent(font_size)
	var pos := Vector2(center.x - sz.x * 0.5, center.y + (ascent - descent) * 0.5)
	draw_string(_f_cjk, pos + Vector2(0.0, 1.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.0, 0.0, 0.0, color.a * 0.45))
	draw_string(_f_cjk, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)