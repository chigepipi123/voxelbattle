class_name GunMats
extends RefCounted
## 体素武器像素材质库：16×16 / 32×32 程序化像素贴图 + Nearest 过滤（无外部素材）。
## 所有材质按名字缓存，供 VoxelGunModel 与 WeaponView 复用，不产生平滑塑料感。

const S := 16
const B := 32

static var _tex: Dictionary = {}
static var _mat: Dictionary = {}

## 贴图名 -> [金属度, 粗糙度, UV 重复]
const SPEC := {
	"steel": [0.42, 0.56, 2.0],
	"dark": [0.28, 0.66, 2.0],
	"bright": [0.55, 0.44, 1.5],
	"wood": [0.0, 0.86, 1.4],
	"wood_dark": [0.0, 0.88, 1.4],
	"polymer": [0.02, 0.78, 2.0],
	"olive": [0.12, 0.78, 1.5],
	"brass": [0.62, 0.42, 1.5],
	"rubber": [0.0, 0.94, 2.0],
	"red_hull": [0.05, 0.7, 1.5],
	"sleeve": [0.0, 0.96, 1.3],
	"cuff": [0.0, 0.96, 1.3],
	"skin": [0.0, 0.92, 1.3],
	"rocket": [0.08, 0.8, 1.5],
}

const TXT_RED := "reddot"
const TXT_DARK_RET := "reticle_dark"
const TXT_GLASS := "glass"


static func _hash(x: int, y: int, s: int) -> float:
	var v := sin(float(x) * 12.9898 + float(y) * 78.233 + float(s) * 37.719) * 43758.5453
	return v - floor(v)


static func _clampc(c: Color, v: float) -> Color:
	return Color(clampf(c.r + v, 0.0, 1.0), clampf(c.g + v, 0.0, 1.0), clampf(c.b + v, 0.0, 1.0), 1.0)


static func _noise(base: Color, amp: float, seed_i: int, lo: float = 0.12, hi: float = 0.88, dark: float = 0.13, light: float = 0.11) -> Image:
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_i
	for y in S:
		for x in S:
			var h := _hash(x, y, seed_i)
			var c := base
			if h < lo:
				c = base.darkened(dark)
			elif h > hi:
				c = base.lightened(light)
			img.set_pixel(x, y, _clampc(c, rng.randf_range(-amp, amp)))
	return img


static func _wood(base: Color, seed_i: int, dark: Color) -> Image:
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_i
	for y in S:
		var row_t := (_hash(0, y, seed_i + 3) - 0.5) * 0.16
		for x in S:
			var c := _clampc(base, row_t)
			# 木纹：沿 X 方向的细长纹路与偶尔的深色年轮
			if y % 4 == 1 and _hash(x / 3, y, seed_i + 7) < 0.42:
				c = c.lerp(dark, 0.55)
			elif _hash(x, y, seed_i + 9) > 0.9:
				c = c.lightened(0.1)
			if _hash(x / 4, y, seed_i + 11) < 0.18:
				c = c.darkened(0.12)
			img.set_pixel(x, y, _clampc(c, rng.randf_range(-0.025, 0.025)))
	return img


