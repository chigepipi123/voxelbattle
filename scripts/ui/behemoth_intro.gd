class_name BehemothIntro
extends Control
## 战争巨兽出场动画覆盖层（纯绘制，类似 IntroCinematic）：电影黑边 + 开幕黑场 + 战术警报标签 + 巨型标题
## 「战争巨兽抵达」+ 队色副标「齐柏林飞艇 L30 · 英军/德军」+ 橙/队色展开分割线 + 两侧动态箭头 + 跳过提示。
## 相机跟拍与时间推进由 GameMain 驱动；本类只负责画面与动画节奏。

const SEG_OPEN := 0.55          # 黑场淡出
const SEG_TITLE := 0.45         # 标题开始入场
const SEG_OUT := 0.45           # 结尾淡出
const TEAM_COLORS := {"blue": Color(0.34, 0.60, 1.0), "red": Color(1.0, 0.36, 0.28)}
const TEAM_NAMES := {"blue": "英军", "red": "德军"}
const ORANGE := Color(1.0, 0.64, 0.30)

var t := 0.0
var duration := 5.2
var team := "blue"
var behemoth_name := "齐柏林飞艇 L30"
var is_own := true

var _f_cjk: Font
var _f_cjk_light: Font
var _f_cjk_bold: Font
var _f_label: Font
var _f_label_bold: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	_f_cjk = Fonts.cjk(600)
	_f_cjk_light = Fonts.cjk(400)
	_f_cjk_bold = Fonts.cjk(800)
	_f_label = Fonts.latin("label", 600)
	_f_label_bold = Fonts.latin("label", 800)


func start(p_team: String, p_name: String = "齐柏林飞艇 L30", p_own: bool = true) -> void:
	team = p_team
	behemoth_name = p_name
	is_own = p_own
	t = 0.0
	visible = true
	queue_redraw()


func stop() -> void:
	visible = false


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _team_col() -> Color:
	return TEAM_COLORS.get(team, ORANGE)


func _ease_out(x: float) -> float:
	var a := clampf(x, 0.0, 1.0)
	return 1.0 - (1.0 - a) * (1.0 - a) * (1.0 - a)


func _fade_window(t0: float, t1: float, fin: float = 0.3, fout: float = 0.25) -> float:
	if t < t0 or t > t1:
		return 0.0
	var a := 1.0
	if t < t0 + fin:
		a = (t - t0) / maxf(fin, 0.001)
	if t > t1 - fout:
		a = minf(a, (t1 - t) / maxf(fout, 0.001))
	return clampf(a, 0.0, 1.0)


func _text(text: String, pos: Vector2, fsize: int, color: Color, f: Font, alpha: float, shadow: bool = true) -> void:
	if alpha <= 0.01:
		return
	if shadow:
		draw_string(f, pos + Vector2(0.0, 3.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.0, 0.0, 0.0, 0.6 * alpha))
	draw_string(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(color.r, color.g, color.b, color.a * alpha))


func _text_c(text: String, cy: float, fsize: int, color: Color, f: Font, alpha: float, w: float) -> void:
	var tw := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
	_text(text, Vector2((w - tw) * 0.5, cy), fsize, color, f, alpha)


func _chevron(center: Vector2, s: float, dir: float, col: Color, alpha: float) -> void:
	if alpha <= 0.01:
		return
	var pts := PackedVector2Array([center + Vector2(-s * dir, -s * 0.8), center + Vector2(s * 0.45 * dir, 0.0), center + Vector2(-s * dir, s * 0.8)])
	draw_polyline(pts, Color(col.r, col.g, col.b, alpha), 4.0, true)


