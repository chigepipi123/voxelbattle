class_name WeaponDB
extends RefCounted
## 武器数值数据库：11 把真实枪械原型的体素战场参数（纯静态数据，无状态）。
## 字段：
##   id, name, name_en, cls(ar/smg/rifle/lmg/sniper/shotgun/pistol/launcher), era(ww1/ww2/modern)
##   damage, head_mult, rpm, fire_mode(auto/semi/bolt/pump/single), mag, reserve, reload_time
##   ads_fov, ads_time, spread_hip(度), spread_ads(度), recoil_pitch(度), recoil_yaw(度), recoil_recover
##   pellets(默认1), falloff_start(米), falloff_end(米), falloff_min
##   projectile(hitscan/rocket), scope(none/reddot/scope), sfx_shot, move_mult, model_scale
##   hip_pos, ads_pos(相机空间，ADS 时 weapon_root 位置，使瞄具正好落在屏幕中心)
## 扩展字段：aim_dist(ADS 时瞄具距相机距离), hip_rot(腰射欧拉角·度), reload_style, flash_scale, eject
## 说明：ads_pos = Vector3(0, 0, -aim_dist) - sight_local * model_scale（sight_local 见 VoxelGunModel）。

const ADS_CENTER := Vector3(0.0, 0.0, 0.0)

