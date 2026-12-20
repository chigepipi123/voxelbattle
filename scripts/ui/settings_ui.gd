class_name SettingsUI
extends Control
## 设置界面（全代码构建，不依赖 .tscn 节点）：顶部标题栏 + 三个页签
##   screen  画面与音频（SettingsScreenPage）：画质 / FPS / 玩家名 / 音量
##   controls 键鼠按键：20 个动作重新绑定（冲突自动互换）+ 灵敏度 / ADS 倍率 / 反转 Y / FOV
##   touch    触屏布局（SettingsTouchPage）：16:9 画布拖动按钮、显示开关与大小、全局触控设置与重置
## 公开 API：setup(show_close) / open(tab) / close() / is_open()，信号 closed。
## 所有修改立即写入 Settings 并保存（连续拖动时 0.2s 节流，松手 / 切换页签 / close() 强制落盘）。

signal closed

const Kit := preload("res://scripts/ui/ui_kit.gd")
const ScreenPageScript := preload("res://scripts/ui/settings_screen_page.gd")
const TouchPageScript := preload("res://scripts/ui/settings_touch_page.gd")

const TABS := ["screen", "controls", "touch"]
const TAB_LABELS := {"screen": "画面与音频", "controls": "键鼠按键", "touch": "触屏布局"}
const SAVE_INTERVAL := 0.2
const LISTEN_PROMPT := "按下新按键…（右键取消）"

var _built := false
var _is_open := false
var _tab := "controls"
var _listen_action := ""
var _show_close := true
var _save_pending := false
var _save_elapsed := 0.0

var _close_btn: Button
var _tab_btns: Dictionary = {}
var _pages: Dictionary = {}
# 画面与音频页 / 触屏布局页（独立子面板）
var _screen_page: SettingsScreenPage
var _touch_page: SettingsTouchPage
# 键鼠按键页
var _bind_btns: Dictionary = {}        # action_id -> Button
var _reset_bind_btn: Button
var _cancel_bind_btn: Button
var _sens_nodes: Dictionary = {}       # key -> {"slider": HSlider, "value": Label, "fmt": String}
var _invert_y_toggle: Button


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_process(false)
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not _is_open:
		visible = false
		mouse_filter = Control.MOUSE_FILTER_IGNORE


# ================================================================== 公开 API
func setup(show_close: bool = true) -> void:
	## 构建界面（幂等：只在第一次真正构建，之后仅同步关闭按钮可见性）。
	_show_close = show_close
	if _built:
		if _close_btn != null:
			_close_btn.visible = _show_close
		return
	_built = true
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	if _close_btn != null:
		_close_btn.visible = _show_close
	if not Settings.changed.is_connected(_on_settings_changed):
		Settings.changed.connect(_on_settings_changed)
	_refresh()


func open(tab: String = "controls") -> void:
	## 打开面板并切到指定页签（screen / controls / touch）；打开时基于 Settings 最新值刷新。
	if not _built:
		setup(true)
	_cancel_listen()
	if _screen_page != null:
		_screen_page.release_edit_focus()
	_flush_if_pending()
	_tab = _normalize_tab(tab)
	_is_open = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(true)
	_refresh()


func close() -> void:
	## 关闭面板：取消重绑监听、保存 Settings.save_settings()、隐藏并发出 closed 信号。
	_cancel_listen()
	if _screen_page != null:
		_screen_page.release_edit_focus()
	_settings_save()
	_save_pending = false
	_save_elapsed = 0.0
	_is_open = false
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(false)
	closed.emit()


func is_open() -> bool:
	return _is_open


func get_current_tab() -> String:
	return _tab


func set_tab(tab: String) -> void:
	## 切换页签（不改变打开状态）。
	var t := _normalize_tab(tab)
	if t == _tab:
		_refresh()
		return
	_cancel_listen()
	if _screen_page != null:
		_screen_page.release_edit_focus()
	_flush_if_pending()
	_tab = t
	_refresh()


