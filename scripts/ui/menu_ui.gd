class_name MainMenuUI
extends Control
## 主菜单：标题、地图信息、开始战斗(单人 Bot)/创建房间/加入房间(IP)/设置/退出 + 操作说明。
## 背景是游戏内的战场实时镜头（由 GameMain 的 fly_cam 提供）。

signal start_single
signal host_game
signal join_game(ip: String, port: int)
signal open_settings
signal quit_game

var _root: Control
var _join_panel: VBoxContainer
var _ip_edit: LineEdit
var _port_edit: LineEdit
var _msg: Label
var _is_open := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	visible = false


func _build() -> void:
	# 左侧竖条暗色面板
	var left := ColorRect.new()
	left.color = Color(0.02, 0.032, 0.045, 0.84)
	left.anchor_left = 0.0
	left.anchor_top = 0.0
	left.anchor_bottom = 1.0
	left.anchor_right = 0.0
	left.offset_left = 0.0
	left.offset_right = 700.0
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(left)
	var strip := ColorRect.new()
	strip.color = BtnKit.COL_ACCENT
	strip.anchor_top = 0.0
	strip.anchor_bottom = 1.0
	strip.offset_left = 700.0
	strip.offset_right = 704.0
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(strip)

	var pad := VBoxContainer.new()
	pad.position = Vector2(52.0, 54.0)
	pad.size = Vector2(600.0, 760.0)
	pad.add_theme_constant_override("separation", 8)
	add_child(pad)
	pad.add_child(BtnKit.make_label("VOXEL BATTLEFIELD", 46, BtnKit.COL_ACCENT, 700, true))
	pad.add_child(BtnKit.make_label("体素战场", 34, BtnKit.COL_TEXT, 600))
	var sub := BtnKit.make_label("MC 风格大战场 FPS · 征服模式 · 单机 Bot / 联机对战", 17, BtnKit.COL_DIM, 400)
	pad.add_child(sub)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0.0, 12.0)
	pad.add_child(sp)

	# 地图信息卡
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", BtnKit.style_box(Color(0.055, 0.08, 0.105, 0.86), BtnKit.COL_BORDER, 12, 1))
	pad.add_child(card)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 4)
	card.add_child(cv)
	cv.add_child(BtnKit.make_label("当前战场 · 圣康坦的伤痕 ST. QUENTIN SCAR（1918 法国皮卡第）", 18, BtnKit.COL_ACCENT, 600))
	cv.add_child(BtnKit.make_label("192×192×48 体素 · 6 据点 A–F · 村庄/修道院/风车农场/战壕/无人区", 15, BtnKit.COL_DIM, 400))
	cv.add_child(BtnKit.make_label("4 兵种 · 11 把体素像素枪 · 手雷/RPG · 坦克 · 可破坏工事", 15, BtnKit.COL_DIM, 400))
	cv.add_child(BtnKit.make_label("全程序化像素贴图与音效 · 触控/键鼠全自定义", 15, BtnKit.COL_DIM, 400))
	var sp2 := Control.new()
	sp2.custom_minimum_size = Vector2(0.0, 10.0)
	pad.add_child(sp2)

	# 按钮列
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	pad.add_child(vb)
	var b_start := BtnKit.make_button("开始战斗（单人 Bot）", true, 24)
	b_start.pressed.connect(func() -> void: start_single.emit())
	vb.add_child(b_start)
	var b_host := BtnKit.make_button("创建联机房间（主机）", false, 21)
	b_host.pressed.connect(func() -> void:
		Sfx.play("ui_click", 1.0, -6.0)
		host_game.emit())
	vb.add_child(b_host)
	var b_join := BtnKit.make_button("加入联机房间（输入 IP）", false, 21)
	b_join.pressed.connect(func() -> void:
		Sfx.play("ui_click", 1.0, -6.0)
		_join_panel.visible = not _join_panel.visible)
	vb.add_child(b_join)
	var b_set := BtnKit.make_button("设置（按键 / 触控布局 / 画面音频）", false, 21)
	b_set.pressed.connect(func() -> void:
		Sfx.play("ui_click", 1.0, -6.0)
		open_settings.emit())
	vb.add_child(b_set)
	var b_quit := BtnKit.make_button("退出游戏", false, 21)
	b_quit.pressed.connect(func() -> void: quit_game.emit())
	vb.add_child(b_quit)

	# 加入房间面板
	_join_panel = VBoxContainer.new()
	_join_panel.add_theme_constant_override("separation", 6)
	_join_panel.visible = false
	pad.add_child(_join_panel)
	var jrow := HBoxContainer.new()
	jrow.add_theme_constant_override("separation", 8)
	_join_panel.add_child(jrow)
	_ip_edit = LineEdit.new()
	_ip_edit.text = "127.0.0.1"
	_ip_edit.placeholder_text = "主机 IP"
	_ip_edit.custom_minimum_size = Vector2(300.0, 46.0)
	_ip_edit.add_theme_font_override("font", Fonts.latin("label", 500))
	_ip_edit.add_theme_font_size_override("font_size", 18)
	jrow.add_child(_ip_edit)
	_port_edit = LineEdit.new()
	_port_edit.text = "27015"
	_port_edit.custom_minimum_size = Vector2(110.0, 46.0)
	_port_edit.add_theme_font_override("font", Fonts.latin("label", 500))
	_port_edit.add_theme_font_size_override("font_size", 18)
	jrow.add_child(_port_edit)
	var b_conn := BtnKit.make_button("连接", true, 19)
	b_conn.pressed.connect(func() -> void:
		var ip := _ip_edit.text.strip_edges()
		var port := int(_port_edit.text)
		if ip == "" or port <= 0:
			_msg.text = "请输入有效的 IP 与端口"
			return
		join_game.emit(ip, port))
	_join_panel.add_child(b_conn)
	_msg = BtnKit.make_label("", 15, BtnKit.COL_ACCENT, 500)
	pad.add_child(_msg)

	# 右侧操作说明
	var help := PanelContainer.new()
	help.add_theme_stylebox_override("panel", BtnKit.style_box(Color(0.03, 0.045, 0.06, 0.78), BtnKit.COL_BORDER, 12, 1))
	help.anchor_left = 1.0
	help.anchor_right = 1.0
	help.anchor_top = 1.0
	help.anchor_bottom = 1.0
	help.offset_left = -470.0
	help.offset_right = -32.0
	help.offset_top = -260.0
	help.offset_bottom = -32.0
	add_child(help)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 4)
	help.add_child(hv)
	hv.add_child(BtnKit.make_label("操作说明（可在设置中自定义）", 17, BtnKit.COL_ACCENT, 600))
	hv.add_child(BtnKit.make_label("桌面：WASD 移动 · 鼠标视角 · 左键开火 · 右键瞄准 · R 换弹", 14, BtnKit.COL_DIM, 400))
	hv.add_child(BtnKit.make_label("Space 跳 · Shift 冲刺 · C 蹲 · E 上下车/补给 · 1/2/3 切枪", 14, BtnKit.COL_DIM, 400))
	hv.add_child(BtnKit.make_label("G 手雷 · I 检视 · V 近战 · Q 标记 · Tab 记分板 · Esc 暂停", 14, BtnKit.COL_DIM, 400))
	hv.add_child(BtnKit.make_label("触屏：左半屏摇杆移动 · 右半屏拖动视角 · 右侧按钮操作", 14, BtnKit.COL_DIM, 400))
	hv.add_child(BtnKit.make_label("设置 → 触屏布局：拖动按钮改位置/大小/显示/左右手", 14, BtnKit.COL_DIM, 400))
	var sp3 := Control.new()
	sp3.custom_minimum_size = Vector2(0.0, 4.0)
	hv.add_child(sp3)
	hv.add_child(BtnKit.make_label("原创体素致敬作品 · Godot 4.8 · v1.0", 13, Color(0.55, 0.64, 0.72), 400))
	hv.add_child(BtnKit.make_label("音效素材：CC0 / CC-BY 3.0（Vincent Sevedge、Nayckron 等，详见 docs/CREDITS_AUDIO.md）", 11, Color(0.50, 0.58, 0.66), 400))


func open() -> void:
	visible = true
	_is_open = true
	_join_panel.visible = false
	_msg.text = ""


func close() -> void:
	visible = false
	_is_open = false


func set_msg(text: String) -> void:
	_msg.text = text