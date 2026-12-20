class_name GameHud
extends Control
## 战斗 HUD：据点条、票数、小地图、击杀信息、准星/命中标记、弹药/血量、换弹进度、狙击镜遮罩、受伤红晕、记分板。

const TEAM_COL_BLUE := Color(0.26, 0.52, 0.95)
const TEAM_COL_RED := Color(0.92, 0.34, 0.26)
const COL_ACCENT := Color(1.0, 0.62, 0.28)
const COL_TEXT := Color(0.94, 0.96, 0.98)
const COL_DIM := Color(0.72, 0.80, 0.86)

var game = null
var _f_cjk: Font
var _f_cjk_light: Font
var _f_label: Font
var _f_label_bold: Font
var damage_flash := 0.0
var show_scoreboard := false
var _scope_tex: ImageTexture = null
var _scope_tex_w := 0.0
var _scope_tex_h := 0.0
var _time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_f_cjk = Fonts.cjk(600)
	_f_cjk_light = Fonts.cjk(400)
	_f_label = Fonts.latin("label_med", 500) if false else Fonts.latin("label", 500)
	_f_label_bold = Fonts.latin("label", 700)
	_scope_tex = null
	_scope_tex_w = 0.0
	_scope_tex_h = 0.0


func on_damage(amount: float) -> void:
	damage_flash = minf(1.0, damage_flash + 0.35 + amount / 90.0)


func _make_scope_tex() -> ImageTexture:
	var n := 256
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := (n - 1) * 0.5
	var r := n * 0.40
	for y in n:
		for x in n:
			var d := Vector2(float(x) - c, float(y) - c).length()
			var a := 0.0
			if d > r + 3.0:
				a = 0.97
			elif d > r - 3.0:
				a = clampf((d - (r - 3.0)) / 6.0, 0.0, 1.0) * 0.97
			img.set_pixel(x, y, Color(0.0, 0.0, 0.0, a))
	return ImageTexture.create_from_image(img)


func _process(delta: float) -> void:
	_time += delta
	damage_flash = maxf(0.0, damage_flash - delta * 1.35)
	show_scoreboard = Input.is_action_pressed("scoreboard") and not Input.is_action_pressed("pause")
	queue_redraw()


func _panel(rect: Rect2, accent: Color = Color(0, 0, 0, 0), bg_alpha: float = 0.60) -> void:
	draw_rect(rect, Color(0.02, 0.035, 0.05, bg_alpha))
	draw_rect(rect, Color(0.62, 0.72, 0.80, 0.28), false, 1.0)
	if accent.a > 0.0:
		draw_rect(Rect2(rect.position.x, rect.position.y, 4.0, rect.size.y), accent)


func _t(text: String, pos: Vector2, fsize: int, color: Color, f: Font = null, align_width: float = -1.0, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font := f if f != null else _f_cjk
	draw_string(font, pos + Vector2(0.0, 1.5), text, align, align_width, fsize, Color(0.0, 0.0, 0.0, color.a * 0.55))
	draw_string(font, pos, text, align, align_width, fsize, color)


func _tc(text: String, center: Vector2, fsize: int, color: Color, f: Font = null) -> void:
	var font := f if f != null else _f_cjk
	var sz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize)
	var asc := font.get_ascent(fsize)
	var desc := font.get_descent(fsize)
	_t(text, Vector2(center.x - sz.x * 0.5, center.y + (asc - desc) * 0.5), fsize, color, font)


func _draw() -> void:
	if game == null:
		return
	var pl = game.player
	if pl == null:
		return
	var w := size.x
	var h := size.y
	if game.state == "playing" or game.state == "paused":
		_draw_vignette(pl, w, h)
		if pl.alive:
			_draw_scope(pl, w, h)
		_draw_top_flags(w, h)
		_draw_tickets(w, h)
		_draw_minimap(pl, w, h)
		_draw_killfeed(w, h)
		_draw_announce(w, h)
	_draw_behemoth(w, h)
	if pl.alive and game.state == "playing":
		_draw_bottom(pl, w, h)
		_draw_crosshair(pl, w, h)
	if show_scoreboard:
		_draw_scoreboard(w, h)
	if not pl.alive and game.state == "playing":
		_panel(Rect2(w * 0.5 - 240.0, h * 0.5 - 46.0, 480.0, 92.0), TEAM_COL_RED, 0.72)
		_tc("阵亡 · 正在等待重新部署", Vector2(w * 0.5, h * 0.5 - 8.0), 28, Color(1.0, 0.86, 0.82))
		_tc("即将打开部署界面…", Vector2(w * 0.5, h * 0.5 + 26.0), 18, COL_DIM, _f_cjk_light)


