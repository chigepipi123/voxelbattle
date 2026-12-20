extends Node
## [autoload Settings] 全局设置：画质/音频/灵敏度 + 键盘鼠标按键重绑定 + 触控按钮布局自定义。
## 所有修改通过 set_* / save_settings() 持久化到 user://settings.cfg。

signal changed
signal quality_changed

const CONFIG_PATH := "user://settings.cfg"

const ACTIONS := [
	{"id": "move_forward", "label": "前进", "code": KEY_W, "mouse": false},
	{"id": "move_back", "label": "后退", "code": KEY_S, "mouse": false},
	{"id": "move_left", "label": "左移", "code": KEY_A, "mouse": false},
	{"id": "move_right", "label": "右移", "code": KEY_D, "mouse": false},
	{"id": "jump", "label": "跳跃", "code": KEY_SPACE, "mouse": false},
	{"id": "sprint", "label": "冲刺", "code": KEY_SHIFT, "mouse": false},
	{"id": "crouch", "label": "下蹲", "code": KEY_C, "mouse": false},
	{"id": "fire", "label": "开火", "code": MOUSE_BUTTON_LEFT, "mouse": true},
	{"id": "ads", "label": "瞄准（ADS）", "code": MOUSE_BUTTON_RIGHT, "mouse": true},
	{"id": "reload", "label": "换弹", "code": KEY_R, "mouse": false},
	{"id": "interact", "label": "互动（上下车/补给）", "code": KEY_E, "mouse": false},
	{"id": "weapon_1", "label": "主武器", "code": KEY_1, "mouse": false},
	{"id": "weapon_2", "label": "副武器", "code": KEY_2, "mouse": false},
	{"id": "weapon_3", "label": "特殊装备（RPG/医疗包/弹药箱）", "code": KEY_3, "mouse": false},
	{"id": "grenade", "label": "手雷", "code": KEY_G, "mouse": false},
	{"id": "inspect", "label": "检视武器", "code": KEY_I, "mouse": false},
	{"id": "melee", "label": "近战", "code": KEY_V, "mouse": false},
	{"id": "spot", "label": "标记敌人", "code": KEY_Q, "mouse": false},
	{"id": "scoreboard", "label": "记分板", "code": KEY_TAB, "mouse": false},
	{"id": "pause", "label": "暂停菜单", "code": KEY_ESCAPE, "mouse": false},
	{"id": "vehicle_view", "label": "载具：切换第一/第三人称", "code": KEY_F, "mouse": false},
	{"id": "vehicle_seat", "label": "载具：切换座位", "code": KEY_X, "mouse": false},
]

const TOUCH_DEFS := [
	{"id": "fire", "label": "开火", "x": 0.870, "y": 0.730, "r": 62.0, "k": 1.0, "shown": true},
	{"id": "ads", "label": "瞄准", "x": 0.760, "y": 0.610, "r": 46.0, "k": 1.0, "shown": true},
	{"id": "reload", "label": "换弹", "x": 0.875, "y": 0.510, "r": 40.0, "k": 1.0, "shown": true},
	{"id": "jump", "label": "跳跃", "x": 0.780, "y": 0.865, "r": 38.0, "k": 1.0, "shown": true},
	{"id": "crouch", "label": "下蹲", "x": 0.665, "y": 0.870, "r": 36.0, "k": 1.0, "shown": true},
	{"id": "switch", "label": "切枪", "x": 0.660, "y": 0.690, "r": 38.0, "k": 1.0, "shown": true},
	{"id": "grenade", "label": "手雷", "x": 0.655, "y": 0.520, "r": 35.0, "k": 1.0, "shown": true},
	{"id": "interact", "label": "互动", "x": 0.750, "y": 0.750, "r": 34.0, "k": 1.0, "shown": true},
	{"id": "gadget", "label": "装备", "x": 0.545, "y": 0.700, "r": 35.0, "k": 1.0, "shown": true},
	{"id": "inspect", "label": "检视", "x": 0.910, "y": 0.350, "r": 32.0, "k": 1.0, "shown": false},
]

