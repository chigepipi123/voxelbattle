class_name SettingsScreenPage
extends PanelContainer
## 设置 → 画面与音频 页：画质档位（high/medium/low/fast）、显示 FPS、玩家名、主音量、音效音量。
## 所有修改立即写 Settings；离散操作 emit dirty(true)，滑块 / 输入过程 emit dirty(false)（由 SettingsUI 节流落盘）。

signal dirty(immediate: bool)

const Kit := preload("res://scripts/ui/ui_kit.gd")

const QUALITIES := [
	{"id": "high", "label": "高", "en": "HIGH", "desc": "完整阴影/写实云/泛光（电脑推荐；手机可能掉帧）"},
	{"id": "medium", "label": "中", "en": "MEDIUM", "desc": "手机推荐：轻量云、柔和阴影、0.74 渲染比例"},
	{"id": "low", "label": "低", "en": "LOW", "desc": "流畅优先：更小阴影、少雨少火光、0.62 渲染比例"},
	{"id": "fast", "label": "极速", "en": "FAST", "desc": "最流畅：关闭阴影、雾、泛光与雨丝"},
]

var _built := false
var _quality_btns: Dictionary = {}       # quality id -> Button
var _quality_desc: Label
var _show_fps_toggle: Button
var _name_edit: LineEdit
var _sliders: Dictionary = {}            # key -> {"slider": HSlider, "value": Label}


func _ready() -> void:
	build()


func build() -> void:
	## 构建一次（幂等）。
	if _built:
		return
	_built = true
	add_theme_stylebox_override("panel", Kit.style_page())
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	add_child(margin)
	var outer := VBoxContainer.new()
	outer.name = "ScreenOuter"
	margin.add_child(outer)
	outer.add_child(Kit.expand_spacer_v())
	var cols := HBoxContainer.new()
	cols.name = "ScreenColumns"
	cols.add_theme_constant_override("separation", 20)
	outer.add_child(cols)
	cols.add_child(_build_display_card())
	cols.add_child(_build_audio_card())
	outer.add_child(Kit.expand_spacer_v())
	refresh()


func _build_card_head(title_cn: String, title_en: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	v.add_child(head)
	head.add_child(Kit.make_label(title_cn, 24, Kit.COL_ORANGE, 600))
	var en := Kit.make_label(title_en, 17, Kit.COL_TEXT_FAINT, 600, "label")
	en.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(en)
	v.add_child(Kit.hline(Kit.COL_BORDER_SOFT, 1.0))
	return v


func _build_display_card() -> PanelContainer:
	var card := Kit.make_panel("DisplayCard", Kit.style_card())
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var v := _build_card_head("画面显示", "DISPLAY")
	card.add_child(v)
	# ---- 画质档位：4 档互斥按钮 ----
	v.add_child(Kit.make_label("画质档位", 20, Kit.COL_TEXT_DIM, 400))
	var qrow := HBoxContainer.new()
	qrow.name = "QualityRow"
	qrow.add_theme_constant_override("separation", 8)
	v.add_child(qrow)
	for q in QUALITIES:
		var qid := str(q["id"])
		var b := Button.new()
		b.name = "Quality" + qid.capitalize()
		b.text = str(q["label"])
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0.0, 50.0)
		Kit.style_button(b, "tab", 21)
		b.pressed.connect(_on_quality_pressed.bind(qid))
		qrow.add_child(b)
		_quality_btns[qid] = b
	_quality_desc = Kit.make_label("", 17, Kit.COL_TEXT_DIM, 400)
	_quality_desc.name = "QualityDesc"
	_quality_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_quality_desc)
	v.add_child(Kit.hline(Kit.COL_BORDER_SOFT, 1.0))
	# ---- 显示 FPS ----
	_show_fps_toggle = Kit.make_toggle("ShowFpsToggle")
	_show_fps_toggle.pressed.connect(_on_show_fps_pressed)
	v.add_child(_make_toggle_row("显示 FPS", "左上角实时帧率", _show_fps_toggle))
	v.add_child(Kit.hline(Kit.COL_BORDER_SOFT, 1.0))
	# ---- 玩家名 ----
	var nrow := HBoxContainer.new()
	nrow.name = "NameRow"
	nrow.add_theme_constant_override("separation", 12)
	var nlb := Kit.make_label("玩家名称", 20, Kit.COL_TEXT, 400)
	nlb.custom_minimum_size.x = 110.0
	nrow.add_child(nlb)
	_name_edit = LineEdit.new()
	_name_edit.name = "NameEdit"
	_name_edit.placeholder_text = "士兵"
	_name_edit.max_length = 16
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	Kit.style_line_edit(_name_edit)
	_name_edit.text_changed.connect(_on_name_changed)
	_name_edit.text_submitted.connect(_on_name_submitted)
	_name_edit.focus_exited.connect(_on_name_focus_exited)
	nrow.add_child(_name_edit)
	v.add_child(nrow)
	v.add_child(Kit.make_label("留空时自动使用默认名「士兵」", 15, Kit.COL_TEXT_FAINT, 400))
	return card


