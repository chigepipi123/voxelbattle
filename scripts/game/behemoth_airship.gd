class_name BehemothAirship
extends CharacterBody3D
## 战争巨兽 · 齐柏林飞艇 L30：大型体素飞艇（分段气囊 + 吊舱 + 引擎舱螺旋桨 + 尾翼十字 + 队色带 + 名牌）。
## 从地图西侧边缘缓慢飞入战场上空并绕大圈（半径 58m，高度 34m）；5 座自动机枪炮塔 + 每 5-7s 投弹；被击毁时连续爆炸 + 下坠燃烧消失。
## remote_mode=true 时仅供联机客户端做远端显示/死亡特效（位置由主机同步，不参与伤害/AI）。

signal destroyed(behemoth, attacker, weapon_id)

const MAX_HEALTH := 2600.0
const ENVELOPE_R := 5.0
const ALTITUDE := 34.0
const SPEED := 2.2
const ORBIT_R := 58.0
const ORBIT_CENTER := Vector2(96.0, 96.0)
const TURRET_RANGE := 65.0
const TURRET_COUNT := 5
const BOMB_RADIUS := 4.0
const BOMB_DAMAGE := 70.0
const TEAM_COLORS := {"blue": Color(0.22, 0.46, 0.90), "red": Color(0.86, 0.25, 0.18)}
const TEAM_NAMES := {"blue": "英军", "red": "德军"}
const ENV_BASE := Color(0.47, 0.51, 0.41)
const ENV_HIT := Color(0.74, 0.62, 0.42)

var team := "blue"
var display_name := "齐柏林飞艇 L30"
var alive := true
var health := MAX_HEALTH
var max_health := MAX_HEALTH
var world: VoxelWorld = null
var fx: BattleFx = null
var game = null
var kills := 0
var remote_mode := false
var combat_enabled := true
var damage_taken := 0.0
var shots_fired := 0
var bombs_dropped := 0
var flight_state := "ingress"

var _yaw := -PI * 0.5
var _alt := ALTITUDE
var _orbit_ang := PI
var _orbit_dir := 1.0
var _t := 0.0
var _hull_mat: StandardMaterial3D = null
var _props: Array = []
var _turrets: Array = []
var _threats: Array = []
var _threat_t := 0.0
var _bomb_cd := 4.0
var _hit_flash := 0.0
var _flashing := false
var _dying := false
var _dying_t := 0.0
var _dying_boom_t := 0.0
var _last_hit_weapon := ""
var _last_hit_by = null
var _initialized := false


func _ready() -> void:
	if _initialized:
		return
	_initialized = true
	collision_layer = Layers.VEHICLE
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(11.0, 15.0, 45.0)
	cs.shape = shape
	cs.position = Vector3(0.0, -0.5, 0.0)
	add_child(cs)
	add_to_group("vehicles")
	add_to_group("behemoths")
	_build_model()


func _team_color() -> Color:
	return TEAM_COLORS.get(team, Color(0.6, 0.6, 0.6))


