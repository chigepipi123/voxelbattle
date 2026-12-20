class_name DeployUI
extends Control
## 部署界面：出生点选择 + 兵种/主武器选择 + 战场态势 + “部署”按钮。
## 开局部署与阵亡后重新部署共用（背后是 GameMain 的部署俯视镜头）。

signal deploy_requested(spawn_idx: int, class_id: String, primary_id: String)
signal spawn_selected(idx: int)
signal back_to_menu

const CLASSES := [
	{"id": "assault", "name": "突击兵", "desc": "AK-47 / M4A1 · 装备 RPG-7（反坦克/拆工事）· 手雷×2", "weapons": ["ar_ak", "ar_m4"]},
	{"id": "medic", "name": "医疗兵", "desc": "MP18 / Thompson / M1 Garand · 医疗包（自疗+附近队友回血）· 手雷×2", "weapons": ["smg_mp18", "smg_thompson", "rifle_garand"]},
	{"id": "support", "name": "支援兵", "desc": "MG42 / Lewis Gun · 弹药箱（自补+附近队友补弹）· 手雷×2", "weapons": ["lmg_mg42", "lmg_lewis"]},
	{"id": "scout", "name": "侦察兵", "desc": "Kar98k（狙击镜） / SPAS-12（泵动霰弹）· 手雷×2", "weapons": ["sniper_kar98", "shotgun_spas"]},
]

var _bg: ColorRect
var _title: Label
var _sub: Label
var _team_lbl: Label
var _status_lbl: Label
var _spawn_panel: PanelContainer
var _spawn_box: VBoxContainer
var _class_panel: PanelContainer
var _class_box: GridContainer
var _class_desc: Label
var _weapon_panel: PanelContainer
var _weapon_box: VBoxContainer
var _weapon_stats: Label
var _info_panel: PanelContainer
var _info_box: VBoxContainer
var _deploy_btn: Button
var _back_btn: Button

var _spawn_options: Array = []
var _sel_spawn := 0
var _sel_class := "assault"
var _sel_primary := "ar_ak"
var _reason := ""
var _stats: Dictionary = {}
var _flags_info: Array = []
var _tickets: Dictionary = {}
var _team := "blue"
var _spawn_btns: Array = []
var _class_btns: Array = []
var _weapon_btns: Array = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build()


func _build() -> void:
	_bg = ColorRect.new()
	_bg.color = Color(0.015, 0.028, 0.042, 0.62)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_bg)
	_title = BtnKit.make_label("部署 DEPLOY", 40, BtnKit.COL_ACCENT, 700)
	add_child(_title)
	_sub = BtnKit.make_label("", 17, BtnKit.COL_DIM, 400)
	add_child(_sub)
	_team_lbl = BtnKit.make_label("", 18, BtnKit.COL_TEXT, 600)
	add_child(_team_lbl)
	_status_lbl = BtnKit.make_label("", 16, BtnKit.COL_TEXT, 500)
	add_child(_status_lbl)

	# 左：出生点
	_spawn_panel = BtnKit.make_panel()
	add_child(_spawn_panel)
	_spawn_box = VBoxContainer.new()
	_spawn_box.add_theme_constant_override("separation", 8)
	_spawn_panel.add_child(_spawn_box)
	_spawn_box.add_child(BtnKit.make_label("选择重生点", 20, BtnKit.COL_ACCENT, 600))
	var sp_note := BtnKit.make_label("己方据点 / 大本营后方", 13, BtnKit.COL_DIM, 400)
	_spawn_box.add_child(sp_note)
	var sp_holder := VBoxContainer.new()
	sp_holder.name = "Spawns"
	sp_holder.add_theme_constant_override("separation", 8)
	_spawn_box.add_child(sp_holder)

	# 中上：兵种
	_class_panel = BtnKit.make_panel()
	add_child(_class_panel)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 8)
	_class_panel.add_child(cv)
	cv.add_child(BtnKit.make_label("选择兵种", 20, BtnKit.COL_ACCENT, 600))
	_class_box = GridContainer.new()
	_class_box.columns = 2
	_class_box.add_theme_constant_override("h_separation", 8)
	_class_box.add_theme_constant_override("v_separation", 8)
	cv.add_child(_class_box)
	_class_desc = BtnKit.make_label("", 14, BtnKit.COL_DIM, 400)
	_class_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_class_desc.custom_minimum_size = Vector2(460.0, 44.0)
	cv.add_child(_class_desc)

	# 中下：主武器
	_weapon_panel = BtnKit.make_panel()
	add_child(_weapon_panel)
	var wv := VBoxContainer.new()
	wv.add_theme_constant_override("separation", 8)
	_weapon_panel.add_child(wv)
	wv.add_child(BtnKit.make_label("选择主武器", 20, BtnKit.COL_ACCENT, 600))
	_weapon_box = VBoxContainer.new()
	_weapon_box.add_theme_constant_override("separation", 8)
	wv.add_child(_weapon_box)
	_weapon_stats = BtnKit.make_label("", 14, BtnKit.COL_DIM, 400)
	_weapon_stats.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_weapon_stats.custom_minimum_size = Vector2(460.0, 62.0)
	wv.add_child(_weapon_stats)

	# 右：战场态势
	_info_panel = BtnKit.make_panel()
	add_child(_info_panel)
	_info_box = VBoxContainer.new()
	_info_box.add_theme_constant_override("separation", 6)
	_info_panel.add_child(_info_box)

	_deploy_btn = BtnKit.make_button("部署 DEPLOY", true, 28)
	_deploy_btn.pressed.connect(func() -> void:
		Sfx.play("ui_confirm", 1.0, -4.0)
		deploy_requested.emit(_sel_spawn, _sel_class, _sel_primary))
	add_child(_deploy_btn)
	_back_btn = BtnKit.make_button("返回主菜单", false, 18)
	_back_btn.pressed.connect(func() -> void:
		Sfx.play("ui_back", 1.0, -6.0)
		back_to_menu.emit())
	add_child(_back_btn)


