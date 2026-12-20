class_name SettingsTouchCanvas
extends Control
## 触屏布局预览 / 编辑画布（16:9）：按 Settings 当前值绘制全部触屏按钮与摇杆底座，
## 支持鼠标 / 触摸拖动按钮改位置（实时写回 Settings.set_touch_button）与点击选中。
## 注意：显示坐标已考虑左右手镜像；拖动时换算回存储坐标 stored_x = 1 - display_x。

signal selection_changed(id: String)   # 选中的按钮变化
signal layout_changed()                # 拖动过程中位置变化（连续，由上层节流保存）
signal layout_committed()              # 一次拖动结束（上层应立即落盘）

const Kit := preload("res://scripts/ui/ui_kit.gd")
const ASPECT := 16.0 / 9.0
const MIN_VISUAL_R := 13.0    # 按钮缩到很小时仍保证可见 / 可选中
const HIT_PAD := 7.0          # 命中测试向外扩张，方便手指点中

var selected_id := ""
var _drag_id := ""
var _drag_pointer := -999
var _drag_offset := Vector2.ZERO
var _drag_moved := false
var _border_sb: StyleBoxFlat


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	focus_mode = Control.FOCUS_NONE
	_border_sb = StyleBoxFlat.new()
	_border_sb.bg_color = Color(0, 0, 0, 0)
	_border_sb.border_color = Kit.COL_BORDER
	_border_sb.set_border_width_all(1)
	_border_sb.set_corner_radius_all(10)


func _ready() -> void:
	refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


# ------------------------------------------------------------------ 查询 / 刷新
func refresh() -> void:
	## 校验选中项并重绘（Settings 值变化后由上层调用）。
	if not has_def(selected_id):
		selected_id = ""
		for t in Settings.TOUCH_DEFS:
			selected_id = str(t["id"])
			break
	queue_redraw()


func has_def(id: String) -> bool:
	return not Settings.touch_def(id).is_empty()


func select(id: String) -> void:
	## 选中某个按钮（高亮描边并通知上层显示专属控件）。
	if not has_def(id) or selected_id == id:
		return
	selected_id = id
	queue_redraw()
	selection_changed.emit(id)


func display_center(id: String) -> Vector2:
	## 当前显示位置（已含左右手镜像），单位=画布像素。
	return Settings.touch_screen_pos(id, size)


func display_radius(id: String) -> float:
	## 按 Settings 计算的真实半径（canvas 高度代入视口高度）。
	return Settings.touch_radius_px(id, size.y)


func visual_radius(id: String) -> float:
	return maxf(display_radius(id), MIN_VISUAL_R)


func hit_radius(id: String) -> float:
	return visual_radius(id) + HIT_PAD


func hit_test(pos: Vector2) -> String:
	## 命中最近的按钮（隐藏按钮同样可点选，但同等距离下优先显示的按钮）。
	var best := ""
	var best_score := INF
	for t in Settings.TOUCH_DEFS:
		var id := str(t["id"])
		var d := pos.distance_to(display_center(id))
		if d > hit_radius(id):
			continue
		if not bool(Settings.touch_button(id).get("shown", true)):
			d += 6.0
		if d < best_score:
			best_score = d
			best = id
	return best


# ------------------------------------------------------------------ 输入：鼠标 / 触摸拖动
func _gui_input(event: InputEvent) -> void:
	## 默认开启 emulate_mouse_from_touch（触摸会生成模拟鼠标事件），此时只处理鼠标事件；
	## 若设备关闭了模拟鼠标，则直接处理 ScreenTouch / ScreenDrag，两种情况都可用。
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_press(event.position, -1)
			else:
				_release(-1)
			accept_event()
	elif event is InputEventMouseMotion:
		if _drag_pointer == -1:
			_move(event.position)
	elif event is InputEventScreenTouch and not Input.is_emulating_mouse_from_touch():
		if event.pressed:
			_press(event.position, event.index)
		else:
			_release(event.index)
		accept_event()
	elif event is InputEventScreenDrag and not Input.is_emulating_mouse_from_touch():
		if _drag_pointer == event.index:
			_move(event.position)
		accept_event()


func _press(pos: Vector2, pointer: int) -> void:
	if _drag_id != "":
		return
	var id := hit_test(pos)
	if id == "":
		return
	if selected_id != id:
		selected_id = id
		selection_changed.emit(id)
	_drag_id = id
	_drag_pointer = pointer
	_drag_offset = pos - display_center(id)
	_drag_moved = false
	queue_redraw()