# ---- 一般设置 ----
var player_name := "士兵"
var sens_mouse := 1.0        # 0.2 .. 3.0
var sens_touch := 1.0        # 0.2 .. 3.0
var invert_y := false
var fov := 75.0              # 60 .. 100
var ads_sens_mult := 0.85
var master_vol := 0.9        # 0 .. 1
var sfx_vol := 1.0           # 0 .. 1
var quality := "high"        # high / medium / low / fast
var _mobile_tuned := false   # 手机端是否已做过默认画质迁移（v2：首次运行从 high 调到 medium）
var show_fps := true
var force_touch_ui := false
var touch_scale := 1.0       # 0.7 .. 1.5（全局按钮缩放）
var touch_opacity := 0.9     # 0.3 .. 1.0
var touch_left_handed := false
var touch_show_joystick := true
var touch_floating_stick := true
var touch_auto_sprint := true
var aim_assist := 0.3        # 0 .. 1（仅触屏且开启时生效）

# ---- 输入 ----
var bindings: Dictionary = {}      # action -> {"code": int, "mouse": bool}
var touch_layout: Dictionary = {}  # id -> {"x": float, "y": float, "r": float, "k": float, "shown": bool}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_init_defaults()
	load_settings()
	# 手机端首次运行/旧配置迁移：默认从高画质降到手机「中」档（之后用户可在设置里自行改回）
	if is_mobile_device() and not _mobile_tuned:
		if quality == "high":
			quality = "medium"
		_mobile_tuned = true
		save_settings()
	apply_input_map()
	apply_audio()


func _init_defaults() -> void:
	bindings.clear()
	for a in ACTIONS:
		bindings[a["id"]] = {"code": int(a["code"]), "mouse": bool(a["mouse"])}
	touch_layout.clear()
	for t in TOUCH_DEFS:
		touch_layout[t["id"]] = {"x": float(t["x"]), "y": float(t["y"]), "r": float(t["r"]), "k": 1.0, "shown": bool(t["shown"])}


func use_touch_ui() -> bool:
	return force_touch_ui or OS.has_feature("mobile") or OS.has_feature("android")


func action_label(action_id: String) -> String:
	for a in ACTIONS:
		if a["id"] == action_id:
			return str(a["label"])
	return action_id


func binding_label(action_id: String) -> String:
	var b: Dictionary = bindings.get(action_id, {})
	if b.is_empty():
		return "未绑定"
	var code := int(b.get("code", 0))
	if bool(b.get("mouse", false)):
		match code:
			MOUSE_BUTTON_LEFT: return "鼠标左键"
			MOUSE_BUTTON_RIGHT: return "鼠标右键"
			MOUSE_BUTTON_MIDDLE: return "鼠标中键"
			MOUSE_BUTTON_WHEEL_UP: return "滚轮上"
			MOUSE_BUTTON_WHEEL_DOWN: return "滚轮下"
			MOUSE_BUTTON_XBUTTON1: return "鼠标侧键1"
			MOUSE_BUTTON_XBUTTON2: return "鼠标侧键2"
			_: return "鼠标键%d" % code
	if code == 0:
		return "未绑定"
	return OS.get_keycode_string(code)


func set_binding(action_id: String, code: int, is_mouse: bool) -> void:
	if not bindings.has(action_id):
		return
	var old: Dictionary = bindings[action_id]
	# 冲突检测：若别的动作占用了该键，则互换
	for other_id in bindings.keys():
		if other_id == action_id:
			continue
		var ob: Dictionary = bindings[other_id]
		if int(ob.get("code", 0)) == code and bool(ob.get("mouse", false)) == is_mouse:
			bindings[other_id] = {"code": int(old.get("code", 0)), "mouse": bool(old.get("mouse", false))}
			break
	bindings[action_id] = {"code": code, "mouse": is_mouse}
	apply_input_map()
	save_settings()
	changed.emit()