static func _texture_data(name: String) -> Image:
	match name:
		"steel":
			var img := _noise(Color(0.36, 0.39, 0.44), 0.03, 201)
			for i in 5:
				var y := int(_hash(i, 1, 205) * 15.0)
				var x0 := int(_hash(i, 2, 206) * 12.0)
				for k in 3:
					img.set_pixel(clampi(x0 + k, 0, S - 1), y, Color(0.56, 0.60, 0.66))
			img.set_pixel(3, 12, Color(0.22, 0.24, 0.28))
			img.set_pixel(12, 4, Color(0.22, 0.24, 0.28))
			return img
		"dark":
			var img := _noise(Color(0.17, 0.19, 0.22), 0.025, 211)
			for i in 4:
				img.set_pixel(int(_hash(i, 3, 213) * 15.0), int(_hash(i, 4, 214) * 15.0), Color(0.32, 0.35, 0.39))
			return img
		"bright":
			var img := _noise(Color(0.58, 0.61, 0.66), 0.03, 221)
			for i in 4:
				var y2 := int(_hash(i, 5, 223) * 15.0)
				for x in 4:
					img.set_pixel(clampi(int(_hash(i, 6, 224) * 12.0) + x, 0, 15), y2, Color(0.36, 0.39, 0.44))
			return img
		"wood":
			return _wood(Color(0.46, 0.29, 0.16), 301, Color(0.25, 0.15, 0.08))
		"wood_dark":
			return _wood(Color(0.36, 0.21, 0.11), 311, Color(0.18, 0.10, 0.05))
		"polymer":
			var img := _noise(Color(0.14, 0.155, 0.16), 0.02, 231, 0.16, 0.86, 0.2, 0.14)
			for y in S:
				if y % 2 == 0:
					for x in S:
						if (x + y) % 2 == 0:
							var c := img.get_pixel(x, y)
							img.set_pixel(x, y, _clampc(c, -0.025))
			return img
		"olive":
			var img := _noise(Color(0.33, 0.37, 0.21), 0.03, 241)
			for i in 7:
				var px := int(_hash(i, 1, 243) * 15.0)
				var py := int(_hash(i, 2, 244) * 15.0)
				img.set_pixel(px, py, Color(0.46, 0.50, 0.30))
				img.set_pixel(clampi(px + 1, 0, 15), py, Color(0.22, 0.25, 0.14))
			return img
		"brass":
			var img := _noise(Color(0.80, 0.62, 0.26), 0.025, 251, 0.2, 0.84, 0.16, 0.12)
			for y in S:
				img.set_pixel(3, y, Color(0.94, 0.80, 0.42))
				img.set_pixel(11, y, Color(0.58, 0.42, 0.16))
			return img
		"rubber":
			return _noise(Color(0.075, 0.08, 0.09), 0.015, 261, 0.2, 0.84, 0.22, 0.3)
		"red_hull":
			var img := _noise(Color(0.62, 0.17, 0.13), 0.03, 265)
			for x in S:
				img.set_pixel(x, 2, Color(0.76, 0.26, 0.20))
				img.set_pixel(x, 13, Color(0.42, 0.10, 0.08))
			return img
		"sleeve":
			var img := _noise(Color(0.30, 0.35, 0.19), 0.03, 271, 0.15, 0.85, 0.15, 0.12)
			for y in S:
				for x in S:
					if (x + y * 2) % 4 == 0:
						img.set_pixel(x, y, _clampc(img.get_pixel(x, y), -0.045))
					elif y % 4 == 0:
						img.set_pixel(x, y, _clampc(img.get_pixel(x, y), 0.035))
			return img
		"cuff":
			return _noise(Color(0.19, 0.23, 0.13), 0.025, 281)
		"skin":
			var img := _noise(Color(0.74, 0.54, 0.39), 0.025, 291, 0.14, 0.88, 0.09, 0.08)
			for i in 5:
				img.set_pixel(int(_hash(i, 1, 293) * 15.0), int(_hash(i, 2, 294) * 15.0), Color(0.61, 0.42, 0.30))
			return img
		"rocket":
			var img := _noise(Color(0.40, 0.38, 0.22), 0.03, 321)
			for x in S:
				img.set_pixel(x, 6, Color(0.62, 0.24, 0.16))
				img.set_pixel(x, 7, Color(0.50, 0.18, 0.12))
				img.set_pixel(x, 12, Color(0.24, 0.24, 0.14))
			return img
		"glass":
			var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
			for y in S:
				for x in S:
					var d := (x + y) % 16
					var c := Color(0.16, 0.36, 0.52, 0.72)
					if d < 2:
						c = Color(0.52, 0.78, 0.90, 0.80)
					elif d > 13:
						c = Color(0.09, 0.22, 0.34, 0.76)
					img.set_pixel(x, y, c)
			return img
		"fx_flash":
			return _flash_image()
		"fx_glow":
			return _glow_image()
	return _noise(Color(1, 0, 1), 0.0, 1)