func _normalize_tab(tab: String) -> String:
	var t := tab.strip_edges().to_lower()
	match t:
		"screen", "audio", "display", "graphics", "video":
			return "screen"
		"touch", "layout", "touch_layout":
			return "touch"
		"controls", "keys", "keybinds", "bindings", "keyboard":
			return "controls"
		_:
			return "controls"


# ================================================================== 保存节流
func _save_soon() -> void:
	## 连续修改（滑块拖动 / 文本输入 / 画布拖动）标记待保存，由 _process 节流落盘。
	_save_pending = true


func _flush_save() -> void:
	## 立即保存 Settings（离散操作、松手、切换页签时调用）。
	_save_pending = false
	_save_elapsed = 0.0
	_settings_save()


func _flush_if_pending() -> void:
	if _save_pending:
		_flush_save()


func _settings_save() -> void:
	Settings.save_settings()


func _process(delta: float) -> void:
	if not _save_pending:
		return
	_save_elapsed += delta
	if _save_elapsed >= SAVE_INTERVAL:
		_flush_save()


func _on_page_dirty(immediate: bool) -> void:
	if immediate:
		_flush_save()
	else:
		_save_soon()


func _on_settings_changed() -> void:
	## Settings 被外部修改（set_binding / reset_bindings / reset_touch_layout 等发出 changed）时同步刷新。
	if _built and _is_open:
		_refresh()


# ================================================================== 输入处理
func _input(event: InputEvent) -> void:
	if not _is_open:
		return
	# ---- 重新绑定监听：捕获下一个键盘按键 / 鼠标键 ----
	if _listen_action != "":
		if event is InputEventKey:
			var ke := event as InputEventKey
			if ke.pressed and not ke.echo:
				var code := int(ke.keycode)
				if code == 0:
					code = int(ke.physical_keycode)
				if code == KEY_ESCAPE:
					# Esc 不当作可绑定键：取消监听
					_cancel_listen()
				elif code != 0:
					_finish_listen(code, false)
			get_viewport().set_input_as_handled()
			return
		elif event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			# 鼠标左键点在「取消重绑」按钮上：放行给 GUI 按钮处理（右键仍按取消处理）
			if mb.button_index == MOUSE_BUTTON_LEFT and _is_on_cancel_bind_btn(mb.position):
				return
			if mb.pressed:
				if mb.button_index == MOUSE_BUTTON_RIGHT:
					# 右键取消监听
					_cancel_listen()
				else:
					_finish_listen(int(mb.button_index), true)
			get_viewport().set_input_as_handled()
			return
		return
	# ---- 非监听状态：Esc 关闭面板 ----
	if event is InputEventKey:
		var ke2 := event as InputEventKey
		if ke2.pressed and not ke2.echo:
			if int(ke2.keycode) == KEY_ESCAPE or int(ke2.physical_keycode) == KEY_ESCAPE:
				close()
				get_viewport().set_input_as_handled()


func _is_on_cancel_bind_btn(pos: Vector2) -> bool:
	return _cancel_bind_btn != null and _cancel_bind_btn.visible and _cancel_bind_btn.get_global_rect().has_point(pos)


func _on_cancel_bind_pressed() -> void:
	Kit.click()
	_cancel_listen()


func _on_bind_button_pressed(aid: String) -> void:
	Kit.click()
	if _listen_action == aid:
		_refresh_bindings()
		return
	_begin_listen(aid)


func _begin_listen(aid: String) -> void:
	## 进入重新绑定状态：该行按钮显示提示文字，等待下一个按键 / 鼠标键。
	if not Settings.bindings.has(aid):
		return
	if _screen_page != null:
		_screen_page.release_edit_focus()
	_listen_action = aid
	_refresh_bindings()


func _cancel_listen() -> void:
	if _listen_action == "":
		return
	_listen_action = ""
	_refresh_bindings()


func _finish_listen(code: int, is_mouse: bool) -> void:
	var aid := _listen_action
	_listen_action = ""
	if aid != "":
		# set_binding 内部处理冲突互换、apply_input_map()、save_settings() 与 changed 信号
		Settings.set_binding(aid, code, is_mouse)
	Kit.click()
	_refresh_bindings()