const WEAPONS := {
	# ---------------------------------------------------------------- 突击步枪
	"ar_ak": {
		"id": "ar_ak", "name": "AK-47", "name_en": "AK-47", "cls": "ar", "era": "modern",
		"damage": 32.0, "head_mult": 2.0, "rpm": 600.0, "fire_mode": "auto",
		"mag": 30, "reserve": 150, "reload_time": 2.4,
		"ads_fov": 50.0, "ads_time": 0.24,
		"spread_hip": 1.9, "spread_ads": 0.34,
		"recoil_pitch": 1.65, "recoil_yaw": 0.75, "recoil_recover": 6.0,
		"pellets": 1, "falloff_start": 30.0, "falloff_end": 70.0, "falloff_min": 0.55,
		"projectile": "hitscan", "scope": "none", "sfx_shot": "shot_ak",
		"move_mult": 0.92, "model_scale": 1.0,
		"hip_pos": Vector3(0.205, -0.19, -0.46), "ads_pos": Vector3(0.0, -0.135, -0.105),
		"hip_rot": Vector3(1.5, 8.0, -2.5), "aim_dist": 0.30, "reload_style": "mag", "flash_scale": 1.0, "eject": true,
		"desc": "中距单发威力大、后坐偏大的经典突击步枪；600 RPM，木托 + 弯曲弹匣。",
	},
	"ar_m4": {
		"id": "ar_m4", "name": "M4A1", "name_en": "M4A1 Carbine", "cls": "ar", "era": "modern",
		"damage": 26.0, "head_mult": 2.0, "rpm": 800.0, "fire_mode": "auto",
		"mag": 30, "reserve": 180, "reload_time": 2.1,
		"ads_fov": 50.0, "ads_time": 0.20,
		"spread_hip": 1.5, "spread_ads": 0.24,
		"recoil_pitch": 0.95, "recoil_yaw": 0.40, "recoil_recover": 9.0,
		"pellets": 1, "falloff_start": 28.0, "falloff_end": 70.0, "falloff_min": 0.50,
		"projectile": "hitscan", "scope": "reddot", "sfx_shot": "shot_m4",
		"move_mult": 0.95, "model_scale": 1.0,
		"hip_pos": Vector3(0.205, -0.19, -0.46), "ads_pos": Vector3(0.0, -0.130, -0.240),
		"hip_rot": Vector3(1.5, 8.0, -2.5), "aim_dist": 0.30, "reload_style": "mag", "flash_scale": 0.95, "eject": true,
		"desc": "高射速低后坐的全能卡宾枪；800 RPM，红点瞄具 + 伸缩托 + 直弹匣。",
	},
	# ---------------------------------------------------------------- 冲锋枪
	"smg_mp18": {
		"id": "smg_mp18", "name": "MP18", "name_en": "MP 18", "cls": "smg", "era": "ww1",
		"damage": 24.0, "head_mult": 2.0, "rpm": 550.0, "fire_mode": "auto",
		"mag": 32, "reserve": 160, "reload_time": 2.2,
		"ads_fov": 52.0, "ads_time": 0.20,
		"spread_hip": 1.3, "spread_ads": 0.42,
		"recoil_pitch": 0.80, "recoil_yaw": 0.42, "recoil_recover": 9.5,
		"pellets": 1, "falloff_start": 12.0, "falloff_end": 36.0, "falloff_min": 0.35,
		"projectile": "hitscan", "scope": "none", "sfx_shot": "shot_smg",
		"move_mult": 1.0, "model_scale": 1.0,
		"hip_pos": Vector3(0.215, -0.185, -0.44), "ads_pos": Vector3(0.0, -0.114, -0.140),
		"hip_rot": Vector3(1.5, 8.0, -2.5), "aim_dist": 0.30, "reload_style": "mag", "flash_scale": 0.85, "eject": true,
		"desc": "一战德制冲锋枪，木托 + 侧装蜗牛弹鼓，32 发近战缠斗利器。",
	},
	"smg_thompson": {
		"id": "smg_thompson", "name": "Thompson M1A1", "name_en": "Thompson M1A1", "cls": "smg", "era": "ww2",
		"damage": 25.0, "head_mult": 2.0, "rpm": 700.0, "fire_mode": "auto",
		"mag": 30, "reserve": 150, "reload_time": 2.3,
		"ads_fov": 52.0, "ads_time": 0.20,
		"spread_hip": 1.45, "spread_ads": 0.45,
		"recoil_pitch": 1.0, "recoil_yaw": 0.50, "recoil_recover": 9.0,
		"pellets": 1, "falloff_start": 13.0, "falloff_end": 38.0, "falloff_min": 0.38,
		"projectile": "hitscan", "scope": "none", "sfx_shot": "shot_smg",
		"move_mult": 0.99, "model_scale": 1.0,
		"hip_pos": Vector3(0.215, -0.19, -0.45), "ads_pos": Vector3(0.0, -0.125, -0.130),
		"hip_rot": Vector3(1.5, 8.0, -2.5), "aim_dist": 0.30, "reload_style": "mag", "flash_scale": 0.9, "eject": true,
		"desc": "盒形机匣 + 前握把 + 圆弹鼓，700 RPM 的 .45 泼水近战冲锋枪。",
	},
	# ---------------------------------------------------------------- 半自动步枪
	"rifle_garand": {
		"id": "rifle_garand", "name": "M1 Garand", "name_en": "M1 Garand", "cls": "rifle", "era": "ww2",
		"damage": 48.0, "head_mult": 2.2, "rpm": 300.0, "fire_mode": "semi",
		"mag": 8, "reserve": 64, "reload_time": 2.5,
		"ads_fov": 45.0, "ads_time": 0.24,
		"spread_hip": 2.6, "spread_ads": 0.12,
		"recoil_pitch": 2.2, "recoil_yaw": 0.55, "recoil_recover": 7.0,
		"pellets": 1, "falloff_start": 45.0, "falloff_end": 100.0, "falloff_min": 0.65,
		"projectile": "hitscan", "scope": "none", "sfx_shot": "shot_sniper",
		"move_mult": 0.93, "model_scale": 1.0,
		"hip_pos": Vector3(0.215, -0.195, -0.49), "ads_pos": Vector3(0.0, -0.125, -0.240),
		"hip_rot": Vector3(1.5, 7.5, -2.5), "aim_dist": 0.30, "reload_style": "clip", "flash_scale": 1.1, "eject": true,
		"desc": "8 发漏夹半自动步枪，中距两枪制；换弹时漏夹弹出再压入新夹。",
	},
	# ---------------------------------------------------------------- 轻机枪
	"lmg_mg42": {
		"id": "lmg_mg42", "name": "MG42", "name_en": "MG 42", "cls": "lmg", "era": "ww2",
		"damage": 30.0, "head_mult": 1.8, "rpm": 900.0, "fire_mode": "auto",
		"mag": 75, "reserve": 150, "reload_time": 4.0,
		"ads_fov": 50.0, "ads_time": 0.32,
		"spread_hip": 2.8, "spread_ads": 0.55,
		"recoil_pitch": 1.1, "recoil_yaw": 0.65, "recoil_recover": 9.0,
		"pellets": 1, "falloff_start": 30.0, "falloff_end": 80.0, "falloff_min": 0.55,
		"projectile": "hitscan", "scope": "none", "sfx_shot": "shot_lmg",
		"move_mult": 0.82, "model_scale": 1.0,
		"hip_pos": Vector3(0.225, -0.205, -0.50), "ads_pos": Vector3(0.0, -0.134, -0.160),
		"hip_rot": Vector3(1.5, 7.0, -2.5), "aim_dist": 0.30, "reload_style": "lmg", "flash_scale": 1.2, "eject": true,
		"desc": "900 RPM 的「撕布机」：长枪管 + 两脚架 + 侧挂弹链盒，压制火力核心。",
	},
	"lmg_lewis": {
		"id": "lmg_lewis", "name": "Lewis Gun", "name_en": "Lewis Gun", "cls": "lmg", "era": "ww1",
		"damage": 34.0, "head_mult": 1.8, "rpm": 550.0, "fire_mode": "auto",
		"mag": 47, "reserve": 141, "reload_time": 3.6,
		"ads_fov": 48.0, "ads_time": 0.34,
		"spread_hip": 2.5, "spread_ads": 0.42,
		"recoil_pitch": 1.25, "recoil_yaw": 0.55, "recoil_recover": 8.0,
		"pellets": 1, "falloff_start": 32.0, "falloff_end": 80.0, "falloff_min": 0.58,
		"projectile": "hitscan", "scope": "none", "sfx_shot": "shot_lmg",
		"move_mult": 0.82, "model_scale": 1.0,
		"hip_pos": Vector3(0.225, -0.205, -0.48), "ads_pos": Vector3(0.0, -0.205, -0.145),
		"hip_rot": Vector3(1.5, 7.0, -2.5), "aim_dist": 0.30, "reload_style": "lmg_pan", "flash_scale": 1.15, "eject": true,
		"desc": "粗大散热套筒 + 顶装 47 发圆弹盘，慢速重弹的英制轻机枪。",
	},
	# ---------------------------------------------------------------- 狙击步枪
	"sniper_kar98": {
		"id": "sniper_kar98", "name": "Kar98k", "name_en": "Karabiner 98k", "cls": "sniper", "era": "ww2",
		"damage": 95.0, "head_mult": 2.5, "rpm": 45.0, "fire_mode": "bolt",
		"mag": 5, "reserve": 25, "reload_time": 3.0,
		"ads_fov": 20.0, "ads_time": 0.36,
		"spread_hip": 3.5, "spread_ads": 0.02,
		"recoil_pitch": 3.0, "recoil_yaw": 0.60, "recoil_recover": 5.5,
		"pellets": 1, "falloff_start": 60.0, "falloff_end": 160.0, "falloff_min": 0.80,
		"projectile": "hitscan", "scope": "scope", "sfx_shot": "shot_sniper",
		"move_mult": 0.88, "model_scale": 1.0,
		"hip_pos": Vector3(0.215, -0.20, -0.50), "ads_pos": Vector3(0.0, -0.155, -0.162),
		"hip_rot": Vector3(1.5, 7.5, -2.5), "aim_dist": 0.10, "reload_style": "bolt", "flash_scale": 1.25, "eject": true,
		"desc": "长木托 + 拉栓 + 瞄准镜，栓动 45 RPM，一枪爆头（爆头 ×2.5）。",
	},
	# ---------------------------------------------------------------- 霰弹枪
	"shotgun_spas": {
		"id": "shotgun_spas", "name": "SPAS-12", "name_en": "SPAS-12", "cls": "shotgun", "era": "modern",
		"damage": 13.0, "head_mult": 1.5, "rpm": 90.0, "fire_mode": "pump",
		"mag": 7, "reserve": 35, "reload_time": 3.2,
		"ads_fov": 55.0, "ads_time": 0.22,
		"spread_hip": 4.2, "spread_ads": 3.0,
		"recoil_pitch": 3.2, "recoil_yaw": 0.90, "recoil_recover": 6.0,
		"pellets": 8, "falloff_start": 6.0, "falloff_end": 22.0, "falloff_min": 0.15,
		"projectile": "hitscan", "scope": "none", "sfx_shot": "shot_shotgun",
		"move_mult": 0.95, "model_scale": 1.0,
		"hip_pos": Vector3(0.215, -0.195, -0.48), "ads_pos": Vector3(0.0, -0.121, -0.185),
		"hip_rot": Vector3(1.5, 8.0, -2.5), "aim_dist": 0.30, "reload_style": "shotgun", "flash_scale": 1.5, "eject": true,
		"desc": "8 发弹丸泵动霰弹枪：折叠骨架托 + 泵动护木，近距一枪制。",
	},
	# ---------------------------------------------------------------- 手枪
	"pistol_m1911": {
		"id": "pistol_m1911", "name": "M1911", "name_en": "M1911", "cls": "pistol", "era": "ww1",
		"damage": 28.0, "head_mult": 2.0, "rpm": 400.0, "fire_mode": "semi",
		"mag": 7, "reserve": 49, "reload_time": 1.7,
		"ads_fov": 55.0, "ads_time": 0.16,
		"spread_hip": 1.8, "spread_ads": 0.55,
		"recoil_pitch": 1.8, "recoil_yaw": 0.60, "recoil_recover": 10.0,
		"pellets": 1, "falloff_start": 15.0, "falloff_end": 40.0, "falloff_min": 0.40,
		"projectile": "hitscan", "scope": "none", "sfx_shot": "shot_pistol",
		"move_mult": 1.0, "model_scale": 0.66,
		"hip_pos": Vector3(0.165, -0.155, -0.40), "ads_pos": Vector3(0.0, -0.0924, -0.2932),
		"hip_rot": Vector3(2.0, 5.0, -1.5), "aim_dist": 0.28, "reload_style": "mag", "flash_scale": 0.8, "eject": true,
		"desc": "7 发 .45 副武器，短滑套 + 木握把片，换弹最快的随身手枪。",
	},
	# ---------------------------------------------------------------- 火箭筒
	"launcher_rpg": {
		"id": "launcher_rpg", "name": "RPG-7", "name_en": "RPG-7", "cls": "launcher", "era": "modern",
		"damage": 120.0, "head_mult": 1.0, "rpm": 25.0, "fire_mode": "single",
		"mag": 1, "reserve": 4, "reload_time": 3.2,
		"ads_fov": 55.0, "ads_time": 0.30,
		"spread_hip": 1.2, "spread_ads": 0.15,
		"recoil_pitch": 4.2, "recoil_yaw": 1.0, "recoil_recover": 5.0,
		"pellets": 1, "falloff_start": 80.0, "falloff_end": 200.0, "falloff_min": 0.85,
		"projectile": "rocket", "scope": "none", "sfx_shot": "shot_rpg",
		"move_mult": 0.86, "model_scale": 1.0,
		"hip_pos": Vector3(0.235, -0.205, -0.48), "ads_pos": Vector3(0.0, -0.165, -0.250),
		"hip_rot": Vector3(2.0, 9.0, -3.0), "aim_dist": 0.30, "reload_style": "rpg", "flash_scale": 1.7, "eject": false,
		"desc": "单发 85mm 火箭弹，喇叭尾管 + 外露火箭弹头；伤害 120 并带溅射，换弹 3.2s。",
	},
}


## 取武器数据副本（未知 id 返回空字典）。
static func get_weapon(id: String) -> Dictionary:
	if not WEAPONS.has(id):
		return {}
	return (WEAPONS[id] as Dictionary).duplicate(true)


## 全部武器 id（按数据库定义顺序）。
static func all_ids() -> Array:
	var out: Array = []
	for k in WEAPONS.keys():
		out.append(k)
	return out


## 是否存在该武器。
static func has_weapon(id: String) -> bool:
	return WEAPONS.has(id)
