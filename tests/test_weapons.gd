extends SceneTree
## 武器表现层自测（无头）：godot --headless --path . --script res://tests/test_weapons.gd
## 覆盖 WeaponDB 字段/数值、VoxelGunModel 面数/长度/材质/ADS 对齐、WeaponView 全 API + 事件音效 + 不出画 + ADS 对齐。
## 图集（Xvfb+Vulkan）：godot --path . --rendering-method forward_plus --rendering-driver vulkan --resolution 1280x720 \
##   --script res://tests/test_weapons.gd -- --gallery=sheet|fps|fps2|fps3 --out=/abs/x.png

const IDS := ["ar_ak", "ar_m4", "smg_mp18", "smg_thompson", "rifle_garand", "lmg_mg42", "lmg_lewis", "sniper_kar98", "shotgun_spas", "pistol_m1911", "launcher_rpg"]
const FLOAT_FIELDS := ["damage", "head_mult", "rpm", "reload_time", "ads_fov", "ads_time", "spread_hip", "spread_ads", "recoil_pitch", "recoil_yaw", "recoil_recover", "falloff_start", "falloff_end", "falloff_min", "move_mult", "model_scale"]
const INT_FIELDS := ["mag", "reserve", "pellets"]
const STR_FIELDS := ["id", "name", "name_en", "cls", "era", "fire_mode", "projectile", "scope", "sfx_shot", "desc"]
const VEC_FIELDS := ["hip_pos", "ads_pos"]
const EXPECTED := {
	"ar_ak": {"name": "AK-47", "cls": "ar", "era": "modern", "fire_mode": "auto", "damage": 32.0, "rpm": 600.0, "mag": 30, "reserve": 150, "reload_time": 2.4},
	"ar_m4": {"name": "M4A1", "cls": "ar", "era": "modern", "fire_mode": "auto", "damage": 26.0, "rpm": 800.0, "mag": 30, "reserve": 180, "reload_time": 2.1},
	"smg_mp18": {"name": "MP18", "cls": "smg", "era": "ww1", "fire_mode": "auto", "damage": 24.0, "rpm": 550.0, "mag": 32, "reserve": 160, "reload_time": 2.2},
	"smg_thompson": {"name": "Thompson M1A1", "cls": "smg", "era": "ww2", "fire_mode": "auto", "damage": 25.0, "rpm": 700.0, "mag": 30, "reserve": 150, "reload_time": 2.3},
	"rifle_garand": {"name": "M1 Garand", "cls": "rifle", "era": "ww2", "fire_mode": "semi", "damage": 48.0, "rpm": 300.0, "mag": 8, "reserve": 64, "reload_time": 2.5},
	"lmg_mg42": {"name": "MG42", "cls": "lmg", "era": "ww2", "fire_mode": "auto", "damage": 30.0, "rpm": 900.0, "mag": 75, "reserve": 150, "reload_time": 4.0},
	"lmg_lewis": {"name": "Lewis Gun", "cls": "lmg", "era": "ww1", "fire_mode": "auto", "damage": 34.0, "rpm": 550.0, "mag": 47, "reserve": 141, "reload_time": 3.6},
	"sniper_kar98": {"name": "Kar98k", "cls": "sniper", "era": "ww2", "fire_mode": "bolt", "damage": 95.0, "head_mult": 2.5, "rpm": 45.0, "mag": 5, "reserve": 25, "reload_time": 3.0, "scope": "scope", "ads_fov": 20.0},
	"shotgun_spas": {"name": "SPAS-12", "cls": "shotgun", "era": "modern", "fire_mode": "pump", "damage": 13.0, "pellets": 8, "rpm": 90.0, "mag": 7, "reserve": 35, "reload_time": 3.2},
	"pistol_m1911": {"name": "M1911", "cls": "pistol", "era": "ww1", "fire_mode": "semi", "damage": 28.0, "rpm": 400.0, "mag": 7, "reserve": 49, "reload_time": 1.7},
	"launcher_rpg": {"name": "RPG-7", "cls": "launcher", "era": "modern", "fire_mode": "single", "damage": 120.0, "rpm": 25.0, "mag": 1, "reserve": 4, "reload_time": 3.2, "projectile": "rocket"},
}
const CLS_SET := ["ar", "smg", "rifle", "lmg", "sniper", "shotgun", "pistol", "launcher"]
const ERA_SET := ["ww1", "ww2", "modern"]
const MODE_SET := ["auto", "semi", "bolt", "pump", "single"]
const PROJ_SET := ["hitscan", "rocket"]
const SCOPE_SET := ["none", "reddot", "scope"]
const SFX_SET := ["shot_ak", "shot_m4", "shot_smg", "shot_lmg", "shot_sniper", "shot_shotgun", "shot_pistol", "shot_rpg"]
const VALID_SFX_KEYS := ["mag_out", "mag_in", "bolt", "bolt_close", "pump", "rpg_load"]