func _draw_vignette(pl, w: float, h: float) -> void:
	var low := 0.0
	if pl.alive and pl.health < 40.0:
		low = (1.0 - pl.health / 40.0) * (0.35 + 0.15 * sin(_time * 5.0))
	var a := clampf(damage_flash * 0.55 + low, 0.0, 0.75)
	if a <= 0.01:
		return
	var band := minf(w, h) * 0.18
	draw_rect(Rect2(0.0, 0.0, w, band), Color(0.75, 0.06, 0.04, a * 0.55))
	draw_rect(Rect2(0.0, h - band, w, band), Color(0.75, 0.06, 0.04, a * 0.55))
	draw_rect(Rect2(0.0, 0.0, band, h), Color(0.75, 0.06, 0.04, a * 0.45))
	draw_rect(Rect2(w - band, 0.0, band, h), Color(0.75, 0.06, 0.04, a * 0.45))


func _ensure_scope_tex(w: float, h: float) -> void:
	if _scope_tex != null and absf(_scope_tex_w - w) < 0.5 and absf(_scope_tex_h - h) < 0.5:
		return
	_scope_tex_w = w
	_scope_tex_h = h
	var tw := 384
	var th := maxi(64, int(round(float(tw) * h / maxf(w, 1.0))))
	var img := Image.create(tw, th, false, Image.FORMAT_RGBA8)
	var cx := (tw - 1) * 0.5
	var cy := (th - 1) * 0.5
	var rr := th * 0.42
	var edge := maxf(2.2, th * 0.014)
	for y in th:
		for x in tw:
			var d := Vector2(float(x) - cx, float(y) - cy).length()
			if d > rr + edge:
				img.set_pixel(x, y, Color(0.0, 0.0, 0.0, 0.985))
			elif d > rr - edge:
				var t := clampf((d - (rr - edge)) / (edge * 2.0), 0.0, 1.0)
				img.set_pixel(x, y, Color(0.0, 0.0, 0.0, t * 0.985))
			else:
				# 镜内：边缘暗角（中心完全透明，保留清晰视野）
				var inner := clampf((d - rr * 0.72) / (rr * 0.28), 0.0, 1.0)
				var va := inner * inner * 0.34
				img.set_pixel(x, y, Color(0.008, 0.010, 0.014, va))
	_scope_tex = ImageTexture.create_from_image(img)


func _draw_scope(pl, w: float, h: float) -> void:
	var wc = pl.weapon_ctrl
	if wc == null:
		return
	var wd: Dictionary = wc.current_weapon()
	if wd.is_empty() or str(wd.get("scope", "none")) != "scope":
		return
	var ads := float(wc.ads_t)
	if ads < 0.55:
		return
	_ensure_scope_tex(w, h)
	if _scope_tex == null:
		return
	var a := clampf((ads - 0.55) / 0.30, 0.0, 1.0)
	draw_texture_rect(_scope_tex, Rect2(0.0, 0.0, w, h), false, Color(1.0, 1.0, 1.0, a))
	var c := Vector2(w * 0.5, h * 0.5)
	var r := h * 0.42
	# 镜圈
	draw_arc(c, r, 0.0, TAU, 80, Color(0.0, 0.0, 0.0, 0.98 * a), 8.0, true)
	draw_arc(c, r - 5.0, 0.0, TAU, 80, Color(0.28, 0.31, 0.35, 0.55 * a), 1.6, true)
	# 十字线：白色细衬底 + 黑色主线（亮/暗背景都看得清）
	var ink := Color(0.015, 0.015, 0.02, 0.96 * a)
	var hi := Color(1.0, 1.0, 1.0, 0.22 * a)
	var gap := 16.0
	var reach := r * 0.955
	for pass_i in 2:
		var col := hi if pass_i == 0 else ink
		var wd_line := 5.0 if pass_i == 0 else 2.2
		draw_line(Vector2(c.x - reach, c.y), Vector2(c.x - gap, c.y), col, wd_line, true)
		draw_line(Vector2(c.x + gap, c.y), Vector2(c.x + reach, c.y), col, wd_line, true)
		draw_line(Vector2(c.x, c.y - reach), Vector2(c.x, c.y - gap), col, wd_line, true)
		draw_line(Vector2(c.x, c.y + gap), Vector2(c.x, c.y + reach), col, wd_line, true)
	# 粗柱（外段加粗，典型狙击镜分化）
	for pass_i in 2:
		var col2 := hi if pass_i == 0 else ink
		var wd2 := 9.0 if pass_i == 0 else 5.0
		draw_line(Vector2(c.x - reach, c.y), Vector2(c.x - r * 0.52, c.y), col2, wd2, true)
		draw_line(Vector2(c.x + r * 0.52, c.y), Vector2(c.x + reach, c.y), col2, wd2, true)
		draw_line(Vector2(c.x, c.y + r * 0.52), Vector2(c.x, c.y + reach), col2, wd2, true)
	# 密位点
	var step := r * 0.085
	for i in range(1, 5):
		var off := step * float(i)
		draw_circle(Vector2(c.x - off, c.y), 2.0, ink)
		draw_circle(Vector2(c.x + off, c.y), 2.0, ink)
		draw_circle(Vector2(c.x, c.y + off), 2.0, ink)
	# 中心点
	draw_circle(c, 2.8, ink)
	draw_circle(c, 1.2, Color(0.75, 0.82, 0.86, 0.85 * a))
	# 镜内信息
	var wn := str(wd.get("name", "狙击步枪"))
	_t("%s  ·  4×" % wn, Vector2(c.x - r * 0.86, c.y + r * 0.86), 15, Color(0.80, 0.86, 0.90, 0.72 * a), _f_label)
	_t("按住右键/瞄准键稳定 · 松开收镜", Vector2(c.x - r * 0.86, c.y + r * 0.86 + 22.0), 12, Color(0.68, 0.74, 0.80, 0.55 * a), _f_cjk_light)


