class_name BotSoldier
extends BattlePlayer
## Bot 士兵：A* 寻路占点 + 索敌/瞄准/连发点射 + 卡住自救 + 按武器控距 + 掩体/医疗/弹药支援 + 突击兵 RPG 反载具。

const CLASS_NAMES := {"assault": "突击兵", "medic": "医疗兵", "support": "支援兵", "scout": "侦察兵"}
const LOADOUTS := {
	"assault": [
		{"primary": "ar_ak", "special": "launcher_rpg", "gadget": ""},
		{"primary": "ar_m4", "special": "launcher_rpg", "gadget": ""},
	],
	"medic": [
		{"primary": "smg_mp18", "special": "", "gadget": "medkit"},
		{"primary": "smg_thompson", "special": "", "gadget": "medkit"},
		{"primary": "rifle_garand", "special": "", "gadget": "medkit"},
	],
	"support": [
		{"primary": "lmg_mg42", "special": "", "gadget": "ammo_box"},
		{"primary": "lmg_lewis", "special": "", "gadget": "ammo_box"},
	],
	"scout": [
		{"primary": "sniper_kar98", "special": "", "gadget": ""},
		{"primary": "shotgun_spas", "special": "", "gadget": ""},
	],
}
const RANGE_BY_CLS := {
	"ar": 48.0, "smg": 27.0, "rifle": 58.0, "lmg": 54.0,
	"sniper": 100.0, "shotgun": 17.0, "pistol": 22.0, "launcher": 42.0,
}

var nav: BotNav = null
var flags: Array = []
var target_flag: FlagPoint = null
var fsm := "advance"
var loadout: Dictionary = {}
var rng := RandomNumberGenerator.new()

var _path := PackedVector2Array()
var _path_idx := 0
var _repath_t := 0.0
var _think_t := 0.0
var _enemy = null
var _veh_enemy = null        # 突击兵 RPG 锁定的敌方载具/巨兽
var _reaction := 0.0
var _burst_on := false
var _burst_t := 0.0
var _strafe_dir := 1.0
var _strafe_t := 0.0
var _aim_err := Vector2.ZERO
var _aim_err_t := 0.0
var _stuck_t := 0.0
var _rpg_hold_t := 0.0
var _heal_check_t := 0.0
var _ammo_check_t := 0.0
var _cover_t := 0.0
var _cover_dir := Vector3.ZERO
var _stand_ang := 0.0
var _slot_bias := 0
var _slot_uid := 1
var _yield_t := 0.0


func setup_bot(p_team: String, p_name: String, p_class: String, p_world: VoxelWorld, p_fx: BattleFx, p_flags: Array, p_nav: BotNav, p_seed: int = 1) -> void:
	setup(p_team, p_name, p_class, true)
	world = p_world
	fx = p_fx
	flags = p_flags
	nav = p_nav
	touch_mode = false
	rng.seed = p_seed
	_slot_bias = absi(p_seed) % 5
	_slot_uid = absi(p_seed) + 1
	# 黄金角分布：每个 Bot 的站位角唯一，即使同队 10+ 人也不会重合
	_stand_ang = fposmod(float(_slot_uid) * 2.399963, TAU)
	var opts: Array = LOADOUTS.get(p_class, LOADOUTS["assault"])
	loadout = (opts[rng.randi() % opts.size()] as Dictionary).duplicate()
	weapon_ctrl = WeaponController.new()
	weapon_ctrl.name = "WeaponController"
	add_child(weapon_ctrl)
	weapon_ctrl.setup(self, null, world, fx)
	weapon_ctrl.set_loadout(str(loadout["primary"]), str(loadout["special"]), str(loadout["gadget"]))
	attach_weapons(null, weapon_ctrl)
	add_soldier_visual()


func reset_ai() -> void:
	_enemy = null
	_veh_enemy = null
	target_flag = null
	_path = PackedVector2Array()
	_path_idx = 0
	_repath_t = 0.0
	_think_t = 0.0
	_reaction = 0.0
	_burst_on = false
	_burst_t = 0.0
	_strafe_t = 0.0
	_stuck_t = 0.0
	_rpg_hold_t = 0.0
	_heal_check_t = 0.0
	_ammo_check_t = 0.0
	_cover_t = 0.0
	_cover_dir = Vector3.ZERO
	fsm = "advance"
	input_move = Vector2.ZERO
	input_fire = false
	input_fire_edge = false
	input_ads = false
	input_jump_edge = false
	input_weapon_cycle = false
	input_weapon_slot = -1
	input_gadget_edge = false


