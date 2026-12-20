shader_type sky;
// 写实阴天黄昏天空：Rayleigh 大气渐变 + Mie 前向散射光晕 + 太阳盘（可被云透射削弱）
// + 体积感云层（朝太阳方向密度采样近似自阴影、厚度压暗、逆光银边、地平线融入雾霭）+ 地面雾霭。
// uniform 名称与旧版保持兼容，由 VoxelSky.make_sky_material() 设置。
uniform vec3 sun_direction = vec3(-0.58, 0.34, 0.56);
uniform vec3 sun_color : source_color = vec3(1.0, 0.56, 0.30);
uniform vec3 horizon_warm : source_color = vec3(0.52, 0.37, 0.29);
uniform vec3 horizon_cool : source_color = vec3(0.29, 0.34, 0.39);
uniform vec3 mid_color : source_color = vec3(0.19, 0.235, 0.30);
uniform vec3 zenith_color : source_color = vec3(0.065, 0.09, 0.14);
uniform vec3 ground_haze : source_color = vec3(0.18, 0.20, 0.21);
uniform vec3 cloud_lit : source_color = vec3(0.70, 0.64, 0.58);
uniform vec3 cloud_shadow : source_color = vec3(0.175, 0.205, 0.255);
uniform float cloud_cover = 0.80;
uniform float cloud_scale = 1.05;
uniform float cloud_detail = 1.25;
uniform float sun_intensity = 3.4;
uniform float exposure = 1.0;
uniform float horizon_glow = 0.68;
uniform float star_amount = 0.0;
// 轻量云层开关：0=写实多层云（桌面高画质），1=单 fbm3 廉价云（手机/中低画质，约省 6 倍噪声采样）
uniform float cloud_low = 1.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm4(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 4; i++) {
		v += a * vnoise(p);
		p = rot * p * 2.03 + vec2(17.3, 9.1);
		a *= 0.5;
	}
	return v / 0.9375;
}

float fbm3(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 3; i++) {
		v += a * vnoise(p);
		p = rot * p * 2.03 + vec2(17.3, 9.1);
		a *= 0.5;
	}
	return v / 0.875;
}