func reset_bindings() -> void:
	for a in ACTIONS:
		bindings[a["id"]] = {"code": int(a["code"]), "mouse": bool(a["mouse"])}
	apply_input_map()
	save_settings()
	changed.emit()


func apply_input_map() -> void:
	for a in ACTIONS:
		var aid := str(a["id"])
		if not InputMap.has_action(aid):
			InputMap.add_action(aid, 0.2)
		InputMap.action_erase_events(aid)
		var b: Dictionary = bindings.get(aid, {})
		if b.is_empty():
			continue
		var code := int(b.get("code", 0))
		if bool(b.get("mouse", false)):
			var mb := InputEventMouseButton.new()
			mb.button_index = code as MouseButton
			InputMap.action_add_event(aid, mb)
		else:
			var ke := InputEventKey.new()
			ke.keycode = code as Key
			InputMap.action_add_event(aid, ke)


func touch_def(id: String) -> Dictionary:
	for t in TOUCH_DEFS:
		if t["id"] == id:
			return t
	return {}


func touch_button(id: String) -> Dictionary:
	if not touch_layout.has(id):
		var d := touch_def(id)
		touch_layout[id] = {"x": float(d.get("x", 0.5)), "y": float(d.get("y", 0.5)), "r": float(d.get("r", 40.0)), "k": 1.0, "shown": bool(d.get("shown", true))}
	return touch_layout[id]


func set_touch_button(id: String, x: float, y: float, k: float, shown: bool) -> void:
	var d := touch_def(id)
	touch_layout[id] = {
		"x": clampf(x, 0.02, 0.98),
		"y": clampf(y, 0.05, 0.98),
		"r": float(d.get("r", 40.0)),
		"k": clampf(k, 0.5, 1.8),
		"shown": shown,
	}


func reset_touch_layout() -> void:
	for t in TOUCH_DEFS:
		touch_layout[t["id"]] = {"x": float(t["x"]), "y": float(t["y"]), "r": float(t["r"]), "k": 1.0, "shown": bool(t["shown"])}
	save_settings()
	changed.emit()


func touch_radius_px(id: String, viewport_height: float) -> float:
	var b := touch_button(id)
	var base := float(b.get("r", 40.0))
	return base * float(b.get("k", 1.0)) * touch_scale * (viewport_height / 900.0)


func touch_screen_pos(id: String, viewport_size: Vector2) -> Vector2:
	var b := touch_button(id)
	var nx := float(b.get("x", 0.5))
	if touch_left_handed:
		nx = 1.0 - nx
	return Vector2(nx * viewport_size.x, float(b.get("y", 0.5)) * viewport_size.y)


func apply_audio() -> void:
	var v := clampf(master_vol * sfx_vol, 0.0001, 2.0)
	var bus := AudioServer.get_bus_index("Master")
	if bus >= 0:
		AudioServer.set_bus_volume_db(bus, linear_to_db(v))
		AudioServer.set_bus_mute(bus, v <= 0.001)


func is_mobile_device() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("android")


