extends Node
## 战争巨兽 / AI 载具专项测试：AI 坦克移动+开火、坦克座位/视角、飞机飞行+开火+击毁、巨兽生成+炮塔+受伤+击毁、出场动画 UI。
## 运行：godot --headless --path . res://tests/test_warfare.tscn

var _ok := true
var world: VoxelWorld = null
var nav: BotNav = null
var conquest: Conquest = null
var fx: BattleFx = null


func _check(name: String, cond: bool, detail: String = "") -> void:
	print("[TEST_WARFARE] %s %s %s" % [name, "PASS" if cond else "FAIL", detail])
	if not cond:
		_ok = false


func _dummy(team: String, pos: Vector3, nm: String = "靶子") -> BattlePlayer:
	var d := BattlePlayer.new()
	d.setup(team, nm, "assault", true)
	d.set_context(world, fx)
	add_child(d)
	d.add_to_group("soldiers")
	d.set_spawn(pos, 0.0)
	return d


func _ready() -> void:
	print("[TEST_WARFARE] start")
	world = VoxelWorld.new()
	add_child(world)
	world.generate()
	await get_tree().physics_frame
	nav = BotNav.new()
	nav.build(world)
	conquest = Conquest.new()
	add_child(conquest)
	conquest.setup(world)
	conquest.running = false
	fx = BattleFx.new()
	add_child(fx)
	print("[TEST_WARFARE] map flags=%d spawns blue=%d red=%d" % [conquest.flags.size(), world.get_spawn_points("blue").size(), world.get_spawn_points("red").size()])
	await _test_tank()
	await _test_plane()
	await _test_behemoth()
	await _test_intro_ui()
	print("[TEST_WARFARE] ", "PASS" if _ok else "FAIL")
	get_tree().quit(0 if _ok else 1)


