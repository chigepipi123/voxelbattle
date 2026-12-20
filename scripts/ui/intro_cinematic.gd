class_name IntroCinematic
extends Control
## 战地一风格入场动画覆盖层：黑场标题 → 飞越战场三段镜头字幕 → 切镜白闪 → 结束白闪。
## 相机运动与跳过逻辑由 GameMain 驱动；本类只负责电影黑边/字幕/闪白绘制。

const SEG_A_START := 1.25
const SEG_B := 3.55
const SEG_C := 5.65
const FADE_OUT := 7.55

var t := 0.0
var duration := 8.4
var _f_cjk: Font
var _f_cjk_light: Font
var _f_label: Font
var _f_brand: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_f_cjk = Fonts.cjk(700)
	_f_cjk_light = Fonts.cjk(400)
	_f_label = Fonts.latin("label", 700)
	_f_brand = Fonts.latin("label", 700)


func start() -> void:
	t = 0.0
	visible = true
	queue_redraw()


func stop() -> void:
	visible = false


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _fade_window(t0: float, t1: float, fin: float = 0.35, fout: float = 0.35) -> float:
	if t < t0 or t > t1:
		return 0.0
	var a := 1.0
	if t < t0 + fin:
		a = (t - t0) / maxf(fin, 0.001)
	if t > t1 - fout:
		a = minf(a, (t1 - t) / maxf(fout, 0.001))
	return clampf(a, 0.0, 1.0)


func _text_alpha(text: String, pos: Vector2, fsize: int, color: Color, f: Font, alpha: float, shadow: bool = true) -> void:
	if alpha <= 0.01:
		return
	if shadow:
		draw_string(f, pos + Vector2(0.0, 3.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.0, 0.0, 0.0, 0.55 * alpha))
	draw_string(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(color.r, color.g, color.b, color.a * alpha))


