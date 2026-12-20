class_name BtnKit
extends RefCounted
## 菜单/部署 UI 通用样式与控件工厂（暗色面板 + 橙色高亮 + CJK 字体，触屏友好大按钮）。

const COL_PANEL := Color(0.030, 0.048, 0.064, 0.88)
const COL_CARD := Color(0.055, 0.080, 0.105, 0.88)
const COL_BORDER := Color(0.42, 0.52, 0.62, 0.42)
const COL_ACCENT := Color(1.0, 0.62, 0.28)
const COL_TEXT := Color(0.93, 0.96, 0.98)
const COL_DIM := Color(0.70, 0.79, 0.86)
const COL_BLUE := Color(0.26, 0.52, 0.95)
const COL_RED := Color(0.92, 0.34, 0.26)


static func style_box(bg: Color, border: Color = Color(0, 0, 0, 0), radius: int = 10, bw: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw if border.a > 0.0 else 0)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	return sb


static func make_button(text: String, primary: bool = false, font_size: int = 22) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0.0, 58.0 if primary else 50.0)
	b.add_theme_font_override("font", Fonts.cjk(600))
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", Color(1.0, 0.93, 0.84) if primary else COL_TEXT)
	b.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	b.add_theme_color_override("font_pressed_color", COL_ACCENT)
	b.add_theme_color_override("font_focus_color", COL_TEXT)
	var n_bg := Color(0.52, 0.27, 0.08, 0.92) if primary else Color(0.055, 0.08, 0.105, 0.86)
	var n_bd := COL_ACCENT if primary else COL_BORDER
	var n_bw := 2 if primary else 1
	b.add_theme_stylebox_override("normal", style_box(n_bg, n_bd, 10, n_bw))
	b.add_theme_stylebox_override("hover", style_box(n_bg.lightened(0.10), Color(1.0, 0.74, 0.42) if primary else Color(0.72, 0.82, 0.90, 0.75), 10, n_bw))
	b.add_theme_stylebox_override("pressed", style_box(Color(0.36, 0.18, 0.05, 0.95) if primary else Color(0.10, 0.14, 0.18, 0.95), COL_ACCENT, 10, 2))
	b.add_theme_stylebox_override("focus", style_box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 10, 0))
	b.add_theme_stylebox_override("disabled", style_box(Color(0.05, 0.06, 0.07, 0.6), Color(0.3, 0.35, 0.4, 0.3), 10, 1))
	return b


static func make_label(text: String, size_px: int = 18, color: Color = COL_TEXT, weight: int = 500, latin: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Fonts.latin("label", weight) if latin else Fonts.cjk(weight))
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	return l


static func make_panel(bg: Color = COL_PANEL, border: Color = COL_BORDER, radius: int = 14, bw: int = 1) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style_box(bg, border, radius, bw))
	return p


static func make_option_button(text: String, selected: bool = false, font_size: int = 20) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.toggle_mode = true
	b.button_pressed = selected
	b.custom_minimum_size = Vector2(0.0, 48.0)
	b.add_theme_font_override("font", Fonts.cjk(600))
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", COL_TEXT)
	b.add_theme_color_override("font_pressed_color", COL_ACCENT)
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	b.add_theme_stylebox_override("normal", style_box(Color(0.05, 0.075, 0.10, 0.82), COL_BORDER, 8, 1))
	b.add_theme_stylebox_override("hover", style_box(Color(0.09, 0.13, 0.17, 0.9), Color(0.72, 0.82, 0.90, 0.75), 8, 1))
	b.add_theme_stylebox_override("pressed", style_box(Color(0.36, 0.19, 0.07, 0.95), COL_ACCENT, 8, 2))
	b.add_theme_stylebox_override("focus", style_box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 8, 0))
	return b