class SfxSpy extends Node:
	var calls: Array = []
	func play(sfx_name: String, _pitch: float = 1.0, _vol_db: float = 0.0) -> void:
		calls.append(sfx_name)
	func has(sfx_name: String) -> bool:
		return true


var _fails := 0


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fails += 1
		print("  FAIL ", msg)


func _init() -> void:
	var gm := ""
	var gout := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--gallery="):
			gm = a.trim_prefix("--gallery=")
		elif a.begins_with("--out="):
			gout = a.trim_prefix("--out=")
	if gm != "":
		await _run_gallery(gm, gout)
		return
	await _run_tests()


# ---------------- 无头自测
func _run_tests() -> void:
	print("[test_weapons] ===== 1. WeaponDB =====")
	_check(WeaponDB.WEAPONS.size() == 11, "WEAPONS 应为 11 把，实际 %d" % WeaponDB.WEAPONS.size())
	var ids: Array = WeaponDB.all_ids()
	_check(ids.size() == 11, "all_ids() 应返回 11 个，实际 %d" % ids.size())
	for i in IDS.size():
		_check(i < ids.size() and ids[i] == IDS[i], "all_ids 顺序不符: 期望 %s" % IDS[i])
	for id in IDS:
		_check(WeaponDB.WEAPONS.has(id), "WEAPONS 缺少 " + id)
		var w: Dictionary = WeaponDB.get_weapon(id)
		_check(not w.is_empty(), "get_weapon(%s) 为空" % id)
		for k in FLOAT_FIELDS:
			_check(w.has(k) and typeof(w[k]) == TYPE_FLOAT, "%s 字段 %s 缺失或不是 float" % [id, k])
		for k in INT_FIELDS:
			_check(w.has(k) and typeof(w[k]) == TYPE_INT, "%s 字段 %s 缺失或不是 int" % [id, k])
		for k in STR_FIELDS:
			_check(w.has(k) and typeof(w[k]) == TYPE_STRING and str(w[k]) != "", "%s 字段 %s 缺失或不是非空 String" % [id, k])
		for k in VEC_FIELDS:
			_check(w.has(k) and typeof(w[k]) == TYPE_VECTOR3, "%s 字段 %s 缺失或不是 Vector3" % [id, k])
		# 字段合法性
		_check(w["id"] == id, "%s id 字段不一致" % id)
		_check(w["cls"] in CLS_SET, "%s cls 非法: %s" % [id, w["cls"]])
		_check(w["era"] in ERA_SET, "%s era 非法" % id)
		_check(w["fire_mode"] in MODE_SET, "%s fire_mode 非法" % id)
		_check(w["projectile"] in PROJ_SET, "%s projectile 非法" % id)
		_check(w["scope"] in SCOPE_SET, "%s scope 非法" % id)
		_check(w["sfx_shot"] in SFX_SET, "%s sfx_shot 非法: %s" % [id, w["sfx_shot"]])
		_check(w["damage"] > 0.0 and w["rpm"] > 0.0 and w["mag"] > 0 and w["reserve"] >= 0 and w["pellets"] >= 1, "%s 数值非法" % id)
		_check(w["reload_time"] > 0.5 and w["ads_time"] > 0.05 and w["ads_fov"] >= 15.0 and w["ads_fov"] <= 60.0, "%s 换弹/ADS 参数非法" % id)
		_check(w["spread_ads"] <= w["spread_hip"] and w["falloff_end"] > w["falloff_start"] and w["falloff_min"] > 0.0 and w["falloff_min"] <= 1.0, "%s 散布/衰减非法" % id)
		_check(w["head_mult"] >= 1.0 and w["recoil_recover"] > 0.0 and w["move_mult"] > 0.5 and w["move_mult"] <= 1.2, "%s 倍率/后坐非法" % id)
		_check(w["model_scale"] > 0.4 and w["model_scale"] <= 1.3, "%s model_scale 非法" % id)
		_check(w["hip_pos"].z < -0.2 and w["ads_pos"].z < -0.05, "%s hiP/ads pos 非法" % id)
		for k in EXPECTED[id].keys():
			var ev = EXPECTED[id][k]
			if typeof(ev) == TYPE_FLOAT:
				_check(absf(float(w[k]) - float(ev)) < 0.0001, "%s.%s 期望 %.2f 实际 %.2f" % [id, k, ev, w[k]])
			elif typeof(ev) == TYPE_INT:
				_check(int(w[k]) == int(ev), "%s.%s 期望 %d 实际 %d" % [id, k, ev, w[k]])
			else:
				_check(str(w[k]) == str(ev), "%s.%s 期望 %s 实际 %s" % [id, k, ev, w[k]])
	# get_weapon 应返回副本，未知 id 返回空
	var copy: Dictionary = WeaponDB.get_weapon("ar_ak")
	copy["damage"] = 999.0
	_check(absf(float(WeaponDB.WEAPONS["ar_ak"]["damage"]) - 32.0) < 0.0001, "get_weapon 返回的副本被修改污染了 WEAPONS")
	_check(WeaponDB.get_weapon("no_such_gun").is_empty(), "未知武器 get_weapon 应返回空字典")
	print("[test_weapons] WeaponDB: %d 把，字段与关键数值校验完成" % WeaponDB.WEAPONS.size())

	print("[test_weapons] ===== 2. GunMats / VoxelGunModel =====")
	_check(GunMats.tex_size("steel") == Vector2i(16, 16), "steel 贴图应为 16×16")
	_check(GunMats.tex_size("fx_flash") == Vector2i(32, 32), "fx_flash 贴图应为 32×32")
	for nm in ["steel", "wood", "polymer", "brass", "olive", "skin", "sleeve"]:
		var gm_mat: StandardMaterial3D = GunMats.mat(nm)
		_check(gm_mat.albedo_texture != null, "%s 材质缺少程序化贴图" % nm)
		_check(gm_mat.texture_filter == BaseMaterial3D.TEXTURE_FILTER_NEAREST, "%s 材质未设置 Nearest 过滤" % nm)
	var model_tris := {}
	for id in IDS:
		var m := VoxelGunModel.new()
		root.add_child(m)
		var ret: VoxelGunModel = m.build(id)
		_check(ret == m, "%s build() 应返回自身引用" % id)
		_check(m.weapon_id == id, "%s weapon_id 未记录" % id)
		_check(m.mag != null and m.mag.name == "Mag" and m.mag.get_node_or_null("MagAnim") != null, "%s 缺少 Mag/MagAnim" % id)
		_check(m.bolt != null and m.bolt.name == "Bolt" and m.bolt.get_node_or_null("BoltAnim") != null, "%s 缺少 Bolt/BoltAnim" % id)
		_check(m.trigger != null and m.trigger.name == "Trigger", "%s 缺少 Trigger" % id)
		_check(m.muzzle is Marker3D and m.muzzle.position.distance_to(m.muzzle_pos) < 0.0001, "%s 缺少 Muzzle Marker3D/muzzle_pos" % id)
		_check(m.eject_point is Marker3D, "%s 缺少 EjectPoint" % id)
		var faces := m.get_face_count()
		_check(faces > 100, "%s 面数应 > 100，实际 %d" % [id, faces])
		_check(faces == m.tri_count, "%s tri_count 与 get_face_count() 不一致" % id)
		_check(m.gun_length >= 0.45 and m.gun_length <= 1.15, "%s 枪身长度应在 0.45–1.15，实际 %.3f" % [id, m.gun_length])
		_check(m.sight_local != Vector3.ZERO, "%s sight_local 未设置" % id)
		var arms: Node = m.get_node_or_null("Arms")
		_check(arms != null, "%s 缺少方块手臂 Arms" % id)
		var arm_meshes := 0
		if arms != null:
			for c in arms.get_children():
				if c is MeshInstance3D:
					arm_meshes += 1
		_check(arm_meshes >= 8, "%s 手臂方块过少: %d" % [id, arm_meshes])
		# ADS 对齐一致性：ads_pos = (0,0,-aim_dist) - sight_local * model_scale
		var w: Dictionary = WeaponDB.get_weapon(id)
		var scale_f: float = float(w["model_scale"])
		var exp_ads: Vector3 = Vector3(0.0, 0.0, -float(w["aim_dist"])) - m.sight_local * scale_f
		_check(exp_ads.distance_to(w["ads_pos"]) < 0.002, "%s ads_pos 与 sight_local×model_scale 不一致: 期望 %s 实际 %s" % [id, str(exp_ads), str(w["ads_pos"])])
		model_tris[id] = [m.gun_mesh_count, faces, m.gun_length]
		print("[test_weapons]   %-14s boxes=%3d tris=%4d length=%.3f sight=%s scale=%.2f" % [id, m.gun_mesh_count, faces, m.gun_length, str(m.sight_local), scale_f])
		m.queue_free()
		await process_frame

	print("[test_weapons] ===== 3. WeaponView（先测无 /root/Sfx 时安全调用）=====")
	var view := WeaponView.new()
	view.name = "TestWeaponView"
	root.add_child(view)
	await process_frame
	_check(view.is_inside_tree(), "WeaponView 未入树")
	_check(view.vp != null and view.vp.transparent_bg and view.vp.own_world_3d, "SubViewport 应为透明 + own_world_3d")
	_check(view.cam != null and view.cam.fov >= 50.0 and view.cam.fov <= 55.0, "视图相机 FOV 应在 50–55，实际 %.1f" % (view.cam.fov if view.cam != null else -1.0))
	_check(view.mouse_filter == Control.MOUSE_FILTER_IGNORE, "mouse_filter 应为 IGNORE")
	_check(view.get_parent() == root, "父节点异常")
	_check(view.weapon_id == "ar_ak", "默认应装备 ar_ak，实际 %s" % view.weapon_id)
	# 临时摘除真实 Sfx autoload：先验无 /root/Sfx 安全，再挂 spy
	var real_sfx: Node = root.get_node_or_null("Sfx")
	if real_sfx != null:
		root.remove_child(real_sfx)
	_check(root.get_node_or_null("Sfx") == null, "测试前置：/root/Sfx 应已摘除")
	# 无 Sfx 节点时换弹/检视不应报错
	view.setup("ar_ak", "high")
	view.start_reload(1.0)
	for i in 30:
		view.tick(0.04, Vector3.ZERO, true, Vector2.ZERO)
	_check(view.state == WeaponView.WState.IDLE, "无 Sfx 时换弹未正常结束")
	# 装入 SfxSpy 到 /root/Sfx（此时 /root/Sfx 空闲）
	var spy := SfxSpy.new()
	spy.name = "Sfx"
	root.add_child(spy)
	await process_frame
	var all_seen := {}
	var max_ads_err := 0.0
	for id in IDS:
		var w: Dictionary = WeaponDB.get_weapon(id)
		view.setup(id, "high" if id != "lmg_lewis" else "low")
		_check(view.weapon_id == id and view.model != null and view.model.weapon_id == id, "%s setup 未生效" % id)
		_check(view.state == WeaponView.WState.IDLE, "%s setup 后应 IDLE" % id)
		# --- on_fire ---
		spy.calls.clear()
		view.on_fire()
		_check(view.muzzle_fx != null and view.muzzle_fx.visible, "%s on_fire 后枪口焰未显示" % id)
		if str(w["projectile"]) == "rocket":
			_check(view.back_fx != null and view.back_fx.visible, "RPG on_fire 后尾焰未显示")
			_check(not view.model.mag_anim.visible, "RPG 发射后弹头应隐藏")
		else:
			var any_shell := false
			for n in view._shell_nodes:
				if n.visible:
					any_shell = true
			_check(any_shell, "%s on_fire 未抛出弹壳方块" % id)
		var fired_rig: Vector3 = view.rig.position
		var fired_rot: Vector3 = view.rig.rotation
		view.tick(0.016, Vector3.ZERO, true, Vector2.ZERO)
		_check(view.rig.position.is_finite() and view.rig.rotation.is_finite(), "%s 开火后 rig 变换出现 NaN" % id)
		_check(view.rig.rotation.x != fired_rot.x or view.rig.position.z != fired_rig.z, "%s on_fire 未产生后坐位移" % id)
		for i in 30:
			view.tick(0.02, Vector3.ZERO, true, Vector2.ZERO)
		_check(not view.muzzle_fx.visible, "%s 枪口焰未在 0.6s 内熄灭" % id)
		_check(is_zero_approx(view.flash_light.light_energy), "%s 枪口 OmniLight 未归零" % id)
		# --- start_reload ---
		spy.calls.clear()
		view.start_reload(float(w["reload_time"]))
		_check(view.state == WeaponView.WState.RELOAD, "%s start_reload 未进入 RELOAD" % id)
		var dt := 0.04
		var guard := 0
		var off_center := false
		var max_mag := 0.0
		var max_anim := 0.0
		var max_bolt := 0.0
		while view.state == WeaponView.WState.RELOAD and guard < 400:
			guard += 1
			view.tick(dt, Vector3.ZERO, true, Vector2.ZERO)
			if not _center_visible(view):
				off_center = true
			max_mag = maxf(max_mag, view.model.mag_anim.position.length())
			max_bolt = maxf(max_bolt, view.model.bolt_anim.position.length())
			max_anim = maxf(max_anim, view.anim_root.position.length() + absf(view.anim_root.rotation.x) + absf(view.anim_root.rotation.y))
			if not view.rig.position.is_finite() or not view.anim_root.position.is_finite():
				_check(false, "%s 换弹 tick 出现 NaN" % id)
				break
		_check(max_anim > 0.02, "%s 换弹动画未驱动 AnimRoot 变换 (%.4f)" % [id, max_anim])
		_check(max_mag > 0.015, "%s 换弹动画未驱动 MagAnim (%.4f)" % [id, max_mag])
		if style_needs_bolt(id, w):
			_check(max_bolt > 0.01, "%s 换弹动画未驱动 BoltAnim (%.4f)" % [id, max_bolt])
		_check(view.state == WeaponView.WState.IDLE, "%s 换弹未在 duration 内结束 (guard=%d)" % [id, guard])
		_check(absf(view.action_t) < 0.001, "%s 换弹结束后 action_t 未清零" % id)
		_check(not off_center, "%s 换弹动画中枪身中心跑出画面" % id)
		_check(view.model.mag_anim.visible and view.model.mag_anim.position.length() < 0.001, "%s 换弹结束后弹匣未复位/可见" % id)
		_check(view.model.bolt_anim.position.length() < 0.001, "%s 换弹结束后枪栓未复位" % id)
		_check(not spy.calls.is_empty(), "%s 换弹未触发任何 Sfx" % id)
		for k in spy.calls:
			_check(k in VALID_SFX_KEYS, "%s 换弹触发了未知音效: %s" % [id, k])
			all_seen[k] = true
		var style := str(w.get("reload_style", "mag"))
		if style == "shotgun":
			_check("pump" in spy.calls, "霰弹枪换弹应触发 pump")
		if style == "rpg":
			_check("rpg_load" in spy.calls, "RPG 换弹应触发 rpg_load")
		if style == "mag" or style == "clip":
			_check("mag_out" in spy.calls and "mag_in" in spy.calls, "%s 换弹应触发 mag_out/mag_in" % id)
		# --- play_inspect ---
		view.play_inspect()
		_check(view.state == WeaponView.WState.INSPECT, "%s play_inspect 未进入 INSPECT" % id)
		off_center = false
		guard = 0
		var max_insp := 0.0
		while view.state == WeaponView.WState.INSPECT and guard < 300:
			guard += 1
			view.tick(dt, Vector3.ZERO, true, Vector2.ZERO)
			if not _center_visible(view):
				off_center = true
			max_insp = maxf(max_insp, absf(view.anim_root.rotation.x) + absf(view.anim_root.rotation.y) + absf(view.anim_root.rotation.z))
		_check(view.state == WeaponView.WState.IDLE, "%s 检视未正常结束" % id)
		_check(not off_center, "%s 检视动画中枪身中心跑出画面" % id)
		_check(max_insp > 0.3, "%s 检视动画未驱动 AnimRoot 旋转 (%.3f)" % [id, max_insp])
		# --- set_ads 1.0 / 对齐屏幕中心 ---
		view.set_ads(1.0)
		for i in 30:
			view.tick(0.02, Vector3.ZERO, true, Vector2.ZERO)
		_check(view.ads_t > 0.98, "%s ADS 未平滑到位: %.3f" % [id, view.ads_t])
		var sight_cam: Vector3 = view.model.to_global(view.model.sight_local)
		var target := Vector3(0.0, 0.0, -float(w["aim_dist"]))
		var err: float = sight_cam.distance_to(target)
		max_ads_err = maxf(max_ads_err, err)
		_check(err < 0.012, "%s ADS 瞄具未对齐屏幕中心: %s vs %s (err=%.4f)" % [id, str(sight_cam), str(target), err])
		# 开镜开火
		view.on_fire()
		view.tick(0.016, Vector3.ZERO, true, Vector2.ZERO)
		view.set_ads(0.0)
		for i in 30:
			view.tick(0.02, Vector3.ZERO, true, Vector2.ZERO)
		_check(view.ads_t < 0.02, "%s ADS 未回落到腰射: %.3f" % [id, view.ads_t])
		# --- set_sprint + 移动 Bob + 视角 Sway ---
		view.set_sprint(true)
		for i in 25:
			view.tick(0.02, Vector3(0.0,0.0,-7.0), true, Vector2(0.02,0.0))
		_check(view.sprint_t > 0.8, "%s 冲刺姿态未到位: %.2f" % [id, view.sprint_t])
		_check(view.move_frac > 0.8, "%s 移动量未响应速度: %.2f" % [id, view.move_frac])
		view.set_sprint(false)
		for i in 25:
			view.tick(0.02, Vector3.ZERO, true, Vector2.ZERO)
		_check(view.sprint_t < 0.1, "%s 冲刺姿态未回落: %.2f" % [id, view.sprint_t])
		# --- play_melee ---
		view.play_melee()
		_check(view.state == WeaponView.WState.MELEE, "%s play_melee 未进入 MELEE" % id)
		off_center = false
		guard = 0
		while view.state == WeaponView.WState.MELEE and guard < 100:
			guard += 1
			view.tick(dt, Vector3.ZERO, true, Vector2.ZERO)
			if not _center_visible(view):
				off_center = true
		_check(view.state == WeaponView.WState.IDLE, "%s 近战未正常结束" % id)
		_check(not off_center, "%s 近战动画中枪身中心跑出画面" % id)
		# 开火打断检视
		view.play_inspect()
		view.on_fire()
		_check(view.state == WeaponView.WState.IDLE, "%s 开火应打断检视" % id)
	# 全部换弹音效类型都应出现
	for k in VALID_SFX_KEYS:
		_check(all_seen.has(k), "换弹事件从未触发音效: %s" % k)
	# --- set_weapon 切枪 ---
	for i in IDS.size():
		var a: String = IDS[i]
		var b: String = IDS[(i + 1) % IDS.size()]
		view.setup(a, "high")
		view.set_weapon(b)
		_check(view.weapon_id == b, "set_weapon(%s) 后 weapon_id 应为 %s" % [b, b])
		_check(view.state == WeaponView.WState.EQUIP, "set_weapon 应进入 EQUIP 收起/举枪过渡")
		view.tick(0.02, Vector3.ZERO, true, Vector2.ZERO)
		var g2 := 0
		while view.state == WeaponView.WState.EQUIP and g2 < 100:
			g2 += 1
			view.tick(0.02, Vector3.ZERO, true, Vector2.ZERO)
		_check(view.state == WeaponView.WState.IDLE, "切枪举枪过渡未结束")
		_check(_center_visible(view), "切枪完成后 %s 枪身中心不在画面内" % b)
	# 未知 id 容错
	view.set_weapon("not_a_gun")
	_check(view.weapon_id == "ar_ak", "未知武器 set_weapon 不应改变当前武器")
	view.setup("not_a_gun", "low")
	_check(view.weapon_id == "ar_ak", "未知武器 setup 应回退 ar_ak")
	# 低画质设置
	view.setup("ar_m4", "low")
	_check(view.stretch_shrink == 2 and not view.key_light.shadow_enabled, "low 画质应降低分辨率并关闭阴影")
	view.setup("ar_m4", "high")
	_check(view.stretch_shrink == 1 and view.key_light.shadow_enabled, "high 画质应恢复分辨率与阴影")
	print("[test_weapons] ADS 瞄准最大误差 = %.5f（阈值 0.012）" % max_ads_err)
	# 清理：摘掉 spy，把真实 Sfx autoload 放回 /root
	root.remove_child(spy)
	spy.free()
	if real_sfx != null:
		root.add_child(real_sfx)
	_check(real_sfx == null or root.get_node_or_null("Sfx") == real_sfx, "测试后未恢复 /root/Sfx")
	view.queue_free()
	await process_frame
	await process_frame

	if _fails == 0:
		print("[test_weapons] TEST_WEAPONS PASS (11 把武器全部通过)")
	else:
		print("[test_weapons] TEST_WEAPONS FAIL (%d 项失败)" % _fails)
	quit(0 if _fails == 0 else 1)