func _draw() -> void:
	var w := size.x
	var h := size.y
	var tc := _team_col()
	var bar_h := h * 0.105
	var bar_k := _ease_out(t / 0.4)
	var fade_out := clampf((duration - t) / SEG_OUT, 0.0, 1.0)
	# ---- 暗角压暗（突出中心标题，保留两侧可见的飞艇） ----
	var vig := 0.34 * _ease_out(t / 0.6) * fade_out
	for i in 6:
		var k := float(i) / 6.0
		draw_rect(Rect2(0.0, h * k * 0.28, w, h * 0.05), Color(0.0, 0.0, 0.0, vig * (1.0 - k) * 0.55))
		draw_rect(Rect2(0.0, h - h * (k + 1.0) * 0.28 + h * 0.05, w, h * 0.05), Color(0.0, 0.0, 0.0, vig * (1.0 - k) * 0.55))
	# ---- 顶部/底部斜纹警示条（队色细线，随时间流动） ----
	var stripe_a := clampf((t - 0.25) / 0.4, 0.0, 1.0) * fade_out
	if stripe_a > 0.01:
		var strip_y := bar_h + 12.0
		for i in 28:
			var x := fmod(float(i) * 58.0 + t * 60.0, w + 60.0) - 30.0
			var hh := 4.0 + 5.0 * float(i % 3)
			var col_s := ORANGE if i % 4 == 0 else tc
			draw_rect(Rect2(x, strip_y, 26.0, hh * 0.45), Color(col_s.r, col_s.g, col_s.b, 0.55 * stripe_a))
	# ---- 电影黑边 ----
	var bh := bar_h * bar_k
	draw_rect(Rect2(0.0, 0.0, w, bh), Color(0.0, 0.0, 0.0, 1.0))
	draw_rect(Rect2(0.0, h - bh, w, bh), Color(0.0, 0.0, 0.0, 1.0))
	# ---- 四角取景框标记 ----
	var br_a := clampf((t - 0.3) / 0.4, 0.0, 1.0) * fade_out
	if br_a > 0.01:
		var m := 26.0
		var l := 26.0
		var c1 := Color(tc.r, tc.g, tc.b, 0.85 * br_a)
		var y0 := bar_h + 18.0
		var y1 := h - bar_h - 18.0
		draw_line(Vector2(m, y0), Vector2(m + l, y0), c1, 2.5)
		draw_line(Vector2(m, y0), Vector2(m, y0 + l), c1, 2.5)
		draw_line(Vector2(w - m, y0), Vector2(w - m - l, y0), c1, 2.5)
		draw_line(Vector2(w - m, y0), Vector2(w - m, y0 + l), c1, 2.5)
		draw_line(Vector2(m, y1), Vector2(m + l, y1), c1, 2.5)
		draw_line(Vector2(m, y1), Vector2(m, y1 - l), c1, 2.5)
		draw_line(Vector2(w - m, y1), Vector2(w - m - l, y1), c1, 2.5)
		draw_line(Vector2(w - m, y1), Vector2(w - m, y1 - l), c1, 2.5)
	# ---- 顶部品牌 / 右侧英文警报 ----
	var top_y := bar_h + 44.0
	_text("VOXEL BATTLEFIELD · 体素战场", Vector2(40.0, top_y), 18, ORANGE, _f_label_bold, 0.9 * br_a)
	var en := "BEHEMOTH INBOUND"
	var en_a := 0.65 + 0.35 * sin(t * 6.0)
	var en_w := _f_label_bold.get_string_size(en, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	_text(en, Vector2(w - 40.0 - en_w, top_y), 20, Color(tc.r, tc.g, tc.b, 1.0), _f_label_bold, en_a * br_a)
	draw_circle(Vector2(w - 54.0 - en_w, top_y - 6.0), 5.0, Color(1.0, 0.35, 0.25, en_a * br_a))
	# ---- 两侧动态箭头 ----
	var chev_a := clampf((t - 0.6) / 0.5, 0.0, 1.0) * fade_out
	if chev_a > 0.01:
		var cy := h * 0.5
		var cx_off := fmod(t * 70.0, 34.0)
		for k in 4:
			var col_c := tc if k % 2 == 0 else ORANGE
			var a_c := (1.0 - float(k) / 4.0) * chev_a
			_chevron(Vector2(76.0 + float(k) * 30.0 - cx_off, cy), 16.0, 1.0, col_c, a_c)
			_chevron(Vector2(w - 76.0 - float(k) * 30.0 + cx_off, cy), 16.0, -1.0, col_c, a_c)
	# ---- 标题组：小标签 → 巨型标题（缩放入场）→ 分割线 → 副标 → 说明 ----
	var ta := _we(t, SEG_TITLE, 0.35)
	if ta > 0.01:
		var cy := h * 0.40
		# 战术警报标签（带左右短线）
		var tag := "战 术 警 报  ·  BEHEMOTH ARRIVED"
		var tag_fs := 22
		var tw := _f_cjk.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, tag_fs).x
		_text(tag, Vector2((w - tw) * 0.5, cy - 86.0), tag_fs, ORANGE, _f_cjk, ta)
		var lw := 70.0 * _ease_out((t - SEG_TITLE) / 0.5)
		draw_rect(Rect2((w - tw) * 0.5 - lw - 18.0, cy - 95.0, lw, 2.0), Color(ORANGE.r, ORANGE.g, ORANGE.b, 0.8 * ta))
		draw_rect(Rect2((w + tw) * 0.5 + 18.0, cy - 95.0, lw, 2.0), Color(ORANGE.r, ORANGE.g, ORANGE.b, 0.8 * ta))
		# 巨型标题：缩放 + 轻微上滑
		var big := "战争巨兽抵达"
		var big_fs := 92
		var big_w := _f_cjk_bold.get_string_size(big, HORIZONTAL_ALIGNMENT_LEFT, -1, big_fs).x
		var sc := lerpf(1.28, 1.0, _ease_out((t - SEG_TITLE) / 0.55))
		var slide := lerpf(16.0, 0.0, _ease_out((t - SEG_TITLE) / 0.55))
		draw_set_transform(Vector2(w * 0.5, cy + slide), 0.0, Vector2(sc, sc))
		draw_string(_f_cjk_bold, Vector2(-big_w * 0.5 + 4.0, 20.0), big, HORIZONTAL_ALIGNMENT_LEFT, -1, big_fs, Color(0.0, 0.0, 0.0, 0.62 * ta))
		draw_string(_f_cjk_bold, Vector2(-big_w * 0.5, 16.0), big, HORIZONTAL_ALIGNMENT_LEFT, -1, big_fs, Color(1.0, 0.96, 0.88, 0.98 * ta))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# 橙/队色展开分割线
		var line_k := _ease_out((t - SEG_TITLE - 0.2) / 0.55)
		var full_w := minf(w * 0.56, 760.0) * line_k
		if line_k > 0.01:
			draw_rect(Rect2(w * 0.5 - full_w * 0.5, cy + 30.0, full_w, 4.0), Color(ORANGE.r, ORANGE.g, ORANGE.b, 0.95 * ta))
			draw_rect(Rect2(w * 0.5 - full_w * 0.5, cy + 38.0, full_w * 0.66, 2.0), Color(tc.r, tc.g, tc.b, 0.9 * ta))
			draw_rect(Rect2(w * 0.5 - full_w * 0.08, cy + 46.0, full_w * 0.16, 2.0), Color(tc.r, tc.g, tc.b, 0.7 * ta))
		# 副标题：齐柏林飞艇 L30 · 英军/德军
		var sub_a := _fade_window(SEG_TITLE + 0.35, duration - SEG_OUT + 0.1, 0.35, 0.2)
		var sub := "%s · %s" % [behemoth_name, str(TEAM_NAMES.get(team, team))]
		_text_c(sub, cy + 100.0, 36, tc.lightened(0.28), _f_cjk, sub_a, w)
		var desc_a := _fade_window(SEG_TITLE + 0.6, duration - SEG_OUT + 0.1, 0.35, 0.2)
		_text_c("空中巨兽 · 五座自动炮塔 · 重型航空炸弹 · 装甲 2600", cy + 140.0, 20, Color(0.86, 0.90, 0.92), _f_cjk_light, desc_a, w)
	# ---- 左下：归属提示 ----
	var foot_a := _fade_window(0.9, duration - SEG_OUT + 0.15, 0.4, 0.2)
	var foot := ""
	if is_own:
		foot = "%s获得战争巨兽支援 — 全军压上！" % str(TEAM_NAMES.get(team, team))
	else:
		foot = "敌方战争巨兽来袭 — 集中火力击落它！"
	_text(foot, Vector2(40.0, h - bar_h - 26.0), 20, Color(tc.r, tc.g, tc.b, 1.0) if is_own else Color(1.0, 0.55, 0.42), _f_cjk, foot_a)
	# ---- 右下：跳过提示 ----
	if t > 0.65 and t < duration - SEG_OUT:
		var hint := "点击屏幕 / 按任意键跳过 ›"
		var hw := _f_cjk_light.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
		var ha := 0.72 + 0.18 * sin(t * 4.0)
		_text(hint, Vector2(w - 40.0 - hw, h - bar_h - 26.0), 17, Color(0.88, 0.92, 0.95, 0.85), _f_cjk_light, ha)
	# ---- 开幕黑场淡出 / 结尾淡出 ----
	if t < SEG_OPEN:
		var black_a := 1.0 - clampf(t / SEG_OPEN, 0.0, 1.0)
		draw_rect(Rect2(0.0, 0.0, w, h), Color(0.0, 0.0, 0.0, black_a * 0.92))
	if fade_out < 1.0:
		var fo := 1.0 - _ease_out(fade_out)
		draw_rect(Rect2(0.0, 0.0, w, h), Color(0.0, 0.0, 0.0, fo * 0.85))


func _we(tt: float, t0: float, dur: float) -> float:
	## 入场淡入窗口（t0 开始 dur 秒渐显，不随结尾淡出）。
	if tt < t0:
		return 0.0
	return clampf((tt - t0) / maxf(dur, 0.001), 0.0, 1.0)