func _draw_top_flags(w: float, h: float) -> void:
	var cq = game.conquest
	if cq == null:
		return
	var flags: Array = cq.flags
	var n := flags.size()
	if n == 0:
		return
	var chip_w := 88.0
	var gap := 8.0
	var total := n * chip_w + (n - 1) * gap
	var x0 := (w - total) * 0.5
	var y0 := 18.0
	for i in n:
		var f = flags[i]
		var x := x0 + i * (chip_w + gap)
		var col: Color = TEAM_COL_BLUE if f.owner_team == "blue" else (TEAM_COL_RED if f.owner_team == "red" else Color(0.78, 0.80, 0.84))
		var rect := Rect2(x, y0, chip_w, 70.0)
		_panel(rect, col)
		draw_rect(Rect2(x, y0, chip_w, 4.0), col)
		_tc(f.flag_id, Vector2(x + chip_w * 0.5, y0 + 27.0), 28, col.lightened(0.25), _f_label_bold)
		_tc(f.label, Vector2(x + chip_w * 0.5, y0 + 51.0), 13, COL_DIM, _f_cjk_light)
		# 占领进度／争夺
		var bar := Rect2(x + 8.0, y0 + 62.0, chip_w - 16.0, 4.0)
		draw_rect(bar, Color(1, 1, 1, 0.12))
		if f.contested:
			draw_rect(bar, Color(1.0, 0.62, 0.26, 0.6 + 0.35 * sin(_time * 8.0)))
		elif f.cap_team != "" and f.cap_progress > 0.0:
			var cc: Color = TEAM_COL_BLUE if f.cap_team == "blue" else TEAM_COL_RED
			draw_rect(Rect2(bar.position.x, bar.position.y, bar.size.x * f.cap_progress, bar.size.y), cc)


func _draw_tickets(w: float, h: float) -> void:
	var cq = game.conquest
	if cq == null:
		return
	var rect := Rect2(24.0, 22.0, 300.0, 92.0)
	_panel(rect)
	var tb := float(cq.tickets.get("blue", 0.0))
	var tr := float(cq.tickets.get("red", 0.0))
	var counts: Dictionary = cq.team_flag_counts()
	# 英军
	_t("英军 BRITISH", Vector2(40.0, 50.0), 17, TEAM_COL_BLUE.lightened(0.25), _f_cjk)
	_t(str(int(ceil(tb))), Vector2(228.0, 51.0), 22, COL_TEXT, _f_label_bold, 80.0, HORIZONTAL_ALIGNMENT_RIGHT)
	draw_rect(Rect2(40.0, 58.0, 268.0, 6.0), Color(1, 1, 1, 0.12))
	draw_rect(Rect2(40.0, 58.0, 268.0 * clampf(tb / 300.0, 0.0, 1.0), 6.0), TEAM_COL_BLUE)
	# 德军
	_t("德军 GERMAN", Vector2(40.0, 89.0), 17, TEAM_COL_RED.lightened(0.25), _f_cjk)
	_t(str(int(ceil(tr))), Vector2(228.0, 90.0), 22, COL_TEXT, _f_label_bold, 80.0, HORIZONTAL_ALIGNMENT_RIGHT)
	draw_rect(Rect2(40.0, 97.0, 268.0, 6.0), Color(1, 1, 1, 0.12))
	draw_rect(Rect2(40.0, 97.0, 268.0 * clampf(tr / 300.0, 0.0, 1.0), 6.0), TEAM_COL_RED)