## 该枪换弹是否拉动 Bolt（手枪滑套不动）。
func style_needs_bolt(id: String, _w: Dictionary) -> bool:
	return id != "pistol_m1911"


## 枪身中心是否在相机视野内（FOV 55、16:9，带安全边距）。
func _center_visible(view: WeaponView) -> bool:
	var p: Vector3 = view.get_gun_center_camera()
	if not p.is_finite():
		return false
	var d := -p.z
	if d < 0.08:
		return false
	return absf(p.x) <= d * 0.80 and absf(p.y) <= d * 0.46


# ---------------- 可选渲染图集（Xvfb + Vulkan）
func _run_gallery(mode: String, out_path: String) -> void:
	if out_path == "":
		out_path = ProjectSettings.globalize_path("res://shots/weapons/" + ("sheet.png" if mode == "sheet" else "fps_poses.png"))
	if mode == "sheet":
		await _gallery_sheet(out_path)
	else:
		await _gallery_fps(out_path, mode)
	quit(0)


func _gallery_env() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.070, 0.095, 0.130)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.64, 0.70, 0.82)
	env.ambient_light_energy = 0.52
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.06
	return env


func _gallery_lights(parent: Node) -> void:
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.92, 0.82)
	key.light_energy = 2.3
	key.light_specular = 0.7
	key.rotation_degrees = Vector3(-42.0,-34.0,0.0)
	key.shadow_enabled = true
	key.directional_shadow_max_distance = 9.0
	parent.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.58, 0.72, 1.0)
	fill.light_energy = 0.9
	fill.light_specular = 0.3
	fill.rotation_degrees = Vector3(-10.0,58.0,0.0)
	parent.add_child(fill)
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(1.0, 0.72, 0.46)
	rim.light_energy = 1.3
	rim.rotation_degrees = Vector3(-18.0,158.0,0.0)
	parent.add_child(rim)


