class_name SettingsTouchPage
extends PanelContainer
## 设置 → 触屏布局 页：左上 16:9 布局编辑画布（SettingsTouchCanvas）+ 选中按钮专属控件；
## 右侧全局触控设置（总缩放 / 透明度 / 灵敏度 / 开关 / 重置）。所有修改写 Settings 并发出 dirty 信号。

signal dirty(immediate: bool)   # 有设置变化：immediate=true 立即落盘，false 可节流保存

const Kit := preload("res://scripts/ui/ui_kit.gd")
const CanvasScript := preload("res://scripts/ui/settings_touch_canvas.gd")

const GLOBAL_SLIDERS := [
	{"key": "touch_scale", "node": "TouchScaleSlider", "label": "触控总缩放", "min": 0.7, "max": 1.5, "step": 0.05, "fmt": "%.2f×"},
	{"key": "touch_opacity", "node": "TouchOpacitySlider", "label": "按钮透明度", "min": 0.3, "max": 1.0, "step": 0.05, "fmt": "%d%%", "percent": true},
	{"key": "sens_touch", "node": "TouchSensSlider", "label": "触屏视角灵敏度", "min": 0.2, "max": 3.0, "step": 0.05, "fmt": "%.2f"},
	{"key": "aim_assist", "node": "AimAssistSlider", "label": "辅助瞄准", "min": 0.0, "max": 1.0, "step": 0.05, "fmt": "%d%%", "percent": true},
]
const GLOBAL_TOGGLES := [
	{"key": "touch_left_handed", "node": "LeftHandedToggle", "label": "左右手交换", "hint": "镜像左右布局"},
	{"key": "touch_show_joystick", "node": "ShowJoystickToggle", "label": "显示摇杆", "hint": "不显示摇杆底座"},
	{"key": "touch_floating_stick", "node": "FloatingStickToggle", "label": "浮动摇杆", "hint": "摇杆跟随手指落点"},
	{"key": "touch_auto_sprint", "node": "AutoSprintToggle", "label": "自动冲刺", "hint": "摇杆推满自动冲刺"},
]

var canvas: SettingsTouchCanvas
var holder: Control
var _built := false
var _selected_id := "fire"
var _slider_nodes: Dictionary = {}   # key -> {"slider": HSlider, "value": Label, "spec": Dictionary}
var _toggle_nodes: Dictionary = {}   # key -> Button
var _sel_name: Label
var _sel_toggle: Button
var _sel_slider: HSlider
var _sel_value: Label


func _ready() -> void:
	build()


func build() -> void:
	## 构建一次（幂等）：左列画布 + 选中按钮控件，右列全局触控设置。
	if _built:
		return
	_built = true
	add_theme_stylebox_override("panel", Kit.style_page())
	var root := HBoxContainer.new()
	root.name = "TouchRoot"
	root.add_theme_constant_override("separation", 14)
	add_child(root)
	_build_left(root)
	_build_right(root)
	refresh()


func _build_left(root: HBoxContainer) -> void:
	var left := VBoxContainer.new()
	left.name = "CanvasColumn"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.custom_minimum_size = Vector2(860.0, 0.0)
	left.add_theme_constant_override("separation", 10)
	root.add_child(left)
	# 画布容器：普通 Control，内部画布按 16:9 居中适配
	holder = Control.new()
	holder.name = "CanvasHolder"
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.custom_minimum_size = Vector2(0.0, 240.0)
	holder.resized.connect(_fit_canvas)
	left.add_child(holder)
	canvas = CanvasScript.new()
	canvas.name = "TouchCanvas"
	holder.add_child(canvas)
	canvas.selection_changed.connect(_on_canvas_selected)
	canvas.layout_changed.connect(func() -> void: dirty.emit(false))
	canvas.layout_committed.connect(func() -> void: dirty.emit(true))
	# 选中按钮专属控件：显示开关 + 按钮大小
	var sel_panel := Kit.make_panel("SelectedPanel", Kit.flat(Color(0.059, 0.094, 0.129, 0.95), Kit.COL_BORDER_SOFT, 10, 1, 16.0, 10.0))
	left.add_child(sel_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	sel_panel.add_child(row)
	_sel_name = Kit.make_label("选中：开火", 20, Kit.COL_ORANGE, 600)
	_sel_name.name = "SelNameLabel"
	_sel_name.custom_minimum_size.x = 150.0
	row.add_child(_sel_name)
	row.add_child(Kit.expand_spacer())
	row.add_child(Kit.make_label("显示", 19, Kit.COL_TEXT_DIM, 400))
	_sel_toggle = Kit.make_toggle("SelShownToggle")
	_sel_toggle.pressed.connect(_on_sel_toggle_pressed)
	row.add_child(_sel_toggle)
	row.add_child(Kit.gap(10.0, 0.0))
	row.add_child(Kit.make_label("按钮大小", 19, Kit.COL_TEXT_DIM, 400))
	_sel_slider = Kit.make_slider("SelSizeSlider", 0.5, 1.8, 0.05, 1.0)
	_sel_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sel_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sel_slider.custom_minimum_size.x = 220.0
	_sel_slider.value_changed.connect(_on_sel_size_changed)
	_sel_slider.drag_ended.connect(func(_changed: bool) -> void: dirty.emit(true))
	row.add_child(_sel_slider)
	_sel_value = Kit.make_label("1.00×", 19, Kit.COL_TEXT, 600, "num")
	_sel_value.name = "SelSizeValue"
	_sel_value.custom_minimum_size.x = 66.0
	_sel_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_sel_value)