func _physics_process(delta: float) -> void:
	if alive and spawned:
		_ai_think(delta)
	super._physics_process(delta)


func _ai_think(delta: float) -> void:
	_repath_t = maxf(0.0, _repath_t - delta)
	_rpg_hold_t = maxf(0.0, _rpg_hold_t - delta)
	_think_t -= delta
	if _think_t <= 0.0:
		_think_t = 0.16 + rng.randf() * 0.08
		_choose_objective()
		_think_rpg_target()
		if _veh_enemy != null and _can_use_rpg():
			_enemy = null
		else:
			_scan_enemy()
		if _enemy == null and _veh_enemy == null:
			_ensure_path()
	# 清理每帧输入
	input_fire = false
	input_fire_edge = false
	input_ads = false
	input_sprint = false
	input_move = Vector2.ZERO
	input_gadget_edge = false
	input_reload_edge = false
	input_weapon_cycle = false
	input_weapon_slot = -1
	if _cover_t > 0.0:
		_cover_t = maxf(0.0, _cover_t - delta)
	# 兵种辅助行为：医疗兵治疗附近友军 / 支援兵补弹 / 低血量自疗
	_class_support(delta)
	if _enemy != null and (not is_instance_valid(_enemy) or not _enemy.alive or not _enemy.spawned):
		_enemy = null
	if _veh_enemy != null and not _enemy_valid(_veh_enemy):
		_veh_enemy = null
	var rpg_mode: bool = _veh_enemy != null and _can_use_rpg()
	if rpg_mode:
		_rpg_combat(delta)
	elif _enemy != null:
		if _rpg_slot_active():
			input_weapon_slot = 0
		_combat(delta)
	else:
		if _rpg_slot_active():
			input_weapon_slot = 0
		_path_move(delta)
	# 卡住自救：跳 + 重寻路
	if input_move.length() > 0.25:
		var hsp := Vector2(velocity.x, velocity.z).length()
		if hsp < 0.6:
			_stuck_t += delta
			if _stuck_t > 0.45 and is_on_floor():
				input_jump_edge = true
			if _stuck_t > 1.5:
				_stuck_t = 0.0
				_repath_t = 0.0
				_ensure_path()
		else:
			_stuck_t = maxf(0.0, _stuck_t - delta * 1.5)


func _scan_enemy() -> void:
	if weapon_ctrl == null:
		return
	var w: Dictionary = weapon_ctrl.current_weapon()
	if w.is_empty() or str(w.get("projectile", "hitscan")) == "rocket":
		if _enemy != null:
			_enemy = null
		return
	var rng_m := float(RANGE_BY_CLS.get(str(w.get("cls", "ar")), 45.0))
	if weapon_ctrl.get_mag() <= 0 and weapon_ctrl.get_reserve() <= 0:
		rng_m = 22.0
	var space := get_world_3d().direct_space_state
	if space == null:
		return
	var eye := get_aim_origin()
	var best = null
	var best_score := 1.0e9
	for e in get_tree().get_nodes_in_group("soldiers"):
		if e == self or e == null or not is_instance_valid(e):
			continue
		if str(e.get("team")) == team or not e.get("alive") or not e.get("spawned"):
			continue
		var tp: Vector3 = e.global_position + Vector3(0.0, 1.05, 0.0)
		var to := tp - eye
		var dist := to.length()
		if dist > rng_m or dist < 0.5:
			continue
		var q := PhysicsRayQueryParameters3D.create(eye, tp, Layers.WORLD)
		if not space.intersect_ray(q).is_empty():
			continue
		var score := dist
		if e == _enemy:
			score *= 0.8
		if score < best_score:
			best_score = score
			best = e
	if best != _enemy:
		_enemy = best
		if _enemy != null:
			_reaction = rng.randf_range(0.28, 0.52) + (0.22 if class_id == "scout" else 0.0)
			_burst_t = 0.0
			_burst_on = false
			fsm = "combat"
		else:
			fsm = "advance"