func _build_model() -> void:
	## 气囊：11 段椭圆剖面方块 + 深色分段棱纹 + 队色标志带
	var tc := _team_color()
	var rib_col := Color(0.30, 0.34, 0.28)
	_hull_mat = StandardMaterial3D.new()
	_hull_mat.albedo_color = ENV_BASE
	_hull_mat.roughness = 0.88
	_hull_mat.metallic = 0.05
	var alt_mat := StandardMaterial3D.new()
	alt_mat.albedo_color = Color(0.53, 0.56, 0.46)
	alt_mat.roughness = 0.88
	var zs := [-22.0, -18.0, -13.6, -8.8, -4.0, 0.8, 5.6, 10.4, 14.8, 18.8, 22.2]
	var prof := [0.34, 0.66, 0.85, 0.95, 1.0, 1.0, 0.985, 0.91, 0.76, 0.54, 0.3]
	for i in zs.size():
		var r: float = ENVELOPE_R * float(prof[i])
		var z0: float = float(zs[i]) - (2.6 if i == 0 else 0.0)
		var z1: float = float(zs[i]) + (2.6 if i == zs.size() - 1 else 0.0)
		var seg_len: float = z1 - z0
		var seg := AIVehicleUtils.add_box(self, Vector3(r * 2.0, r * 2.0, seg_len), Vector3(0.0, 0.0, float(zs[i])), ENV_BASE, 0.88, 0.05)
		seg.material_override = _hull_mat if i % 2 == 0 else alt_mat
		if i > 0:
			var pr: float = ENVELOPE_R * float(prof[i - 1])
			var rr: float = maxf((r + pr) * 0.5, 1.2)
			var bz: float = (float(zs[i]) + float(zs[i - 1])) * 0.5
			AIVehicleUtils.add_box(self, Vector3(rr * 2.0 + 0.42, rr * 2.0 + 0.42, 0.34), Vector3(0.0, 0.0, bz), rib_col, 0.8, 0.15)
	# 队色标志带（气囊中前部两圈 + 尾部）
	for zb in [10.4, 14.8]:
		var idx := zs.find(zb)
		var rb: float = ENVELOPE_R * float(prof[idx]) + 0.16
		AIVehicleUtils.add_box(self, Vector3(rb * 2.0, rb * 2.0, 0.85), Vector3(0.0, 0.0, zb), tc, 0.75, 0.05)
	# 艇首系留锥
	AIVehicleUtils.add_box(self, Vector3(2.1, 2.1, 1.5), Vector3(0.0, 0.0, -25.0), rib_col, 0.7, 0.3)
	AIVehicleUtils.add_box(self, Vector3(0.9, 0.9, 1.3), Vector3(0.0, 0.0, -26.2), Color(0.24, 0.26, 0.25), 0.6, 0.5)
	# 下部吊舱
	var steel := Color(0.30, 0.33, 0.34)
	var dark := Color(0.15, 0.17, 0.17)
	AIVehicleUtils.add_box(self, Vector3(2.9, 2.3, 12.6), Vector3(0.0, -6.3, 0.8), steel, 0.7, 0.35)
	AIVehicleUtils.add_box(self, Vector3(2.1, 0.8, 15.4), Vector3(0.0, -7.75, 0.8), dark, 0.8, 0.2)
	AIVehicleUtils.add_box(self, Vector3(1.9, 1.45, 1.7), Vector3(0.0, -6.0, -6.3), steel, 0.7, 0.35)
	for sx in [-1.52, 1.52]:
		for k in 6:
			AIVehicleUtils.add_box(self, Vector3(0.12, 0.52, 0.78), Vector3(sx, -6.15, -3.4 + float(k) * 1.65), Color(0.68, 0.77, 0.80), 0.25, 0.1)
	for sx in [-1.05, 1.05]:
		for sz in [-4.0, -0.5, 4.4]:
			AIVehicleUtils.add_box(self, Vector3(0.3, 2.0, 0.55), Vector3(sx, -4.5, sz), dark, 0.8, 0.2)
	# 4 个引擎舱 + 旋转螺旋桨
	var pods := [Vector3(-6.7, -0.7, -8.0), Vector3(6.7, -0.7, -8.0), Vector3(-6.7, -0.7, 6.0), Vector3(6.7, -0.7, 6.0)]
	for pp in pods:
		var pv: Vector3 = pp
		AIVehicleUtils.add_box(self, Vector3(1.15, 1.15, 2.9), pv, steel, 0.6, 0.45)
		AIVehicleUtils.add_box(self, Vector3(1.7, 0.3, 0.75), Vector3(signf(pv.x) * 5.75, pv.y, pv.z), dark, 0.8, 0.2)
		var prop := Node3D.new()
		prop.position = Vector3(pv.x, pv.y, pv.z + 1.65)
		add_child(prop)
		AIVehicleUtils.add_box(prop, Vector3(0.16, 2.3, 0.1), Vector3.ZERO, dark)
		AIVehicleUtils.add_box(prop, Vector3(2.3, 0.16, 0.1), Vector3.ZERO, dark)
		AIVehicleUtils.add_box(prop, Vector3(0.36, 0.36, 0.28), Vector3.ZERO, steel, 0.6, 0.5)
		_props.append(prop)
	# 尾翼十字 + 队色翼尖
	AIVehicleUtils.add_box(self, Vector3(0.34, 4.8, 3.5), Vector3(0.0, 6.3, 22.2), rib_col, 0.8, 0.15)
	AIVehicleUtils.add_box(self, Vector3(0.38, 1.0, 3.5), Vector3(0.0, 9.1, 22.2), tc, 0.75, 0.1)
	AIVehicleUtils.add_box(self, Vector3(0.34, 3.9, 3.5), Vector3(0.0, -6.2, 22.2), rib_col, 0.8, 0.15)
	AIVehicleUtils.add_box(self, Vector3(0.38, 0.9, 3.5), Vector3(0.0, -8.5, 22.2), tc, 0.75, 0.1)
	for sx in [-6.4, 6.4]:
		AIVehicleUtils.add_box(self, Vector3(4.3, 0.34, 3.5), Vector3(sx, 0.2, 22.2), rib_col, 0.8, 0.15)
		AIVehicleUtils.add_box(self, Vector3(0.95, 0.38, 3.5), Vector3(sx + signf(sx) * 2.3, 0.2, 22.2), tc, 0.75, 0.1)
	# 5 座炮塔（可旋转小模型）
	var tpos := [Vector3(0.0, 5.55, -12.0), Vector3(0.0, 5.85, 5.2), Vector3(-4.65, 0.2, 2.0), Vector3(4.65, 0.2, 2.0), Vector3(0.0, -8.5, 3.6)]
	for tp in tpos:
		var tn := Node3D.new()
		tn.position = tp
		add_child(tn)
		AIVehicleUtils.add_box(tn, Vector3(0.86, 0.36, 0.86), Vector3.ZERO, dark, 0.8, 0.3)
		AIVehicleUtils.add_box(tn, Vector3(0.13, 0.13, 1.05), Vector3(-0.17, 0.14, -0.7), steel, 0.5, 0.6)
		AIVehicleUtils.add_box(tn, Vector3(0.13, 0.13, 1.05), Vector3(0.17, 0.14, -0.7), steel, 0.5, 0.6)
		var mz := Node3D.new()
		mz.position = Vector3(0.0, 0.14, -1.3)
		tn.add_child(mz)
		_turrets.append({"node": tn, "muzzle": mz, "target": null, "cd": randf_range(0.0, 0.5), "scan_cd": randf_range(0.1, 0.8), "yaw": 0.0})
	# 名字牌（Label3D，队色，始终可见）
	var lbl := Label3D.new()
	lbl.name = "NameLabel"
	lbl.text = "齐柏林飞艇 L30"
	lbl.font_size = 96
	lbl.pixel_size = 0.028
	lbl.position = Vector3(0.0, 12.6, 0.0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = tc.lightened(0.35)
	lbl.outline_size = 26
	lbl.outline_modulate = Color(0.04, 0.05, 0.06)
	lbl.shaded = false
	lbl.no_depth_test = true
	add_child(lbl)
	var sub := Label3D.new()
	sub.name = "TeamLabel"
	sub.text = "%s · 战争巨兽" % str(TEAM_NAMES.get(team, team))
	sub.font_size = 56
	sub.pixel_size = 0.028
	sub.position = Vector3(0.0, 10.2, 0.0)
	sub.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sub.modulate = Color(0.96, 0.96, 0.94)
	sub.outline_size = 22
	sub.outline_modulate = Color(0.04, 0.05, 0.06)
	sub.shaded = false
	sub.no_depth_test = true
	add_child(sub)


func set_spawn(pos: Vector3, yaw_in: float = -PI * 0.5, orbit_immediate: bool = false) -> void:
	# 高度自适应：取环线上若干点地形的最高值 + 12m，避免新地图高地穿模
	var max_t := _terrain_y(ORBIT_CENTER.x, ORBIT_CENTER.y)
	for k in 8:
		var a := TAU * float(k) / 8.0
		max_t = maxf(max_t, _terrain_y(ORBIT_CENTER.x + cos(a) * ORBIT_R, ORBIT_CENTER.y + sin(a) * ORBIT_R))
	_alt = maxf(ALTITUDE, max_t + 12.0)
	global_position = Vector3(pos.x, maxf(pos.y, _alt), pos.z)
	_yaw = yaw_in
	_orbit_dir = 1.0
	health = max_health
	alive = true
	damage_taken = 0.0
	shots_fired = 0
	bombs_dropped = 0
	kills = 0
	visible = true
	collision_layer = Layers.VEHICLE
	velocity = Vector3.ZERO
	_dying = false
	_dying_t = 0.0
	_dying_boom_t = 0.0
	_hit_flash = 0.0
	_flashing = false
	_threats.clear()
	_threat_t = 0.0
	_bomb_cd = randf_range(3.0, 5.0)
	_t = 0.0
	if orbit_immediate:
		flight_state = "orbit"
		_orbit_ang = atan2(pos.z - ORBIT_CENTER.y, pos.x - ORBIT_CENTER.x)
		_yaw = atan2(sin(_orbit_ang) * _orbit_dir, -cos(_orbit_ang) * _orbit_dir)
	else:
		flight_state = "ingress"
		_orbit_ang = PI
		_yaw = yaw_in
	for td in _turrets:
		td["target"] = null
		td["yaw"] = 0.0
		td["cd"] = randf_range(0.1, 0.6)
		td["scan_cd"] = randf_range(0.1, 0.9)
		var tn: Node3D = td["node"]
		tn.rotation.y = 0.0
	rotation = Vector3.ZERO
	rotation.y = _yaw
	if _hull_mat != null:
		_hull_mat.albedo_color = ENV_BASE


func get_aim_point() -> Vector3:
	return global_position


func get_team_name() -> String:
	return str(TEAM_NAMES.get(team, team))


func _terrain_y(x: float, z: float) -> float:
	if world == null:
		return 8.0
	return float(world.get_top_solid_y(clampi(int(x), 0, VoxelWorld.WX - 1), clampi(int(z), 0, VoxelWorld.WZ - 1)))


func _physics_process(delta: float) -> void:
	_t += delta
	# 螺旋桨转动 / 受击闪光恢复
	for p in _props:
		var pn: Node3D = p
		if pn != null:
			pn.rotation.z = wrapf(pn.rotation.z + (7.5 if alive else 2.5) * delta, -PI, PI)
	if _flashing:
		_hit_flash -= delta
		if _hit_flash <= 0.0:
			_flashing = false
			if _hull_mat != null:
				_hull_mat.albedo_color = ENV_BASE
	if remote_mode:
		if not alive and _dying:
			_update_remote_dying(delta)
		return
	if not alive:
		if _dying:
			_update_dying(delta)
		return
	_update_flight(delta)
	if combat_enabled:
		_update_combat(delta)


func _update_flight(delta: float) -> void:
	if flight_state == "ingress":
		var entry := Vector3(ORBIT_CENTER.x - ORBIT_R, _alt, ORBIT_CENTER.y)
		var to := entry - global_position
		to.y = 0.0
		if to.length() < 2.4:
			flight_state = "orbit"
			_orbit_ang = PI
		else:
			var wy := atan2(-to.x, -to.z)
			_yaw = lerp_angle(_yaw, wy, clampf(1.3 * delta, 0.0, 1.0))
	else:
		_orbit_ang = atan2(global_position.z - ORBIT_CENTER.y, global_position.x - ORBIT_CENTER.x)
		var ahead := _orbit_ang + _orbit_dir * 0.24
		var tp := Vector3(ORBIT_CENTER.x + cos(ahead) * ORBIT_R, _alt, ORBIT_CENTER.y + sin(ahead) * ORBIT_R)
		var to2 := tp - global_position
		to2.y = 0.0
		if to2.length() > 0.1:
			var wy2 := atan2(-to2.x, -to2.z)
			_yaw = lerp_angle(_yaw, wy2, clampf(1.5 * delta, 0.0, 1.0))
	var fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
	velocity = fwd * SPEED
	global_position += velocity * delta
	var target_y := _alt + sin(_t * 0.35) * 0.8
	global_position.y = lerpf(global_position.y, target_y, clampf(1.2 * delta, 0.0, 1.0))
	rotation = Vector3(sin(_t * 0.5) * 0.014, _yaw, sin(_t * 0.42) * 0.03)


func _threat_valid(e, max_range: float) -> bool:
	if e == null or not is_instance_valid(e) or not AIVehicleUtils.entity_alive(e):
		return false
	if AIVehicleUtils.entity_team(e) == team:
		return false
	return AIVehicleUtils.aim_point(e).distance_to(global_position) <= max_range


func _collect_threats() -> Array:
	var out: Array = []
	var space := AIVehicleUtils.parse_space(self)
	if space == null:
		return out
	var center := global_position
	for gname in ["soldiers", "vehicles"]:
		for e in get_tree().get_nodes_in_group(str(gname)):
			if e == null or e == self or not is_instance_valid(e) or not AIVehicleUtils.entity_alive(e):
				continue
			if AIVehicleUtils.entity_team(e) == team:
				continue
			var ap := AIVehicleUtils.aim_point(e)
			if ap.distance_to(center) > TURRET_RANGE:
				continue
			if not AIVehicleUtils.has_los(space, center, ap, [get_rid()], Layers.WORLD):
				continue
			out.append(e)
	return out


func _pick_turret_target(td: Dictionary):
	if _threats.is_empty():
		return null
	# 炮塔优先打地面目标（士兵/坦克）；只有 65m 内没有地面敌人时才攻击飞机，避免飞艇开场秒杀飞机
	var ground: Array = []
	for e in _threats:
		if is_instance_valid(e) and not e.is_in_group("planes"):
			ground.append(e)
	var pool: Array = ground if not ground.is_empty() else _threats
	var idx := randi() % pool.size()
	for _attempt in 3:
		var cand = pool[idx]
		var used := false
		for other in _turrets:
			if other != td and other["target"] == cand:
				used = true
				break
		if not used:
			return cand
		idx = randi() % pool.size()
	return pool[idx]


func _aim_turret(td: Dictionary, tgt, delta: float) -> void:
	var tn: Node3D = td["node"]
	var to: Vector3 = AIVehicleUtils.aim_point(tgt) - tn.global_position
	if to.length() < 0.1:
		return
	var want_local := wrapf(atan2(-to.x, -to.z) - _yaw, -PI, PI)
	var cur: float = float(td["yaw"])
	var dy := wrapf(want_local - cur, -PI, PI)
	cur = wrapf(cur + clampf(dy, -3.2 * delta, 3.2 * delta), -PI, PI)
	td["yaw"] = cur
	tn.rotation.y = cur


func _turret_los(td: Dictionary, tgt) -> bool:
	var space := AIVehicleUtils.parse_space(self)
	if space == null:
		return false
	var mz: Node3D = td["muzzle"]
	var from: Vector3 = mz.global_position if mz != null else (td["node"] as Node3D).global_position
	return AIVehicleUtils.has_los(space, from, AIVehicleUtils.aim_point(tgt), [get_rid()], Layers.WORLD)


func _turret_fire(td: Dictionary, tgt) -> void:
	shots_fired += 1
	var mz: Node3D = td["muzzle"]
	var origin: Vector3 = mz.global_position if mz != null else (td["node"] as Node3D).global_position
	var ap := AIVehicleUtils.aim_point(tgt)
	var is_plane: bool = tgt.is_in_group("planes")
	var dir := (ap - origin).normalized()
	var up_ref := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
	var right := dir.cross(up_ref).normalized()
	var up := right.cross(dir).normalized()
	var r := deg_to_rad(3.0 if is_plane else 1.1) * sqrt(randf())
	var ang := randf() * TAU
	dir = (dir + (right * cos(ang) + up * sin(ang)) * tan(r)).normalized()
	var space := get_world_3d().direct_space_state
	var hit_pos := origin + dir * 85.0
	if space != null:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + dir * 86.0, Layers.SHOOT_MASK, [get_rid()]))
		if not hit.is_empty():
			hit_pos = hit["position"]
			var col = hit.get("collider", null)
			if col != null and col != self and col.has_method("take_damage") and AIVehicleUtils.entity_alive(col):
				if AIVehicleUtils.entity_team(col) != team:
					var dmg_shot := randf_range(14.0, 22.0) * (0.35 if is_plane else 1.0)
					col.take_damage(dmg_shot, self, "behemoth_mg", hit_pos, false)
			elif fx != null:
				fx.spawn_impact(hit_pos, hit.get("normal", Vector3.UP), "stone", false)
	if fx != null:
		fx.spawn_tracer(origin, hit_pos, Color(1.0, 0.74, 0.36), 0.05)
	if randf() < 0.55:
		Sfx.play("mg_tank", randf_range(1.05, 1.25), -12.0)


