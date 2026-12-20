class_name TouchUI
extends Control
## 触屏操控层：左/右半屏浮动摇杆、视角拖动、可自定义按钮（Settings.touch_layout）。
## 仅暴露输入状态给玩家控制器；按钮位置/半径/透明度全部读写 Settings，支持布局编辑器复用绘制逻辑。

signal pause_pressed

var active := false
var vehicle_mode := false
var _pointers: Dictionary = {}   # pointer_id -> {"role": "stick"|"look"|"button", "button": String}
var _held: Dictionary = {}       # button id -> bool
var _pressed: Dictionary = {}    # button id -> true（边沿触发，consume 清除）
var _look := Vector2.ZERO
var _move := Vector2.ZERO
var _stick_active := false
var _stick_id := -999
var _stick_center := Vector2.ZERO
var _stick_knob := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	set_process(true)


func set_active(on: bool) -> void:
	active = on
	visible = on
	if not on:
		release_all()
	queue_redraw()


func release_all() -> void:
	_pointers.clear()
	_held.clear()
	_pressed.clear()
	_look = Vector2.ZERO
	_move = Vector2.ZERO
	_stick_active = false
	_stick_id = -999


func get_move() -> Vector2:
	return _move


func consume_look() -> Vector2:
	var v := _look
	_look = Vector2.ZERO
	return v


func is_down(id: String) -> bool:
	return bool(_held.get(id, false))


func consume_press(id: String) -> bool:
	if bool(_pressed.get(id, false)):
		_pressed[id] = false
		return true
	return false


func _stick_base() -> Vector2:
	var nx := 0.84 if Settings.touch_left_handed else 0.16
	return Vector2(size.x * nx, size.y * 0.76)


func _pause_center() -> Vector2:
	return Vector2(size.x - 42.0, 40.0)


func _accent(id: String) -> Color:
	match id:
		"fire":
			return Color(1.0, 0.62, 0.28)
		"ads":
			return Color(0.55, 0.82, 0.96)
		"grenade":
			return Color(1.0, 0.84, 0.35)
		"interact":
			return Color(0.58, 0.90, 0.62)
		"reload", "switch":
			return Color(0.86, 0.92, 0.96)
		_:
			return Color(0.82, 0.88, 0.92)


func _veh_defs() -> Array:
	var vx := size.x * (0.56 if Settings.touch_left_handed else 0.44)
	var rr := 40.0 * Settings.touch_scale * (size.y / 900.0)
	return [
		{"id": "vehicle_view", "label": "视角", "c": Vector2(vx, size.y * 0.54), "r": rr, "accent": Color(0.55, 0.82, 0.96)},
		{"id": "vehicle_seat", "label": "换座", "c": Vector2(vx, size.y * 0.70), "r": rr, "accent": Color(1.0, 0.62, 0.28)},
	]


func _hit_button(pos: Vector2) -> String:
	if vehicle_mode:
		for vd in _veh_defs():
			if pos.distance_to(vd["c"]) <= float(vd["r"]) * 1.15:
				return str(vd["id"])
	for t in Settings.TOUCH_DEFS:
		var id := str(t["id"])
		var b := Settings.touch_button(id)
		if not bool(b.get("shown", true)):
			continue
		var c := Settings.touch_screen_pos(id, size)
		var r := Settings.touch_radius_px(id, size.y) * 1.15
		if pos.distance_to(c) <= r:
			return id
	return ""


func _stick_zone(pos: Vector2) -> bool:
	if pos.y < 90.0 or pos.y > size.y - 20.0:
		return false
	var right_side := Settings.touch_left_handed
	return pos.x > size.x * 0.5 if right_side else pos.x < size.x * 0.5


func _input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_down(event.index, event.position)
		else:
			_up(event.index)
	elif event is InputEventScreenDrag:
		_move_ptr(event.index, event.position, event.relative)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_down(-1, event.position)
		else:
			_up(-1)
	elif event is InputEventMouseMotion:
		if _pointers.has(-1):
			_move_ptr(-1, event.position, event.relative)


func _down(id: int, pos: Vector2) -> void:
	if pos.distance_to(_pause_center()) <= 30.0:
		pause_pressed.emit()
		return
	var bid := _hit_button(pos)
	if bid != "":
		_pointers[id] = {"role": "button", "button": bid}
		_held[bid] = true
		if bid != "fire" and bid != "ads":
			_pressed[bid] = true
		return
	if _stick_zone(pos) and not _stick_active:
		_pointers[id] = {"role": "stick"}
		_stick_active = true
		_stick_id = id
		var base := _stick_base()
		if Settings.touch_floating_stick:
			_stick_center = Vector2(clampf(pos.x, 100.0, size.x - 100.0), clampf(pos.y, 120.0, size.y - 100.0))
		else:
			_stick_center = base
		_stick_knob = _stick_center
		_move = Vector2.ZERO
		return
	_pointers[id] = {"role": "look"}