func _test_tank() -> void:
	print("[TEST_WARFARE] --- tank AI ---")
	var base: Vector3 = world.get_spawn_points("blue")[0] if world.get_spawn_points("blue").size() > 0 else Vector3(96, 20, 96)
	var tank_pos := base
	for off in [Vector2(4, 4), Vector2(-4, 4), Vector2(4, -4), Vector2(-4, -4), Vector2(5, 0)]:
		var ov: Vector2 = off
		var p := VoxelGameplay.find_spawn(world, int(base.x + ov.x), int(base.z + ov.y))
		if absf(p.y - base.y) <= 2.5:
			tank_pos = p
			break
	var t := TankVehicle.new()
	t.team = "blue"
	t.display_name = "蓝军坦克"
	t.world = world
	t.fx = fx
	t.nav = nav
	t.flags = conquest.flags
	add_child(t)
	var dir := Vector3(96.0, 0.0, 96.0) - tank_pos
	t.set_spawn(tank_pos, atan2(-dir.x, -dir.z))
	t.set_ai(true)
	_check("tank_spawn", t.alive and t.is_in_group("vehicles") and t.ai_active, "pos=%s flag=%s" % [str(t.global_position), (t._ai_target_flag.flag_id if t._ai_target_flag != null else "-")])
	# 先让 AI 起步（选定目标据点并沿路径行驶），再在坦克行进方向正前方 ~26m 的视线畅通处放红方靶子
	for i in 40:
		await get_tree().physics_frame
	var space := t.get_world_3d().direct_space_state
	var fwd := Vector3(-sin(t.hull_yaw), 0.0, -cos(t.hull_yaw))
	var eye := t.global_position + Vector3(0.0, 2.6, 0.0)
	var dp := VoxelGameplay.find_spawn(world, int(t.global_position.x + fwd.x * 26.0), int(t.global_position.z + fwd.z * 26.0))
	var found_los := false
	for dist in [26.0, 22.0, 30.0, 18.0, 34.0]:
		if found_los:
			break
		for da in [0.0, 0.2, -0.2, 0.4, -0.4, 0.6, -0.6]:
			var ang := t.hull_yaw + float(da)
			var cand := Vector3(t.global_position.x - sin(ang) * float(dist), 0.0, t.global_position.z - cos(ang) * float(dist))
			var g := VoxelGameplay.find_spawn(world, int(cand.x), int(cand.z))
			if g.distance_to(t.global_position) < 14.0 or g.distance_to(t.global_position) > 40.0:
				continue
			if absf(g.y - t.global_position.y) > 3.0:
				continue
			var q := PhysicsRayQueryParameters3D.create(eye, g + Vector3(0.0, 1.05, 0.0), Layers.WORLD)
			if space.intersect_ray(q).is_empty():
				dp = g
				found_los = true
				break
	print("[TEST_WARFARE] tank target pos=%s los=%s dist=%.1f" % [str(dp), str(found_los), dp.distance_to(t.global_position)])
	var target := _dummy("red", dp, "红靶")
	var start := t.global_position
	var max_moved := 0.0
	for i in 420:
		await get_tree().physics_frame
		max_moved = maxf(max_moved, t.global_position.distance_to(start))
	var hp_after: float = target.health if is_instance_valid(target) and target.alive else 0.0
	_check("tank_ai_move", max_moved > 1.5, "moved=%.1f pos=%s" % [max_moved, str(t.global_position)])
	_check("tank_ai_fire", t.shells_fired + t.shots_fired > 0, "shells=%d shots=%d" % [t.shells_fired, t.shots_fired])
	_check("tank_ai_damage", (not is_instance_valid(target)) or (not target.alive) or hp_after < 99.0, "target_alive=%s hp=%.0f" % [str(is_instance_valid(target) and target.alive), hp_after])
	if is_instance_valid(target):
		target.queue_free()
	# ---- 玩家乘坐：座位循环 / 视角切换 / touch_ui.vehicle_mode ----
	var p := BattlePlayer.new()
	p.setup("blue", "测试员", "assault", false)
	p.set_context(world, fx)
	add_child(p)
	p.set_spawn(dp, 0.0)
	var touch := TouchUI.new()
	add_child(touch)
	p.touch_ui = touch
	p.touch_mode = false
	_check("tank_enter", t.can_enter(p))
	t.enter(p)
	await get_tree().physics_frame
	_check("tank_enter_state", p.in_vehicle == t and t.driver == p and not t.ai_active and t.view_mode == 1 and t.cam != null and t.cam.current and touch.vehicle_mode == true, "seat=%s view=%s" % [t.seat_name(), t.view_name()])
	# 第三人称相机应在车体后上方（距炮塔中心 5m+）
	var cam_d3: float = t.cam.global_position.distance_to(t.global_position + Vector3(0, 2.35, 0))
	_check("tank_cam_third", cam_d3 > 1.3 and cam_d3 <= 9.2, "cam_dist=%.1f (射线防穿墙可拉近)" % cam_d3)
	# 键盘 F（vehicle_view）切换视角：Input.action_press 后由 TankVehicle._physics_process 读取 is_action_just_pressed
	Input.action_press("vehicle_view")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("vehicle_view")
	await get_tree().physics_frame
	_check("tank_view_toggle", t.view_mode == 0 and t.view_name() == "第一人称", "view=%s" % t.view_name())
	var cam_d1: float = t.cam.global_position.distance_to(t.global_position + Vector3(0, 2.35, 0))
	_check("tank_cam_first", cam_d1 < 1.6 and cam_d3 > cam_d1 + 0.5, "cam_dist=%.1f (third=%.1f)" % [cam_d1, cam_d3])
	# 键盘 X（vehicle_seat）：车长 → 炮手
	Input.action_press("vehicle_seat")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("vehicle_seat")
	await get_tree().physics_frame
	var s1: String = t.seat_name()
	_check("tank_seat_keyboard", s1 == "炮手", "seat=%s" % s1)
	# 触屏「换座」按钮：炮手 → 机枪手；触屏「视角」：第一人称 → 第三人称
	p.touch_mode = true
	touch._pressed["vehicle_seat"] = true
	await get_tree().physics_frame
	await get_tree().physics_frame
	var s2: String = t.seat_name()
	touch._pressed["vehicle_view"] = true
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check("tank_seat_touch", s2 == "机枪手", "seat=%s" % s2)
	_check("tank_view_touch", t.view_mode == 1 and t.view_name() == "第三人称", "view=%s" % t.view_name())
	t.cycle_seat()
	var s3: String = t.seat_name()
	_check("tank_seats", s1 == "炮手" and s2 == "机枪手" and s3 == "车长", "%s -> %s -> %s" % [s1, s2, s3])
	var info: Dictionary = t.get_vehicle_hud_info()
	_check("tank_hud_info", str(info.get("seat", "")) == "车长" and str(info.get("hint", "")).contains("切换视角") and str(info.get("hint", "")).contains("换座"), str(info.get("seat", "")) + " / " + str(info.get("hint", "")))
	p.queue_free()
	t.queue_free()
	await get_tree().physics_frame