func _gallery_sheet(out_path: String) -> void:
	var we := WorldEnvironment.new()
	we.environment = _gallery_env()
	root.add_child(we)
	_gallery_lights(root)
	var cam := Camera3D.new()
	cam.fov = 33.0
	cam.position = Vector3(0.0,0.0,3.5)
	cam.current = true
	root.add_child(cam)
	cam.rotation_degrees = Vector3.ZERO
	# 地面
	var floor_mi := MeshInstance3D.new()
	var fbm := BoxMesh.new()
	fbm.size = Vector3(8.0,0.05,2.6)
	floor_mi.mesh = fbm
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.060, 0.080, 0.110)
	fmat.roughness = 0.95
	floor_mi.material_override = fmat
	floor_mi.position = Vector3(0.0,-1.03,0.0)
	root.add_child(floor_mi)
	var rows := [
		[0.64, [["ar_ak", -44.0], ["ar_m4", -44.0], ["smg_mp18", 44.0], ["smg_thompson", -44.0]]],
		[0.0, [["rifle_garand", -44.0], ["sniper_kar98", -44.0], ["lmg_mg42", -44.0], ["lmg_lewis", -44.0]]],
		[-0.64, [["shotgun_spas", -44.0], ["pistol_m1911", -42.0], ["launcher_rpg", -46.0]]],
	]
	var font := Fonts.latin("label", 700)
	for row in rows:
		var y: float = row[0]
		var items: Array = row[1]
		var n := items.size()
		for i in n:
			var id: String = items[i][0]
			var yaw: float = items[i][1]
			var w: Dictionary = WeaponDB.get_weapon(id)
			var x := (float(i) - float(n - 1) * 0.5) * 0.88
			var m := VoxelGunModel.new()
			m.build(id)
			var sc: float = float(w["model_scale"])
			if id == "pistol_m1911":
				sc = 0.95  # 总览图里略放大以便辨认轮廓（游戏内仍为 0.66）
			m.scale = Vector3.ONE * sc
			m.position = Vector3(x, y + 0.045, 0.0)
			m.rotation_degrees = Vector3(0.0, yaw, 0.0)
			var arms: Node = m.get_node_or_null("Arms")
			if arms != null:
				arms.visible = false  # 总览只看枪身轮廓；方块手臂在第一人称图里展示
			root.add_child(m)
			var lb := Label3D.new()
			lb.text = "%s  ·  %s" % [w["name"], w["cls"]]
			lb.font = font
			lb.font_size = 32
			lb.pixel_size = 0.00165
			lb.modulate = Color(1.0, 0.76, 0.42)
			lb.outline_size = 0
			lb.no_depth_test = true
			lb.position = Vector3(x, y - 0.235, 0.2)
			root.add_child(lb)
	var title := Label3D.new()
	title.text = "VOXEL BATTLEFIELD  ·  WEAPON LINEUP (11)"
	title.font = font
	title.font_size = 44
	title.pixel_size = 0.0021
	title.modulate = Color(0.86, 0.92, 0.98)
	title.no_depth_test = true
	title.position = Vector3(0.0,0.90,0.2)
	root.add_child(title)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var err := img.save_png(out_path)
	print("[test_weapons] SHEET saved=", out_path, " err=", err, " size=", img.get_size())


