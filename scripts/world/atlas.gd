class_name VoxelAtlas
extends RefCounted
## 程序化生成一战泥泞战线风格的 16×16 像素纹理图集（256×256，16×16 个 tile）。
## 整体色调：阴雨天的低饱和泥褐、暗橄榄绿、脏石灰、焦黑；新增 tile 27 深泥 / 28 湿土。

const TILE := 16
const GRID := 16
const SIZE := 256


static func _px(img: Image, tile: int, x: int, y: int, c: Color) -> void:
	if x < 0 or x >= TILE or y < 0 or y >= TILE:
		return
	img.set_pixel((tile % GRID) * TILE + x, (tile / GRID) * TILE + y, Color(clampf(c.r, 0.0, 1.0), clampf(c.g, 0.0, 1.0), clampf(c.b, 0.0, 1.0), 1.0))


static func _hash(x: int, y: int, s: int) -> float:
	var v := sin(float(x) * 12.9898 + float(y) * 78.233 + float(s) * 37.719) * 43758.5453
	return v - floor(v)


static func _tint(c: Color, d: float) -> Color:
	return Color(clampf(c.r + d, 0.0, 1.0), clampf(c.g + d, 0.0, 1.0), clampf(c.b + d, 0.0, 1.0), 1.0)


static func _jit(c: Color, rng: RandomNumberGenerator, amp: float) -> Color:
	return _tint(c, rng.randf_range(-amp, amp))