func _update_combat(delta: float) -> void:
	_threat_t -= delta
	if _threat_t <= 0.0:
		_threat_t = 0.5
		_threats = _collect_threats()
	# 5 座自动炮塔：每 0.55-1.15s 随机选 65m 内有视线的敌方目标，瞄准后有视线即开火
	for i in _turrets.size():
		var td: Dictionary = _turrets[i]
		td["cd"] = maxf(0.0, float(td["cd"]) - delta)
		td["scan_cd"] = maxf(0.0, float(td["scan_cd"]) - delta)
		var tgt = td["target"]
		if tgt != null and not _threat_valid(tgt, 68.0):
			tgt = null
			td["target"] = null
		if tgt == null or float(td["scan_cd"]) <= 0.0:
			td["scan_cd"] = randf_range(0.55, 1.15)
			tgt = _pick_turret_target(td)
			td["target"] = tgt
		if tgt != null:
			_aim_turret(td, tgt, delta)
			if float(td["cd"]) <= 0.0 and _turret_los(td, tgt):
				_turret_fire(td, tgt)
				td["cd"] = randf_range(0.32, 0.55)
	# 投弹：每 5-7s 向据点 / 敌群投 1 枚炸弹（半径 4，伤害 70）
	_bomb_cd -= delta
	if _bomb_cd <= 0.0:
		if _try_bomb():
			_bomb_cd = randf_range(5.0, 7.0)
		else:
			_bomb_cd = 1.2


