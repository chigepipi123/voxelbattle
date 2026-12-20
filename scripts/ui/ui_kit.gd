class_name UIKit
extends RefCounted
## 通用 UI 样式工厂：暗色半透明面板 (#0b1118 / #101923) + 边框 #2a3a4a + 橙色 #ffb066 高亮。
## 供设置界面及其子面板用代码构建触屏 / 鼠标友好的控件（按钮高度统一 ≥ 44px），风格与 PreviewUI / TouchUI 一致。

const COL_BG := Color("0b1118")        # 主背景
const COL_BG_DEEP := Color("070c12")   # 画布等更深的面
const COL_PANEL := Color("101923")     # 卡片 / 内容面板
const COL_PANEL_HI := Color("17232f")  # 悬停 / 次级面板
const COL_BORDER := Color("2a3a4a")    # 主边框
const COL_BORDER_SOFT := Color("1f2d3a")
const COL_ORANGE := Color("ffb066")    # 高亮橙
const COL_ORANGE_HOT := Color("ff8f3a")
const COL_TEXT := Color("e9eff4")
const COL_TEXT_DIM := Color("a3b4c2")
const COL_TEXT_FAINT := Color("718696")
const COL_GREEN := Color("8fe3a4")
const COL_RED := Color("ef7064")

const MIN_BTN_H := 44.0

static var _tex_cache: Dictionary = {}


# ------------------------------------------------------------------ 颜色 / 样式盒
static func rgba(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, a)


static func flat(bg: Color, border: Color = COL_BORDER, radius: int = 10, border_width: int = 1, pad_x: float = 14.0, pad_y: float = 8.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	sb.anti_aliasing = true
	return sb


static func style_page() -> StyleBoxFlat:
	return flat(rgba(COL_BG, 0.94), COL_BORDER, 14, 1, 12.0, 12.0)


static func style_bar() -> StyleBoxFlat:
	return flat(rgba(COL_BG, 0.97), COL_BORDER, 12, 1, 18.0, 6.0)


static func style_card() -> StyleBoxFlat:
	return flat(rgba(COL_PANEL, 0.95), COL_BORDER, 12, 1, 20.0, 16.0)


static func style_inset(pad_x: float = 16.0, pad_y: float = 12.0) -> StyleBoxFlat:
	return flat(Color(0.043, 0.070, 0.097, 0.94), COL_BORDER_SOFT, 10, 1, pad_x, pad_y)


static func style_row() -> StyleBoxFlat:
	return flat(Color(0.055, 0.090, 0.125, 0.88), COL_BORDER_SOFT, 8, 1, 12.0, 2.0)


# ------------------------------------------------------------------ 基础控件工厂
static func make_label(text: String, size_px: int = 20, color: Color = COL_TEXT, weight: int = 600, latin_kind: String = "") -> Label:
	## latin_kind 为空用中文字体 Fonts.cjk(weight)；"label" / "num" 用 Fonts.latin(kind, weight)。
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Fonts.cjk(weight) if latin_kind == "" else Fonts.latin(latin_kind, weight))
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func make_panel(node_name: String, style: StyleBoxFlat) -> PanelContainer:
	var p := PanelContainer.new()
	p.name = node_name
	p.add_theme_stylebox_override("panel", style)
	return p