func _choose_objective() -> void:
	if flags.is_empty():
		return
	var best: FlagPoint = null
	var best_d := 1.0e9
	var cur_score := 1.0e9
	for f in flags:
		if f == null:
			continue
		var sc := _flag_score(f, _slot_bias)
		if f == target_flag:
			cur_score = sc
		if sc < best_d:
			best_d = sc
			best = f
	if best == null:
		return
	# 迟滞：当前目标仍然不差时不要频繁换目标，避免来回折返
	if target_flag != null and target_flag != best and cur_score <= best_d + 7.0:
		return
	if best != target_flag:
		target_flag = best
		_repath_t = 0.0
		_path = PackedVector2Array()
		_path_idx = 0


func _flag_score(f: FlagPoint, slot: int) -> float:
	## 目标评分（越小越优先）：争夺中/敌方占领优先；己方据点被争夺且近（<55m）时回防；
	## 用 slot 与据点字母做轻微偏置，让同队 Bot 自然分散到不同据点/站位。
	var d := Vector2(f.center.x - global_position.x, f.center.z - global_position.z).length()
	var score := d
	var enemy_adv: bool = f.cap_team != "" and f.cap_team != team
	if f.owner_team == team:
		if f.contested or enemy_adv:
			score = d * 0.45 - 40.0
			if d < 55.0:
				score -= 25.0
		else:
			score += 95.0
	else:
		if f.contested:
			score -= 26.0
		if f.cap_team == team:
			score -= 16.0
		if enemy_adv:
			score -= 10.0
		if f.owner_team == "neutral":
			score -= 5.0
	score += float((slot + f.flag_id.unicode_at(0)) % 5) * 5.0
	return score


func _stand_point() -> Vector3:
	## 据点钟每个 Bot 的站位点（圆内偏移环，半径按编号变化 + 黄金角），避免全队挤在同一点。
	if target_flag == null:
		return global_position
	var r := minf(target_flag.radius * 0.62, 2.0 + float(_slot_uid % 6) * 0.58)
	var a := _stand_ang + float(target_flag.flag_id.unicode_at(0) % 7) * 0.7
	return target_flag.center + Vector3(cos(a) * r, 0.0, sin(a) * r)


## 附近友军（活着的Bot/玩家）的推开向量：<1.6m 线性加权，完全重合时按自身 id 取一个固定方向。
func _neighbor_push() -> Vector3:
	var push := Vector3.ZERO
	var tree := get_tree()
	if tree == null:
		return push
	for s in tree.get_nodes_in_group("soldiers"):
		if s == self or s == null or not is_instance_valid(s):
			continue
		if s is SoldierGhost or not (s is BattlePlayer):
			continue
		if str(s.team) != team:
			continue
		if not bool(s.get("alive")) or not bool(s.get("spawned")):
			continue
		var dx: float = global_position.x - s.global_position.x
		var dz: float = global_position.z - s.global_position.z
		var dy: float = absf(global_position.y - s.global_position.y)
		if dy > 2.2:
			continue
		var d2 := dx * dx + dz * dz
		if d2 < 2.56 and d2 > 0.0004:
			var d := sqrt(d2)
			push += Vector3(dx / d, 0.0, dz / d) * ((1.6 - d) / 1.6)
		elif d2 <= 0.0004:
			var a := fposmod(float(_slot_uid) * 2.399963, TAU)
			push += Vector3(cos(a), 0.0, sin(a))
	return push


func _enemy_valid(e) -> bool:
	if e == null or not is_instance_valid(e):
		return false
	if "alive" in e and not bool(e.alive):
		return false
	if "spawned" in e and not bool(e.spawned):
		return false
	return true


func _can_use_rpg() -> bool:
	if class_id != "assault" or weapon_ctrl == null:
		return false
	if weapon_ctrl.slots.size() < 3:
		return false
	var sd: Dictionary = weapon_ctrl.slots[2]
	return int(sd.get("mag", 0)) + int(sd.get("reserve", 0)) > 0


func _rpg_slot_active() -> bool:
	return weapon_ctrl != null and weapon_ctrl.slots.size() >= 3 and weapon_ctrl.current_slot == 2