func _build_right(root: HBoxContainer) -> void:
	var right := Kit.make_panel("GlobalPanel", Kit.style_inset())
	right.custom_minimum_size = Vector2(600.0, 0.0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 0.45
	root.add_child(right)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	right.add_child(col)
	# ---- 标题 ----
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	col.add_child(head)
	head.add_child(Kit.make_label("全局触控设置", 22, Kit.COL_ORANGE, 600))
	head.add_child(Kit.expand_spacer())
	var en := Kit.make_label("TOUCH", 16, Kit.COL_TEXT_FAINT, 600, "label")
	en.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(en)
	col.add_child(Kit.hline(Kit.COL_BORDER_SOFT, 1.0))
	# ---- 滑块 ----
	for spec in GLOBAL_SLIDERS:
		col.add_child(_build_slider_row(spec))
	col.add_child(Kit.hline(Kit.COL_BORDER_SOFT, 1.0))
	# ---- 开关 ----
	for spec in GLOBAL_TOGGLES:
		col.add_child(_build_toggle_row(spec))
	var ve := Control.new()
	ve.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ve.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(ve)
	col.add_child(Kit.hline(Kit.COL_BORDER_SOFT, 1.0))
	# ---- 重置布局 ----
	var reset := Kit.make_button("ResetTouchButton", "重置触控布局", "primary", 21)
	reset.pressed.connect(_on_reset_pressed)
	col.add_child(reset)


func _build_slider_row(spec: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var lb := Kit.make_label(str(spec["label"]), 19, Kit.COL_TEXT_DIM, 400)
	lb.custom_minimum_size.x = 138.0
	row.add_child(lb)
	var key := str(spec["key"])
	var sl := Kit.make_slider(str(spec["node"]), float(spec["min"]), float(spec["max"]), float(spec["step"]), float(Settings.get(key)))
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.value_changed.connect(_on_global_slider_changed.bind(key, spec))
	sl.drag_ended.connect(func(_changed: bool) -> void: dirty.emit(true))
	row.add_child(sl)
	var val := Kit.make_label(_format_value(spec, float(Settings.get(key))), 19, Kit.COL_TEXT, 600, "num")
	val.name = str(spec["node"]).replace("Slider", "Value")
	val.custom_minimum_size.x = 66.0
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(val)
	_slider_nodes[key] = {"slider": sl, "value": val, "spec": spec}
	return row


func _build_toggle_row(spec: Dictionary) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var key := str(spec["key"])
	row.add_child(Kit.make_label(str(spec["label"]), 19, Kit.COL_TEXT, 400))
	row.add_child(Kit.gap(4.0, 0.0))
	var hint := Kit.make_label(str(spec.get("hint", "")), 15, Kit.COL_TEXT_FAINT, 400)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.clip_text = true
	row.add_child(hint)
	var tg := Kit.make_toggle(str(spec["node"]))
	tg.pressed.connect(_on_global_toggle_pressed.bind(key))
	row.add_child(tg)
	_toggle_nodes[key] = tg
	return row


# ------------------------------------------------------------------ 画布适配
func _fit_canvas() -> void:
	## 16:9 画布在容器内居中，高度上限约屏幕的 56%。
	if canvas == null or holder == null or not is_inside_tree():
		return
	var avail := holder.size
	if avail.x < 8.0 or avail.y < 8.0:
		return
	var max_h := maxf(180.0, get_viewport_rect().size.y * 0.56)
	var h := minf(avail.y, minf(max_h, avail.x / CanvasScript.ASPECT))
	var w := h * CanvasScript.ASPECT
	canvas.size = Vector2(w, h)
	canvas.position = Vector2((avail.x - w) * 0.5, (avail.y - h) * 0.5)


# ------------------------------------------------------------------ 刷新（基于 Settings 最新值）
func refresh() -> void:
	if not _built:
		return
	# 选中项有效性
	if Settings.touch_def(_selected_id).is_empty():
		_selected_id = ""
		for t in Settings.TOUCH_DEFS:
			_selected_id = str(t["id"])
			break
	if canvas.selected_id != _selected_id:
		canvas.selected_id = _selected_id
	# 全局滑块 / 开关
	for spec in GLOBAL_SLIDERS:
		var key := str(spec["key"])
		var entry: Dictionary = _slider_nodes[key]
		var v := clampf(float(Settings.get(key)), float(spec["min"]), float(spec["max"]))
		(entry["slider"] as HSlider).set_value_no_signal(v)
		(entry["value"] as Label).text = _format_value(spec, v)
	for spec in GLOBAL_TOGGLES:
		var key := str(spec["key"])
		Kit.set_toggle(_toggle_nodes[key], bool(Settings.get(key)))
	_refresh_selected()
	canvas.refresh()
	if is_inside_tree():
		call_deferred("_fit_canvas")


func _refresh_selected() -> void:
	var def := Settings.touch_def(_selected_id)
	var b := Settings.touch_button(_selected_id)
	_sel_name.text = "选中：%s" % str(def.get("label", _selected_id))
	Kit.set_toggle(_sel_toggle, bool(b.get("shown", true)))
	var k := clampf(float(b.get("k", 1.0)), 0.5, 1.8)
	_sel_slider.set_value_no_signal(k)
	_sel_value.text = "%.2f×" % k


func _format_value(spec: Dictionary, v: float) -> String:
	if bool(spec.get("percent", false)):
		return "%d%%" % int(round(v * 100.0))
	return str(spec["fmt"]) % v


# ------------------------------------------------------------------ 事件回调
func _on_canvas_selected(id: String) -> void:
	_selected_id = id
	_refresh_selected()


func _on_sel_toggle_pressed() -> void:
	var b := Settings.touch_button(_selected_id)
	var shown := not bool(b.get("shown", true))
	Settings.set_touch_button(_selected_id, float(b.get("x", 0.5)), float(b.get("y", 0.5)), float(b.get("k", 1.0)), shown)
	Kit.click()
	Kit.set_toggle(_sel_toggle, bool(Settings.touch_button(_selected_id).get("shown", true)))
	canvas.queue_redraw()
	dirty.emit(true)


func _on_sel_size_changed(value: float) -> void:
	var b := Settings.touch_button(_selected_id)
	Settings.set_touch_button(_selected_id, float(b.get("x", 0.5)), float(b.get("y", 0.5)), value, bool(b.get("shown", true)))
	_sel_value.text = "%.2f×" % value
	canvas.queue_redraw()
	dirty.emit(false)


func _on_global_slider_changed(value: float, key: String, spec: Dictionary) -> void:
	Settings.set(key, value)
	var entry: Dictionary = _slider_nodes[key]
	(entry["value"] as Label).text = _format_value(spec, value)
	canvas.queue_redraw()
	dirty.emit(false)


func _on_global_toggle_pressed(key: String) -> void:
	var on := not bool(Settings.get(key))
	Settings.set(key, on)
	Kit.click()
	Kit.set_toggle(_toggle_nodes[key], on)
	canvas.queue_redraw()
	dirty.emit(true)


func _on_reset_pressed() -> void:
	Kit.click()
	Settings.reset_touch_layout()   # 内部已保存并 emit changed
	refresh()
	dirty.emit(true)