func _try_bomb() -> bool:
	var cands: Array = []
	for gname in ["soldiers", "vehicles"]:
		for e in get_tree().get_nodes_in_group(str(gname)):
			if e == null or e == self or not is_instance_valid(e) or not AIVehicleUtils.entity_alive(e):
				continue
			if AIVehicleUtils.entity_team(e) == team:
				continue
			if e.is_in_group("planes") or e.is_in_group("behemoths"):
				continue
			if Vector2(e.global_position.x - global_position.x, e.global_position.z - global_position.z).length() > 78.0:
				continue
			cands.append(e)
	if cands.is_empty():
		return false
	var best = null
	var best_score := -1.0
	for e in cands:
		var cnt := 0.0
		for o in cands:
			if o.global_position.distance_to(e.global_position) <= 9.0:
				cnt += 1.0
		if e.is_in_group("vehicles"):
			cnt += 1.5
		if game != null and is_instance_valid(game) and "conquest" in game and game.conquest != null:
			for f in game.conquest.flags:
				if f != null and f.is_inside(e.global_position):
					cnt += 1.5
					break
		if cnt > best_score:
			best_score = cnt
			best = e
	if best == null:
		return false
	var tp: Vector3 = best.global_position
	var tv := Vector3.ZERO
	if "velocity" in best:
		tv = best.velocity * 0.8
	var tx := clampf(tp.x + tv.x, 4.0, VoxelWorld.WX - 4.0)
	var tz := clampf(tp.z + tv.z, 4.0, VoxelWorld.WZ - 4.0)
	var gy := _terrain_y(tx, tz) + 1.0
	var start := global_position + Vector3(0.0, -8.6, 0.0)
	var fall_h: float = maxf(start.y - gy, 3.0)
	var t_fall := sqrt(2.0 * fall_h / AIVehicleUtils.BOMB_GRAVITY)
	if t_fall < 0.4:
		return false
	var vx := (tx - start.x) / t_fall
	var vz := (tz - start.z) / t_fall
	if Vector2(vx, vz).length() > 28.0:
		return false
	AIVehicleUtils.drop_bomb(self, start, Vector3(vx, 0.0, vz), team, self, "behemoth_bomb", BOMB_RADIUS, BOMB_DAMAGE, fx, world, game, 1.4)
	bombs_dropped += 1
	return true