func _world_dir_to_move(dirw: Vector3) -> Vector2:
	var local := Basis(Vector3.UP, yaw).inverse() * dirw
	return Vector2(local.x, -local.z).limit_length(1.0)


func _class_support(delta: float) -> void:
	## 医疗兵：自疗 + 靠近治疗附近低血量友军（每 6s 一次，医疗包同时治疗 6m 内友军）。
	## 支援兵：附近友军（或自己）弹匣偏低时使用弹药箱补弹。
	if weapon_ctrl == null:
		return
	_heal_check_t = maxf(0.0, _heal_check_t - delta)
	_ammo_check_t = maxf(0.0, _ammo_check_t - delta)
	if class_id == "medic":
		if health < 45.0 and weapon_ctrl.get_gadget_ready():
			input_gadget_edge = true
			_heal_check_t = 6.0
			return
		if _heal_check_t > 0.0 or not weapon_ctrl.get_gadget_ready():
			return
		for s in get_tree().get_nodes_in_group("soldiers"):
			if s == null or s == self or not is_instance_valid(s) or not s.alive or not s.spawned:
				continue
			if str(s.get("team")) != team:
				continue
			if float(s.get("health")) < 62.0 and s.global_position.distance_to(global_position) <= 6.2:
				input_gadget_edge = true
				_heal_check_t = 6.0
				break
	elif class_id == "support":
		if _ammo_check_t > 0.0 or not weapon_ctrl.get_gadget_ready():
			return
		for s in get_tree().get_nodes_in_group("soldiers"):
			if s == null or not is_instance_valid(s) or not s.alive or not s.spawned:
				continue
			if str(s.get("team")) != team:
				continue
			if s != self and s.global_position.distance_to(global_position) > 6.0:
				continue
			if not ("weapon_ctrl" in s):
				continue
			var wc = s.weapon_ctrl
			if wc == null or not wc.has_method("get_mag"):
				continue
			if int(wc.get_mag()) <= int(float(wc.get_mag_size()) * 0.35):
				input_gadget_edge = true
				_ammo_check_t = 6.0
				break


func _think_rpg_target() -> void:
	## 突击兵：45m 内出现敌方载具/巨兽时锁定为 RPG 目标（优先巨兽/最近）。
	if not _can_use_rpg() or _rpg_hold_t > 0.0:
		_veh_enemy = null
		return
	if _veh_enemy != null and (not _enemy_valid(_veh_enemy) or _veh_enemy.global_position.distance_to(global_position) > 52.0):
		_veh_enemy = null
	var space := get_world_3d().direct_space_state
	if space == null:
		return
	var eye := get_aim_origin()
	var best = null
	var best_score := 1.0e9
	for e in get_tree().get_nodes_in_group("vehicles"):
		if e == null or e == self or not is_instance_valid(e) or not _enemy_valid(e):
			continue
		if AIVehicleUtils.entity_team(e) == team:
			continue
		var ap := AIVehicleUtils.aim_point(e)
		var to := ap - eye
		var dist := to.length()
		if dist > 46.0 or dist < 3.5:
			continue
		if not AIVehicleUtils.has_los(space, eye, ap, [get_rid()], Layers.WORLD):
			continue
		var score := dist
		if e.is_in_group("behemoths"):
			score *= 0.5
		elif e.is_in_group("planes"):
			if dist > 36.0:
				continue
			score *= 1.45
		if e == _veh_enemy:
			score *= 0.8
		if score < best_score:
			best_score = score
			best = e
	if best != _veh_enemy:
		_veh_enemy = best
		if _veh_enemy != null:
			_reaction = rng.randf_range(0.35, 0.6)
			fsm = "rpg"