func open(p_spawn_options: Array, p_class: String, p_primary: String, p_reason: String, p_stats: Dictionary, p_flags_info: Array, p_tickets: Dictionary, p_team: String) -> void:
	_spawn_options = p_spawn_options
	_sel_class = p_class
	_sel_primary = p_primary
	_reason = p_reason
	_stats = p_stats
	_flags_info = p_flags_info
	_tickets = p_tickets
	_team = p_team
	_sel_spawn = 0
	# 校验主武器在兵种武器池中
	var cdef := _class_def(_sel_class)
	if not (cdef["weapons"] as Array).has(_sel_primary):
		_sel_primary = str((cdef["weapons"] as Array)[0])
	visible = true
	_rebuild_dynamic()
	_layout()
	call_deferred("_layout")


func _class_def(id: String) -> Dictionary:
	for c in CLASSES:
		if c["id"] == id:
			return c
	return CLASSES[0]


func _rebuild_dynamic() -> void:
	# ---- 出生点 ----
	var holder: VBoxContainer = _spawn_box.get_node("Spawns")
	for c in holder.get_children():
		c.queue_free()
	_spawn_btns.clear()
	for i in _spawn_options.size():
		var opt: Dictionary = _spawn_options[i]
		var b := BtnKit.make_option_button(str(opt.get("name", "重生点")), i == _sel_spawn, 18)
		b.pressed.connect(func() -> void:
			_sel_spawn = i
			_refresh_buttons()
			Sfx.play("ui_click", 1.0, -8.0)
			spawn_selected.emit(_sel_spawn))
		holder.add_child(b)
		_spawn_btns.append(b)
	# ---- 兵种 ----
	for c in _class_box.get_children():
		c.queue_free()
	_class_btns.clear()
	for cdef in CLASSES:
		var cid := str(cdef["id"])
		var b2 := BtnKit.make_option_button(str(cdef["name"]), cid == _sel_class, 20)
		b2.custom_minimum_size = Vector2(222.0, 50.0)
		b2.pressed.connect(func() -> void:
			_sel_class = cid
			var cd := _class_def(cid)
			if not (cd["weapons"] as Array).has(_sel_primary):
				_sel_primary = str((cd["weapons"] as Array)[0])
			_rebuild_weapons()
			_refresh_buttons()
			Sfx.play("ui_click", 1.0, -8.0))
		_class_box.add_child(b2)
		_class_btns.append({"id": cid, "btn": b2})
	# ---- 主武器 ----
	_rebuild_weapons()
	# ---- 标题/副标题 ----
	if _reason == "阵亡":
		_title.text = "阵亡 · 重新部署"
		_sub.text = "你已阵亡 — 上局表现：击杀 %d · 死亡 %d · 占点 %d" % [int(_stats.get("kills", 0)), int(_stats.get("deaths", 0)), int(_stats.get("captures", 0))]
	elif _reason == "menu":
		_title.text = "部署 DEPLOY"
		_sub.text = "选择重生点、兵种与主武器，加入战斗。"
	else:
		_title.text = "部署 DEPLOY"
		_sub.text = _reason
	_team_lbl.text = "你的阵营：" + ("英军 BRITISH" if _team == "blue" else "德军 GERMAN")
	_team_lbl.add_theme_color_override("font_color", BtnKit.COL_BLUE.lightened(0.3) if _team == "blue" else BtnKit.COL_RED.lightened(0.3))


func _rebuild_weapons() -> void:
	for c in _weapon_box.get_children():
		c.queue_free()
	_weapon_btns.clear()
	var cdef := _class_def(_sel_class)
	for wid in cdef["weapons"]:
		var w := WeaponDB.get_weapon(str(wid))
		var label := "%s  ·  %s" % [str(w.get("name", "")), str(w.get("cls", "")).to_upper()]
		var b := BtnKit.make_option_button(label, str(wid) == _sel_primary, 19)
		b.pressed.connect(func() -> void:
			_sel_primary = str(wid)
			_refresh_buttons()
			Sfx.play("ui_click", 1.0, -8.0))
		_weapon_box.add_child(b)
		_weapon_btns.append({"id": str(wid), "btn": b})
	_refresh_buttons()