static func expand_spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func expand_spacer_v() -> Control:
	var c := Control.new()
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func gap(w: float = 0.0, h: float = 0.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func hline(color: Color = COL_BORDER_SOFT, thickness: float = 1.0) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.custom_minimum_size = Vector2(0.0, thickness)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


# ------------------------------------------------------------------ 按钮
static func style_button(btn: Button, kind: String = "normal", font_size: int = 20) -> void:
	## kind: "normal" 普通 / "primary" 橙色主按钮 / "tab" 页签 / "toggle" 开关 / "key" 键位按钮。
	## 开关、页签类按钮请自行设置 toggle_mode = true：开启时绘制 pressed 样式（橙色高亮）。
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if btn.custom_minimum_size.y < MIN_BTN_H:
		btn.custom_minimum_size.y = MIN_BTN_H
	btn.add_theme_font_override("font", Fonts.cjk(600))
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var sb_n: StyleBoxFlat
	var sb_h: StyleBoxFlat
	var sb_p: StyleBoxFlat
	var sb_hp: StyleBoxFlat
	var c_n: Color
	var c_h: Color
	var c_p: Color
	match kind:
		"primary":
			sb_n = flat(rgba(COL_ORANGE, 0.16), COL_ORANGE, 10, 1, 16.0, 8.0)
			sb_h = flat(rgba(COL_ORANGE, 0.26), COL_ORANGE, 10, 1, 16.0, 8.0)
			sb_p = flat(rgba(COL_ORANGE, 0.40), COL_ORANGE, 10, 2, 16.0, 8.0)
			sb_hp = flat(rgba(COL_ORANGE, 0.44), COL_ORANGE, 10, 2, 16.0, 8.0)
			c_n = COL_ORANGE
			c_h = Color("ffe0c2")
			c_p = Color("fff0e0")
		"tab", "toggle":
			sb_n = flat(Color(0.043, 0.070, 0.097, 0.95), COL_BORDER_SOFT, 10, 1, 14.0, 8.0)
			sb_h = flat(Color(0.090, 0.137, 0.184, 0.96), Color("3d5266"), 10, 1, 14.0, 8.0)
			sb_p = flat(rgba(COL_ORANGE, 0.20), COL_ORANGE, 10, 2, 14.0, 8.0)
			sb_hp = flat(rgba(COL_ORANGE, 0.26), COL_ORANGE, 10, 2, 14.0, 8.0)
			c_n = COL_TEXT_DIM
			c_h = COL_TEXT
			c_p = COL_ORANGE
		"key":
			sb_n = flat(Color(0.063, 0.102, 0.141, 0.96), COL_BORDER, 8, 1, 12.0, 6.0)
			sb_h = flat(Color(0.094, 0.145, 0.196, 0.98), rgba(COL_ORANGE, 0.65), 8, 1, 12.0, 6.0)
			sb_p = flat(rgba(COL_ORANGE, 0.24), COL_ORANGE, 8, 2, 12.0, 6.0)
			sb_hp = flat(rgba(COL_ORANGE, 0.30), COL_ORANGE, 8, 2, 12.0, 6.0)
			c_n = COL_TEXT
			c_h = Color.WHITE
			c_p = COL_ORANGE
		_:
			sb_n = flat(Color(0.055, 0.090, 0.125, 0.95), COL_BORDER, 10, 1, 14.0, 8.0)
			sb_h = flat(Color(0.094, 0.145, 0.196, 0.98), Color("40566b"), 10, 1, 14.0, 8.0)
			sb_p = flat(rgba(COL_ORANGE, 0.22), COL_ORANGE, 10, 2, 14.0, 8.0)
			sb_hp = flat(rgba(COL_ORANGE, 0.28), COL_ORANGE, 10, 2, 14.0, 8.0)
			c_n = COL_TEXT
			c_h = Color.WHITE
			c_p = COL_ORANGE
	btn.add_theme_stylebox_override("normal", sb_n)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_p)
	btn.add_theme_stylebox_override("hover_pressed", sb_hp)
	btn.add_theme_stylebox_override("disabled", flat(Color(0.05, 0.07, 0.09, 0.70), COL_BORDER_SOFT, 10, 1, 14.0, 8.0))
	btn.add_theme_color_override("font_color", c_n)
	btn.add_theme_color_override("font_hover_color", c_h)
	btn.add_theme_color_override("font_pressed_color", c_p)
	btn.add_theme_color_override("font_hover_pressed_color", c_p)
	btn.add_theme_color_override("font_focus_color", c_n)
	btn.add_theme_color_override("font_disabled_color", COL_TEXT_FAINT)


static func make_button(node_name: String, text: String, kind: String = "normal", font_size: int = 20, min_width: float = 0.0) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	if min_width > 0.0:
		b.custom_minimum_size.x = min_width
	style_button(b, kind, font_size)
	return b


static func make_toggle(node_name: String, font_size: int = 19, width: float = 88.0) -> Button:
	## 开关按钮：toggle_mode=true，开启时橙色高亮，文字在 refresh 里由 set_toggle 设为 开/关。
	var b := Button.new()
	b.name = node_name
	b.toggle_mode = true
	b.text = "关"
	b.custom_minimum_size = Vector2(width, MIN_BTN_H)
	style_button(b, "toggle", font_size)
	return b


static func set_toggle(btn: Button, on: bool) -> void:
	btn.set_pressed_no_signal(on)
	btn.text = "开" if on else "关"