func _rpg_combat(delta: float) -> void:
	## 反载具射击：切到 RPG 槽，带提前量瞄准，保持 14–38m 距离。
	if weapon_ctrl == null or _veh_enemy == null:
		return
	var eye := get_aim_origin()
	var ap := AIVehicleUtils.aim_point(_veh_enemy)
	var to: Vector3 = ap - eye
	var dist := to.length()
	var tvel := Vector3.ZERO
	if "velocity" in _veh_enemy:
		tvel = _veh_enemy.velocity
	var aim_pos: Vector3 = ap + tvel * (minf(dist, 40.0) / 36.0) * 0.85
	var to_aim := aim_pos - eye
	var want_yaw := atan2(-to_aim.x, -to_aim.z)
	var want_pitch := asin(clampf(to_aim.normalized().y, -1.0, 1.0))
	_aim_err_t -= delta
	if _aim_err_t <= 0.0:
		_aim_err = Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * deg_to_rad(1.3)
		_aim_err_t = rng.randf_range(0.3, 0.6)
	var goal_yaw := want_yaw + _aim_err.x
	var goal_pitch := clampf(want_pitch + _aim_err.y, deg_to_rad(-70.0), deg_to_rad(70.0))
	var dy := wrapf(goal_yaw - yaw, -PI, PI)
	yaw += clampf(dy, -6.5 * delta, 6.5 * delta)
	pitch = lerpf(pitch, goal_pitch, clampf(5.5 * delta, 0.0, 1.0))
	_reaction -= delta
	if weapon_ctrl.current_slot != 2 and not weapon_ctrl.switching:
		input_gadget_edge = true
	_strafe_t -= delta
	if _strafe_t <= 0.0:
		_strafe_dir = -_strafe_dir
		_strafe_t = rng.randf_range(0.6, 1.5)
	if dist < 14.0:
		input_move = Vector2(0.5 * _strafe_dir, -0.8)
	elif dist > 38.0:
		input_move = Vector2(0.3 * _strafe_dir, 0.7)
	else:
		input_move = Vector2(0.5 * _strafe_dir, 0.0)
	if weapon_ctrl.current_slot == 2 and _reaction <= 0.0 and not weapon_ctrl.switching and not weapon_ctrl.reloading:
		var yaw_err := absf(wrapf(want_yaw - yaw, -PI, PI))
		var pitch_err := absf(want_pitch - pitch)
		if yaw_err < deg_to_rad(3.0) and pitch_err < deg_to_rad(3.5) and weapon_ctrl.get_mag() > 0:
			_burst_t -= delta
			if _burst_t <= 0.0:
				input_fire_edge = true
				input_fire = true
				_burst_t = 0.9


func _ensure_path() -> void:
	if target_flag == null or nav == null:
		return
	if _repath_t > 0.0 and _path.size() > 0:
		return
	_repath_t = rng.randf_range(2.2, 3.6)
	_path = nav.find_path(global_position, _stand_point())
	_path_idx = 0
	while _path_idx < _path.size():
		var wp: Vector2 = _path[_path_idx]
		if Vector2(wp.x - global_position.x, wp.y - global_position.z).length() >= 2.0:
			break
		_path_idx += 1


func _path_move(delta: float) -> void:
	if target_flag == null:
		return
	var sp := _stand_point()
	var to_sp := Vector3(sp.x - global_position.x, 0.0, sp.z - global_position.z)
	var inside := target_flag.is_inside(global_position)
	var push := _neighbor_push()
	var crowded := push.length() > 0.06
	# 被挤占：连续 0.45s 有人在站位点旁 → 让位到下一个环位并重寻路
	if inside and to_sp.length() < 2.2 and crowded:
		_yield_t += delta
		if _yield_t > 0.45:
			_yield_t = 0.0
			_stand_ang = fposmod(_stand_ang + 2.399963, TAU)
			_repath_t = 0.0
			_ensure_path()
			sp = _stand_point()
			to_sp = Vector3(sp.x - global_position.x, 0.0, sp.z - global_position.z)
	else:
		_yield_t = 0.0
	# 到达自己的站位点且周围没人 → 停下面向据点中心（绝不在拥挤处原地扎堆）
	if inside and to_sp.length() < 0.9 and not crowded:
		var fy := atan2(-(target_flag.center.x - global_position.x), -(target_flag.center.z - global_position.z))
		yaw = lerp_angle(yaw, fy, clampf(4.0 * delta, 0.0, 1.0))
		pitch = lerpf(pitch, 0.0, clampf(4.0 * delta, 0.0, 1.0))
		input_move = Vector2.ZERO
		return
	var dirw := Vector3.ZERO
	if _path.size() > 0 and _path_idx < _path.size():
		var wp: Vector2 = _path[_path_idx]
		var to_wp := Vector3(wp.x - global_position.x, 0.0, wp.y - global_position.z)
		if to_wp.length() < 1.35:
			_path_idx += 1
			return
		dirw = to_wp.normalized()
		if _path_idx >= _path.size() - 1 and to_sp.length() < 6.0:
			dirw = to_sp.normalized()
	else:
		if to_sp.length() < 0.9 and not crowded:
			return
		dirw = to_sp.normalized() if to_sp.length() > 0.05 else Vector3.ZERO
	# 友军避让：移动中把推开向量混入方向（同一路径上的 Bot 会自动错开）
	if push.length() > 0.05:
		dirw = (dirw + push * 2.0).normalized()
	if dirw.length() < 0.01:
		return
	var want_yaw := atan2(-dirw.x, -dirw.z)
	yaw = lerp_angle(yaw, want_yaw, clampf(7.0 * delta, 0.0, 1.0))
	pitch = lerpf(pitch, 0.0, clampf(3.5 * delta, 0.0, 1.0))
	var b := Basis(Vector3.UP, yaw)
	var local := b.inverse() * dirw
	input_move = Vector2(local.x, -local.z).limit_length(1.0)
	input_sprint = true