# ================================================================== 构建界面
func _build() -> void:
	# ---- 全屏暗色遮罩（鼠标事件由根节点 STOP 拦截，遮罩本身透传） ----
	var dim := ColorRect.new()
	dim.name = "Backdrop"
	dim.color = Color(0.020, 0.035, 0.055, 0.88)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	# ---- 外边距 + 主列 ----
	var margin := MarginContainer.new()
	margin.name = "Frame"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margin)
	var frame := VBoxContainer.new()
	frame.name = "Layout"
	frame.add_theme_constant_override("separation", 8)
	margin.add_child(frame)
	frame.add_child(_build_header())
	frame.add_child(_build_tabs())
	# ---- 内容区：三个页签页叠放，仅当前页可见 ----
	var content := Control.new()
	content.name = "Content"
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(content)
	_screen_page = ScreenPageScript.new()
	_screen_page.name = "PageScreen"
	_screen_page.dirty.connect(_on_page_dirty)
	_pages["screen"] = _screen_page
	_touch_page = TouchPageScript.new()
	_touch_page.name = "PageTouch"
	_touch_page.dirty.connect(_on_page_dirty)
	_pages["touch"] = _touch_page
	_pages["controls"] = _build_controls_page()
	for t in TABS:
		var p: Control = _pages[t]
		p.visible = false
		p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.add_child(p)
	# 子页面可能在入树前就调用 refresh，这里显式构建保证幂等
	_screen_page.build()
	_touch_page.build()


func _build_header() -> PanelContainer:
	var bar := Kit.make_panel("Header", Kit.style_bar())
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	bar.add_child(hb)
	var stripe := ColorRect.new()
	stripe.color = Kit.COL_ORANGE
	stripe.custom_minimum_size = Vector2(5.0, 30.0)
	stripe.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(stripe)
	hb.add_child(Kit.make_label("设置", 32, Kit.COL_TEXT, 600))
	var en := Kit.make_label("SETTINGS", 24, Kit.COL_ORANGE, 700, "label")
	en.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(en)
	hb.add_child(Kit.expand_spacer())
	var tip := Kit.make_label("Esc 返回", 16, Kit.COL_TEXT_FAINT, 400)
	tip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(tip)
	_close_btn = Kit.make_button("CloseButton", "返回", "primary", 22, 150.0)
	_close_btn.custom_minimum_size.y = 46.0
	_close_btn.pressed.connect(_on_close_pressed)
	hb.add_child(_close_btn)
	return bar


func _build_tabs() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "Tabs"
	row.add_theme_constant_override("separation", 8)
	for t in TABS:
		var b := Button.new()
		b.name = "Tab" + str(t).capitalize()
		b.text = str(TAB_LABELS[t])
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0.0, 46.0)
		Kit.style_button(b, "tab", 21)
		b.pressed.connect(_on_tab_pressed.bind(t))
		row.add_child(b)
		_tab_btns[t] = b
	return row