func _move(pos: Vector2) -> void:
	if _drag_id == "":
		return
	var w := maxf(size.x, 1.0)
	var h := maxf(size.y, 1.0)
	var c := pos - _drag_offset
	var disp_x := clampf(c.x / w, 0.0, 1.0)
	var disp_y := clampf(c.y / h, 0.0, 1.0)
	# 左右手镜像：屏幕显示 x 与存储 x 互补
	var stored_x := (1.0 - disp_x) if Settings.touch_left_handed else disp_x
	var b := Settings.touch_button(_drag_id)
	var old_x := float(b.get("x", 0.5))
	var old_y := float(b.get("y", 0.5))
	if absf(old_x - stored_x) < 0.0005 and absf(old_y - disp_y) < 0.0005:
		return
	Settings.set_touch_button(_drag_id, stored_x, disp_y, float(b.get("k", 1.0)), bool(b.get("shown", true)))
	_drag_moved = true
	queue_redraw()
	layout_changed.emit()


func _release(pointer: int) -> void:
	if _drag_id == "" or pointer != _drag_pointer:
		return
	var moved := _drag_moved
	_drag_id = ""
	_drag_pointer = -999
	_drag_moved = false
	if moved:
		layout_committed.emit()


# ------------------------------------------------------------------ 绘制
func _accent(id: String) -> Color:
	# 与 touch_ui.gd 的按钮配色保持一致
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


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 16.0 or h < 16.0:
		return
	# ---- 16:9 深色底 + 网格 ----
	draw_rect(Rect2(0.0, 0.0, w, h), Color(0.027, 0.047, 0.071, 1.0))
	_draw_grid(w, h)
	var f_cn := Fonts.cjk(600)
	var f_light := Fonts.cjk(400)
	# 左上标题 / 模式，右上操作提示
	draw_string(f_cn, Vector2(14.0, 24.0), "触屏布局预览 16:9", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.82, 0.88, 0.93, 0.92))
	var mode_txt := "左手模式（已镜像）" if Settings.touch_left_handed else "右手模式"
	var mode_col := Kit.COL_ORANGE if Settings.touch_left_handed else Color(0.63, 0.70, 0.77, 0.85)
	draw_string(f_light, Vector2(14.0, 44.0), mode_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, mode_col)
	var hint := "拖动按钮改位置 · 点击选中"
	var hw := f_light.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	draw_string(f_light, Vector2(w - hw - 14.0, 24.0), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.66, 0.73, 0.80, 0.90))
	# 虚线图例（隐藏按钮）
	var legend := "虚线框 = 已隐藏"
	var lw := f_light.get_string_size(legend, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var ly := 44.0
	draw_dashed_line(Vector2(w - lw - 44.0, ly - 4.0), Vector2(w - lw - 30.0, ly - 4.0), Color(0.80, 0.86, 0.92, 0.55), 2.0, 4.0)
	draw_string(f_light, Vector2(w - lw - 14.0, ly), legend, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.66, 0.73, 0.80, 0.90))
	# ---- 摇杆底座 ----
	_draw_joystick(w, h, f_cn)
	# ---- 全部触屏按钮 ----
	for t in Settings.TOUCH_DEFS:
		_draw_button(str(t["id"]), str(t["label"]), f_cn)
	# ---- 外边框 ----
	draw_style_box(_border_sb, Rect2(0.5, 0.5, w - 1.0, h - 1.0))


func _draw_grid(w: float, h: float) -> void:
	# 5% 一格暗网格，10% 处略亮；中轴线用橙色虚线
	for i in range(1, 20):
		var x := w * float(i) / 20.0
		var y := h * float(i) / 20.0
		var is_major := i % 2 == 0
		var col := Color(0.42, 0.55, 0.68, 0.12 if is_major else 0.06)
		draw_line(Vector2(x, 0.0), Vector2(x, h), col, 1.0)
		draw_line(Vector2(0.0, y), Vector2(w, y), col, 1.0)
	draw_dashed_line(Vector2(w * 0.5, 0.0), Vector2(w * 0.5, h), Color(1.0, 0.69, 0.40, 0.26), 1.5, 6.0)
	draw_dashed_line(Vector2(0.0, h * 0.5), Vector2(w, h * 0.5), Color(1.0, 0.69, 0.40, 0.26), 1.5, 6.0)


func _draw_dashed_circle(c: Vector2, r: float, color: Color, width: float, dashes: int, fill_ratio: float = 0.55) -> void:
	var n := maxi(10, dashes)
	for i in n:
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * (float(i) + fill_ratio) / float(n)
		draw_arc(c, r, a0, a1, 4, color, width, true)