func _draw_minimap(pl, w: float, h: float) -> void:
	var rect := Rect2(w - 190.0, 70.0, 160.0, 160.0)
	_panel(rect, Color(0, 0, 0, 0), 0.58)
	var map_size := 192.0
	var sc := rect.size.x / map_size
	var ox := rect.position.x
	var oy := rect.position.y
	# 据点
	var cq = game.conquest
	if cq != null:
		for f in cq.flags:
			var p := Vector2(ox + float(f.center.x) * sc, oy + float(f.center.z) * sc)
			var col: Color = TEAM_COL_BLUE if f.owner_team == "blue" else (TEAM_COL_RED if f.owner_team == "red" else Color(0.82, 0.84, 0.86))
			draw_circle(p, 8.0, Color(0.02, 0.03, 0.04, 0.9))
			draw_arc(p, 8.0, 0.0, TAU, 20, col, 2.0, true)
			_tc(f.flag_id, p + Vector2(0.0, 0.0), 11, col.lightened(0.2), _f_label_bold)
	# 士兵
	for s in get_tree().get_nodes_in_group("soldiers"):
		if s == null or not is_instance_valid(s) or not s.alive or not s.spawned:
			continue
		var sp := Vector2(ox + float(s.global_position.x) * sc, oy + float(s.global_position.z) * sc)
		if sp.x < rect.position.x or sp.x > rect.end.x or sp.y < rect.position.y or sp.y > rect.end.y:
			continue
		if s == pl:
			continue
		var c: Color = TEAM_COL_BLUE if s.team == "blue" else TEAM_COL_RED
		draw_circle(sp, 2.4 if s.team != pl.team else 2.0, c)
	# 玩家箭头
	if pl.alive:
		var pp := Vector2(ox + float(pl.global_position.x) * sc, oy + float(pl.global_position.z) * sc)
		var fwd := Vector2(-sin(pl.yaw), -cos(pl.yaw))
		var right := Vector2(-fwd.y, fwd.x)
		var tri := PackedVector2Array([pp + fwd * 7.0, pp - fwd * 4.0 + right * 4.0, pp - fwd * 4.0 - right * 4.0])
		draw_colored_polygon(tri, Color(1.0, 0.86, 0.42))
	# 北向
	_tc("N", Vector2(rect.position.x + 10.0, rect.position.y + 10.0), 11, COL_DIM, _f_label_bold)


func _draw_killfeed(w: float, h: float) -> void:
	var kf: Array = game.killfeed
	if kf.is_empty():
		return
	var y := 244.0
	var shown := 0
	for i in range(kf.size() - 1, -1, -1):
		if shown >= 5:
			break
		var e: Dictionary = kf[i]
		var age := float(e.get("t", 0.0))
		if age > 6.0:
			continue
		var a := clampf((6.0 - age) / 1.2, 0.0, 1.0)
		var text := str(e["text"])
		var col: Color = e.get("color", COL_TEXT)
		var sz := _f_cjk_light.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		var bw := sz + 22.0
		var rx := w - 24.0 - bw
		draw_rect(Rect2(rx, y, bw, 26.0), Color(0.02, 0.035, 0.05, 0.55 * a))
		draw_rect(Rect2(w - 24.0 - 3.0, y, 3.0, 26.0), Color(col.r, col.g, col.b, 0.9 * a))
		_t(text, Vector2(rx + 10.0, y + 18.0), 15, Color(col.r, col.g, col.b, a), _f_cjk_light)
		y += 30.0
		shown += 1


func _draw_announce(w: float, h: float) -> void:
	var ann: Dictionary = game.announcement
	if ann.is_empty():
		return
	var age := float(ann.get("t", 99.0))
	if age > 3.4:
		return
	var a := clampf((3.4 - age) / 1.0, 0.0, 1.0)
	var text := str(ann.get("text", ""))
	var col: Color = ann.get("color", COL_ACCENT)
	var sz := _f_cjk.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
	var rect := Rect2((w - sz - 56.0) * 0.5, 108.0, sz + 56.0, 48.0)
	draw_rect(rect, Color(0.02, 0.035, 0.05, 0.72 * a))
	draw_rect(Rect2(rect.position.x, rect.position.y, rect.size.x, 3.0), Color(col.r, col.g, col.b, a))
	_tc(text, Vector2(w * 0.5, 133.0), 26, Color(col.r, col.g, col.b, a))