static func build_image() -> Image:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.4, 0.4, 0.4, 1.0))
	var rng := RandomNumberGenerator.new()

	# ---- 0 grass_top：暗橄榄泥绿 ----
	rng.seed = 100
	for y in TILE:
		for x in TILE:
			var c := Color(0.27, 0.335, 0.17)
			var h := _hash(x, y, 1)
			if h < 0.18:
				c = Color(0.20, 0.265, 0.12)
			elif h > 0.84:
				c = Color(0.335, 0.39, 0.21)
			var h2 := _hash(x, y, 31)
			if h2 < 0.10:
				c = Color(0.29, 0.25, 0.17)
			elif h2 > 0.94:
				c = Color(0.24, 0.28, 0.15)
			_px(img, 0, x, y, _jit(c, rng, 0.028))

	# ---- 1 grass_side ----
	rng.seed = 101
	for y in TILE:
		for x in TILE:
			var c := Color(0.37, 0.285, 0.205)
			if _hash(x, y, 32) < 0.12:
				c = Color(0.30, 0.225, 0.16)
			var depth := 3 + int(_hash(x, 0, 3) * 3.0)
			if y < depth:
				c = Color(0.265, 0.33, 0.17) if _hash(x, y, 2) > 0.18 else Color(0.21, 0.275, 0.13)
			elif y == depth:
				c = Color(0.23, 0.27, 0.155)
			_px(img, 1, x, y, _jit(c, rng, 0.028))

	# ---- 2 dirt：湿土 ----
	rng.seed = 102
	for y in TILE:
		for x in TILE:
			var c := Color(0.385, 0.295, 0.215)
			var h := _hash(x, y, 4)
			if h < 0.13:
				c = Color(0.30, 0.225, 0.16)
			elif h > 0.87:
				c = Color(0.45, 0.355, 0.26)
			if _hash(x, y, 42) > 0.94:
				c = Color(0.44, 0.42, 0.39)
			_px(img, 2, x, y, _jit(c, rng, 0.03))

	# ---- 3 stone：脏旧石灰岩 ----
	rng.seed = 103
	for y in TILE:
		for x in TILE:
			var c := Color(0.43, 0.43, 0.42)
			var h := _hash(x, y, 5)
			if h < 0.13:
				c = Color(0.35, 0.35, 0.345)
			elif h > 0.90:
				c = Color(0.51, 0.50, 0.48)
			if (x == 4 and y >= 4 and y <= 7) or (y == 7 and x >= 4 and x <= 9) or (x == 11 and y >= 10) or (y == 11 and x >= 8 and x <= 12):
				c = Color(0.29, 0.29, 0.285)
			if _hash(x / 2, y / 2, 35) > 0.82:
				c = _tint(c, -0.05)
			if _hash(x, y, 36) > 0.93:
				c = Color(0.29, 0.34, 0.22)
			_px(img, 3, x, y, _jit(c, rng, 0.028))

	# ---- 4 cobble：旧石板路 ----
	rng.seed = 104
	for y in TILE:
		for x in TILE:
			var row := y / 4
			var mortar := (y % 4 == 0) or ((x + row * 3) % 6 == 0)
			var c := Color(0.26, 0.255, 0.245) if mortar else Color(0.465, 0.455, 0.43)
			if not mortar:
				c = _tint(c, (_hash(x, y, 6) - 0.5) * 0.14)
				if y % 4 == 1:
					c = _tint(c, 0.045)
				elif y % 4 == 2:
					c = _tint(c, -0.04)
				if _hash(x / 3, y / 4, 37) > 0.78:
					c = Color(0.31, 0.30, 0.27)
			elif _hash(x, y, 38) < 0.16:
				c = Color(0.24, 0.29, 0.17)
			_px(img, 4, x, y, _jit(c, rng, 0.024))

	# ---- 5 sand：湿泥沙滩 ----
	rng.seed = 105
	for y in TILE:
		for x in TILE:
			var c := Color(0.46, 0.405, 0.29)
			var h := _hash(x, y, 7)
			if h < 0.14:
				c = Color(0.36, 0.31, 0.225)
			elif h > 0.88:
				c = Color(0.53, 0.47, 0.35)
			if _hash(x, y, 51) > 0.9:
				c = Color(0.32, 0.27, 0.20)
			_px(img, 5, x, y, _jit(c, rng, 0.025))

	# ---- 6 water：暗浑河水 ----
	rng.seed = 106
	for y in TILE:
		for x in TILE:
			var c := Color(0.105, 0.195, 0.225)
			if y == 2 or y == 9:
				c = _tint(c, 0.04)
			if (y == 6 and (x + y) % 5 < 2) or (y == 13 and (x * 2 + y) % 6 < 2):
				c = Color(0.17, 0.27, 0.29)
			if y == 4 or y == 12:
				c = _tint(c, -0.03)
			if _hash(x, y, 61) > 0.93:
				c = Color(0.24, 0.33, 0.33)
			_px(img, 6, x, y, _jit(c, rng, 0.016))

	# ---- 7 planks：风化湿木板 ----
	rng.seed = 107
	for y in TILE:
		for x in TILE:
			var c := Color(0.45, 0.375, 0.265)
			var row := y / 4
			if y % 4 == 3:
				c = Color(0.23, 0.185, 0.125)
			elif (x + row * 7) % 16 == 2:
				c = Color(0.32, 0.26, 0.18)
			else:
				c = _tint(c, (_hash(x, y, 8) - 0.5) * 0.10)
				if _hash(x, y, 72) > 0.93:
					c = _tint(c, -0.10)
			_px(img, 7, x, y, _jit(c, rng, 0.02))

	# ---- 8 log_side ----
	rng.seed = 108
	for y in TILE:
		for x in TILE:
			var c := Color(0.29, 0.215, 0.145)
			var h := _hash(x, 9, 9)
			if h < 0.28:
				c = Color(0.205, 0.15, 0.10)
			elif h > 0.78:
				c = Color(0.36, 0.275, 0.19)
			if x == 3 or x == 9:
				c = _tint(c, -0.055)
			if _hash(x, y, 81) > 0.92:
				c = Color(0.18, 0.24, 0.14)
			_px(img, 8, x, y, _jit(c, rng, 0.022))

	# ---- 9 log_top ----
	rng.seed = 109
	for y in TILE:
		for x in TILE:
			var dx := x - 7.5
			var dy := y - 7.5
			var d := sqrt(dx * dx + dy * dy)
			if d > 7.2:
				_px(img, 9, x, y, _jit(Color(0.29, 0.215, 0.145), rng, 0.028))
			else:
				var c := Color(0.50, 0.40, 0.27)
				if int(d) % 2 == 1:
					c = Color(0.38, 0.30, 0.20)
				if d > 5.8:
					c = Color(0.24, 0.185, 0.125)
				_px(img, 9, x, y, _jit(c, rng, 0.018))

	# ---- 10 leaves：暗橄榄/枯叶 ----
	rng.seed = 110
	for y in TILE:
		for x in TILE:
			var h := _hash(x, y, 10)
			var c := Color(0.155, 0.235, 0.115)
			if h < 0.32:
				c = Color(0.10, 0.17, 0.08)
			elif h > 0.78:
				c = Color(0.215, 0.30, 0.145)
			elif h > 0.66:
				c = Color(0.18, 0.265, 0.13)
			if _hash(x, y, 101) > 0.93:
				c = Color(0.27, 0.225, 0.13)
			_px(img, 10, x, y, _jit(c, rng, 0.022))

	# ---- 11 brick：烟熏旧砖 ----
	rng.seed = 111
	for y in TILE:
		for x in TILE:
			var mortar := (y % 4 == 0) or ((x + (y / 4) * 4) % 8 == 0)
			var c := Color(0.47, 0.44, 0.385) if mortar else Color(0.45, 0.265, 0.215)
			if not mortar:
				var bi := (y / 4) * 3 + (x / 8)
				c = _tint(c, (_hash(x, y, 11) - 0.5) * 0.09)
				if _hash(bi, y / 4, 111) > 0.72:
					c = Color(0.27, 0.215, 0.20)
				elif _hash(bi, y / 4, 112) > 0.62:
					c = Color(0.38, 0.29, 0.24)
			_px(img, 11, x, y, _jit(c, rng, 0.02))

	# ---- 12 mossy：旧石 + 暗苔 ----
	rng.seed = 112
	for y in TILE:
		for x in TILE:
			var c := Color(0.44, 0.435, 0.415)
			var h := _hash(x, y, 12)
			if h < 0.42:
				c = Color(0.225, 0.32, 0.155)
			elif h < 0.50:
				c = Color(0.285, 0.375, 0.195)
			elif h > 0.86:
				c = Color(0.33, 0.33, 0.32)
			if _hash(x, y, 121) < 0.06:
				c = Color(0.30, 0.27, 0.20)
			_px(img, 12, x, y, _jit(c, rng, 0.025))

	# ---- 13 gravel：湿碎石泥路 ----
	rng.seed = 113
	for y in TILE:
		for x in TILE:
			var h := _hash(x, y, 13)
			var c := Color(0.40, 0.38, 0.35)
			if h < 0.26:
				c = Color(0.29, 0.28, 0.26)
			elif h < 0.52:
				c = Color(0.35, 0.33, 0.305)
			elif h > 0.82:
				c = Color(0.48, 0.455, 0.41)
			if _hash(x, y, 131) > 0.9:
				c = Color(0.30, 0.25, 0.19)
			_px(img, 13, x, y, _jit(c, rng, 0.024))

	# ---- 14 dark_planks：熏黑木地板 ----
	rng.seed = 114
	for y in TILE:
		for x in TILE:
			var c := Color(0.285, 0.225, 0.165)
			var row := y / 4
			if y % 4 == 3:
				c = Color(0.16, 0.125, 0.09)
			elif (x + row * 7) % 16 == 2:
				c = Color(0.215, 0.165, 0.12)
			else:
				c = _tint(c, (_hash(x, y, 14) - 0.5) * 0.08)
			_px(img, 14, x, y, _jit(c, rng, 0.02))

	# ---- 15 basalt ----
	rng.seed = 115
	for y in TILE:
		for x in TILE:
			var c := Color(0.205, 0.215, 0.245)
			var h := _hash(x, y, 15)
			if h < 0.24:
				c = Color(0.145, 0.155, 0.185)
			elif h > 0.84:
				c = Color(0.275, 0.285, 0.32)
			_px(img, 15, x, y, _jit(c, rng, 0.02))

	# ---- 16 mud：湿润深泥（车辙/水光）----
	rng.seed = 116
	for y in TILE:
		for x in TILE:
			var c := Color(0.255, 0.205, 0.15)
			var h := _hash(x, y, 16)
			if h < 0.20:
				c = Color(0.175, 0.14, 0.105)
			elif h > 0.86:
				c = Color(0.335, 0.28, 0.21)
			if (y == 5 or y == 11) and _hash(x, 0, 161) > 0.55:
				c = Color(0.20, 0.205, 0.185)
			if _hash(x / 3, y / 3, 162) > 0.86:
				c = Color(0.19, 0.235, 0.245)
			_px(img, 16, x, y, _jit(c, rng, 0.02))

	# ---- 17 plaster：脏灰泥墙（裂缝/露砖/流痕）----
	rng.seed = 117
	for y in TILE:
		for x in TILE:
			var c := Color(0.67, 0.63, 0.54)
			var h := _hash(x, y, 17)
			if h < 0.12:
				c = Color(0.53, 0.49, 0.42)
			elif h > 0.92:
				c = Color(0.75, 0.71, 0.63)
			if _hash(x / 4, y / 4, 171) > 0.76:
				c = _tint(c, -0.07)
			if (x + y == 11 and x >= 3 and x <= 8) or (x == 9 and y >= 7 and y <= 12) or (y == 13 and x >= 1 and x <= 5):
				c = Color(0.33, 0.30, 0.26)
			if x >= 12 and y >= 11 and _hash(x, y, 172) > 0.35:
				c = Color(0.46, 0.29, 0.235) if y != 13 else Color(0.42, 0.39, 0.34)
			_px(img, 17, x, y, _jit(c, rng, 0.018))

	# ---- 18 terracotta ----
	rng.seed = 118
	for y in TILE:
		for x in TILE:
			var c := Color(0.48, 0.285, 0.225)
			if y % 4 == 3:
				c = _tint(c, -0.075)
			else:
				c = _tint(c, (_hash(x, y, 18) - 0.5) * 0.08)
			if _hash(x / 5, y / 4, 181) > 0.82:
				c = Color(0.25, 0.20, 0.18)
			_px(img, 18, x, y, _jit(c, rng, 0.02))

	# ---- 19 hay：受潮草垛 ----
	rng.seed = 119
	for y in TILE:
		for x in TILE:
			var c := Color(0.58, 0.48, 0.205)
			if y % 4 == 1:
				c = Color(0.42, 0.335, 0.135)
			if x == 3 or x == 11:
				c = _tint(c, -0.10)
			c = _tint(c, (_hash(x, y, 19) - 0.5) * 0.10)
			_px(img, 19, x, y, _jit(c, rng, 0.022))

	# ---- 20 metal：锈铁 ----
	rng.seed = 120
	for y in TILE:
		for x in TILE:
			var c := Color(0.275, 0.285, 0.30)
			if y % 8 == 0 or x % 8 == 0:
				c = Color(0.165, 0.175, 0.19)
			if (x % 8 == 2 or x % 8 == 5) and (y % 8 == 2 or y % 8 == 5):
				c = Color(0.43, 0.44, 0.46)
			if _hash(x / 3, y / 3, 201) > 0.80:
				c = Color(0.40, 0.245, 0.15)
			_px(img, 20, x, y, _jit(c, rng, 0.02))

	# ---- 21 roof：暗色烟熏屋瓦 ----
	rng.seed = 121
	for y in TILE:
		for x in TILE:
			var c := Color(0.29, 0.195, 0.175)
			var row := y / 4
			if y % 4 == 0:
				c = Color(0.175, 0.12, 0.11)
			elif (x + row * 2) % 8 == 0:
				c = Color(0.22, 0.15, 0.135)
			else:
				c = _tint(c, (_hash(x, y, 21) - 0.5) * 0.10)
			if _hash(x / 2, y / 2, 211) > 0.84:
				c = Color(0.20, 0.185, 0.18)
			_px(img, 21, x, y, _jit(c, rng, 0.02))

	# ---- 22 glass：脏污破损窗 ----
	rng.seed = 122
	for y in TILE:
		for x in TILE:
			var c := Color(0.30, 0.385, 0.40)
			if x == 0 or y == 0 or x == 15 or y == 15 or x == 7 or y == 7:
				c = Color(0.47, 0.48, 0.45)
			elif (x + y == 9 and x >= 3 and x <= 6) or (x + y == 12 and x >= 6 and x <= 8) or (x == 11 and y >= 3 and y <= 9):
				c = Color(0.14, 0.18, 0.20)
			elif (x + y == 5 and x >= 2 and x <= 4) or (x + y == 10 and x >= 10 and x <= 12):
				c = Color(0.42, 0.50, 0.50)
			_px(img, 22, x, y, _jit(c, rng, 0.012))

	# ---- 23 blue_cloth（泥污蓝）----
	for y in TILE:
		for x in TILE:
			var c := Color(0.185, 0.295, 0.52)
			if x % 5 == 0:
				c = _tint(c, -0.06)
			elif x % 5 == 2:
				c = _tint(c, 0.045)
			if _hash(x, y, 231) > 0.9:
				c = Color(0.24, 0.26, 0.33)
			_px(img, 23, x, y, _jit(c, rng, 0.02))

	# ---- 24 canvas ----
	for y in TILE:
		for x in TILE:
			var c := Color(0.62, 0.585, 0.49)
			if x % 6 == 0:
				c = _tint(c, -0.055)
			if _hash(x, y, 241) > 0.9:
				c = Color(0.44, 0.40, 0.33)
			_px(img, 24, x, y, _jit(c, rng, 0.018))

	# ---- 25 red_cloth（泥污红）----
	for y in TILE:
		for x in TILE:
			var c := Color(0.53, 0.195, 0.165)
			if x % 5 == 0:
				c = _tint(c, -0.065)
			elif x % 5 == 2:
				c = _tint(c, 0.04)
			if _hash(x, y, 251) > 0.9:
				c = Color(0.31, 0.21, 0.19)
			_px(img, 25, x, y, _jit(c, rng, 0.02))

	# ---- 26 scorched：焦土 + 余烬 ----
	rng.seed = 126
	for y in TILE:
		for x in TILE:
			var c := Color(0.135, 0.125, 0.115)
			var h := _hash(x, y, 26)
			if h < 0.22:
				c = Color(0.075, 0.07, 0.065)
			elif h > 0.86:
				c = Color(0.235, 0.205, 0.18)
			if _hash(x, y, 261) > 0.955:
				c = Color(0.66, 0.27, 0.10)
			_px(img, 26, x, y, _jit(c, rng, 0.018))

	# ---- 27 deep_mud：黑亮烂泥 + 积水反光 ----
	rng.seed = 127
	for y in TILE:
		for x in TILE:
			var c := Color(0.155, 0.125, 0.095)
			var h := _hash(x, y, 27)
			if h < 0.26:
				c = Color(0.095, 0.075, 0.06)
			elif h > 0.82:
				c = Color(0.225, 0.19, 0.145)
			if _hash(x / 4, y / 4, 271) > 0.62 and _hash(x, y, 272) > 0.35:
				c = Color(0.21, 0.27, 0.29) if _hash(x, y, 273) > 0.3 else Color(0.30, 0.36, 0.37)
			_px(img, 27, x, y, _jit(c, rng, 0.016))

	# ---- 28 wet_dirt：湿土 + 碎石 ----
	rng.seed = 128
	for y in TILE:
		for x in TILE:
			var c := Color(0.31, 0.24, 0.17)
			var h := _hash(x, y, 28)
			if h < 0.18:
				c = Color(0.225, 0.17, 0.12)
			elif h > 0.86:
				c = Color(0.38, 0.31, 0.23)
			if _hash(x, y, 281) > 0.92:
				c = Color(0.41, 0.385, 0.34)
			elif _hash(x / 3, y / 3, 282) > 0.78:
				c = Color(0.27, 0.225, 0.165)
			_px(img, 28, x, y, _jit(c, rng, 0.022))
	return img


static func build_texture() -> ImageTexture:
	var img := build_image()
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)