func _test_plane() -> void:
	print("[TEST_WARFARE] --- plane AI ---")
	var home: Vector3 = world.get_spawn_points("blue")[0] if world.get_spawn_points("blue").size() > 0 else Vector3(96, 20, 96)
	home = VoxelGameplay.find_spawn(world, int(home.x), int(home.z))
	var pl := PlaneVehicle.new()
	pl.team = "blue"
	pl.display_name = "蓝军战斗机"
	pl.world = world
	pl.fx = fx
	add_child(pl)
	var pos := home + Vector3(0.0, 30.0, 0.0)
	pl.set_spawn(pos, 0.0, home)
	pl.set_ai(true)
	_check("plane_spawn", pl.alive and pl.is_in_group("vehicles") and pl.is_in_group("planes") and int(pl.health) == 180 and pl.collision_layer == Layers.VEHICLE)
	# 环线上放 2 个红方地面靶子（供俯冲扫射/投弹）+ 1 架不还击的红方靶机（大碰撞盒，稳定验证机枪命中伤害）
	var ang := 0.6
	var ring := Vector3(PlaneVehicle.ORBIT_C.x + cos(ang) * PlaneVehicle.ORBIT_R, 0.0, PlaneVehicle.ORBIT_C.z + sin(ang) * PlaneVehicle.ORBIT_R)
	var g := VoxelGameplay.find_spawn(world, int(ring.x), int(ring.z))
	var d1 := _dummy("red", g, "红靶1")
	var d2 := _dummy("red", VoxelGameplay.find_spawn(world, int(ring.x) + 2, int(ring.z) + 1), "红靶2")
	var rp := PlaneVehicle.new()
	rp.team = "red"
	rp.display_name = "红军靶机"
	rp.world = world
	rp.fx = fx
	add_child(rp)
	rp.set_spawn(ring + Vector3(0.0, 26.0, 0.0), 0.0, home)
	rp.set_ai(false)
	var start := pl.global_position
	var max_moved := 0.0
	var min_y := 999.0
	var rp_hp_min := 180.0
	for i in 540:
		await get_tree().physics_frame
		if is_instance_valid(pl) and pl.alive:
			max_moved = maxf(max_moved, pl.global_position.distance_to(start))
			min_y = minf(min_y, pl.global_position.y)
		if is_instance_valid(rp):
			rp_hp_min = minf(rp_hp_min, rp.health)
	_check("plane_fly", max_moved > 10.0 and min_y > 18.0, "moved=%.1f min_y=%.1f state=%s" % [max_moved, min_y, pl.ai_state])
	_check("plane_fire", pl.shots_fired + pl.bombs_dropped > 0, "shots=%d bombs=%d" % [pl.shots_fired, pl.bombs_dropped])
	var dmg_any: bool = rp_hp_min < 178.0 or (is_instance_valid(rp) and not rp.alive) or (is_instance_valid(d1) and d1.health < 99.0) or (is_instance_valid(d2) and d2.health < 99.0)
	_check("plane_attack_hits", dmg_any, "red_plane_hp_min=%.0f d1=%s d2=%s" % [rp_hp_min, str(is_instance_valid(d1) and d1.health), str(is_instance_valid(d2) and d2.health)])
	if is_instance_valid(d1): d1.queue_free()
	if is_instance_valid(d2): d2.queue_free()
	if is_instance_valid(rp): rp.queue_free()
	await get_tree().physics_frame
	if not pl.alive:
		print("[TEST_WARFARE] blue plane died during combat test, respawn for destroy test")
		pl.set_spawn(pos, 0.0, home)
		pl.set_ai(true)
	# 击毁 → 信号 / alive=false / 坠毁后隐藏；再 set_spawn 复活
	var got_destroyed := [false]
	pl.destroyed.connect(func(_pl): got_destroyed[0] = true)
	pl.take_damage(999.0, null, "test_weapon")
	_check("plane_destroyed", (not pl.alive) and got_destroyed[0] and pl.collision_layer == 0, "hp=%.0f" % pl.health)
	for i in 120:
		await get_tree().physics_frame
	_check("plane_crash_hide", not pl.visible, "")
	pl.set_spawn(pos, 0.0, home)
	_check("plane_respawn", pl.alive and pl.visible and int(pl.health) == 180 and pl.ai_active, "")
	# 玩家双座 + 视角切换
	var p := BattlePlayer.new()
	p.setup("blue", "飞行员", "assault", false)
	p.set_context(world, fx)
	add_child(p)
	p.set_spawn(home, 0.0)
	pl.set_ai(true)
	pl.enter(p)
	_check("plane_enter", p.in_vehicle == pl and pl.seat == 0 and pl.seat_name() == "飞行员" and (not pl.ai_active) and pl._cam.current, "seat=%s" % pl.seat_name())
	pl.cycle_seat()
	_check("plane_seat_gunner", pl.seat == 1 and pl.seat_name() == "后座机枪手", "seat=%s" % pl.seat_name())
	pl.view_mode = 0
	var p_ang0: float = atan2(pl.global_position.z - PlaneVehicle.ORBIT_C.z, pl.global_position.x - PlaneVehicle.ORBIT_C.x)
	for i in 90:
		await get_tree().physics_frame
	var p_ang1: float = atan2(pl.global_position.z - PlaneVehicle.ORBIT_C.z, pl.global_position.x - PlaneVehicle.ORBIT_C.x)
	_check("plane_autopilot_seat1", absf(wrapf(p_ang1 - p_ang0, -PI, PI)) > 0.05, "d_ang=%.2f" % wrapf(p_ang1 - p_ang0, -PI, PI))
	var pinfo: Dictionary = pl.get_vehicle_hud_info()
	_check("plane_hud_info", str(pinfo.get("seat", "")) == "后座机枪手" and str(pinfo.get("hint", "")).contains("换座"), str(pinfo.get("seat", "")))
	pl.exit_crew()
	_check("plane_exit", p.in_vehicle == null and pl.ai_active and p.alive and p.cam.current, "player_pos=%s" % str(p.global_position))
	p.queue_free()
	pl.queue_free()
	await get_tree().physics_frame