func _damage_mult(weapon_id: String) -> float:
	match weapon_id:
		"launcher_rpg":
			return 0.65
		"cannon_tank":
			return 0.9
		"plane_bomb", "behemoth_bomb":
			return 0.85
		"plane_explosion", "tank_explosion":
			return 0.8
		"behemoth_mg":
			return 0.5
		_:
			return 0.75


func take_damage(amount: float, attacker = null, weapon_id: String = "", hit_pos: Vector3 = Vector3.ZERO, is_head: bool = false) -> void:
	if not alive or remote_mode:
		return
	var dmg: float = amount * _damage_mult(weapon_id)
	health -= dmg
	damage_taken += dmg
	_last_hit_weapon = weapon_id
	_last_hit_by = attacker
	_hit_flash = 0.12
	_flashing = true
	if _hull_mat != null:
		_hull_mat.albedo_color = ENV_HIT
	Sfx.play("hit_metal", randf_range(0.5, 0.72), -3.0)
	if health <= 0.0:
		health = 0.0
		_begin_destroy(attacker, weapon_id)


func _begin_destroy(attacker, weapon_id: String) -> void:
	alive = false
	_dying = true
	_dying_t = 0.0
	_dying_boom_t = 0.0
	for td in _turrets:
		td["target"] = null
	if fx != null:
		fx.spawn_explosion(global_position + Vector3(0.0, 0.0, 6.0), 5.0, world, false, true)
	destroyed.emit(self, attacker, weapon_id)