func _draw_bottom(pl, w: float, h: float) -> void:
	if pl.in_vehicle != null and is_instance_valid(pl.in_vehicle):
		_draw_vehicle_hud(pl.in_vehicle, w, h)
		return
	if game != null and bool(game.get("touch_mode") == true):
		_draw_bottom_touch(pl, w, h)
		return
	var wc = pl.weapon_ctrl
	var pw := 580.0
	var ph := 78.0
	var rect := Rect2((w - pw) * 0.5, h - ph - 16.0, pw, ph)
	_panel(rect, COL_ACCENT, 0.64)
	# ---- 血量 ----
	var hp_ratio := clampf(pl.health / pl.max_health, 0.0, 1.0)
	var hp_col := Color(0.42, 0.84, 0.52) if hp_ratio > 0.35 else Color(0.95, 0.36, 0.28)
	_t("生命", Vector2(rect.position.x + 18.0, rect.position.y + 24.0), 13, COL_DIM, _f_cjk_light)
	_t(str(int(ceil(pl.health))), Vector2(rect.position.x + 18.0, rect.position.y + 59.0), 28, COL_TEXT, _f_label_bold)
	draw_rect(Rect2(rect.position.x + 78.0, rect.position.y + 38.0, 128.0, 8.0), Color(1, 1, 1, 0.14))
	draw_rect(Rect2(rect.position.x + 78.0, rect.position.y + 38.0, 128.0 * hp_ratio, 8.0), hp_col)
	var cls_name := str(game.CLASS_NAMES.get(pl.class_id, pl.class_id)) if "CLASS_NAMES" in game else str(pl.class_id)
	_t(cls_name, Vector2(rect.position.x + 78.0, rect.position.y + 64.0), 13, COL_DIM, _f_cjk_light)
	# 分隔线
	draw_line(Vector2(rect.position.x + 222.0, rect.position.y + 12.0), Vector2(rect.position.x + 222.0, rect.position.y + ph - 12.0), Color(0.62, 0.72, 0.80, 0.22), 1.0)
	# ---- 武器 / 弹药 ----
	if wc != null and not wc.current_weapon().is_empty():
		var wd: Dictionary = wc.current_weapon()
		var mag: int = int(wc.get_mag())
		var res: int = int(wc.get_reserve())
		var msize: int = int(wc.get_mag_size())
		_t(str(wd.get("name", "")), Vector2(rect.position.x + 240.0, rect.position.y + 27.0), 18, COL_TEXT, _f_cjk)
		var ammo_col := Color(1.0, 0.42, 0.34) if mag <= maxi(1, int(msize * 0.22)) else COL_TEXT
		_t(str(mag), Vector2(rect.position.x + 240.0, rect.position.y + 64.0), 36, ammo_col, _f_label_bold)
		var mag_w := _f_label_bold.get_string_size(str(mag), HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x
		_t("/ " + str(res), Vector2(rect.position.x + 248.0 + mag_w, rect.position.y + 60.0), 20, COL_DIM, _f_label)
		# 换弹进度条
		if wc.reloading:
			var p: float = float(wc.get_reload_progress())
			draw_rect(Rect2(rect.position.x + 240.0, rect.position.y + 68.0, 180.0, 4.0), Color(1, 1, 1, 0.14))
			draw_rect(Rect2(rect.position.x + 240.0, rect.position.y + 68.0, 180.0 * p, 4.0), COL_ACCENT)
		# 副武器/切枪提示（小字）
		if wc.slots.size() > 1:
			var other := ""
			if wc.current_slot == 0:
				other = str(WeaponDB.get_weapon(str(wc.slots[1]["id"])).get("name", ""))
			else:
				other = str(WeaponDB.get_weapon(str(wc.slots[0]["id"])).get("name", ""))
			_t("切换: " + other, Vector2(rect.position.x + 304.0, rect.position.y + 62.0), 11, Color(0.72, 0.8, 0.86, 0.75), _f_cjk_light, 126.0, HORIZONTAL_ALIGNMENT_RIGHT)
	# ---- 手雷 / 装备 ----
	draw_line(Vector2(rect.position.x + 438.0, rect.position.y + 12.0), Vector2(rect.position.x + 438.0, rect.position.y + ph - 12.0), Color(0.62, 0.72, 0.80, 0.22), 1.0)
	if wc != null:
		_t("手雷", Vector2(rect.position.x + 454.0, rect.position.y + 24.0), 12, COL_DIM, _f_cjk_light)
		_t("×%d" % wc.grenades, Vector2(rect.position.x + 454.0, rect.position.y + 48.0), 22, COL_TEXT, _f_label_bold)
		var gtxt := ""
		if wc.slots.size() >= 3:
			gtxt = "装备: RPG"
		elif wc.gadget_kind == "medkit":
			gtxt = "医疗包 就绪" if wc.get_gadget_ready() else "医疗包 %ds" % int(ceil(wc.get_gadget_cooldown()))
		elif wc.gadget_kind == "ammo_box":
			gtxt = "弹药箱 就绪" if wc.get_gadget_ready() else "弹药箱 %ds" % int(ceil(wc.get_gadget_cooldown()))
		if gtxt != "":
			_t(gtxt, Vector2(rect.position.x + 506.0, rect.position.y + 46.0), 12, (COL_ACCENT if wc.get_gadget_ready() or wc.slots.size() >= 3 else COL_DIM), _f_cjk_light)
	# 阵亡/载具提示省略


func _draw_crosshair(pl, w: float, h: float) -> void:
	var center := Vector2(w * 0.5, h * 0.5)
	if pl.in_vehicle != null and is_instance_valid(pl.in_vehicle):
		var tank = pl.in_vehicle
		var rr := 16.0
		draw_arc(center, rr, 0.0, TAU, 32, Color(0.0, 0.0, 0.0, 0.55), 3.6, true)
		draw_arc(center, rr, 0.0, TAU, 32, Color(1.0, 0.86, 0.5, 0.9), 1.8, true)
		for dd in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			draw_line(center + dd * (rr + 3.0), center + dd * (rr + 11.0), Color(1.0, 0.86, 0.5, 0.85), 2.0)
		draw_circle(center, 2.0, Color(1.0, 0.8, 0.4, 0.95))
		if tank.cannon_cd > 0.0:
			var tp: float = 1.0 - clampf(tank.cannon_cd / 4.0, 0.0, 1.0)
			draw_arc(center, 30.0, -PI * 0.5, -PI * 0.5 + TAU, 44, Color(1, 1, 1, 0.18), 4.0, true)
			draw_arc(center, 30.0, -PI * 0.5, -PI * 0.5 + TAU * tp, 44, COL_ACCENT, 4.0, true)
			_tc("装填中", center + Vector2(0.0, 56.0), 15, COL_ACCENT, _f_cjk_light)
		return
	var wc = pl.weapon_ctrl
	var wd: Dictionary = wc.current_weapon() if wc != null else {}
	var scope_name := str(wd.get("scope", "none"))
	var ads: float = float(pl.ads_t)
	var scope_mode: bool = scope_name == "scope" and ads > 0.82
	if not scope_mode:
		var spread: float = float(wc.get_spread_deg()) if wc != null else 1.0
		var gap := 5.0 + spread * 3.0 * lerpf(1.0, 0.58, ads)
		if not pl.is_on_floor():
			gap += 8.0
		if ads > 0.72:
			if scope_name == "reddot":
				draw_circle(center, 3.0, Color(0.02, 0.02, 0.02, 0.85))
				draw_circle(center, 1.8, Color(1.0, 0.28, 0.22, 0.95))
			else:
				draw_circle(center, 2.2, Color(1.0, 1.0, 1.0, 0.86))
		else:
			var ln := 8.0
			if pl.sprinting:
				gap += 6.0
			for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				var a: Vector2 = center + d * gap
				var b: Vector2 = center + d * (gap + ln)
				draw_line(a, b, Color(0.0, 0.0, 0.0, 0.60), 4.2)
				draw_line(a, b, Color(0.96, 0.98, 1.0, 0.92), 2.0)
			draw_circle(center, 1.7, Color(0.0, 0.0, 0.0, 0.55))
			draw_circle(center, 1.2, Color(0.98, 0.99, 1.0, 0.92))
	# 换弹环
	if wc != null and wc.reloading:
		var p: float = float(wc.get_reload_progress())
		draw_arc(center, 34.0, -PI * 0.5, -PI * 0.5 + TAU, 44, Color(1, 1, 1, 0.18), 4.0, true)
		draw_arc(center, 34.0, -PI * 0.5, -PI * 0.5 + TAU * p, 44, COL_ACCENT, 4.0, true)
		_tc("换弹中", center + Vector2(0.0, 60.0), 15, COL_ACCENT, _f_cjk_light)
	elif wc != null and wc.get_mag() <= 0:
		_tc("弹匣已空 · 按换弹", center + Vector2(0.0, 58.0), 16, Color(1.0, 0.58, 0.46), _f_cjk)
	# 命中标记
	if wc != null and wc.hit_confirm_time > 0.0:
		var a2 := clampf(wc.hit_confirm_time / 0.12, 0.0, 1.0)
		var kill: bool = wc.hit_confirm_kill
		var head: bool = wc.hit_confirm_head
		var col := Color(1.0, 0.32, 0.28, a2) if kill else (Color(1.0, 0.72, 0.32, a2) if head else Color(1.0, 1.0, 1.0, a2))
		var inner := 8.0
		var outer := 18.0 if kill else 14.0
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			draw_line(center + d * inner, center + d * outer, Color(0, 0, 0, 0.58 * a2), 4.4)
			draw_line(center + d * inner, center + d * outer, col, 2.6)


func _draw_scoreboard(w: float, h: float) -> void:
	draw_rect(Rect2(0.0, 0.0, w, h), Color(0.0, 0.0, 0.0, 0.52))
	var pw := minf(1040.0, w - 80.0)
	var ph := h - 130.0
	var rect := Rect2((w - pw) * 0.5, 70.0, pw, ph)
	_panel(rect, COL_ACCENT, 0.88)
	var cq = game.conquest
	_t("战况 SCOREBOARD", Vector2(rect.position.x + 26.0, rect.position.y + 42.0), 26, COL_ACCENT, _f_cjk)
	if cq != null:
		_t("蓝 %d  ·  红 %d  ·  据点 %d:%d" % [int(ceil(float(cq.tickets["blue"]))), int(ceil(float(cq.tickets["red"]))), int(cq.team_flag_counts()["blue"]), int(cq.team_flag_counts()["red"])], Vector2(rect.position.x + 300.0, rect.position.y + 40.0), 18, COL_DIM, _f_cjk_light)
	var col_w := (pw - 60.0) * 0.5
	for ti in 2:
		var team := "blue" if ti == 0 else "red"
		var tc: Color = TEAM_COL_BLUE if ti == 0 else TEAM_COL_RED
		var x0 := rect.position.x + 24.0 + ti * (col_w + 16.0)
		var y0 := rect.position.y + 66.0
		draw_rect(Rect2(x0, y0, col_w, 34.0), Color(tc.r, tc.g, tc.b, 0.22))
		_t(("英军 BRITISH" if ti == 0 else "德军 GERMAN"), Vector2(x0 + 12.0, y0 + 24.0), 18, tc.lightened(0.25), _f_cjk)
		_t("K / D / 占点", Vector2(x0 + col_w - 150.0, y0 + 23.0), 13, COL_DIM, _f_cjk_light)
		var rows: Array = []
		for s in get_tree().get_nodes_in_group("soldiers"):
			if s != null and is_instance_valid(s) and s.team == team:
				rows.append(s)
		rows.sort_custom(func(a, b): return a.kills > b.kills if a.kills != b.kills else a.deaths < b.deaths)
		var ry := y0 + 42.0
		for s in rows:
			if s == game.player:
				draw_rect(Rect2(x0, ry - 22.0, col_w, 30.0), Color(1.0, 0.62, 0.28, 0.14))
			var nm := str(s.display_name)
			var cls := str(game.CLASS_NAMES.get(s.class_id, s.class_id)) if "CLASS_NAMES" in game else str(s.class_id)
			_t(nm, Vector2(x0 + 12.0, ry), 16, COL_TEXT, _f_cjk_light)
			_t(cls, Vector2(x0 + 190.0, ry), 14, COL_DIM, _f_cjk_light)
			_t("%d / %d / %d" % [s.kills, s.deaths, s.captures], Vector2(x0 + col_w - 150.0, ry), 16, COL_TEXT, _f_label)
			ry += 32.0
			if ry > rect.end.y - 20.0:
				break
	_t("松开 TAB 关闭 · 单人模式为 AI 填充", Vector2(rect.position.x + 26.0, rect.end.y - 18.0), 13, Color(0.72, 0.8, 0.86, 0.7), _f_cjk_light)


func _draw_vehicle_hud(tank, w: float, h: float) -> void:
	## 载具面板（坦克 / 飞机通用）：装甲/机体 + 标题 + 座位与视角 + 武器状态 + 「F 切换视角 · X 换座」提示。
	var info: Dictionary = {}
	if tank.has_method("get_vehicle_hud_info"):
		info = tank.get_vehicle_hud_info()
	var pw := 680.0
	var ph := 82.0
	var rect := Rect2((w - pw) * 0.5, h - ph - 16.0, pw, ph)
	_panel(rect, Color(1.0, 0.72, 0.36), 0.68)
	var hp_v := float(info.get("hp", tank.health if "health" in tank else 0.0))
	var max_hp := maxf(float(info.get("max_hp", tank.max_health if "max_health" in tank else 1.0)), 1.0)
	var hp_ratio := clampf(hp_v / max_hp, 0.0, 1.0)
	var is_plane: bool = tank.is_in_group("planes")
	_t("机体" if is_plane else "装甲", Vector2(rect.position.x + 18.0, rect.position.y + 22.0), 13, COL_DIM, _f_cjk_light)
	_t(str(int(ceil(hp_v))), Vector2(rect.position.x + 18.0, rect.position.y + 52.0), 26, COL_TEXT, _f_label_bold)
	draw_rect(Rect2(rect.position.x + 20.0, rect.position.y + 63.0, 140.0, 6.0), Color(1, 1, 1, 0.12))
	draw_rect(Rect2(rect.position.x + 20.0, rect.position.y + 63.0, 140.0 * hp_ratio, 6.0), Color(0.45, 0.86, 0.52) if hp_ratio > 0.35 else Color(0.95, 0.36, 0.28))
	draw_line(Vector2(rect.position.x + 180.0, rect.position.y + 12.0), Vector2(rect.position.x + 180.0, rect.position.y + ph - 12.0), Color(0.62, 0.72, 0.80, 0.22), 1.0)
	var title := str(info.get("title", tank.display_name if "display_name" in tank else "载具"))
	_t(title, Vector2(rect.position.x + 196.0, rect.position.y + 27.0), 19, COL_TEXT, _f_cjk)
	var seat_txt := "座位：%s · %s" % [str(info.get("seat", "车长")), str(info.get("view", "第三人称"))]
	_t(seat_txt, Vector2(rect.position.x + 196.0, rect.position.y + 55.0), 15, Color(1.0, 0.82, 0.55), _f_cjk_light)
	var rx := rect.position.x + 430.0
	var wtxt := str(info.get("weapon", "主炮 就绪" if float(tank.get("cannon_cd")) <= 0.0 else "主炮 装填 %.1fs" % float(tank.get("cannon_cd"))))
	var ready := bool(info.get("weapon_ready", true))
	_t(wtxt, Vector2(rx, rect.position.y + 25.0), 15, COL_ACCENT if ready else COL_DIM, _f_cjk_light)
	if not ready:
		var ratio := float(info.get("weapon_ratio", 0.0))
		draw_rect(Rect2(rx, rect.position.y + 30.0, 190.0, 4.0), Color(1, 1, 1, 0.12))
		draw_rect(Rect2(rx, rect.position.y + 30.0, 190.0 * ratio, 4.0), COL_ACCENT)
	_t(str(info.get("hint", "F 切换视角 · X 换座")), Vector2(rx, rect.position.y + 48.0), 13, COL_ACCENT, _f_cjk_light)
	_t(str(info.get("help", "开火=主炮 · 瞄准键=机枪 · 互动=下车")), Vector2(rx, rect.position.y + 67.0), 12, COL_DIM, _f_cjk_light)


func _draw_bottom_touch(pl, w: float, h: float) -> void:
	# 触屏：底部中间被按钮占据，改用左下（摇杆与按钮之间）的紧凑状态条
	var wc = pl.weapon_ctrl
	var rect := Rect2(w * 0.235, h - 88.0, w * 0.275, 70.0)
	_panel(rect, COL_ACCENT, 0.64)
	var hp_ratio := clampf(float(pl.health) / float(pl.max_health), 0.0, 1.0)
	var hp_col := Color(0.42, 0.84, 0.52) if hp_ratio > 0.35 else Color(0.95, 0.36, 0.28)
	_t(str(int(ceil(float(pl.health)))), Vector2(rect.position.x + 14.0, rect.position.y + 34.0), 24, COL_TEXT, _f_label_bold)
	draw_rect(Rect2(rect.position.x + 14.0, rect.position.y + 44.0, rect.size.x * 0.36, 6.0), Color(1, 1, 1, 0.14))
	draw_rect(Rect2(rect.position.x + 14.0, rect.position.y + 44.0, rect.size.x * 0.36 * hp_ratio, 6.0), hp_col)
	if wc != null and not wc.current_weapon().is_empty():
		var wd: Dictionary = wc.current_weapon()
		var mag: int = int(wc.get_mag())
		var res: int = int(wc.get_reserve())
		var msize: int = int(wc.get_mag_size())
		var tx := rect.position.x + rect.size.x * 0.42
		_t(str(wd.get("name", "")), Vector2(tx, rect.position.y + 24.0), 14, COL_DIM, _f_cjk_light)
		var ammo_col := Color(1.0, 0.42, 0.34) if mag <= maxi(1, int(msize * 0.22)) else COL_TEXT
		_t(str(mag), Vector2(tx, rect.position.y + 56.0), 28, ammo_col, _f_label_bold)
		var mw := _f_label_bold.get_string_size(str(mag), HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
		_t("/ " + str(res), Vector2(tx + mw + 6.0, rect.position.y + 53.0), 17, COL_DIM, _f_label)
		if wc.reloading:
			var p: float = float(wc.get_reload_progress())
			draw_rect(Rect2(rect.position.x + 8.0, rect.end.y - 3.0, (rect.size.x - 16.0) * p, 3.0), COL_ACCENT)
	# 手雷/装备小标
	if wc != null:
		_t("雷×%d" % int(wc.grenades), Vector2(rect.position.x + 14.0, rect.end.y - 6.0), 11, COL_DIM, _f_cjk_light)


func _draw_behemoth(w: float, h: float) -> void:
	## 战争巨兽血条（顶部据点条下方）：哪一方有存活飞艇就显示哪一方的血条。
	if game == null:
		return
	var bms = game.get("behemoths")
	if bms == null or (bms as Array).is_empty():
		return
	for bm in bms:
		if bm == null or not is_instance_valid(bm) or not bm.alive:
			continue
		var pw := minf(440.0, w - 200.0)
		var rect := Rect2((w - pw) * 0.5, 164.0, pw, 46.0)
		var is_blue: bool = str(bm.team) == "blue"
		var tc: Color = TEAM_COL_BLUE if is_blue else TEAM_COL_RED
		_panel(rect, tc, 0.62)
		var hp_ratio := clampf(float(bm.health) / maxf(float(bm.max_health), 1.0), 0.0, 1.0)
		var label := "%s巨兽 · 齐柏林飞艇 L30" % ("英军" if is_blue else "德军")
		_t(label, Vector2(rect.position.x + 14.0, rect.position.y + 20.0), 15, tc.lightened(0.3), _f_cjk)
		_t("%d / %d" % [int(ceil(float(bm.health))), int(float(bm.max_health))], Vector2(rect.position.x + pw - 134.0, rect.position.y + 20.0), 14, COL_TEXT, _f_label_bold, 120.0, HORIZONTAL_ALIGNMENT_RIGHT)
		draw_rect(Rect2(rect.position.x + 14.0, rect.position.y + 29.0, pw - 28.0, 8.0), Color(1, 1, 1, 0.14))
		draw_rect(Rect2(rect.position.x + 14.0, rect.position.y + 29.0, (pw - 28.0) * hp_ratio, 8.0), tc.lightened(0.15))
		break