func _combat(delta: float) -> void:
	if weapon_ctrl == null:
		return
	var w: Dictionary = weapon_ctrl.current_weapon()
	if w.is_empty():
		return
	var eye := get_aim_origin()
	var target_pos: Vector3 = _enemy.global_position + Vector3(0.0, 1.02, 0.0)
	var to: Vector3 = target_pos - eye
	var dist := to.length()
	var want_yaw := atan2(-to.x, -to.z)
	var want_pitch := asin(clampf(to.normalized().y, -1.0, 1.0))
	_aim_err_t -= delta
	if _aim_err_t <= 0.0:
		var err_deg := 2.4
		if class_id == "scout":
			err_deg = 1.7
		elif class_id == "support":
			err_deg = 2.9
		_aim_err = Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * deg_to_rad(err_deg)
		_aim_err_t = rng.randf_range(0.35, 0.8)
	var goal_yaw := want_yaw + _aim_err.x
	var goal_pitch := clampf(want_pitch + _aim_err.y, deg_to_rad(-80.0), deg_to_rad(80.0))
	var dy := wrapf(goal_yaw - yaw, -PI, PI)
	yaw += clampf(dy, -6.5 * delta, 6.5 * delta)
	pitch = lerpf(pitch, goal_pitch, clampf(5.5 * delta, 0.0, 1.0))
	_reaction -= delta
	var yaw_err := absf(wrapf(want_yaw - yaw, -PI, PI))
	var pitch_err := absf(want_pitch - pitch)
	var aligned := yaw_err < deg_to_rad(4.5) and pitch_err < deg_to_rad(5.0)
	if _reaction <= 0.0 and aligned and not weapon_ctrl.switching and not weapon_ctrl.reloading:
		var fm := str(w.get("fire_mode", "auto"))
		if fm == "auto":
			if _burst_on:
				input_fire = true
				_burst_t -= delta
				if _burst_t <= 0.0:
					_burst_on = false
					_burst_t = rng.randf_range(0.18, 0.42)
			else:
				_burst_t -= delta
				if _burst_t <= 0.0:
					_burst_on = true
					_burst_t = rng.randf_range(0.25, 0.6)
		else:
			_burst_t -= delta
			if _burst_t <= 0.0:
				input_fire_edge = true
				input_fire = true
				_burst_t = maxf(60.0 / maxf(float(w.get("rpm", 300.0)), 1.0), 0.1) + 0.06
	# 走位：按武器类型控制交战距离；换弹 / 低血量时后撤找掩体
	_strafe_t -= delta
	if _strafe_t <= 0.0:
		_strafe_dir = -_strafe_dir
		_strafe_t = rng.randf_range(0.5, 1.4)
	var low_hp: bool = health < 40.0
	if low_hp or weapon_ctrl.reloading or weapon_ctrl.switching:
		var to_enemy := Vector3(_enemy.global_position.x - global_position.x, 0.0, _enemy.global_position.z - global_position.z)
		var dir_enemy := to_enemy.normalized() if to_enemy.length() > 0.1 else Vector3.FORWARD
		if _cover_t <= 0.0:
			_cover_t = 0.55
			_cover_dir = _pick_cover_dir(target_pos, dir_enemy)
		var wd := _cover_dir if _cover_dir.length() > 0.1 else (-dir_enemy + dir_enemy.cross(Vector3.UP) * _strafe_dir * 0.8)
		input_move = _world_dir_to_move(wd.normalized())
	else:
		match str(w.get("cls", "ar")):
			"shotgun":
				if dist > 9.5:
					input_move = Vector2(0.25 * _strafe_dir, 1.0)
				elif dist > 5.5:
					input_move = Vector2(0.45 * _strafe_dir, 0.55)
				else:
					input_move = Vector2(0.9 * _strafe_dir, 0.0)
			"smg":
				if dist > 19.0:
					input_move = Vector2(0.3 * _strafe_dir, 0.95)
				elif dist < 7.0:
					input_move = Vector2(0.7 * _strafe_dir, -0.7)
				else:
					input_move = Vector2(0.85 * _strafe_dir, 0.0)
			"ar", "rifle":
				if dist > 33.0:
					input_move = Vector2(0.3 * _strafe_dir, 0.9)
				elif dist < 13.0:
					input_move = Vector2(0.75 * _strafe_dir, -0.65)
				else:
					input_move = Vector2(0.7 * _strafe_dir, 0.0)
			"lmg":
				if dist > 43.0:
					input_move = Vector2(0.25 * _strafe_dir, 0.75)
				elif dist < 18.0:
					input_move = Vector2(0.7 * _strafe_dir, -0.6)
				else:
					input_move = Vector2(0.5 * _strafe_dir, 0.0)
			"sniper":
				if dist < 32.0:
					input_move = Vector2(0.55 * _strafe_dir, -0.95)
				elif dist > 62.0:
					input_move = Vector2(0.2 * _strafe_dir, 0.55)
				else:
					input_move = Vector2(0.2 * _strafe_dir, 0.0)
			_:
				if dist < 10.0:
					input_move = Vector2(0.7 * _strafe_dir, -0.5)
				elif dist > 28.0:
					input_move = Vector2(0.35 * _strafe_dir, 0.65)
				else:
					input_move = Vector2(0.65 * _strafe_dir, 0.0)
	# 主武器彻底没弹药时切副武器
	if weapon_ctrl.current_slot == 0 and not weapon_ctrl.reloading and weapon_ctrl.get_mag() <= 0 and weapon_ctrl.get_reserve() <= 0:
		input_weapon_cycle = true