// 云场：域扭曲 + 大尺度云团 + 细节层；同时向太阳方向多采一次密度用于估算自阴影/受光面
void cloud_sample(vec2 q, float t, vec2 sun_step, out float f, out float f_sun, out float detail) {
	vec2 warp = vec2(fbm3(q * 0.6 + vec2(t * 0.5, 2.0)), fbm3(q * 0.6 + vec2(7.3, -t * 0.3)));
	vec2 p = q + warp * 1.15 * cloud_detail + vec2(t * 0.8, t * 0.2);
	float n = fbm4(p);
	float n2 = fbm3(q * 2.9 + warp * 0.9 + vec2(t * 1.6, -t * 0.5));
	detail = n2;
	f = n * 0.76 + n2 * 0.24;
	f_sun = fbm4(p + sun_step) * 0.76 + n2 * 0.24;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 sun = normalize(sun_direction);
	float h = dir.y;
	float up = clamp(h, 0.0, 1.0);
	float sun_dot = max(dot(dir, sun), 0.0);

	// ---- 大气垂直渐变（Rayleigh 近似）：天顶深灰蓝 → 中层 → 地平线（向阳偏暖、背阳冷灰）----
	float hz = pow(1.0 - up, 4.0);
	vec3 low = mix(horizon_cool, horizon_warm, pow(clamp(sun_dot * 1.15, 0.0, 1.0), 1.6));
	vec3 sky_col = mix(zenith_color, mid_color, smoothstep(0.0, 0.42, up));
	sky_col = mix(sky_col, low, hz);
	sky_col += vec3(0.010, 0.016, 0.028) * smoothstep(0.30, 0.95, up);

	// ---- Mie 前向散射：太阳周围的宽柔光晕 + 内晕 ----
	float mie_wide = pow(sun_dot, 4.0);
	float mie_mid = pow(sun_dot, 20.0);
	float mie_tight = pow(sun_dot, 110.0);
	float h_att = 0.55 + 0.45 * exp(-abs(h) * 4.0);
	sky_col += sun_color * (mie_wide * 0.11 + mie_mid * 0.22 + mie_tight * 0.48) * horizon_glow * h_att;
	// 低太阳时地平线暖色光带
	float band = exp(-abs(h) * 8.0);
	sky_col += sun_color * band * pow(clamp(sun_dot * 0.9 + 0.1, 0.0, 1.0), 4.0) * 0.26 * horizon_glow;

	// ---- 云层：廉价分支（cloud_low>0.5，手机/中低画质）：单次 fbm3 + 解析明暗，保留阴云层次 ----
	float cloud_a = 0.0;
	if (h > -0.02) {
		vec2 uv = dir.xz / (max(h, 0.0) * 0.75 + 0.16) * 0.42;
		vec2 q = uv * cloud_scale;
		float t = TIME * 0.013;
		if (cloud_low > 0.5) {
			float f = fbm3(q + vec2(t * 0.5, t * 0.15) + vec2(3.1, 7.7));
			float base = 1.0 - cloud_cover;
			float cov = smoothstep(base - 0.04, base + 0.30, f);
			float thickness = clamp((f - base) / 0.36, 0.0, 1.0);
			float lit = clamp((1.0 - thickness * 0.66) * 0.86 + 0.16, 0.0, 1.0);
			vec3 c_shadow = cloud_shadow * mix(1.0, 0.62, thickness);
			vec3 c_lit = cloud_lit * 0.88;
			vec3 c_col = mix(c_shadow, c_lit, lit);
			float forward = pow(clamp(sun_dot * 0.85 + 0.15, 0.0, 1.0), 7.0);
			c_col += sun_color * forward * (1.0 - thickness * 0.55) * 0.62 * horizon_glow;
			float hz_fade = exp(-max(h, 0.0) * 5.0);
			c_col = mix(c_col, mix(low, cloud_shadow, 0.35), hz_fade * 0.50);
			cloud_a = clamp(cov * smoothstep(-0.02, 0.08, h) * 0.94, 0.0, 1.0);
			cloud_a *= 1.0 - 0.32 * exp(-max(h, 0.0) * 11.0);
			sky_col = mix(sky_col, c_col, cloud_a);
		} else {
			vec2 sun_h = normalize(sun.xz + vec2(0.0001));
			float f;
			float f_sun;
			float detail;
			cloud_sample(q, t, sun_h * 0.30 * cloud_scale, f, f_sun, detail);
			float base = 1.0 - cloud_cover;
			float cov = smoothstep(base - 0.04, base + 0.30, f);
			float thickness = clamp((f - base) / 0.36, 0.0, 1.0);
			float occlusion = clamp(0.5 + (f_sun - f) * 2.8, 0.0, 1.0);
			float lit = clamp((1.0 - thickness * 0.72) * (1.0 - occlusion * 0.72) + detail * 0.20, 0.0, 1.0);
			vec3 c_shadow = cloud_shadow * mix(1.0, 0.58, thickness);
			vec3 c_lit = cloud_lit * (0.82 + 0.30 * detail);
			vec3 c_col = mix(c_shadow, c_lit, lit);
			float forward = pow(clamp(sun_dot * 0.85 + 0.15, 0.0, 1.0), 7.0);
			c_col += sun_color * forward * (1.0 - thickness * 0.55) * 0.80 * horizon_glow;
			float hz_fade = exp(-max(h, 0.0) * 5.0);
			c_col = mix(c_col, mix(low, cloud_shadow, 0.35), hz_fade * 0.50);
			cloud_a = clamp(cov * smoothstep(-0.02, 0.08, h) * 0.94, 0.0, 1.0);
			cloud_a *= 1.0 - 0.32 * exp(-max(h, 0.0) * 11.0);
			sky_col = mix(sky_col, c_col, cloud_a);
			float cirrus = smoothstep(0.60, 0.84, fbm3(q * 2.3 + vec2(t * 2.0, 0.0)) * 0.6 + detail * 0.4);
			sky_col = mix(sky_col, cloud_lit * 0.80, cirrus * 0.10 * (1.0 - cloud_a * 0.7));
		}
	}

	// ---- 太阳盘 + 柔和光晕（被云层削弱，透过云层仍可见朦胧亮斑）----
	float disc = smoothstep(0.99980, 0.99993, sun_dot);
	float bloom = pow(sun_dot, 320.0) * 1.9 + pow(sun_dot, 80.0) * 0.42;
	float sun_vis = mix(1.0, 0.34, cloud_a);
	sky_col += sun_color * (disc * sun_intensity + bloom) * sun_vis * smoothstep(-0.02, 0.02, h);

	// ---- 地平线以下：地面雾霭 ----
	vec3 below = mix(low * 0.55, ground_haze, clamp(-h * 5.0, 0.0, 1.0));
	sky_col = mix(sky_col, below, smoothstep(0.01, -0.05, h));

	// ---- 地平线薄雾带 ----
	float haze = exp(-abs(h) * 22.0);
	sky_col = mix(sky_col, low * 0.88 + sun_color * 0.08 * pow(sun_dot, 3.0), haze * 0.42);

	COLOR = sky_col * exposure;
}