## 切换画质档位：立即通知监听者（GameMain 会实时应用），并持久化。
func set_quality(q: String) -> void:
	if q == quality:
		return
	quality = q
	quality_changed.emit()
	save_settings()


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("general", "player_name", player_name)
	cfg.set_value("general", "sens_mouse", sens_mouse)
	cfg.set_value("general", "sens_touch", sens_touch)
	cfg.set_value("general", "invert_y", invert_y)
	cfg.set_value("general", "fov", fov)
	cfg.set_value("general", "ads_sens_mult", ads_sens_mult)
	cfg.set_value("general", "master_vol", master_vol)
	cfg.set_value("general", "sfx_vol", sfx_vol)
	cfg.set_value("general", "quality", quality)
	cfg.set_value("general", "_mobile_tuned", _mobile_tuned)
	cfg.set_value("general", "show_fps", show_fps)
	cfg.set_value("touch", "_scale", touch_scale)
	cfg.set_value("touch", "_opacity", touch_opacity)
	cfg.set_value("touch", "_left_handed", touch_left_handed)
	cfg.set_value("touch", "_show_joystick", touch_show_joystick)
	cfg.set_value("touch", "_floating_stick", touch_floating_stick)
	cfg.set_value("touch", "_auto_sprint", touch_auto_sprint)
	cfg.set_value("touch", "_aim_assist", aim_assist)
	for aid in bindings.keys():
		cfg.set_value("bindings", aid, bindings[aid])
	for tid in touch_layout.keys():
		cfg.set_value("touch_buttons", tid, touch_layout[tid])
	cfg.save(CONFIG_PATH)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) != OK:
		return
	player_name = str(cfg.get_value("general", "player_name", player_name))
	sens_mouse = clampf(float(cfg.get_value("general", "sens_mouse", sens_mouse)), 0.2, 3.0)
	sens_touch = clampf(float(cfg.get_value("general", "sens_touch", sens_touch)), 0.2, 3.0)
	invert_y = bool(cfg.get_value("general", "invert_y", invert_y))
	fov = clampf(float(cfg.get_value("general", "fov", fov)), 60.0, 100.0)
	ads_sens_mult = clampf(float(cfg.get_value("general", "ads_sens_mult", ads_sens_mult)), 0.3, 1.2)
	master_vol = clampf(float(cfg.get_value("general", "master_vol", master_vol)), 0.0, 1.0)
	sfx_vol = clampf(float(cfg.get_value("general", "sfx_vol", sfx_vol)), 0.0, 1.0)
	quality = str(cfg.get_value("general", "quality", quality))
	_mobile_tuned = bool(cfg.get_value("general", "_mobile_tuned", false))
	show_fps = bool(cfg.get_value("general", "show_fps", show_fps))
	touch_scale = clampf(float(cfg.get_value("touch", "_scale", touch_scale)), 0.7, 1.5)
	touch_opacity = clampf(float(cfg.get_value("touch", "_opacity", touch_opacity)), 0.3, 1.0)
	touch_left_handed = bool(cfg.get_value("touch", "_left_handed", touch_left_handed))
	touch_show_joystick = bool(cfg.get_value("touch", "_show_joystick", touch_show_joystick))
	touch_floating_stick = bool(cfg.get_value("touch", "_floating_stick", touch_floating_stick))
	touch_auto_sprint = bool(cfg.get_value("touch", "_auto_sprint", touch_auto_sprint))
	aim_assist = clampf(float(cfg.get_value("touch", "_aim_assist", aim_assist)), 0.0, 1.0)
	if cfg.has_section("bindings"):
		for a in ACTIONS:
			var aid := str(a["id"])
			if cfg.has_section_key("bindings", aid):
				var v = cfg.get_value("bindings", aid)
				if v is Dictionary and v.has("code"):
					bindings[aid] = {"code": int(v["code"]), "mouse": bool(v.get("mouse", false))}
	if cfg.has_section("touch_buttons"):
		for t in TOUCH_DEFS:
			var tid := str(t["id"])
			if cfg.has_section_key("touch_buttons", tid):
				var v = cfg.get_value("touch_buttons", tid)
				if v is Dictionary:
					touch_layout[tid] = {
						"x": clampf(float(v.get("x", t["x"])), 0.02, 0.98),
						"y": clampf(float(v.get("y", t["y"])), 0.05, 0.98),
						"r": float(v.get("r", t["r"])),
						"k": clampf(float(v.get("k", 1.0)), 0.5, 1.8),
						"shown": bool(v.get("shown", t["shown"])),
					}