# ------------------------------------------------------------------ 键鼠按键页
func _build_controls_page() -> PanelContainer:
	var page := Kit.make_panel("PageControls", Kit.style_page())
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	page.add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	margin.add_child(v)
	# ---- 标题行：标题 + 提示 + 重置默认按键 ----
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	v.add_child(head)
	head.add_child(Kit.make_label("键位绑定", 23, Kit.COL_ORANGE, 600))
	var hint := Kit.make_label("点击右侧按键 → 按下新的键盘键或鼠标键（右键 / Esc 取消）", 16, Kit.COL_TEXT_DIM, 400)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hint.clip_text = true
	head.add_child(hint)
	_cancel_bind_btn = Kit.make_button("CancelBindButton", "取消重绑", "normal", 20, 130.0)
	_cancel_bind_btn.custom_minimum_size.y = 46.0
	_cancel_bind_btn.visible = false
	_cancel_bind_btn.pressed.connect(_on_cancel_bind_pressed)
	head.add_child(_cancel_bind_btn)
	_reset_bind_btn = Kit.make_button("ResetBindingsButton", "重置默认按键", "primary", 20, 190.0)
	_reset_bind_btn.custom_minimum_size.y = 46.0
	_reset_bind_btn.pressed.connect(_on_reset_bindings_pressed)
	head.add_child(_reset_bind_btn)
	# ---- 20 个动作：滚动容器内分两列排布 ----
	var scroll := ScrollContainer.new()
	scroll.name = "BindingsScroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	Kit.style_scroll(scroll)
	v.add_child(scroll)
	var cols := HBoxContainer.new()
	cols.name = "BindingsColumns"
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 12)
	scroll.add_child(cols)
	var col_a := VBoxContainer.new()
	col_a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_a.add_theme_constant_override("separation", 3)
	cols.add_child(col_a)
	var col_b := VBoxContainer.new()
	col_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col_b.add_theme_constant_override("separation", 3)
	cols.add_child(col_b)
	var half := int(ceil(float(Settings.ACTIONS.size()) * 0.5))
	for i in Settings.ACTIONS.size():
		var a: Dictionary = Settings.ACTIONS[i]
		var row := _build_binding_row(a)
		if i < half:
			col_a.add_child(row)
		else:
			col_b.add_child(row)
	# ---- 灵敏度与视野 ----
	v.add_child(_build_sens_panel())
	return page


func _build_binding_row(action: Dictionary) -> PanelContainer:
	var aid := str(action["id"])
	# 行高 46 = 键位按钮 44 + 上下内边距 1，保证 1600×900 下 10 行一列完整显示（更矮的窗口由 ScrollContainer 滚动）
	var row := Kit.make_panel("BindRow_" + aid, Kit.flat(Color(0.055, 0.090, 0.125, 0.88), Kit.COL_BORDER_SOFT, 8, 1, 12.0, 1.0))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	row.add_child(hb)
	var lb := Kit.make_label(str(action["label"]), 19, Kit.COL_TEXT, 400)
	lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lb.clip_text = true
	lb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hb.add_child(lb)
	var btn := Button.new()
	btn.name = "Bind_" + aid
	btn.text = Settings.binding_label(aid)
	btn.toggle_mode = true
	btn.custom_minimum_size = Vector2(300.0, 44.0)
	btn.clip_text = true
	Kit.style_button(btn, "key", 19)
	btn.pressed.connect(_on_bind_button_pressed.bind(aid))
	hb.add_child(btn)
	_bind_btns[aid] = btn
	return row


func _build_sens_panel() -> PanelContainer:
	var panel := Kit.make_panel("SensPanel", Kit.style_inset(16.0, 8.0))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	panel.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	v.add_child(head)
	head.add_child(Kit.make_label("灵敏度与视野", 21, Kit.COL_ORANGE, 600))
	head.add_child(Kit.expand_spacer())
	head.add_child(Kit.make_label("反转 Y 轴", 19, Kit.COL_TEXT, 400))
	head.add_child(Kit.gap(2.0, 0.0))
	_invert_y_toggle = Kit.make_toggle("InvertYToggle")
	_invert_y_toggle.pressed.connect(_on_invert_y_pressed)
	head.add_child(_invert_y_toggle)
	var grid := GridContainer.new()
	grid.name = "SensGrid"
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 2)
	v.add_child(grid)
	grid.add_child(_build_sens_slider("鼠标灵敏度", "SensMouseSlider", "sens_mouse", 0.2, 3.0, 0.05, "%.2f"))
	grid.add_child(_build_sens_slider("触屏视角灵敏度", "SensTouchSlider", "sens_touch", 0.2, 3.0, 0.05, "%.2f"))
	grid.add_child(_build_sens_slider("开镜灵敏度倍率", "AdsMultSlider", "ads_sens_mult", 0.3, 1.2, 0.05, "%.2f×"))
	grid.add_child(_build_sens_slider("视野 FOV", "FovSlider", "fov", 60.0, 100.0, 1.0, "%.0f°"))
	return panel


