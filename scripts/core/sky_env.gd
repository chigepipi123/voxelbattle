class_name VoxelSky
extends RefCounted
## 阴郁黄昏的体素战场天空与光照（一战西线阴雨天：厚灰云、低角度暖橙微光、冷灰环境光、浓雾）。
## 仅使用 mobile 渲染器也支持的设置（不启用 SSAO / SSR / 体积雾）。
## 支持运行时切换画质档位：apply_profile(res, quality) 会同步调整天空云层精度、阴影、泛光、雾与辐照贴图。

## 低角度夕阳方向（指向太阳）：西偏南，仰角约 22°，透过云层给场景打暖色侧逆光。
const SUN_DIR := Vector3(-0.58, 0.34, 0.56)

static func sun_direction() -> Vector3:
	return SUN_DIR.normalized()

static func is_mobile_renderer() -> bool:
	return str(RenderingServer.get_current_rendering_method()) == "mobile"

static var force_mobile_profile := false   # 调试用：--mobile-profile 参数强制启用手机档参数（桌面验证用）

static func is_mobile_platform() -> bool:
	return force_mobile_profile or is_mobile_renderer() or OS.has_feature("mobile") or OS.has_feature("android")

## 画质档位参数表（手机/桌面分别调参，目标：手机上先稳帧，再谈画面）。
static func profile_for(quality: String, is_mobile: bool) -> Dictionary:
	var q := quality.to_lower()
	if not (q in ["high", "medium", "low", "fast"]):
		q = "high"
	if q == "fast":
		return {"name": "fast", "scale": 0.5, "shadow": false, "splits": 2, "max_dist": 55.0, "atlas": 512,
			"angular": 0.4, "blur": 0.0, "filter": 0, "glow": false, "fog": false, "radiance": 32, "cloud_low": 1.0,
			"rain": 0, "fire_lights": 0, "particles": 0.2, "far": 170.0, "ssaa": false}
	if is_mobile:
		match q:
			"high":
				return {"name": "high-mobile", "scale": 0.85, "shadow": true, "splits": 2, "max_dist": 95.0, "atlas": 2048,
					"angular": 1.0, "blur": 1.0, "filter": 2, "glow": false, "fog": true, "radiance": 64, "cloud_low": 1.0,
					"rain": 200, "fire_lights": 4, "particles": 0.85, "far": 250.0, "ssaa": false}
			"low":
				return {"name": "low-mobile", "scale": 0.60, "shadow": true, "splits": 2, "max_dist": 64.0, "atlas": 1024,
					"angular": 0.5, "blur": 0.0, "filter": 0, "glow": false, "fog": true, "radiance": 32, "cloud_low": 1.0,
					"rain": 60, "fire_lights": 2, "particles": 0.45, "far": 190.0, "ssaa": false}
			_:
				return {"name": "medium-mobile", "scale": 0.72, "shadow": true, "splits": 2, "max_dist": 82.0, "atlas": 1024,
					"angular": 0.85, "blur": 0.8, "filter": 1, "glow": false, "fog": true, "radiance": 32, "cloud_low": 1.0,
					"rain": 130, "fire_lights": 3, "particles": 0.7, "far": 225.0, "ssaa": false}
	match q:
		"high":
			return {"name": "high", "scale": 1.0, "shadow": true, "splits": 4, "max_dist": 150.0, "atlas": 4096,
				"angular": 2.0, "blur": 2.0, "filter": 3, "glow": true, "fog": true, "radiance": 128, "cloud_low": 0.0,
				"rain": 340, "fire_lights": 99, "particles": 1.0, "far": 340.0, "ssaa": true}
		"low":
			return {"name": "low", "scale": 0.72, "shadow": true, "splits": 2, "max_dist": 80.0, "atlas": 1024,
				"angular": 0.6, "blur": 0.0, "filter": 1, "glow": false, "fog": true, "radiance": 32, "cloud_low": 1.0,
				"rain": 80, "fire_lights": 3, "particles": 0.5, "far": 220.0, "ssaa": false}
		_:
			return {"name": "medium", "scale": 0.85, "shadow": true, "splits": 2, "max_dist": 110.0, "atlas": 2048,
				"angular": 1.2, "blur": 1.2, "filter": 2, "glow": true, "fog": true, "radiance": 64, "cloud_low": 1.0,
				"rain": 220, "fire_lights": 5, "particles": 0.85, "far": 285.0, "ssaa": true}


static func make_sky_material(quality: String = "high") -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/sky.gdshader")
	m.set_shader_parameter("sun_direction", sun_direction())
	# 透过厚云的暗橙夕阳
	m.set_shader_parameter("sun_color", Color(1.0, 0.60, 0.34))
	m.set_shader_parameter("horizon_warm", Color(0.68, 0.48, 0.36))
	m.set_shader_parameter("horizon_cool", Color(0.40, 0.45, 0.50))
	m.set_shader_parameter("mid_color", Color(0.27, 0.32, 0.39))
	m.set_shader_parameter("zenith_color", Color(0.105, 0.14, 0.20))
	m.set_shader_parameter("ground_haze", Color(0.24, 0.27, 0.28))
	# 灰白/铅灰云层
	m.set_shader_parameter("cloud_lit", Color(0.82, 0.76, 0.69))
	m.set_shader_parameter("cloud_shadow", Color(0.225, 0.265, 0.325))
	m.set_shader_parameter("cloud_cover", 0.80)
	m.set_shader_parameter("cloud_scale", 1.05)
	m.set_shader_parameter("cloud_detail", 1.25)
	m.set_shader_parameter("sun_intensity", 3.4)
	m.set_shader_parameter("exposure", 1.0)
	m.set_shader_parameter("horizon_glow", 0.68)
	m.set_shader_parameter("star_amount", 0.0)
	var prof := profile_for(quality, is_mobile_platform())
	m.set_shader_parameter("cloud_low", float(prof["cloud_low"]))
	return m


