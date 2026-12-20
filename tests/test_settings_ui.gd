extends Node
## SettingsUI 自测（需以场景运行以加载 autoload/字体）：
##   godot --headless --path . res://tests/test_settings_ui.tscn
## 可选实拍模式（Xvfb + Vulkan）：
##   godot --path . res://tests/test_settings_ui.tscn -- --shots=/abs/out_dir

const SettingsUIScript := preload("res://scripts/ui/settings_ui.gd")

var _fails: Array[String] = []
var _checks := 0
var _backup_exists := false
var _backup_bytes := PackedByteArray()


func _ready() -> void:
	var shots_dir := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots_dir = a.trim_prefix("--shots=")
	if shots_dir != "":
		await _run_shots(shots_dir)
		get_tree().quit(0)
		return
	_backup_settings()
	_reset_settings_defaults()
	await _run_tests()
	_restore_settings()
	print("TEST_SETTINGS_UI ", "PASS" if _fails.is_empty() else "FAIL", " (", _checks - _fails.size(), "/", _checks, ")")
	for f in _fails:
		print("  FAILED: ", f)
	get_tree().quit(0 if _fails.is_empty() else 1)


# ------------------------------------------------------------------ 工具
func _check(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("  PASS ", label)
	else:
		_fails.append(label)
		print("  FAIL ", label)


func _wait_frames(n: int = 2) -> void:
	for i in n:
		await get_tree().process_frame


func _key(code: int, pressed: bool = true) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code as Key
	e.physical_keycode = code as Key
	e.pressed = pressed
	return e


func _mouse_btn(idx: int, pressed: bool = true, pos: Vector2 = Vector2.ZERO) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = idx as MouseButton
	e.pressed = pressed
	e.position = pos
	e.global_position = pos
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if (pressed and idx == MOUSE_BUTTON_LEFT) else 0
	return e


func _push_key(code: int) -> void:
	# 无头模式窗口只有 64×64，鼠标坐标需以视口逻辑坐标推送（in_local_coords=true）
	get_viewport().push_input(_key(code, true), true)
	get_viewport().push_input(_key(code, false), true)


func _push_click(pos: Vector2) -> void:
	get_viewport().push_input(_mouse_btn(MOUSE_BUTTON_LEFT, true, pos), true)
	get_viewport().push_input(_mouse_btn(MOUSE_BUTTON_LEFT, false, pos), true)


func _push_drag(from_g: Vector2, to_g: Vector2, steps: int = 6) -> void:
	var hover := InputEventMouseMotion.new()
	hover.position = from_g
	hover.global_position = from_g
	get_viewport().push_input(hover, true)
	get_viewport().push_input(_mouse_btn(MOUSE_BUTTON_LEFT, true, from_g), true)
	var prev := from_g
	for i in range(1, steps + 1):
		var p := from_g.lerp(to_g, float(i) / float(steps))
		var mm := InputEventMouseMotion.new()
		mm.position = p
		mm.global_position = p
		mm.relative = p - prev
		mm.button_mask = MOUSE_BUTTON_MASK_LEFT
		get_viewport().push_input(mm, true)
		prev = p
	get_viewport().push_input(_mouse_btn(MOUSE_BUTTON_LEFT, false, to_g), true)



func _input_map_has_key(action: String, code: int) -> bool:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey and int((ev as InputEventKey).keycode) == code:
			return true
	return false


func _min_button_height(root: Node) -> float:
	var mn := INF
	for c in root.find_children("*", "Button", true, false):
		var b := c as Button
		mn = minf(mn, b.get_combined_minimum_size().y)
	return mn


func _backup_settings() -> void:
	var path := Settings.CONFIG_PATH
	_backup_exists = FileAccess.file_exists(path)
	if _backup_exists:
		_backup_bytes = FileAccess.get_file_as_bytes(path)


func _restore_settings() -> void:
	var path := Settings.CONFIG_PATH
	if _backup_exists:
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f != null:
			f.store_buffer(_backup_bytes)
			f.close()
	elif FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_reset_settings_defaults()
	if _backup_exists:
		Settings.load_settings()
		Settings.apply_input_map()
		Settings.apply_audio()


func _reset_settings_defaults() -> void:
	Settings.reset_bindings()
	Settings.reset_touch_layout()
	Settings.player_name = "士兵"
	Settings.sens_mouse = 1.0
	Settings.sens_touch = 1.0
	Settings.invert_y = false
	Settings.fov = 75.0
	Settings.ads_sens_mult = 0.85
	Settings.master_vol = 0.9
	Settings.sfx_vol = 1.0
	Settings.quality = "high"
	Settings.show_fps = true
	Settings.touch_scale = 1.0
	Settings.touch_opacity = 0.9
	Settings.touch_left_handed = false
	Settings.touch_show_joystick = true
	Settings.touch_floating_stick = true
	Settings.touch_auto_sprint = true
	Settings.aim_assist = 0.3
	Settings.save_settings()
	Settings.apply_input_map()
	Settings.apply_audio()


func _find(ui: Node, node_name: String) -> Node:
	return ui.find_child(node_name, true, false)


# ------------------------------------------------------------------ 主测试流程
func _run_tests() -> void:
	print("[1] 实例化 / setup 幂等 / 打开关闭")
	var ui: SettingsUI = SettingsUIScript.new()
	ui.name = "SettingsUI"
	add_child(ui)
	await _wait_frames(1)
	_check(not ui.is_open(), "初始 is_open()==false")
	_check(not ui.visible, "初始不可见")
	ui.setup(true)
	var n1 := ui.get_child_count()
	ui.setup(true)
	ui.setup(false)
	ui.setup(true)
	_check(ui.get_child_count() == n1 and n1 > 0, "setup 幂等（重复调用不重复构建）")
	_check(ui.mouse_filter == Control.MOUSE_FILTER_IGNORE, "未打开时 mouse_filter=IGNORE")
	var closed_count := [0]
	ui.closed.connect(func() -> void: closed_count[0] += 1)

	ui.open("screen")
	await _wait_frames(2)
	_check(ui.is_open(), "open(\"screen\") 后 is_open()==true")
	_check(ui.visible, "打开后 visible")
	_check(ui.mouse_filter == Control.MOUSE_FILTER_STOP, "打开后 mouse_filter=STOP（挡住下层点击）")
	var page_screen := _find(ui, "PageScreen") as Control
	var page_controls := _find(ui, "PageControls") as Control
	var page_touch := _find(ui, "PageTouch") as Control
	_check(page_screen != null and page_screen.visible, "screen 页可见")
	_check(page_controls != null and not page_controls.visible and page_touch != null and not page_touch.visible, "其余页隐藏")
	var vp := get_viewport().get_visible_rect().size
	print("  viewport=", vp, " page_screen.size=", page_screen.size)

	print("[2] 画面与音频页：控件 / 修改 / 再次 open 刷新")
	var q_high := _find(ui, "QualityHigh") as Button
	var q_low := _find(ui, "QualityLow") as Button
	var fps_tg := _find(ui, "ShowFpsToggle") as Button
	var name_edit := _find(ui, "NameEdit") as LineEdit
	var master := _find(ui, "MasterVolSlider") as HSlider
	var sfx := _find(ui, "SfxVolSlider") as HSlider
	var master_val := _find(ui, "MasterVolValue") as Label
	var sfx_val := _find(ui, "SfxVolValue") as Label
	_check(q_high != null and q_low != null and fps_tg != null and name_edit != null and master != null and sfx != null, "画面页控件齐全")
	_check(q_high.button_pressed and not q_low.button_pressed, "初始画质 high 高亮")
	_check(fps_tg.button_pressed and fps_tg.text == "开", "初始显示 FPS 开")
	_check(absf(master.value - 0.9) < 0.001 and absf(sfx.value - 1.0) < 0.001, "初始音量滑块值 = Settings")
	_check(master.min_value == 0.0 and master.max_value == 1.0 and sfx.min_value == 0.0 and sfx.max_value == 1.0, "音量滑块范围 0..1")
	var min_h := _min_button_height(ui)
	_check(min_h >= 44.0, "所有按钮高度 ≥ 44px（最小 %.1f）" % min_h)

	q_low.pressed.emit()
	_check(Settings.quality == "low", "点击「低」写 Settings.quality=low")
	_check(q_low.button_pressed and not q_high.button_pressed, "画质按钮高亮切换到 低")
	fps_tg.pressed.emit()
	_check(not Settings.show_fps and not fps_tg.button_pressed and fps_tg.text == "关", "显示 FPS 开关 → false 并刷新")
	name_edit.text = "夜鹰"
	name_edit.text_changed.emit("夜鹰")
	_check(Settings.player_name == "夜鹰", "玩家名输入写 Settings.player_name")
	name_edit.text = "  老兵  "
	name_edit.text_changed.emit("  老兵  ")
	_check(Settings.player_name == "老兵", "玩家名去除首尾空白")
	name_edit.text = "   "
	name_edit.text_changed.emit("   ")
	_check(Settings.player_name == "士兵", "玩家名留空回落默认「士兵」")
	name_edit.text = "   "
	name_edit.focus_exited.emit()
	_check(name_edit.text == "士兵" and Settings.player_name == "士兵", "失焦后输入框回填默认「士兵」")
	_check(name_edit.placeholder_text == "士兵", "玩家名 placeholder=士兵")
	master.value = 0.5
	_check(absf(Settings.master_vol - 0.5) < 0.001, "主音量滑块写 Settings.master_vol")
	_check(master_val.text == "50%", "主音量数值标签=50%")
	sfx.value = 0.4
	_check(absf(Settings.sfx_vol - 0.4) < 0.001 and sfx_val.text == "40%", "音效滑块写 Settings.sfx_vol 并刷新标签")
	var bus_idx := AudioServer.get_bus_index("Master")
	if bus_idx >= 0:
		var want_db := linear_to_db(maxf(Settings.master_vol * Settings.sfx_vol, 0.0001))
		_check(absf(AudioServer.get_bus_volume_db(bus_idx) - want_db) < 0.05, "音量修改后已调用 Settings.apply_audio()（Master 总线 dB=%.2f）" % AudioServer.get_bus_volume_db(bus_idx))

	# 直接改 Settings 后再次 open，验证所有控件按最新值刷新
	Settings.sens_mouse = 2.2
	Settings.quality = "fast"
	Settings.show_fps = false
	Settings.master_vol = 0.75
	Settings.sfx_vol = 0.35
	Settings.player_name = "刷新测试"
	ui.open("audio")
	await _wait_frames(2)
	_check(ui.get_current_tab() == "screen" and page_screen.visible, "open 别名 audio → screen")
	_check((_find(ui, "QualityFast") as Button).button_pressed and not q_low.button_pressed, "再次 open 刷新画质高亮（fast）")
	_check(not fps_tg.button_pressed and fps_tg.text == "关", "再次 open 刷新 FPS 开关（关）")
	_check(name_edit.text == "刷新测试", "再次 open 刷新玩家名")
	_check(absf(master.value - 0.75) < 0.001 and master_val.text == "75%", "再次 open 刷新主音量（75%）")
	_check(absf(sfx.value - 0.35) < 0.001 and sfx_val.text == "35%", "再次 open 刷新音效音量（35%）")
	_check((_find(ui, "QualityDesc") as Label).text.contains("FAST") and (_find(ui, "QualityDesc") as Label).text.contains("关闭阴影"), "画质说明文字随档位刷新")

	print("[3] 键鼠按键页：20 动作 / 重绑 / 冲突互换 / 取消 / 重置 / 灵敏度")
	ui.open("controls")
	await _wait_frames(2)
	_check(page_controls.visible and not page_screen.visible and not page_touch.visible, "controls 页可见，其余隐藏")
	var bind_count := 0
	for a in Settings.ACTIONS:
		var aid := str(a["id"])
		var b := _find(ui, "Bind_" + aid) as Button
		if b != null and b.text == Settings.binding_label(aid) and b.toggle_mode:
			bind_count += 1
	_check(bind_count == Settings.ACTIONS.size() and Settings.ACTIONS.size() >= 20, "动作行齐全且显示当前键名（%d/%d）" % [bind_count, Settings.ACTIONS.size()])
	var bind_jump := _find(ui, "Bind_jump") as Button
	var bind_crouch := _find(ui, "Bind_crouch") as Button
	var bind_fire := _find(ui, "Bind_fire") as Button
	var bind_reload := _find(ui, "Bind_reload") as Button
	var bind_melee := _find(ui, "Bind_melee") as Button
	var bind_inspect := _find(ui, "Bind_inspect") as Button
	_check(_find(ui, "BindingsScroll") is ScrollContainer, "键位列表位于 ScrollContainer 内")

	# ---- 键盘重绑 ----
	bind_jump.pressed.emit()
	_check(bind_jump.text == "按下新按键…（右键取消）", "点击键按钮进入重绑状态并显示提示")
	_check(bind_jump.button_pressed, "重绑中的按钮高亮")
	_check(bind_crouch.text == Settings.binding_label("crouch"), "其他行保持当前键名")
	_push_key(KEY_F)
	await _wait_frames(1)
	_check(int(Settings.bindings["jump"]["code"]) == KEY_F and not bool(Settings.bindings["jump"]["mouse"]), "键盘 F 绑定到 jump")
	_check(bind_jump.text == "F" and not bind_jump.button_pressed, "绑定后刷新按钮文字与高亮")
	_check(_input_map_has_key("jump", KEY_F), "InputMap 已更新 jump→F")

	# ---- 冲突互换 ----
	bind_crouch.pressed.emit()
	_push_key(KEY_F)
	_check(int(Settings.bindings["crouch"]["code"]) == KEY_F, "crouch 绑定 F")
	_check(int(Settings.bindings["jump"]["code"]) == KEY_C, "冲突互换：jump 拿到原 crouch 的 C")
	_check(bind_jump.text == "C" and bind_crouch.text == "F", "冲突互换后两行按钮同步刷新")

	# ---- 鼠标键重绑（左键 → reload，fire 拿到原 R） ----
	bind_reload.pressed.emit()
	get_viewport().push_input(_mouse_btn(MOUSE_BUTTON_LEFT, true), true)
	get_viewport().push_input(_mouse_btn(MOUSE_BUTTON_LEFT, false), true)
	_check(int(Settings.bindings["reload"]["code"]) == MOUSE_BUTTON_LEFT and bool(Settings.bindings["reload"]["mouse"]), "鼠标左键绑定到 reload")
	_check(int(Settings.bindings["fire"]["code"]) == KEY_R and not bool(Settings.bindings["fire"]["mouse"]), "鼠标键冲突互换：fire 拿到原 reload 的 R")
	_check(bind_reload.text == "鼠标左键" and bind_fire.text == "R", "鼠标键绑定后刷新文字")

	# ---- 右键取消 ----
	bind_melee.pressed.emit()
	_check(bind_melee.button_pressed and bind_melee.text == "按下新按键…（右键取消）", "melee 进入重绑")
	get_viewport().push_input(_mouse_btn(MOUSE_BUTTON_RIGHT, true, Vector2(800, 450)), true)
	get_viewport().push_input(_mouse_btn(MOUSE_BUTTON_RIGHT, false, Vector2(800, 450)), true)
	_check(int(Settings.bindings["melee"]["code"]) == KEY_V and bind_melee.text == Settings.binding_label("melee") and not bind_melee.button_pressed, "右键取消重绑：melee 保持 V")
	_check(ui.is_open(), "右键取消不会关闭面板")

	# ---- Esc 取消监听（不当作可绑定键，也不关闭面板） ----
	bind_inspect.pressed.emit()
	_push_key(KEY_ESCAPE)
	_check(int(Settings.bindings["inspect"]["code"]) == KEY_I and bind_inspect.text == Settings.binding_label("inspect") and not bind_inspect.button_pressed, "Esc 取消重绑：inspect 保持 I，Esc 未绑定")
	_check(ui.is_open(), "监听中按 Esc 不关闭面板")

	# ---- 真实鼠标点击链路：点击「标记敌人」键按钮 → 进入监听 → 按 K 绑定 ----
	var bind_spot := _find(ui, "Bind_spot") as Button
	_push_click(bind_spot.get_global_rect().get_center())
	await _wait_frames(1)
	_check(bind_spot.button_pressed and bind_spot.text == "按下新按键…（右键取消）", "真实鼠标点击键位按钮进入监听（spot）")
	_push_key(KEY_K)
	await _wait_frames(1)
	_check(int(Settings.bindings["spot"]["code"]) == KEY_K and bind_spot.text == "K" and not bind_spot.button_pressed, "真实点击链路：按 K 绑定 spot 并刷新")

	# ---- 真实点击「取消重绑」按钮（仅监听中显示）：监听时放行给 GUI → 取消监听 ----
	var cancel_btn := _find(ui, "CancelBindButton") as Button
	_check(cancel_btn != null and not cancel_btn.visible, "非监听状态隐藏「取消重绑」按钮")
	bind_melee.pressed.emit()
	_check(cancel_btn.visible and bind_melee.button_pressed, "监听中显示「取消重绑」按钮")
	_push_click(cancel_btn.get_global_rect().get_center())
	await _wait_frames(1)
	_check(not bind_melee.button_pressed and bind_melee.text == Settings.binding_label("melee") and int(Settings.bindings["melee"]["code"]) == KEY_V, "点击「取消重绑」退出监听：melee 保持 V")
	_check(not cancel_btn.visible and ui.is_open(), "取消后隐藏「取消重绑」按钮且面板保持打开")

	# ---- 非监听状态 Esc 关闭 ----
	_push_key(KEY_ESCAPE)
	await _wait_frames(1)
	_check(not ui.is_open() and closed_count[0] == 1, "非监听状态 Esc 关闭面板并发出 closed")
	_check(not ui.visible and ui.mouse_filter == Control.MOUSE_FILTER_IGNORE, "关闭后隐藏并释放 mouse_filter")

	ui.open("controls")
	await _wait_frames(2)
	var bind_jump2 := _find(ui, "Bind_jump") as Button
	# 监听中重置按键应退出监听并刷新
	bind_jump2.pressed.emit()
	_check(bind_jump2.button_pressed, "重新打开后可进入监听")
	var reset_btn := _find(ui, "ResetBindingsButton") as Button
	reset_btn.pressed.emit()
	_check(not bind_jump2.button_pressed and bind_jump2.text == Settings.binding_label("jump"), "监听中重置按键会退出监听并刷新")
	_check(int(Settings.bindings["jump"]["code"]) == KEY_SPACE and int(Settings.bindings["fire"]["code"]) == MOUSE_BUTTON_LEFT and bool(Settings.bindings["fire"]["mouse"]) and int(Settings.bindings["reload"]["code"]) == KEY_R, "重置默认按键恢复默认绑定")
	_check(bind_jump2.text == Settings.binding_label("jump") and (_find(ui, "Bind_fire") as Button).text == Settings.binding_label("fire") and (_find(ui, "Bind_reload") as Button).text == Settings.binding_label("reload"), "重置后所有按钮文字同步")

	# ---- 灵敏度 / ADS 倍率 / 反转 Y / FOV ----
	var sens_mouse := _find(ui, "SensMouseSlider") as HSlider
	var sens_touch := _find(ui, "SensTouchSlider") as HSlider
	var ads := _find(ui, "AdsMultSlider") as HSlider
	var fov := _find(ui, "FovSlider") as HSlider
	var inv := _find(ui, "InvertYToggle") as Button
	_check(sens_mouse != null and sens_touch != null and ads != null and fov != null and inv != null, "灵敏度控件齐全")
	_check(absf(sens_mouse.value - 2.2) < 0.001 and (_find(ui, "SensMouseValue") as Label).text == "2.20", "再次 open 刷新鼠标灵敏度（2.20）")
	_check(sens_mouse.min_value == 0.2 and sens_mouse.max_value == 3.0, "鼠标灵敏度范围 0.2..3.0")
	_check(sens_touch.min_value == 0.2 and sens_touch.max_value == 3.0, "触屏灵敏度范围 0.2..3.0")
	_check(absf(ads.min_value - 0.3) < 0.001 and absf(ads.max_value - 1.2) < 0.001, "开镜倍率范围 0.3..1.2")
	_check(fov.min_value == 60.0 and fov.max_value == 100.0, "FOV 范围 60..100")
	sens_mouse.value = 1.75
	_check(absf(Settings.sens_mouse - 1.75) < 0.001 and (_find(ui, "SensMouseValue") as Label).text == "1.75", "鼠标灵敏度滑块写 Settings.sens_mouse")
	sens_touch.value = 2.5
	_check(absf(Settings.sens_touch - 2.5) < 0.001, "触屏灵敏度滑块写 Settings.sens_touch")
	ads.value = 0.6
	_check(absf(Settings.ads_sens_mult - 0.6) < 0.001 and (_find(ui, "AdsMultValue") as Label).text == "0.60×", "开镜倍率滑块写 Settings.ads_sens_mult")
	fov.value = 90.0
	_check(absf(Settings.fov - 90.0) < 0.001 and (_find(ui, "FovValue") as Label).text == "90°", "FOV 滑块写 Settings.fov 并刷新标签")
	inv.pressed.emit()
	_check(Settings.invert_y and inv.button_pressed and inv.text == "开", "反转 Y 开关写 Settings.invert_y 并高亮")
	inv.pressed.emit()
	_check(not Settings.invert_y and not inv.button_pressed and inv.text == "关", "反转 Y 开关可再次关闭")

	# 外部修改 Settings（发出 changed）时面板自动刷新
	Settings.set_binding("spot", KEY_X, false)
	await _wait_frames(1)
	_check((_find(ui, "Bind_spot") as Button).text == "X", "外部 set_binding 后自动刷新（spot→X）")
	Settings.reset_bindings()
	await _wait_frames(1)
	_check((_find(ui, "Bind_spot") as Button).text == Settings.binding_label("spot") and int(Settings.bindings["spot"]["code"]) == KEY_Q, "外部 reset_bindings 后自动刷新（spot 恢复 Q）")

	print("[4] 触屏布局页：16:9 画布 / 拖拽 / 左手镜像 / 隐藏按钮 / 全局设置 / 重置")
	ui.open("touch")
	await _wait_frames(3)
	_check(page_touch.visible and not page_controls.visible, "touch 页可见")
	var canvas := _find(ui, "TouchCanvas") as Control
	_check(canvas != null, "画布节点存在")
	var cs := canvas.size
	var cpos := canvas.global_position
	print("  viewport=", vp, " canvas_size=", cs, " canvas_pos=", cpos)
	_check(cs.x > 100.0 and cs.y > 100.0, "画布已布局（非零尺寸）")
	_check(absf(cs.x / cs.y - 16.0 / 9.0) < 0.02, "画布宽高比 16:9（%.1f×%.1f，比值 %.3f）" % [cs.x, cs.y, cs.x / cs.y])
	var holder := _find(ui, "CanvasHolder") as Control
	var max_h := maxf(180.0, vp.y * 0.56)
	var expect_h := minf(holder.size.y, minf(max_h, holder.size.x / (16.0 / 9.0)))
	_check(absf(cs.y - expect_h) < 1.5 and cs.y >= 420.0 and cs.y <= 540.0, "画布按 16:9 适配且高度约占 900 设计高度的 55%%（%.1f×%.1f，期望高 %.1f）" % [cs.x, cs.y, expect_h])
	_check(cpos.x >= page_touch.global_position.x - 1.0 and cpos.y >= page_touch.global_position.y - 1.0, "画布位于触屏页内")
	var sel_name := _find(ui, "SelNameLabel") as Label
	var sel_toggle := _find(ui, "SelShownToggle") as Button
	var sel_slider := _find(ui, "SelSizeSlider") as HSlider
	_check(sel_name != null and sel_toggle != null and sel_slider != null, "选中按钮专属控件齐全")
	_check(sel_name.text == "选中：开火" and sel_toggle.button_pressed and sel_toggle.text == "开", "默认选中开火（显示开）")
	_check(sel_slider.min_value == 0.5 and sel_slider.max_value == 1.8, "按钮大小滑块范围 0.5..1.8")

	# 鼠标拖动 fire → (0.70, 0.60)
	var fire_c := Settings.touch_screen_pos("fire", cs)
	_push_drag(cpos + fire_c, cpos + Vector2(cs.x * 0.70, cs.y * 0.60))
	await _wait_frames(1)
	var fb := Settings.touch_button("fire")
	_check(absf(float(fb["x"]) - 0.70) < 0.006 and absf(float(fb["y"]) - 0.60) < 0.006, "鼠标拖动 fire 到 (0.70,0.60) → Settings 更新（x=%.3f,y=%.3f）" % [float(fb["x"]), float(fb["y"])])
	_check(absf(float(fb["k"]) - 1.0) < 0.001 and bool(fb["shown"]), "拖动不改变 k / shown")
	_check(sel_name.text == "选中：开火", "拖动后选中项仍为开火")

	# 点击隐藏按钮「检视」→ 选中 + 专属控件
	var insp_c := Settings.touch_screen_pos("inspect", cs)
	_push_click(cpos + insp_c)
	await _wait_frames(1)
	_check(sel_name.text == "选中：检视", "点击隐藏按钮（检视）可选中（%s）" % sel_name.text)
	_check(not sel_toggle.button_pressed and sel_toggle.text == "关", "隐藏按钮的显示开关为 关")
	sel_toggle.pressed.emit()
	_check(bool(Settings.touch_button("inspect")["shown"]), "显示开关打开 → inspect.shown=true")
	_check(sel_toggle.button_pressed and sel_toggle.text == "开", "显示开关 UI 同步为 开")
	sel_slider.value = 1.6
	_check(absf(float(Settings.touch_button("inspect")["k"]) - 1.6) < 0.001, "按钮大小滑块 → inspect.k=1.6")
	_check((_find(ui, "SelSizeValue") as Label).text == "1.60×", "按钮大小数值标签=1.60×")
	sel_toggle.pressed.emit()
	_check(not bool(Settings.touch_button("inspect")["shown"]) and not sel_toggle.button_pressed, "再次点击显示开关 → inspect.shown=false")

	# 左右手镜像：显示位置镜像，拖动换算回存储值
	var lh := _find(ui, "LeftHandedToggle") as Button
	lh.pressed.emit()
	_check(Settings.touch_left_handed and lh.button_pressed and lh.text == "开", "左右手交换开关 → Settings.touch_left_handed=true")
	await _wait_frames(1)
	var fb2 := Settings.touch_button("fire")
	var disp_fire := Settings.touch_screen_pos("fire", cs)
	_check(absf(disp_fire.x - (1.0 - float(fb2["x"])) * cs.x) < 0.5, "左手模式显示位置镜像（display_x=%.3f）" % (disp_fire.x / cs.x))
	_push_drag(cpos + disp_fire, cpos + Vector2(cs.x * 0.30, cs.y * 0.50))
	await _wait_frames(1)
	var fb3 := Settings.touch_button("fire")
	_check(absf(float(fb3["x"]) - 0.70) < 0.006 and absf(float(fb3["y"]) - 0.50) < 0.006, "左手模式拖到显示 x=0.30 → 存储 x=0.70（实际 x=%.3f,y=%.3f）" % [float(fb3["x"]), float(fb3["y"])])
	lh.pressed.emit()
	_check(not Settings.touch_left_handed and not lh.button_pressed, "再次点击恢复右手模式")

	# 全局触控控件
	var tscale := _find(ui, "TouchScaleSlider") as HSlider
	var topac := _find(ui, "TouchOpacitySlider") as HSlider
	var tsens := _find(ui, "TouchSensSlider") as HSlider
	var aim := _find(ui, "AimAssistSlider") as HSlider
	var t_showjoy := _find(ui, "ShowJoystickToggle") as Button
	var t_float := _find(ui, "FloatingStickToggle") as Button
	var t_sprint := _find(ui, "AutoSprintToggle") as Button
	_check(tscale != null and topac != null and tsens != null and aim != null and t_showjoy != null and t_float != null and t_sprint != null, "触屏全局控件齐全")
	_check(absf(tsens.value - 2.5) < 0.001, "触屏页视角灵敏度滑块同步 Settings.sens_touch=2.5")
	_check(absf(tscale.min_value - 0.7) < 0.001 and absf(tscale.max_value - 1.5) < 0.001, "触控总缩放范围 0.7..1.5")
	_check(absf(topac.min_value - 0.3) < 0.001 and absf(topac.max_value - 1.0) < 0.001, "透明度范围 0.3..1.0")
	_check(absf(aim.min_value) < 0.001 and absf(aim.max_value - 1.0) < 0.001, "辅助瞄准范围 0..1")
	tscale.value = 1.3
	_check(absf(Settings.touch_scale - 1.3) < 0.001, "触控总缩放滑块 → Settings.touch_scale=1.3")
	topac.value = 0.6
	_check(absf(Settings.touch_opacity - 0.6) < 0.001, "透明度滑块 → Settings.touch_opacity=0.6")
	tsens.value = 1.4
	_check(absf(Settings.sens_touch - 1.4) < 0.001, "触屏页灵敏度滑块 → Settings.sens_touch=1.4")
	tsens.value = 2.5
	aim.value = 0.8
	_check(absf(Settings.aim_assist - 0.8) < 0.001, "辅助瞄准滑块 → Settings.aim_assist=0.8")
	t_showjoy.pressed.emit()
	_check(not Settings.touch_show_joystick and not t_showjoy.button_pressed and t_showjoy.text == "关", "显示摇杆开关 → touch_show_joystick=false")
	t_float.pressed.emit()
	_check(not Settings.touch_floating_stick and not t_float.button_pressed, "浮动摇杆开关 → touch_floating_stick=false")
	t_sprint.pressed.emit()
	_check(not Settings.touch_auto_sprint and not t_sprint.button_pressed, "自动冲刺开关 → touch_auto_sprint=false")

	# 重置触控布局
	var reset_touch := _find(ui, "ResetTouchButton") as Button
	reset_touch.pressed.emit()
	await _wait_frames(1)
	var fire_def := Settings.touch_button("fire")
	var insp_def := Settings.touch_button("inspect")
	_check(absf(float(fire_def["x"]) - 0.870) < 0.001 and absf(float(fire_def["y"]) - 0.730) < 0.001 and absf(float(fire_def["k"]) - 1.0) < 0.001 and bool(fire_def["shown"]), "重置触控布局：fire 恢复默认")
	_check(not bool(insp_def["shown"]) and absf(float(insp_def["k"]) - 1.0) < 0.001 and absf(float(insp_def["x"]) - 0.910) < 0.001, "重置触控布局：inspect 恢复默认隐藏 / 大小 1.0")
	# 上一步拖拽 fire 时选中项已切到 fire；重置后选中项保持 fire，控件同步默认值（显示开 / 大小 1.0）
	_check(absf(sel_slider.value - 1.0) < 0.001 and sel_toggle.button_pressed and sel_toggle.text == "开" and sel_name.text == "选中：开火", "重置后选中按钮（开火）控件同步默认值")

	# 跨页同步：触屏页改了 sens_touch，切回按键页滑块同步
	ui.open("controls")
	await _wait_frames(2)
	_check(absf(sens_touch.value - Settings.sens_touch) < 0.001 and absf(Settings.sens_touch - 2.5) < 0.001, "切回按键页：触屏灵敏度滑块同步（%.2f）" % sens_touch.value)

	# Tab 按钮切换（信号模拟）
	var tab_touch := _find(ui, "TabTouch") as Button
	var tab_screen := _find(ui, "TabScreen") as Button
	var tab_controls := _find(ui, "TabControls") as Button
	_check(tab_controls.button_pressed and not tab_touch.button_pressed and not tab_screen.button_pressed, "当前页签按钮高亮正确（controls）")
	_push_click(tab_touch.get_global_rect().get_center())
	await _wait_frames(2)
	_check(page_touch.visible and tab_touch.button_pressed and not tab_controls.button_pressed and ui.is_open(), "真实鼠标点击页签按钮切换到触屏布局")
	tab_screen.pressed.emit()
	await _wait_frames(2)
	_check(page_screen.visible and tab_screen.button_pressed, "点击页签按钮切换到画面与音频")

	print("[5] 关闭 / closed 信号 / 配置落盘 / setup(false) / open 自动构建")
	var close_btn := _find(ui, "CloseButton") as Button
	_check(close_btn != null and close_btn.visible and close_btn.text == "返回", "关闭按钮存在且可见（返回）")
	_push_click(close_btn.get_global_rect().get_center())
	await _wait_frames(1)
	_check(not ui.is_open() and not ui.visible and ui.mouse_filter == Control.MOUSE_FILTER_IGNORE, "点击返回按钮关闭面板并释放 mouse_filter")
	_check(closed_count[0] == 2, "closed 信号已发出 2 次（实际 %d）" % closed_count[0])
	_check(FileAccess.file_exists(Settings.CONFIG_PATH), "配置文件 user://settings.cfg 存在")
	var cfg := ConfigFile.new()
	var cfg_err := cfg.load(Settings.CONFIG_PATH)
	_check(cfg_err == OK and str(cfg.get_value("general", "quality", "")) == Settings.quality and absf(float(cfg.get_value("general", "sens_mouse", -1.0)) - Settings.sens_mouse) < 0.001 and absf(float(cfg.get_value("general", "fov", -1.0)) - Settings.fov) < 0.001, "配置文件内容与 Settings 一致（quality=%s）" % Settings.quality)
	var tc: Dictionary = cfg.get_value("touch_buttons", "fire", {})
	_check(not tc.is_empty() and absf(float(tc.get("x", -1.0)) - 0.870) < 0.001, "配置文件包含触控布局（fire.x=0.870）")

	# setup(false)：隐藏关闭按钮，Esc 仍可关闭
	var ui2: SettingsUI = SettingsUIScript.new()
	ui2.name = "SettingsUI2"
	add_child(ui2)
	await _wait_frames(1)
	ui2.setup(false)
	ui2.open("screen")
	await _wait_frames(2)
	var close_btn2 := _find(ui2, "CloseButton") as Button
	_check(close_btn2 != null and not close_btn2.visible, "setup(false) 隐藏关闭按钮")
	_check(ui2.is_open(), "setup(false) 仍可打开")
	_push_key(KEY_ESCAPE)
	await _wait_frames(1)
	_check(not ui2.is_open(), "setup(false) 时 Esc 仍可关闭")
	ui2.queue_free()

	# 未显式 setup 时 open() 自动构建
	var ui3: SettingsUI = SettingsUIScript.new()
	ui3.name = "SettingsUI3"
	add_child(ui3)
	ui3.open("touch")
	await _wait_frames(3)
	_check(ui3.is_open() and _find(ui3, "TouchCanvas") != null and (_find(ui3, "TabTouch") as Button).button_pressed, "未先 setup 时 open() 自动构建并打开指定页签")
	ui3.close()
	ui3.queue_free()
	await _wait_frames(1)

	print("[6] 暂停状态下可用（暂停菜单打开设置）：CanvasLayer PROCESS_MODE_ALWAYS")
	var layer := CanvasLayer.new()
	layer.layer = 6
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	var ui4: SettingsUI = SettingsUIScript.new()
	ui4.name = "SettingsUI4"
	layer.add_child(ui4)
	ui4.setup(true)
	get_tree().paused = true
	ui4.open("touch")
	await _wait_frames(3)
	var paused_ok := ui4.is_open()
	var canvas4 := _find(ui4, "TouchCanvas") as Control
	var cs4 := canvas4.size
	var c4 := canvas4.global_position
	var fire4 := Settings.touch_screen_pos("fire", cs4)
	_push_drag(c4 + fire4, c4 + Vector2(cs4.x * 0.5, cs4.y * 0.4))
	await _wait_frames(1)
	var fb4 := Settings.touch_button("fire")
	_check(paused_ok and absf(float(fb4["x"]) - 0.5) < 0.006 and absf(float(fb4["y"]) - 0.4) < 0.006, "暂停时仍可打开并拖动触屏按钮（x=%.3f,y=%.3f）" % [float(fb4["x"]), float(fb4["y"])])
	ui4.open("controls")
	await _wait_frames(2)
	var bj4 := _find(ui4, "Bind_jump") as Button
	bj4.pressed.emit()
	_push_key(KEY_J)
	await _wait_frames(1)
	_check(int(Settings.bindings["jump"]["code"]) == KEY_J, "暂停状态下仍可重新绑定按键（jump→J）")
	_push_key(KEY_ESCAPE)
	await _wait_frames(1)
	_check(not ui4.is_open(), "暂停状态下 Esc 可关闭设置面板")
	get_tree().paused = false
	layer.queue_free()
	await _wait_frames(1)




# ------------------------------------------------------------------ 实拍模式
func _run_shots(shots_dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(shots_dir)
	_reset_settings_defaults()
	var ui: SettingsUI = SettingsUIScript.new()
	ui.name = "SettingsUI"
	add_child(ui)
	await _wait_frames(2)
	ui.setup(true)
	for tab in ["screen", "controls", "touch"]:
		ui.open(tab)
		await _wait_frames(4)
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var path := shots_dir.path_join("settings_%s.png" % tab)
		img.save_png(path)
		print("SHOT ", path, " ", img.get_size())
	# 额外状态：按键监听中
	ui.open("controls")
	await _wait_frames(3)
	ui._begin_listen("jump")
	await _wait_frames(3)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shots_dir.path_join("settings_controls_listen.png"))
	ui._cancel_listen()
	# 额外状态：左手模式 + 放大 + 隐藏摇杆 + 选中隐藏按钮
	Settings.touch_left_handed = true
	Settings.touch_show_joystick = false
	Settings.touch_scale = 1.2
	Settings.touch_opacity = 0.55
	Settings.aim_assist = 0.8
	ui.open("touch")
	await _wait_frames(4)
	var canvas := _find(ui, "TouchCanvas") as Control
	if canvas != null:
		canvas.select("inspect")
	await _wait_frames(3)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shots_dir.path_join("settings_touch_alt.png"))
	print("SHOT extra done")
	_reset_settings_defaults()