func _update_dying(delta: float) -> void:
	## 被击毁：连续爆炸 + 倾斜下坠 + 最终大爆炸（范围伤害）+ 消失。
	_dying_t += delta
	_dying_boom_t -= delta
	global_position.y -= (1.0 + _dying_t * 2.8) * delta
	_yaw += 0.1 * delta
	rotation = Vector3(sin(_t * 0.5) * 0.02 - _dying_t * 0.05, _yaw, _dying_t * 0.085)
	if _dying_boom_t <= 0.0 and _dying_t < 2.8:
		_dying_boom_t = 0.14
		var p: Vector3 = global_transform * Vector3(randf_range(-5.5, 5.5), randf_range(-4.0, 5.0), randf_range(-20.0, 20.0))
		if fx != null:
			fx.spawn_explosion(p, randf_range(2.0, 3.3), world, false, _dying_t > 1.4)
		if randf() < 0.35:
			Sfx.play("explosion_small", randf_range(0.7, 1.0), -6.0)
	var gy := _terrain_y(global_position.x, global_position.z) + 3.0
	if _dying_t >= 3.0 or global_position.y <= gy:
		_dying = false
		var gp := Vector3(global_position.x, maxf(_terrain_y(global_position.x, global_position.z) + 1.2, global_position.y - 4.0), global_position.z)
		AIVehicleUtils.explode_ground(game, gp, 9.0, 100.0, team, self, "behemoth_explosion", fx, world, false, 1.3)
		Sfx.play("explosion_large", 0.7, 0.0)
		visible = false
		collision_layer = 0


