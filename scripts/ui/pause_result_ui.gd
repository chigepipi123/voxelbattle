class_name PauseResultUI
extends Control
## 暂停菜单 与 回合结算 共用面板（居中卡片 + 按钮列）。

signal resume_game
signal open_settings
signal restart_match
signal back_to_menu

var _panel: PanelContainer
var _vbox: VBoxContainer
var _mode := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var bg := ColorRect.new()
	bg.color = Color(0.012, 0.022, 0.032, 0.66)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_panel = BtnKit.make_panel(Color(0.035, 0.052, 0.07, 0.96), Color(0.45, 0.55, 0.65, 0.55), 16, 1)
	_panel.custom_minimum_size = Vector2(540.0, 0.0)
	center.add_child(_panel)
	_vbox = VBoxContainer.new()
	_vbox.add_theme_constant_override("separation", 12)
	_panel.add_child(_vbox)


func _clear() -> void:
	for c in _vbox.get_children():
		c.queue_free()


func _add_title(text: String, color: Color, size_px: int = 44) -> void:
	var l := BtnKit.make_label(text, size_px, color, 700)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vbox.add_child(l)


func _add_text(text: String, color: Color, size_px: int = 18) -> void:
	var l := BtnKit.make_label(text, size_px, color, 400)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_vbox.add_child(l)


func _add_btn(text: String, primary: bool, cb: Callable) -> void:
	var b := BtnKit.make_button(text, primary, 22)
	b.pressed.connect(func() -> void:
		Sfx.play("ui_click", 1.0, -6.0)
		cb.call())
	_vbox.add_child(b)


func _spacer(h: float = 6.0) -> void:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0.0, h)
	_vbox.add_child(c)


func show_pause() -> void:
	_mode = "pause"
	_clear()
	_add_title("暂停 PAUSED", BtnKit.COL_ACCENT)
	_add_text("战斗已暂停。按键与触屏布局可在设置中自定义。", BtnKit.COL_DIM, 16)
	_spacer(4.0)
	_add_btn("继续战斗", true, func() -> void: resume_game.emit())
	_add_btn("设置（按键 / 触控布局 / 画面音频）", false, func() -> void: open_settings.emit())
	_add_btn("重新开始本局", false, func() -> void: restart_match.emit())
	_add_btn("返回主菜单", false, func() -> void: back_to_menu.emit())
	visible = true


func show_result(winner: String, local_team: String, stats: Dictionary, tickets: Dictionary, duration: float, blue_flags: int, red_flags: int) -> void:
	_mode = "result"
	_clear()
	var win := winner == local_team
	_add_title("胜利 VICTORY" if win else "失败 DEFEAT", Color(1.0, 0.72, 0.32) if win else Color(0.95, 0.38, 0.32))
	var mins := int(duration) / 60
	var secs := int(duration) % 60
	_add_text("战斗用时 %02d:%02d" % [mins, secs], BtnKit.COL_DIM, 17)
	_add_text("英军 %d  ·  德军 %d" % [int(ceil(float(tickets.get("blue", 0.0)))), int(ceil(float(tickets.get("red", 0.0))))], BtnKit.COL_TEXT, 26)
	_add_text("据点控制  蓝 %d : %d 红" % [blue_flags, red_flags], BtnKit.COL_DIM, 16)
	_spacer(4.0)
	_add_text("你的战绩", BtnKit.COL_ACCENT, 20)
	_add_text("击杀 %d   死亡 %d   占点 %d" % [int(stats.get("kills", 0)), int(stats.get("deaths", 0)), int(stats.get("captures", 0))], BtnKit.COL_TEXT, 24)
	_spacer(6.0)
	_add_btn("再来一局", true, func() -> void: restart_match.emit())
	_add_btn("返回主菜单", false, func() -> void: back_to_menu.emit())
	_add_btn("设置", false, func() -> void: open_settings.emit())
	visible = true


func hide_panel() -> void:
	visible = false
	_mode = ""