func _draw_joystick(w: float, h: float, f: Font) -> void:
	# 摇杆底座：x=0.16（左手镜像 0.84），y=0.76，半径 = 96 * touch_scale * (h / 900)
	var nx := 0.84 if Settings.touch_left_handed else 0.16
	var c := Vector2(nx * w, 0.76 * h)
	var r := maxf(96.0 * Settings.touch_scale * (h / 900.0), 12.0)
	var op := clampf(Settings.touch_opacity, 0.3, 1.0)
	var on := Settings.touch_show_joystick
	if on:
		draw_circle(c, r, Color(0.03, 0.045, 0.06, 0.26 + 0.16 * op))
		draw_arc(c, r, 0.0, TAU, 56, Color(0.85, 0.90, 0.93, 0.34 + 0.34 * op), 2.2, true)
		draw_arc(c, r * 0.36, 0.0, TAU, 32, Color(0.85, 0.90, 0.93, 0.22), 1.5, true)
		var knob := r * 0.42
		draw_circle(c, knob, Color(0.09, 0.12, 0.15, 0.30 + 0.22 * op))
		draw_arc(c, knob, 0.0, TAU, 40, Color(1.0, 0.62, 0.28, 0.48 + 0.30 * op), 2.2, true)
		draw_circle(c, maxf(r * 0.10, 2.5), Color(1.0, 0.62, 0.28, 0.42))
		_text_center(f, "移动", c + Vector2(0.0, r * 0.70), int(clampf(r * 0.24, 11.0, 20.0)), Color(0.88, 0.92, 0.95, 0.62))
	else:
		draw_circle(c, r, Color(0.03, 0.045, 0.06, 0.18))
		_draw_dashed_circle(c, r, Color(0.58, 0.66, 0.73, 0.50), 2.0, 18, 0.55)
		_text_center(f, "摇杆已隐藏", c, int(clampf(r * 0.22, 11.0, 14.0)), Color(0.66, 0.73, 0.80, 0.75))
	var tag := "摇杆（右侧）" if Settings.touch_left_handed else "摇杆（左侧）"
	_text_center(f, tag, c + Vector2(0.0, r + 14.0), 12, Color(0.62, 0.70, 0.78, 0.78))


func _draw_button(id: String, label: String, f: Font) -> void:
	var b := Settings.touch_button(id)
	var shown := bool(b.get("shown", true))
	var c := display_center(id)
	var r := visual_radius(id)
	var accent := _accent(id)
	var selected := id == selected_id
	var op := clampf(Settings.touch_opacity, 0.3, 1.0)
	if shown:
		# 正常显示：半透明底 + 彩色描边 + 标签（透明度随 touch_opacity 变化）
		draw_circle(c, r, Color(0.03, 0.045, 0.06, 0.22 + 0.26 * op))
		draw_circle(c, r, Color(accent.r, accent.g, accent.b, 0.10 + 0.10 * op))
		if id == "fire":
			draw_circle(c, r * 0.36, Color(accent.r, accent.g, accent.b, 0.16 + 0.14 * op))
		draw_arc(c, r, 0.0, TAU, 48, Color(accent.r, accent.g, accent.b, 0.55 + 0.30 * op), 2.2, true)
		var fs := int(clampf(r * 0.46, 12.0, 21.0))
		_text_center(f, label, c, fs, Color(0.97, 0.98, 0.99, 0.94))
	else:
		# 隐藏按钮：半透明虚线框 + 暗淡标签 + "隐藏"角标
		draw_circle(c, r, Color(0.03, 0.045, 0.06, 0.20))
		_draw_dashed_circle(c, r, Color(accent.r, accent.g, accent.b, 0.52), 2.0, 14, 0.55)
		var fs2 := int(clampf(r * 0.42, 11.0, 17.0))
		_text_center(f, label, c, fs2, Color(0.85, 0.90, 0.94, 0.52))
		_text_center(f, "隐藏", c + Vector2(0.0, r + 12.0), 12, Color(0.76, 0.82, 0.88, 0.82))
	if selected:
		# 选中高亮：橙色描边环 + 四向刻度
		var rr := r + 5.0
		draw_arc(c, rr, 0.0, TAU, 56, Kit.COL_ORANGE, 3.0, true)
		for k in 4:
			var dir := Vector2.RIGHT.rotated(PI * 0.5 * float(k))
			draw_line(c + dir * (rr + 2.0), c + dir * (rr + 8.0), Kit.COL_ORANGE, 2.5, true)


func _text_center(f: Font, text: String, center: Vector2, fsize: int, color: Color) -> void:
	var sz := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize)
	var asc := f.get_ascent(fsize)
	var desc := f.get_descent(fsize)
	var p := Vector2(center.x - sz.x * 0.5, center.y + (asc - desc) * 0.5)
	draw_string(f, p + Vector2(0.0, 1.2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.0, 0.0, 0.0, color.a * 0.5))
	draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, color)