func _update_remote_dying(delta: float) -> void:
	_dying_t += delta
	_dying_boom_t -= delta
	global_position.y -= (1.0 + _dying_t * 2.8) * delta
	rotation = Vector3(-_dying_t * 0.05, _yaw + _dying_t * 0.1, _dying_t * 0.085)
	if _dying_boom_t <= 0.0 and _dying_t < 2.8:
		_dying_boom_t = 0.16
		if fx != null:
			fx.spawn_explosion(global_transform * Vector3(randf_range(-5.5, 5.5), randf_range(-4.0, 5.0), randf_range(-20.0, 20.0)), randf_range(2.0, 3.2), null, false, false)
	if _dying_t >= 3.0:
		_dying = false
		if fx != null:
			fx.spawn_explosion(global_position, 8.0, null, false, true)
		visible = false


func apply_remote_state(pos: Vector3, yaw_in: float, p_health: float, p_alive: bool) -> void:
	## 联机客户端：应用主机同步的位置/朝向/血量/存活状态。
	if not remote_mode:
		return
	if alive and p_alive:
		global_position = pos
		_yaw = yaw_in
		rotation = Vector3(rotation.x, _yaw, rotation.z)
	health = p_health
	if alive and not p_alive:
		alive = false
		_dying = true
		_dying_t = 0.0
		_dying_boom_t = 0.0
		collision_layer = 0
	elif p_alive and not alive and not _dying:
		alive = true
		health = p_health
		visible = true
		collision_layer = Layers.VEHICLE