func _gallery_fps(out_path: String, mode: String) -> void:
	# 逻辑 1600×900，每格 500×281；条目：[id, 姿态, ads, 开火, 空闲秒, 换弹秒]
	var presets := {
		"fps": [
			["ar_ak", "腰射 Hip", 0.0, false, 0.4, 0.0],
			["ar_ak", "开镜 ADS", 1.0, false, 0.9, 0.0],
			["ar_ak", "换弹 Reload 1.3s", 0.0, false, 0.0, 1.30],
			["sniper_kar98", "狙击镜 ADS", 1.0, false, 0.9, 0.0],
			["launcher_rpg", "RPG 换弹 1.9s", 0.0, false, 0.0, 1.95],
			["pistol_m1911", "M1911 开镜", 1.0, false, 0.9, 0.0],
		],
		"fps2": [
			["smg_mp18", "腰射 Hip", 0.0, false, 0.4, 0.0],
			["smg_mp18", "开镜 ADS", 1.0, false, 0.9, 0.0],
			["smg_thompson", "开镜 ADS", 1.0, false, 0.9, 0.0],
			["rifle_garand", "开镜 ADS", 1.0, false, 0.9, 0.0],
			["lmg_mg42", "开镜 ADS", 1.0, false, 0.9, 0.0],
			["lmg_lewis", "开镜 ADS", 1.0, false, 0.9, 0.0],
		],
		"fps3": [
			["ar_m4", "开镜 ADS", 1.0, false, 0.9, 0.0],
			["shotgun_spas", "开镜 ADS", 1.0, false, 0.9, 0.0],
			["launcher_rpg", "开镜 ADS", 1.0, false, 0.9, 0.0],
			["shotgun_spas", "腰射 Hip", 0.0, false, 0.4, 0.0],
			["smg_thompson", "腰射 Hip", 0.0, false, 0.4, 0.0],
			["lmg_lewis", "换弹 1.5s", 0.0, false, 0.0, 1.50],
		],
	}
	var cells: Array = presets.get(mode, presets["fps"])
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.070, 0.095, 0.130)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var font := Fonts.latin("label", 600)
	var cw := 500.0
	var ch := 281.0
	for i in cells.size():
		var id: String = cells[i][0]
		var pose_name: String = cells[i][1]
		var ads_v: float = cells[i][2]
		var firing: bool = cells[i][3]
		var idle_t: float = cells[i][4]
		var reload_at: float = cells[i][5]
		var col := i % 3
		var row_i := i / 3
		var px := 16.0 + float(col) * 524.0
		var py := 56.0 + float(row_i) * 432.0
		var view := WeaponView.new()
		layer.add_child(view)
		await process_frame
		view.setup(id, "high")
		view.anchor_left = 0.0
		view.anchor_top = 0.0
		view.anchor_right = 0.0
		view.anchor_bottom = 0.0
		view.position = Vector2(px, py)
		view.size = Vector2(cw, ch)
		view.tick(0.016, Vector3.ZERO, true, Vector2.ZERO)
		if ads_v > 0.0:
			view.set_ads(ads_v)
			for k in 40:
				view.tick(0.02, Vector3.ZERO, true, Vector2.ZERO)
		if firing:
			view.on_fire()
			view.tick(0.016, Vector3.ZERO, true, Vector2.ZERO)
		if reload_at > 0.0:
			var w: Dictionary = WeaponDB.get_weapon(id)
			view.start_reload(float(w["reload_time"]))
			var tt := 0.0
			while tt < reload_at and view.state == WeaponView.WState.RELOAD:
				view.tick(0.02, Vector3.ZERO, true, Vector2.ZERO)
				tt += 0.02
		for k in maxi(1, int(idle_t / 0.02)):
			view.tick(0.02, Vector3.ZERO, true, Vector2.ZERO)
		var lb := Label.new()
		lb.text = "%s  ·  %s" % [WeaponDB.get_weapon(id)["name"], pose_name]
		lb.add_theme_font_override("font", font)
		lb.add_theme_font_size_override("font_size", 24)
		lb.add_theme_color_override("font_color", Color(1.0, 0.78, 0.46))
		lb.position = Vector2(px + 4.0, py - 36.0)
		lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(lb)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var err := img.save_png(out_path)
	print("[test_weapons] FPS saved=", out_path, " err=", err, " size=", img.get_size())