func _refresh_buttons() -> void:
	for i in _spawn_btns.size():
		(_spawn_btns[i] as Button).set_pressed_no_signal(i == _sel_spawn)
	for e in _class_btns:
		(e["btn"] as Button).set_pressed_no_signal(str(e["id"]) == _sel_class)
	for e in _weapon_btns:
		(e["btn"] as Button).set_pressed_no_signal(str(e["id"]) == _sel_primary)
	var cdef := _class_def(_sel_class)
	_class_desc.text = str(cdef["desc"])
	var w := WeaponDB.get_weapon(_sel_primary)
	_weapon_stats.text = "伤害 %.0f（爆头 ×%.1f） · 射速 %.0f RPM · 弹匣 %d · 备弹 %d · 换弹 %.1fs · %s\n%s" % [
		float(w.get("damage", 0.0)), float(w.get("head_mult", 1.0)), float(w.get("rpm", 0.0)),
		int(w.get("mag", 0)), int(w.get("reserve", 0)), float(w.get("reload_time", 0.0)),
		{"auto": "全自动", "semi": "半自动", "bolt": "栓动", "pump": "泵动", "single": "单发"}.get(str(w.get("fire_mode", "auto")), ""),
		str(w.get("desc", ""))]
	_refresh_info()


func _refresh_info() -> void:
	for c in _info_box.get_children():
		c.queue_free()
	_info_box.add_child(BtnKit.make_label("战场态势", 20, BtnKit.COL_ACCENT, 600))
	var tb := int(ceil(float(_tickets.get("blue", 0))))
	var tr := int(ceil(float(_tickets.get("red", 0))))
	_info_box.add_child(BtnKit.make_label("英军兵力 %d   ·   德军兵力 %d" % [tb, tr], 17, BtnKit.COL_TEXT, 500))
	for f in _flags_info:
		var owner := str(f.get("owner", "neutral"))
		var col: Color = BtnKit.COL_BLUE.lightened(0.25) if owner == "blue" else (BtnKit.COL_RED.lightened(0.25) if owner == "red" else BtnKit.COL_DIM)
		var txt := "据点 %s · %s — %s" % [str(f.get("id", "?")), str(f.get("label", "")), ("英军" if owner == "blue" else ("德军" if owner == "red" else "中立"))]
		if bool(f.get("contested", false)):
			txt += "（争夺中）"
		_info_box.add_child(BtnKit.make_label(txt, 16, col, 500))
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0.0, 8.0)
	_info_box.add_child(sp)
	_info_box.add_child(BtnKit.make_label("小提示", 17, BtnKit.COL_ACCENT, 600))
	var tips := [
		"· 抢占据点 A–E，旗多的一方会持续消耗对方兵力票。",
		"· 突击兵 RPG-7 可炸穿墙体与摧毁坦克；坦克硬吃火箭很疼。",
		"· 医疗兵 / 支援兵按“装备”键(3)可治疗 / 补给附近队友。",
		"· 阵亡界面可重新选择重生点、兵种与主武器。",
		"· 所有按键与触屏布局均可在“设置”中自定义。",
	]
	for t in tips:
		var l := BtnKit.make_label(t, 14, BtnKit.COL_DIM, 400)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(340.0, 20.0)
		_info_box.add_child(l)


func _layout() -> void:
	if _title == null or _deploy_btn == null:
		return
	var w := size.x
	var h := size.y
	var cx := w * 0.5
	_title.position = Vector2(48.0, 26.0)
	_title.size = Vector2(600.0, 52.0)
	_sub.position = Vector2(50.0, 82.0)
	_sub.size = Vector2(w - 100.0, 26.0)
	_team_lbl.position = Vector2(w * 0.5 - 80.0, 28.0)
	_status_lbl.position = Vector2(w * 0.5 - 320.0, 62.0)
	_status_lbl.size = Vector2(640.0, 24.0)
	var col_gap := 16.0
	var col_w_left := 300.0
	var col_w_mid := 500.0
	var col_w_right := 360.0
	var total := col_w_left + col_w_mid + col_w_right + col_gap * 2.0
	var x0 := (w - total) * 0.5
	var top := 118.0
	var bottom_zone := 118.0
	var avail_h := h - top - bottom_zone
	_spawn_panel.position = Vector2(x0, top)
	_spawn_panel.size = Vector2(col_w_left, avail_h)
	var mid_x := x0 + col_w_left + col_gap
	_class_panel.position = Vector2(mid_x, top)
	_class_panel.size = Vector2(col_w_mid, 258.0)
	_weapon_panel.position = Vector2(mid_x, top + 272.0)
	_weapon_panel.size = Vector2(col_w_mid, avail_h - 272.0)
	_info_panel.position = Vector2(mid_x + col_w_mid + col_gap, top)
	_info_panel.size = Vector2(col_w_right, avail_h)
	_deploy_btn.position = Vector2(cx - 190.0, h - 96.0)
	_deploy_btn.size = Vector2(380.0, 64.0)
	_back_btn.position = Vector2(30.0, h - 66.0)
	_back_btn.size = Vector2(190.0, 44.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and visible:
		_layout()