func _build_audio_card() -> PanelContainer:
	var card := Kit.make_panel("AudioCard", Kit.style_card())
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var v := _build_card_head("音频", "AUDIO")
	card.add_child(v)
	v.add_child(_build_slider("主音量", "MasterVolSlider", "MasterVolValue", 0.0, 1.0, 0.01, "master_vol"))
	v.add_child(_build_slider("音效音量", "SfxVolSlider", "SfxVolValue", 0.0, 1.0, 0.01, "sfx_vol"))
	v.add_child(Kit.hline(Kit.COL_BORDER_SOFT, 1.0))
	var note := Kit.make_label("拖动滑块后音量立即生效并自动保存。", 16, Kit.COL_TEXT_FAINT, 400)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(note)
	return card


func _make_toggle_row(label_text: String, hint_text: String, toggle: Button) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.add_child(Kit.make_label(label_text, 20, Kit.COL_TEXT, 400))
	row.add_child(Kit.gap(4.0, 0.0))
	var hint := Kit.make_label(hint_text, 15, Kit.COL_TEXT_FAINT, 400)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.clip_text = true
	row.add_child(hint)
	row.add_child(toggle)
	return row


func _build_slider(label: String, node_name: String, value_name: String, min_v: float, max_v: float, step_v: float, key: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var lb := Kit.make_label(label, 20, Kit.COL_TEXT, 400)
	lb.custom_minimum_size.x = 110.0
	row.add_child(lb)
	var init_v := clampf(float(Settings.get(key)), min_v, max_v)
	var sl := Kit.make_slider(node_name, min_v, max_v, step_v, init_v)
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sl.value_changed.connect(_on_volume_changed.bind(key))
	sl.drag_ended.connect(func(_changed: bool) -> void: dirty.emit(true))
	row.add_child(sl)
	var val := Kit.make_label("%d%%" % int(round(init_v * 100.0)), 20, Kit.COL_TEXT, 600, "num")
	val.name = value_name
	val.custom_minimum_size.x = 70.0
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(val)
	_sliders[key] = {"slider": sl, "value": val}
	return row


# ------------------------------------------------------------------ 刷新
func refresh() -> void:
	## 基于 Settings 最新值刷新全部控件显示。
	if not _built:
		return
	_refresh_quality()
	Kit.set_toggle(_show_fps_toggle, Settings.show_fps)
	if _name_edit != null and not _name_edit.has_focus():
		_name_edit.text = Settings.player_name
	for key in ["master_vol", "sfx_vol"]:
		var entry: Dictionary = _sliders[key]
		var v := clampf(float(Settings.get(key)), 0.0, 1.0)
		(entry["slider"] as HSlider).set_value_no_signal(v)
		(entry["value"] as Label).text = "%d%%" % int(round(v * 100.0))


func _refresh_quality() -> void:
	var found: Dictionary = {}
	for q in QUALITIES:
		var qid := str(q["id"])
		var b: Button = _quality_btns[qid]
		b.set_pressed_no_signal(qid == Settings.quality)
		if qid == Settings.quality:
			found = q
	if found.is_empty():
		_quality_desc.text = "当前画质：%s" % Settings.quality
	else:
		_quality_desc.text = "%s · %s" % [str(found["en"]), str(found["desc"])]


func release_edit_focus() -> void:
	## 由父面板在开始重绑按键 / 切换页签 / 关闭前调用，避免输入框继续吃键。
	if _name_edit != null and _name_edit.has_focus():
		_name_edit.release_focus()


# ------------------------------------------------------------------ 事件回调
func _on_quality_pressed(qid: String) -> void:
	Settings.set_quality(qid)
	Kit.click()
	_refresh_quality()
	dirty.emit(true)


func _on_show_fps_pressed() -> void:
	Settings.show_fps = not Settings.show_fps
	Kit.click()
	Kit.set_toggle(_show_fps_toggle, Settings.show_fps)
	dirty.emit(true)


func _on_volume_changed(value: float, key: String) -> void:
	if key == "master_vol":
		Settings.master_vol = clampf(value, 0.0, 1.0)
	elif key == "sfx_vol":
		Settings.sfx_vol = clampf(value, 0.0, 1.0)
	Settings.apply_audio()
	var entry: Dictionary = _sliders[key]
	(entry["value"] as Label).text = "%d%%" % int(round(value * 100.0))
	dirty.emit(false)


func _on_name_changed(new_text: String) -> void:
	## 输入时实时写 Settings.player_name；留空则回落默认名「士兵」。
	var nm := new_text.strip_edges()
	if nm == "":
		nm = "士兵"
	elif nm.length() > 16:
		nm = nm.substr(0, 16)
	Settings.player_name = nm
	dirty.emit(false)


func _on_name_submitted(_text: String) -> void:
	if _name_edit != null:
		_name_edit.release_focus()
	_normalize_name_field()
	dirty.emit(true)


func _on_name_focus_exited() -> void:
	_normalize_name_field()
	dirty.emit(true)


func _normalize_name_field() -> void:
	if _name_edit == null:
		return
	var nm := _name_edit.text.strip_edges()
	if nm == "":
		nm = "士兵"
	elif nm.length() > 16:
		nm = nm.substr(0, 16)
	Settings.player_name = nm
	if _name_edit.text != nm:
		_name_edit.text = nm