func _move_ptr(id: int, pos: Vector2, relative: Vector2) -> void:
	if not _pointers.has(id):
		return
	var p: Dictionary = _pointers[id]
	var role := str(p["role"])
	if role == "stick" and id == _stick_id:
		var max_r := 84.0 * Settings.touch_scale
		var v := pos - _stick_center
		if v.length() > max_r:
			v = v.normalized() * max_r
		_stick_knob = _stick_center + v
		_move = Vector2(v.x, -v.y) / max_r
		if _move.length() > 1.0:
			_move = _move.normalized()
	elif role == "look":
		_look += relative


func _up(id: int) -> void:
	if not _pointers.has(id):
		return
	var p: Dictionary = _pointers[id]
	var role := str(p["role"])
	if role == "button":
		_held[str(p["button"])] = false
	elif role == "stick" and id == _stick_id:
		_stick_active = false
		_stick_id = -999
		_move = Vector2.ZERO
	_pointers.erase(id)


func _process(_delta: float) -> void:
	if active:
		queue_redraw()


func _draw() -> void:
	if not active:
		return
	var op := Settings.touch_opacity
	var f := Fonts.cjk(600)
	var hpx := size.y / 900.0 * Settings.touch_scale
	# ---- 摇杆 ----
	if Settings.touch_show_joystick:
		var base := _stick_center if _stick_active else _stick_base()
		var rr := 96.0 * hpx
		draw_circle(base, rr, Color(0.03, 0.045, 0.06, 0.30 * op))
		draw_arc(base, rr, 0.0, TAU, 56, Color(0.85, 0.90, 0.93, 0.42 * op), 2.5, true)
		draw_arc(base, rr * 0.36, 0.0, TAU, 32, Color(0.85, 0.90, 0.93, 0.16 * op), 1.5, true)
		var knob := _stick_knob if _stick_active else base
		draw_circle(knob, rr * 0.42, Color(0.09, 0.12, 0.15, (0.60 if _stick_active else 0.30) * op))
		draw_arc(knob, rr * 0.42, 0.0, TAU, 40, Color(1.0, 0.62, 0.28, (0.82 if _stick_active else 0.32) * op), 2.5, true)
		draw_circle(knob, rr * 0.10, Color(1.0, 0.62, 0.28, (0.5 if _stick_active else 0.22) * op))
		if not _stick_active:
			_text_center(f, "移动", base + Vector2(0.0, rr * 0.68), int(20.0 * hpx), Color(0.88, 0.92, 0.95, 0.42 * op))
	# ---- 按钮 ----
	for t in Settings.TOUCH_DEFS:
		var id := str(t["id"])
		var b := Settings.touch_button(id)
		if not bool(b.get("shown", true)):
			continue
		var c := Settings.touch_screen_pos(id, size)
		var r := Settings.touch_radius_px(id, size.y)
		var held := is_down(id)
		var accent := _accent(id)
		draw_circle(c, r, Color(0.03, 0.045, 0.06, (0.46 if held else 0.36) * op))
		draw_arc(c, r, 0.0, TAU, 48, Color(accent.r, accent.g, accent.b, (0.92 if held else 0.52) * op), 3.0 if held else 2.2, true)
		if id == "fire":
			draw_circle(c, r * 0.36, Color(accent.r, accent.g, accent.b, (0.30 if held else 0.14) * op))
		var label := str(t["label"])
		var fs := int(maxf(16.0, r * 0.46))
		_text_center(f, label, c, fs, Color(0.97, 0.98, 0.99, (0.98 if held else 0.88) * op))
	# ---- 载具虚拟按钮（第一/第三人称切换、座位切换）----
	if vehicle_mode:
		for vd in _veh_defs():
			var vc: Vector2 = vd["c"]
			var vr: float = float(vd["r"])
			var va: Color = vd["accent"]
			var vheld := is_down(str(vd["id"]))
			draw_circle(vc, vr, Color(0.03, 0.045, 0.06, (0.52 if vheld else 0.40) * op))
			draw_arc(vc, vr, 0.0, TAU, 40, Color(va.r, va.g, va.b, (0.95 if vheld else 0.58) * op), 2.6, true)
			_text_center(f, str(vd["label"]), vc, int(maxf(16.0, vr * 0.46)), Color(0.97, 0.98, 0.99, 0.9 * op))
	# ---- 暂停按钮 ----
	var pc := _pause_center()
	draw_circle(pc, 22.0, Color(0.03, 0.045, 0.06, 0.52 * op))
	draw_arc(pc, 22.0, 0.0, TAU, 32, Color(0.84, 0.90, 0.94, 0.55 * op), 2.0, true)
	draw_rect(Rect2(pc.x - 7.0, pc.y - 9.0, 5.0, 18.0), Color(0.92, 0.95, 0.97, 0.9 * op))
	draw_rect(Rect2(pc.x + 2.0, pc.y - 9.0, 5.0, 18.0), Color(0.92, 0.95, 0.97, 0.9 * op))


func _text_center(f: Font, text: String, center: Vector2, fsize: int, color: Color) -> void:
	var sz := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize)
	var asc := f.get_ascent(fsize)
	var desc := f.get_descent(fsize)
	var p := Vector2(center.x - sz.x * 0.5, center.y + (asc - desc) * 0.5)
	draw_string(f, p + Vector2(0.0, 1.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.0, 0.0, 0.0, color.a * 0.45))
	draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, color)