func _build_sens_slider(label: String, node_name: String, key: String, min_v: float, max_v: float, step_v: float, fmt: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 10)
	var lb := Kit.make_label(label, 19, Kit.COL_TEXT, 400)
	lb.custom_minimum_size.x = 140.0
	row.add_child(lb)
	var init_v := clampf(float(Settings.get(key)), min_v, max_v)
	var sl := Kit.make_slider(node_name, min_v, max_v, step_v, init_v)
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.value_changed.connect(_on_sens_slider_changed.bind(key, fmt))
	sl.drag_ended.connect(func(_changed: bool) -> void: _flush_save())
	row.add_child(sl)
	var val := Kit.make_label(fmt % init_v, 19, Kit.COL_TEXT, 600, "num")
	val.name = node_name.replace("Slider", "Value")
	val.custom_minimum_size.x = 68.0
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(val)
	_sens_nodes[key] = {"slider": sl, "value": val, "fmt": fmt}
	return row


# ================================================================== 刷新
func _refresh() -> void:
	## 根据 Settings 当前值刷新所有控件显示（打开、切换页签、修改后保持同步）。
	if not _built:
		return
	if _screen_page != null:
		_screen_page.refresh()
	_refresh_controls()
	if _touch_page != null:
		_touch_page.refresh()
	_apply_tab()


func _apply_tab() -> void:
	for t in TABS:
		var btn: Button = _tab_btns[t]
		btn.set_pressed_no_signal(t == _tab)
		var p: Control = _pages[t]
		p.visible = (t == _tab)
	if _tab == "touch" and _touch_page != null and _touch_page.is_inside_tree():
		_touch_page.call_deferred("_fit_canvas")


func _refresh_controls() -> void:
	_refresh_bindings()
	Kit.set_toggle(_invert_y_toggle, Settings.invert_y)
	for key in _sens_nodes.keys():
		var entry: Dictionary = _sens_nodes[key]
		var sl := entry["slider"] as HSlider
		var v := clampf(float(Settings.get(key)), sl.min_value, sl.max_value)
		sl.set_value_no_signal(v)
		(entry["value"] as Label).text = str(entry["fmt"]) % v


func _refresh_bindings() -> void:
	if _cancel_bind_btn != null:
		_cancel_bind_btn.visible = _listen_action != ""
	for aid in _bind_btns.keys():
		var btn: Button = _bind_btns[aid]
		var listening: bool = str(aid) == _listen_action
		btn.set_pressed_no_signal(listening)
		btn.text = LISTEN_PROMPT if listening else Settings.binding_label(str(aid))


# ================================================================== 事件回调：页签 / 关闭
func _on_close_pressed() -> void:
	Kit.click()
	close()


func _on_tab_pressed(tab: String) -> void:
	Kit.click()
	set_tab(tab)


# ================================================================== 事件回调：键鼠按键 / 灵敏度
func _on_reset_bindings_pressed() -> void:
	Kit.click()
	if _listen_action != "":
		_listen_action = ""
	Settings.reset_bindings()   # 内部已 apply_input_map + save_settings
	_refresh_bindings()


func _on_sens_slider_changed(value: float, key: String, fmt: String) -> void:
	match key:
		"sens_mouse":
			Settings.sens_mouse = clampf(value, 0.2, 3.0)
		"sens_touch":
			Settings.sens_touch = clampf(value, 0.2, 3.0)
		"ads_sens_mult":
			Settings.ads_sens_mult = clampf(value, 0.3, 1.2)
		"fov":
			Settings.fov = clampf(value, 60.0, 100.0)
	var entry: Dictionary = _sens_nodes[key]
	(entry["value"] as Label).text = fmt % value
	# 触屏视角灵敏度与触屏页共用：同步刷新触屏页控件与画布
	if key == "sens_touch" and _touch_page != null:
		_touch_page.refresh()
	_save_soon()


func _on_invert_y_pressed() -> void:
	Settings.invert_y = not Settings.invert_y
	Kit.click()
	Kit.set_toggle(_invert_y_toggle, Settings.invert_y)
	_flush_save()