## 32×32 像素枪口焰：白热核心 + 黄橙放射星芒（alpha 为 0 的地方完全透明）
static func _flash_image() -> Image:
	var img := Image.create(B, B, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := 15.5
	for y in B:
		for x in B:
			var dx := absf(float(x) - c)
			var dy := absf(float(y) - c)
			var r := sqrt(dx * dx + dy * dy)
			var ang := atan2(dy, dx)
			var ray := 0.5 + 0.5 * cos(ang * 8.0)
			var ray2 := 0.5 + 0.5 * cos(ang * 4.5 + 0.6)
			var reach := 5.5 + 6.0 * ray + 3.5 * ray2
			if dx < 1.6 and dy < 1.6:
				img.set_pixel(x, y, Color(1.0, 1.0, 0.92, 1.0))
			elif r < reach:
				var t := clampf((r - 2.0) / maxf(reach - 2.0, 0.001), 0.0, 1.0)
				if ray > 0.55 and t < 0.62:
					img.set_pixel(x, y, Color(1.0, 0.86, 0.42, 1.0))
				elif t < 0.55:
					img.set_pixel(x, y, Color(1.0, 0.96, 0.72, 1.0))
				elif t < 0.8:
					img.set_pixel(x, y, Color(1.0, 0.62, 0.22, 0.95))
				else:
					img.set_pixel(x, y, Color(0.95, 0.38, 0.12, 0.85))
	return img


## 16×16 像素辉光（同心方形阶梯衰减）
static func _glow_image() -> Image:
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	for y in S:
		for x in S:
			var dx := absf(float(x) - 7.5)
			var dy := absf(float(y) - 7.5)
			var r := maxf(dx, dy)
			var a := clampf(1.0 - r / 7.5, 0.0, 1.0)
			a = floor(a * 5.0) / 5.0
			img.set_pixel(x, y, Color(1.0, 0.92, 0.74, a))
	return img


static func texture(name: String) -> ImageTexture:
	if _tex.has(name):
		return _tex[name]
	var img := _texture_data(name)
	var t := ImageTexture.create_from_image(img)
	_tex[name] = t
	return t


## 取（缓存的）像素材质。name 见 SPEC；另支持 glass / reddot / reticle_dark / fx_flash / fx_glow。
static func mat(name: String) -> StandardMaterial3D:
	if _mat.has(name):
		return _mat[name]
	var m := StandardMaterial3D.new()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	match name:
		TXT_GLASS:
			m.albedo_texture = texture("glass")
			m.albedo_color = Color(0.85, 0.92, 1.0, 0.92)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		TXT_RED:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(1.0, 0.16, 0.10)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.14, 0.06)
			m.emission_energy_multiplier = 5.0
		TXT_DARK_RET:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = Color(0.03, 0.03, 0.035)
		"fx_flash", "fx_glow":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			m.billboard_keep_scale = true
			m.albedo_texture = texture(name)
			m.albedo_color = Color(1.0, 0.86, 0.62, 1.0) if name == "fx_flash" else Color(1.0, 0.72, 0.42, 0.9)
		_:
			var spec: Array = SPEC.get(name, SPEC["steel"])
			m.albedo_texture = texture(name if SPEC.has(name) else "steel")
			m.metallic = float(spec[0])
			m.roughness = float(spec[1])
			m.metallic_specular = 0.45
			var u: float = float(spec[2])
			m.uv1_scale = Vector3(u, u, u)
	_mat[name] = m
	return m


## 弹壳/枪口焰等特效材质是否已按像素风生成（自测用）
static func tex_size(name: String) -> Vector2i:
	var t := texture(name)
	if t == null:
		return Vector2i.ZERO
	return Vector2i(t.get_width(), t.get_height())