func _draw() -> void:
	var w := size.x
	var h := size.y
	var bar := h * 0.105
	# 电影黑边
	draw_rect(Rect2(0.0, 0.0, w, bar), Color(0.0, 0.0, 0.0, 1.0))
	draw_rect(Rect2(0.0, h - bar, w, bar), Color(0.0, 0.0, 0.0, 1.0))
	# 切镜闪白
	for cut_t in [SEG_B, SEG_C]:
		var dt: float = absf(t - cut_t)
		if dt < 0.16:
			var fa: float = 1.0 - dt / 0.16
			draw_rect(Rect2(0.0, 0.0, w, h), Color(0.96, 0.95, 0.90, fa * 0.55))
	# 开场：黑场淡入 + 标题
	if t < SEG_A_START:
		var black_a := clampf(1.0 - t / 0.85, 0.0, 1.0)
		if black_a > 0.0:
			draw_rect(Rect2(0.0, 0.0, w, h), Color(0.0, 0.0, 0.0, black_a))
		var title_a := _fade_window(0.35, SEG_A_START, 0.35, 0.2)
		var tw := _f_brand.get_string_size("VOXEL BATTLEFIELD", HORIZONTAL_ALIGNMENT_LEFT, -1, 74).x
		_text_alpha("VOXEL BATTLEFIELD", Vector2((w - tw) * 0.5, h * 0.44), 74, Color(1.0, 0.64, 0.30), _f_brand, title_a)
		var sub := "体 素 战 场"
		var sw := _f_cjk.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
		_text_alpha(sub, Vector2((w - sw) * 0.5, h * 0.44 + 62.0), 40, Color(0.95, 0.97, 0.98), _f_cjk, title_a)
		var tag := "第一次世界大战 · 西线 · 1918"
		var gw := _f_cjk_light.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		_text_alpha(tag, Vector2((w - gw) * 0.5, h * 0.44 + 112.0), 22, Color(0.80, 0.86, 0.90), _f_cjk_light, title_a)
	# 三段镜头字幕（左下角，避开黑边）
	var x0 := 64.0
	var base_y := h - bar - 122.0
	if t >= SEG_A_START and t < SEG_B:
		var a1 := _fade_window(SEG_A_START + 0.1, SEG_B - 0.05, 0.4, 0.3)
		_text_alpha("圣 康 坦 的 伤 痕", Vector2(x0, base_y), 62, Color(1.0, 0.95, 0.88), _f_cjk, a1)
		draw_rect(Rect2(x0 + 2.0, base_y + 14.0, 96.0 * a1, 4.0), Color(1.0, 0.62, 0.28, a1))
		_text_alpha("法国皮卡第 · 特拉克西村 · 1918 年春", Vector2(x0 + 2.0, base_y + 52.0), 25, Color(0.95, 0.97, 0.98), _f_cjk_light, a1)
		_text_alpha("村庄 · 修道院 · 风车农场 · 战壕 · 无人区", Vector2(x0 + 2.0, base_y + 86.0), 19, Color(0.80, 0.87, 0.92), _f_cjk_light, a1 * 0.9)
	elif t >= SEG_B and t < SEG_C:
		var a2 := _fade_window(SEG_B + 0.08, SEG_C - 0.05, 0.35, 0.3)
		_text_alpha("征 服 模 式", Vector2(x0, base_y), 62, Color(1.0, 0.95, 0.88), _f_cjk, a2)
		draw_rect(Rect2(x0 + 2.0, base_y + 14.0, 74.0 * a2, 4.0), Color(1.0, 0.62, 0.28, a2))
		_text_alpha("CONQUEST · 五个据点 A–E", Vector2(x0 + 2.0, base_y + 52.0), 25, Color(0.95, 0.97, 0.98), _f_cjk_light, a2)
		_text_alpha("抢占据点、消耗敌军兵力票，赢得这场战役", Vector2(x0 + 2.0, base_y + 86.0), 19, Color(0.80, 0.87, 0.92), _f_cjk_light, a2 * 0.9)
	elif t >= SEG_C and t < FADE_OUT + 0.35:
		var a3 := _fade_window(SEG_C + 0.08, FADE_OUT + 0.3, 0.35, 0.25)
		_text_alpha("英 军  对  德 军", Vector2(x0, base_y), 62, Color(1.0, 0.95, 0.88), _f_cjk, a3)
		draw_rect(Rect2(x0 + 2.0, base_y + 14.0, 74.0 * a3, 4.0), Color(1.0, 0.62, 0.28, a3))
		_text_alpha("11 把体素像素武器 · 4 兵种 · 坦克 · 可破坏工事", Vector2(x0 + 2.0, base_y + 52.0), 25, Color(0.95, 0.97, 0.98), _f_cjk_light, a3)
		_text_alpha("选好兵种与重生点，投入战斗！", Vector2(x0 + 2.0, base_y + 86.0), 19, Color(0.80, 0.87, 0.92), _f_cjk_light, a3 * 0.9)
	# 品牌角标
	_text_alpha("VOXEL BATTLEFIELD", Vector2(30.0, bar + 32.0), 18, Color(1.0, 0.64, 0.30), _f_brand, 0.85 * clampf(t / 0.8, 0.0, 1.0) * clampf((duration - t) / 0.3, 0.0, 1.0))
	# 跳过提示
	if t > 0.7 and t < FADE_OUT:
		var hint := "点击屏幕 / 按任意键跳过 ›"
		var hw := _f_cjk_light.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		_text_alpha(hint, Vector2(w - 34.0 - hw, h - bar - 22.0), 17, Color(0.85, 0.9, 0.93, 0.75), _f_cjk_light, 0.8)
	# 结尾白闪
	if t >= FADE_OUT:
		var wa := clampf((t - FADE_OUT) / (duration - FADE_OUT), 0.0, 1.0)
		wa = wa * wa * (3.0 - 2.0 * wa)
		draw_rect(Rect2(0.0, 0.0, w, h), Color(0.97, 0.96, 0.92, wa))