func _test_behemoth() -> void:
	print("[TEST_WARFARE] --- behemoth ---")
	var bm := BehemothAirship.new()
	bm.team = "blue"
	bm.world = world
	bm.fx = fx
	add_child(bm)
	var ang := 0.2
	var cx := BehemothAirship.ORBIT_CENTER.x
	var cz := BehemothAirship.ORBIT_CENTER.y
	var ring := Vector3(cx + cos(ang) * BehemothAirship.ORBIT_R, 0.0, cz + sin(ang) * BehemothAirship.ORBIT_R)
	var g := VoxelGameplay.find_spawn(world, int(ring.x), int(ring.z))
	var start_pos := Vector3(ring.x, g.y + 20.0, ring.z)
	bm.set_spawn(start_pos, -PI * 0.5, true)
	_check("behemoth_spawn", bm.alive and bm.is_in_group("vehicles") and bm.is_in_group("behemoths") and int(bm.max_health) == 2600 and bm.collision_layer == Layers.VEHICLE, "pos=%s flags=%s" % [str(bm.global_position), str(bm.flight_state)])
	_check("behemoth_groups", bm.get_parent().get_tree().get_nodes_in_group("behemoths").has(bm), "")
	var dummies: Array = []
	for k in 3:
		var dp := VoxelGameplay.find_spawn(world, int(ring.x) + k * 2 - 2, int(ring.z) + k)
		dummies.append(_dummy("red", dp, "红靶%d" % (k + 1)))
	for i in 240:
		await get_tree().physics_frame
	_check("behemoth_turrets_fire", bm.shots_fired + bm.bombs_dropped > 0, "shots=%d bombs=%d pos=%s" % [bm.shots_fired, bm.bombs_dropped, str(bm.global_position)])
	var hurt := false
	for d in dummies:
		if is_instance_valid(d) and d.health < 99.0:
			hurt = true
	_check("behemoth_damages_enemy", hurt, "")
	for d in dummies:
		if is_instance_valid(d): d.queue_free()
	# 受伤（RPG 65% 折算）与击毁
	var hp0: float = bm.health
	bm.take_damage(180.0, null, "launcher_rpg", bm.global_position, false)
	_check("behemoth_damage", bm.health < hp0 and bm.alive, "hp %.0f -> %.0f" % [hp0, bm.health])
	var hp1: float = bm.health
	bm.take_damage(40.0, null, "ar_ak", bm.global_position, false)
	_check("behemoth_bullet_damage", bm.health < hp1 and bm.alive, "hp %.0f -> %.0f" % [hp1, bm.health])
	var got_destroyed := [false]
	bm.destroyed.connect(func(_b, _a, _w): got_destroyed[0] = true)
	var guard := 0
	while bm.alive and guard < 10:
		bm.take_damage(2000.0, null, "launcher_rpg", bm.global_position, false)
		guard += 1
	_check("behemoth_destroyed", (not bm.alive) and got_destroyed[0] and bm.health == 0.0, "calls=%d" % guard)
	for i in 240:
		await get_tree().physics_frame
	_check("behemoth_dying_finish", not bm.visible and not bm._dying and bm.collision_layer == 0, "pos=%s visible=%s" % [str(bm.global_position), str(bm.visible)])
	bm.queue_free()
	await get_tree().physics_frame


func _test_intro_ui() -> void:
	print("[TEST_WARFARE] --- intro ui ---")
	var ui := BehemothIntro.new()
	add_child(ui)
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.size = Vector2(1280, 720)
	ui.start("blue", "齐柏林飞艇 L30", true)
	_check("intro_ui_start", ui.visible and ui.t == 0.0 and ui.duration >= 4.5 and ui.is_own, "duration=%.1f" % ui.duration)
	for tt in [0.2, 1.0, 2.4, 3.8, 5.0]:
		ui.t = tt
		await get_tree().process_frame
	ui.stop()
	_check("intro_ui_stop", not ui.visible, "")
	ui.queue_free()
	await get_tree().process_frame