static func build(parent: Node, quality: String = "high") -> Dictionary:
	var env := Environment.new()
	var sky := Sky.new()
	var mat := make_sky_material(quality)
	sky.sky_material = mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.background_energy_multiplier = 1.0
	# 冷灰蓝天光主导 + 少量天空辐照，保证阴天写实又不过暗
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.58, 0.65, 0.74)
	env.ambient_light_sky_contribution = 0.45
	env.ambient_light_energy = 1.06 if is_mobile_platform() else 0.96
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.12
	env.tonemap_white = 5.0
	env.glow_intensity = 0.28
	env.glow_strength = 1.0
	env.glow_bloom = 0.05
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.glow_hdr_threshold = 0.95
	env.glow_hdr_scale = 2.0
	env.set_glow_level(1, 0.0)
	env.set_glow_level(2, 0.5)
	env.set_glow_level(3, 0.8)
	env.set_glow_level(4, 0.65)
	env.set_glow_level(5, 0.45)
	env.set_glow_level(6, 0.25)
	env.set_glow_level(7, 0.0)
	# 湿润战场的浓雾：灰蓝带泥褐，突出纵深
	env.fog_light_color = Color(0.52, 0.57, 0.60)
	env.fog_light_energy = 0.86
	env.fog_density = 0.0036
	env.fog_sky_affect = 0.45
	env.fog_aerial_perspective = 0.50
	env.fog_sun_scatter = 0.26
	env.ssao_enabled = false
	env.ssr_enabled = false
	env.volumetric_fog_enabled = false
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.02
	env.adjustment_contrast = 1.07
	env.adjustment_saturation = 0.88
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	parent.add_child(we)

	# 低角度暖橙夕阳（柔和长影）
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = Color(1.0, 0.72, 0.48)
	sun.light_energy = 2.35
	sun.light_specular = 0.55
	sun.shadow_bias = 0.06
	sun.shadow_normal_bias = 1.6
	sun.transform = Transform3D(Basis.IDENTITY, Vector3.ZERO).looking_at(-sun_direction(), Vector3.UP)
	parent.add_child(sun)

	# 天光补光：冷灰蓝，压住暖阳的阴影面
	var fill := DirectionalLight3D.new()
	fill.name = "SkyFill"
	fill.light_color = Color(0.56, 0.68, 0.86)
	fill.light_energy = 0.62
	fill.light_specular = 0.12
	fill.shadow_enabled = false
	var d := Vector3(0.35, -0.45, -0.85).normalized()
	fill.transform = Transform3D(Basis.IDENTITY, Vector3.ZERO).looking_at(d, Vector3.UP)
	parent.add_child(fill)
	var res := {"env": we, "env_res": env, "sky": sky, "mat": mat, "sun": sun, "fill": fill}
	var prof := apply_profile(res, quality)
	res["profile"] = prof
	return res


## 运行时应用画质档位（天空/阴影/泛光/雾/辐照）；返回该档位参数（含 3D 缩放/雨量/火光数/视距，由 GameMain 应用）。
static func apply_profile(res: Dictionary, quality: String = "high") -> Dictionary:
	if res.is_empty():
		return profile_for(quality, is_mobile_platform())
	var prof := profile_for(quality, is_mobile_platform())
	var env = res.get("env_res")
	var sky = res.get("sky")
	var mat = res.get("mat")
	var sun = res.get("sun")
	if env != null:
		env.glow_enabled = bool(prof["glow"])
		if bool(prof["glow"]):
			var mob := is_mobile_platform()
			var heavy: bool = str(prof["name"]) == "high"
			env.glow_intensity = 0.34 if heavy and not mob else 0.26
			env.set_glow_level(2, 0.55)
			env.set_glow_level(3, 0.75 if heavy else 0.5)
			env.set_glow_level(4, 0.55 if heavy else 0.25)
			env.set_glow_level(5, 0.30 if heavy else 0.0)
			env.set_glow_level(6, 0.0)
		env.fog_enabled = bool(prof["fog"])
	if sky != null:
		sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
		var rad: int = int(prof["radiance"])
		sky.radiance_size = Sky.RADIANCE_SIZE_32 if rad <= 32 else (Sky.RADIANCE_SIZE_64 if rad <= 64 else Sky.RADIANCE_SIZE_128)
	if mat != null:
		mat.set_shader_parameter("cloud_low", float(prof["cloud_low"]))
	if sun != null:
		sun.shadow_enabled = bool(prof["shadow"])
		sun.shadow_blur = float(prof["blur"])
		sun.light_angular_distance = float(prof["angular"])
		sun.shadow_normal_bias = 1.6 if str(prof["name"]).begins_with("high") else 1.1
		if bool(prof["shadow"]):
			if int(prof["splits"]) >= 4:
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
				sun.directional_shadow_split_1 = 0.08
				sun.directional_shadow_split_2 = 0.22
				sun.directional_shadow_split_3 = 0.52
			else:
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
				sun.directional_shadow_split_1 = 0.18
			sun.directional_shadow_max_distance = float(prof["max_dist"])
			RenderingServer.directional_shadow_atlas_set_size(int(prof["atlas"]), true)
			var qf := int(prof["filter"])
			var sq := RenderingServer.SHADOW_QUALITY_HARD
			if qf >= 3:
				sq = RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM
			elif qf == 2:
				sq = RenderingServer.SHADOW_QUALITY_SOFT_LOW
			elif qf == 1:
				sq = RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW
			RenderingServer.directional_soft_shadow_filter_set_quality(sq)
	return prof