func _pick_cover_dir(target_pos: Vector3, dir_enemy: Vector3) -> Vector3:
	## 低血量/换弹时的掩体方向：依次尝试侧后/正后等 4m 落点，优先能挡住敌方视线的方向。
	var space := get_world_3d().direct_space_state
	if space == null:
		return Vector3.ZERO
	var side := dir_enemy.cross(Vector3.UP).normalized() * _strafe_dir
	var cands := [
		(-dir_enemy + side * 0.85).normalized(),
		(-dir_enemy - side * 0.85).normalized(),
		(-dir_enemy).normalized(),
		(side - dir_enemy * 0.25).normalized(),
		(-side - dir_enemy * 0.25).normalized(),
	]
	var feet := global_position + Vector3(0.0, 0.9, 0.0)
	var first_free := Vector3.ZERO
	for c in cands:
		var probe: Vector3 = feet + c * 4.0
		var q_move := PhysicsRayQueryParameters3D.create(feet, probe, Layers.WORLD)
		if not space.intersect_ray(q_move).is_empty():
			continue
		var q_ground := PhysicsRayQueryParameters3D.create(probe + Vector3(0.0, 2.4, 0.0), probe + Vector3(0.0, -1.5, 0.0), Layers.WORLD)
		if space.intersect_ray(q_ground).is_empty():
			continue
		if first_free == Vector3.ZERO:
			first_free = c
		var q_los := PhysicsRayQueryParameters3D.create(target_pos, probe + Vector3(0.0, 0.6, 0.0), Layers.WORLD)
		if not space.intersect_ray(q_los).is_empty():
			return c
	if first_free != Vector3.ZERO:
		return first_free
	return (-dir_enemy + side * 0.6).normalized()