# ------------------------------------------------------------------ 滑块 / 输入框 / 滚动条
static func grabber_tex(color: Color, radius: float = 12.0, size_px: int = 30) -> ImageTexture:
	## 程序化生成的圆形滑块手柄（抗锯齿 + 暗边 + 高光），缓存复用。
	var key := "%s:%.1f:%d" % [color.to_html(true), radius, size_px]
	if _tex_cache.has(key):
		return _tex_cache[key]
	var img := Image.create(size_px, size_px, false, Image.FORMAT_RGBA8)
	var c := Vector2(size_px * 0.5 - 0.5, size_px * 0.5 - 0.5)
	for y in size_px:
		for x in size_px:
			var d := Vector2(float(x), float(y)).distance_to(c)
			var a := clampf(radius - d + 0.5, 0.0, 1.0)
			var col := color
			if d > radius - 2.6:
				col = color.darkened(0.38)
			elif d < radius * 0.36:
				col = color.lightened(0.38)
			col.a = a
			img.set_pixel(x, y, col)
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[key] = tex
	return tex


static func style_slider(s: HSlider) -> void:
	s.focus_mode = Control.FOCUS_NONE
	s.scrollable = false
	if s.custom_minimum_size.y < MIN_BTN_H:
		s.custom_minimum_size.y = MIN_BTN_H
	var track := StyleBoxFlat.new()
	track.bg_color = Color("13202c")
	track.set_corner_radius_all(4)
	track.content_margin_top = 5.0
	track.content_margin_bottom = 5.0
	var fill := StyleBoxFlat.new()
	fill.bg_color = COL_ORANGE
	fill.set_corner_radius_all(4)
	fill.content_margin_top = 5.0
	fill.content_margin_bottom = 5.0
	var fill_hi := fill.duplicate() as StyleBoxFlat
	fill_hi.bg_color = Color("ffc990")
	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill_hi)
	s.add_theme_icon_override("grabber", grabber_tex(COL_ORANGE))
	s.add_theme_icon_override("grabber_highlight", grabber_tex(Color("ffd2a6")))
	s.add_theme_icon_override("grabber_disabled", grabber_tex(COL_TEXT_FAINT))
	s.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


static func make_slider(node_name: String, min_v: float, max_v: float, step_v: float, value: float = 0.0) -> HSlider:
	var s := HSlider.new()
	s.name = node_name
	s.min_value = min_v
	s.max_value = max_v
	s.step = step_v
	s.value = clampf(value, min_v, max_v)
	style_slider(s)
	return s


static func style_line_edit(le: LineEdit) -> void:
	le.focus_mode = Control.FOCUS_ALL
	if le.custom_minimum_size.y < 46.0:
		le.custom_minimum_size.y = 46.0
	le.add_theme_font_override("font", Fonts.cjk(600))
	le.add_theme_font_size_override("font_size", 21)
	le.add_theme_color_override("font_color", COL_TEXT)
	le.add_theme_color_override("font_placeholder_color", COL_TEXT_FAINT)
	le.add_theme_color_override("caret_color", COL_ORANGE)
	le.add_theme_color_override("selection_color", rgba(COL_ORANGE, 0.35))
	le.add_theme_color_override("font_selected_color", COL_TEXT)
	le.add_theme_stylebox_override("normal", flat(Color("0a121a"), COL_BORDER, 8, 1, 12.0, 8.0))
	le.add_theme_stylebox_override("focus", flat(Color("0c1620"), COL_ORANGE, 8, 2, 12.0, 8.0))
	le.add_theme_stylebox_override("read_only", flat(Color("0a1017"), COL_BORDER_SOFT, 8, 1, 12.0, 8.0))


static func bar_box(c: Color, pad: float = 3.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(4)
	sb.content_margin_left = pad
	sb.content_margin_right = pad
	sb.content_margin_top = pad
	sb.content_margin_bottom = pad
	return sb


static func style_scroll(sc: ScrollContainer) -> void:
	sc.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	var bar := sc.get_v_scroll_bar()
	if bar != null:
		bar.custom_minimum_size.x = 10.0
		bar.add_theme_stylebox_override("scroll", bar_box(Color(0.10, 0.16, 0.22, 0.30)))
		bar.add_theme_stylebox_override("grabber", bar_box(COL_BORDER))
		bar.add_theme_stylebox_override("grabber_highlight", bar_box(Color("3f556b")))
		bar.add_theme_stylebox_override("grabber_pressed", bar_box(COL_ORANGE))


# ------------------------------------------------------------------ 音效
static func click() -> void:
	## 轻量按钮点击音（若 Sfx 自动加载与 ui_click 音效存在则播放）。
	var loop := Engine.get_main_loop() as SceneTree
	if loop == null:
		return
	var sfx := loop.root.get_node_or_null("Sfx")
	if sfx != null and sfx.has_method("has") and sfx.has_method("play") and bool(sfx.call("has", "ui_click")):
		sfx.call("play", "ui_click", 1.0, -8.0)
