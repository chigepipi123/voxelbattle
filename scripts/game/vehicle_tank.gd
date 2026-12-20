class_name TankVehicle
extends CharacterBody3D
## 体素坦克：车体驾驶（W/S 油门、A/D 转向）、炮塔瞄准、主炮（溅射+体素破坏）、同轴机枪、血量与殉爆。
## 本地玩家按互动键(E / 触屏“互动”)上下车：座位 0 车长（驾驶+炮塔+主炮+机枪）/ 1 炮手（炮塔+主炮+机枪）/ 2 机枪手（炮塔+仅机枪）；
## F 切换第一/第三人称，X 换座；无人时由 AI 驾驶：寻路占点 + 炮塔自动索敌 + 主炮/机枪开火 + 卡住倒车脱困。

signal destroyed(tank)
signal crew_exited(tank)

const MAX_HEALTH := 420.0
const MAX_SPEED := 5.6
const REV_SPEED := 2.6
const TURN_SPEED := 1.15
const GRAVITY := 20.0
const CANNON_COOLDOWN := 4.0
const MG_COOLDOWN := 0.085
const CANNON_DAMAGE := 130.0
const CANNON_RADIUS := 5.0
const MG_DAMAGE := 20.0
const RAMP_HEIGHT := 1.15
const SEAT_NAMES := ["车长", "炮手", "机枪手"]
const VIEW_NAMES := ["第一人称", "第三人称"]

var team := "blue"
var display_name := "坦克"
var alive := true
var health := MAX_HEALTH
var max_health := MAX_HEALTH
var driver: BattlePlayer = null
var seat := 0                 # 0 车长 / 1 炮手 / 2 机枪手
var view_mode := 1            # 0 第一人称 / 1 第三人称追尾（默认）
var ai_active := false
var ai_enabled := true
var nav: BotNav = null
var flags: Array = []
var game = null
var kills := 0
var shells_fired := 0
var shots_fired := 0
var hull_yaw := 0.0
var turret_yaw := 0.0
var turret_pitch := 0.0
var cannon_cd := 0.0
var mg_cd := 0.0
var world: VoxelWorld = null
var fx: BattleFx = null
var touch_ui: TouchUI = null
var cam: Camera3D = null

var _turret: Node3D = null
var _barrel: Node3D = null
var _barrel_rest := Vector3.ZERO
var _muzzle: Node3D = null
var _mg_muzzle: Node3D = null
var _look_acc := Vector2.ZERO
var _step_cd := 0.0
var _hit_flash := 0.0
var _body_mat: StandardMaterial3D = null
var _last_hit_weapon := "cannon_tank"
var _last_hit_by = null
var _initialized := false
var _enter_guard := 0.0
var _cam_pos := Vector3.ZERO
var _cam_init := false

# ---- AI 状态 ----
var _ai_path := PackedVector2Array()
var _ai_path_idx := 0
var _ai_target_flag: FlagPoint = null
var _ai_target = null
var _ai_stand_pos := Vector3.ZERO
var _ai_hold := false
var _ai_scan_t := 0.0
var _ai_flag_t := 0.0
var _ai_repath_t := 0.0
var _ai_stuck_t := 0.0
var _ai_last_pos := Vector3.ZERO
var _ai_reverse_t := 0.0
var _ai_reverse_turn := 1.0
var _ai_want_cannon := false
var _ai_want_mg := false


func _ready() -> void:
	if _initialized:
		return
	_initialized = true
	collision_layer = Layers.VEHICLE
	collision_mask = Layers.WORLD | Layers.VEHICLE | Layers.PROP
	floor_max_angle = deg_to_rad(46.0)
	floor_snap_length = 0.6
	up_direction = Vector3.UP
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.7, 1.5, 4.8)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = Vector3(0.0, 0.95, 0.0)
	add_child(cs)
	add_to_group("vehicles")
	_build_model()


func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, rough: float = 0.85) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = 0.1
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi


func _build_model() -> void:
	var green := Color(0.27, 0.32, 0.21)
	var dark := Color(0.16, 0.18, 0.14)
	var track := Color(0.09, 0.09, 0.10)
	var steel := Color(0.24, 0.26, 0.25)
	# 车体
	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = green
	_body_mat.roughness = 0.85
	var hull := _box(self, Vector3(2.7, 1.0, 4.8), Vector3(0.0, 1.15, 0.0), green)
	hull.material_override = _body_mat
	_box(self, Vector3(2.2, 0.5, 3.2), Vector3(0.0, 1.86, 0.25), green)
	_box(self, Vector3(1.6, 0.35, 0.8), Vector3(0.0, 1.28, -2.35), dark)      # 前装甲
	_box(self, Vector3(2.3, 0.35, 1.0), Vector3(0.0, 1.35, 2.35), dark)       # 引擎盖
	# 履带 + 负重轮
	for sx in [-1.38, 1.38]:
		_box(self, Vector3(0.55, 0.95, 5.0), Vector3(sx, 0.75, 0.0), track)
		for wz in [-1.8, -0.6, 0.6, 1.8]:
			_box(self, Vector3(0.62, 0.62, 0.62), Vector3(sx, 0.62, wz), steel, 0.6)
		_box(self, Vector3(0.60, 0.5, 1.2), Vector3(sx, 1.28, -1.75), dark)
		_box(self, Vector3(0.60, 0.5, 1.2), Vector3(sx, 1.28, 1.75), dark)
	# 炮塔
	_turret = Node3D.new()
	_turret.name = "Turret"
	_turret.position = Vector3(0.0, 2.12, 0.35)
	add_child(_turret)
	_box(_turret, Vector3(2.0, 0.85, 2.3), Vector3(0.0, 0.42, 0.0), green)
	_box(_turret, Vector3(1.1, 0.32, 0.9), Vector3(0.0, 0.95, 0.45), dark)     # 指挥塔
	_box(_turret, Vector3(0.18, 0.95, 0.18), Vector3(0.55, 1.45, 0.7), steel)  # 天线
	# 炮管
	_barrel = Node3D.new()
	_barrel.name = "Barrel"
	_barrel.position = Vector3(0.0, 0.42, -1.15)
	_turret.add_child(_barrel)
	_barrel_rest = _barrel.position
	_box(_barrel, Vector3(0.62, 0.5, 0.5), Vector3(0.0, 0.0, 0.1), dark)      # 防盾
	_box(_barrel, Vector3(0.24, 0.24, 3.6), Vector3(0.0, 0.0, -1.9), steel, 0.6)
	_box(_barrel, Vector3(0.32, 0.32, 0.5), Vector3(0.0, 0.0, -3.65), dark, 0.6)  # 炮口制退器
	_muzzle = Node3D.new()
	_muzzle.position = Vector3(0.0, 0.0, -3.95)
	_barrel.add_child(_muzzle)
	# 同轴机枪
	_box(_turret, Vector3(0.14, 0.14, 0.8), Vector3(0.62, 0.86, -1.25), steel, 0.5)
	_mg_muzzle = Node3D.new()
	_mg_muzzle.position = Vector3(0.62, 0.86, -1.7)
	_turret.add_child(_mg_muzzle)
	# 车长视角相机
	cam = Camera3D.new()
	cam.name = "TankCam"
	cam.fov = 72.0
	cam.near = 0.08
	cam.far = 440.0
	cam.current = false
	add_child(cam)


func set_spawn(pos: Vector3, yaw: float) -> void:
	global_position = pos + Vector3(0.0, 0.15, 0.0)
	hull_yaw = yaw
	rotation.y = yaw
	velocity = Vector3.ZERO
	health = max_health
	alive = true
	driver = null
	seat = 0
	view_mode = 1
	turret_yaw = 0.0
	turret_pitch = 0.0
	cannon_cd = 1.0
	mg_cd = 0.0
	visible = true
	collision_layer = Layers.VEHICLE
	collision_mask = Layers.WORLD | Layers.VEHICLE | Layers.PROP
	if _turret != null:
		_turret.rotation.y = 0.0
	if _barrel != null:
		_barrel.rotation.x = 0.0
	_ai_path = PackedVector2Array()
	_ai_path_idx = 0
	_ai_target_flag = null
	_ai_target = null
	_ai_stand_pos = Vector3.ZERO
	_ai_hold = false
	_ai_scan_t = 0.0
	_ai_flag_t = 0.0
	_ai_repath_t = 0.0
	_ai_stuck_t = 0.0
	_ai_last_pos = global_position
	_ai_reverse_t = 0.0
	_cam_init = false
	ai_active = ai_enabled


func set_ai(on: bool) -> void:
	ai_enabled = on
	ai_active = on and alive and driver == null


func can_enter(p: BattlePlayer) -> bool:
	return alive and driver == null and p != null and p.alive and p.in_vehicle == null


func enter(p: BattlePlayer) -> void:
	if not can_enter(p):
		return
	driver = p
	seat = 0
	view_mode = 1
	ai_active = false
	_ai_target = null
	_ai_path = PackedVector2Array()
	_cam_init = false
	touch_ui = p.touch_ui
	p.in_vehicle = self
	p.control_enabled = false
	p.velocity = Vector3.ZERO
	p.set_physics_process(false)
	p.set_mouse_capture(false)
	if p.cam != null:
		p.cam.current = false
	if p.weapon_view != null:
		p.weapon_view.visible = false
	p.global_position = global_position + Vector3(0.0, 1.2, 0.0)
	if touch_ui != null:
		touch_ui.vehicle_mode = true
		touch_ui.release_all()
	if cam != null:
		cam.current = true
		_update_camera(0.016, true)
	if not p.touch_mode:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	_enter_guard = 0.4
	Sfx.start_loop("tank_engine", -9.0)
	Sfx.play("tank_engine_start", 1.0, -5.0)


func exit_crew() -> void:
	if driver == null:
		return
	var p := driver
	driver = null
	seat = 0
	_cam_init = false
	if cam != null:
		cam.current = false
	Sfx.stop_loop("tank_engine")
	if touch_ui != null:
		touch_ui.vehicle_mode = false
		touch_ui.release_all()
	p.in_vehicle = null
	p.set_physics_process(true)
	p.control_enabled = true
	p.touch_mode = Settings.use_touch_ui() or p.touch_mode
	# 在车侧找一个安全落脚点
	var side := global_transform.basis * Vector3(2.6, 0.0, 0.0)
	if _is_blocked(p.global_position + side + Vector3(0, 2.0, 0)):
		side = -side
	var sp := VoxelGameplay.find_spawn(world, int(global_position.x + side.x), int(global_position.z + side.z))
	p.global_position = sp
	p.velocity = Vector3.ZERO
	p.eye_height = 1.58
	if p.cam != null:
		p.cam.current = true
	if p.weapon_view != null:
		p.weapon_view.visible = true
	p.set_mouse_capture(not p.touch_mode)
	ai_active = ai_enabled and alive
	_ai_target = null
	_ai_target_flag = null
	_ai_path = PackedVector2Array()
	_ai_hold = false
	crew_exited.emit(self)


func seat_name() -> String:
	return SEAT_NAMES[clampi(seat, 0, SEAT_NAMES.size() - 1)]


func view_name() -> String:
	return "第一人称" if view_mode == 0 else "第三人称"


func cycle_seat() -> void:
	seat = (seat + 1) % SEAT_NAMES.size()
	_cam_init = false
	Sfx.play("ui_click", 1.0, -8.0)


func _consume_vehicle_actions() -> void:
	if driver == null or not is_instance_valid(driver) or driver.is_bot:
		return
	var want_view := false
	var want_seat := false
	if driver.touch_mode and touch_ui != null:
		want_view = touch_ui.consume_press("vehicle_view")
		want_seat = touch_ui.consume_press("vehicle_seat")
	else:
		if InputMap.has_action("vehicle_view") and Input.is_action_just_pressed("vehicle_view"):
			want_view = true
		if InputMap.has_action("vehicle_seat") and Input.is_action_just_pressed("vehicle_seat"):
			want_seat = true
	if want_view:
		view_mode = 1 - view_mode
		_cam_init = false
		Sfx.play("ui_click", 1.0, -8.0)
	if want_seat:
		cycle_seat()


func get_vehicle_hud_info() -> Dictionary:
	var wtxt := "机枪 就绪"
	var ready := true
	var ratio := 1.0
	if seat != 2:
		if cannon_cd <= 0.0:
			wtxt = "主炮 就绪"
		else:
			wtxt = "主炮 装填 %.1fs" % cannon_cd
			ready = false
			ratio = clampf(1.0 - cannon_cd / CANNON_COOLDOWN, 0.0, 1.0)
	return {
		"title": display_name,
		"hp": health,
		"max_hp": max_health,
		"seat": seat_name(),
		"view": view_name(),
		"weapon": wtxt,
		"weapon_ready": ready,
		"weapon_ratio": ratio,
		"hint": "F 切换视角 · X 换座",
		"help": "开火=主炮 · 瞄准键=机枪 · 互动=下车",
	}


func get_aim_point() -> Vector3:
	return global_transform * Vector3(0.0, 1.45, 0.0)


func _update_camera(delta: float, instant: bool = false) -> void:
	## 随座位/视角更新玩家相机：第三人称追尾（跟随炮塔朝向，射线防穿墙）或第一人称潜望镜（准星=炮管方向）。
	if cam == null or not alive:
		return
	var wy: float = hull_yaw + turret_yaw
	var pitch: float = turret_pitch
	var flat := Vector3(-sin(wy), 0.0, -cos(wy))
	var gun_dir := Vector3(-sin(wy) * cos(pitch), sin(pitch), -cos(wy) * cos(pitch))
	var pivot := global_position + Vector3(0.0, 2.35, 0.0)
	if view_mode == 0:
		var up_off := 1.18 if seat != 2 else 1.0
		var pos := pivot + Vector3(0.0, up_off, 0.0) + flat * 0.25
		cam.global_position = pos
		cam.global_transform.basis = Basis.from_euler(Vector3(pitch, wy, 0.0))
		_cam_pos = pos
		_cam_init = true
		return
	var dist := 8.6
	var desired := pivot - flat * dist + Vector3.UP * 2.6
	var space := get_world_3d().direct_space_state
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(pivot, desired, Layers.WORLD, [get_rid()])
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var hp: Vector3 = hit["position"]
			var dir := (desired - pivot).normalized()
			desired = pivot + dir * maxf(hp.distance_to(pivot) - 0.5, 1.4)
	if instant or not _cam_init:
		_cam_pos = desired
		_cam_init = true
	else:
		_cam_pos = _cam_pos.lerp(desired, clampf(10.0 * delta, 0.0, 1.0))
	# 防止相机钻进地面
	var gy := 0.0
	if world != null:
		gy = float(world.get_top_solid_y(clampi(int(_cam_pos.x), 0, VoxelWorld.WX - 1), clampi(int(_cam_pos.z), 0, VoxelWorld.WZ - 1))) + 0.6
	if _cam_pos.y < gy:
		_cam_pos.y = gy
	cam.global_position = _cam_pos
	cam.global_transform.basis = Basis.looking_at(gun_dir, Vector3.UP)


func _is_blocked(pos: Vector3) -> bool:
	if world == null:
		return false
	var id := world.get_block(int(pos.x), int(pos.y), int(pos.z))
	return id != Blocks.AIR and id != Blocks.WATER


func _unhandled_input(event: InputEvent) -> void:
	if driver == null or driver.touch_mode:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look_acc += event.relative


func _physics_process(delta: float) -> void:
	if not alive:
		return
	cannon_cd = maxf(0.0, cannon_cd - delta)
	mg_cd = maxf(0.0, mg_cd - delta)
	_step_cd = maxf(0.0, _step_cd - delta)
	_hit_flash = maxf(0.0, _hit_flash - delta)
	_enter_guard = maxf(0.0, _enter_guard - delta)
	var mv := Vector2.ZERO
	var look := Vector2.ZERO
	var want_fire := false
	var want_mg := false
	var has_driver: bool = driver != null and is_instance_valid(driver)
	if has_driver:
		_consume_vehicle_actions()
		if driver.touch_mode and touch_ui != null:
			mv = touch_ui.get_move() if seat == 0 else Vector2.ZERO
			look = touch_ui.consume_look()
			if seat == 2:
				want_fire = false
				want_mg = touch_ui.is_down("ads") or touch_ui.is_down("fire")
			else:
				want_fire = touch_ui.is_down("fire")
				want_mg = touch_ui.is_down("ads")
			if _enter_guard <= 0.0 and touch_ui.consume_press("interact"):
				exit_crew()
				return
		else:
			if seat == 0:
				mv = Vector2(
					(1.0 if Input.is_action_pressed("move_right") else 0.0) - (1.0 if Input.is_action_pressed("move_left") else 0.0),
					(1.0 if Input.is_action_pressed("move_forward") else 0.0) - (1.0 if Input.is_action_pressed("move_back") else 0.0))
			look = _look_acc
			_look_acc = Vector2.ZERO
			want_fire = Input.is_action_pressed("fire") and seat != 2
			want_mg = Input.is_action_pressed("ads")
			if _enter_guard <= 0.0 and Input.is_action_just_pressed("interact"):
				exit_crew()
				return
		if seat != 0:
			mv = Vector2.ZERO
		var sens := (0.0042 * Settings.sens_touch) if driver.touch_mode else (0.0022 * Settings.sens_mouse)
		turret_yaw = wrapf(turret_yaw - look.x * sens, -PI, PI)
		turret_pitch = clampf(turret_pitch - look.y * sens * (-1.0 if Settings.invert_y else 1.0), -0.14, 0.42)
	elif ai_active and ai_enabled:
		mv = _ai_update(delta)
	# 行驶
	var fwd_in := clampf(mv.y, -1.0, 1.0)
	var turn_in := clampf(-mv.x, -1.0, 1.0)
	var speed := 0.0
	if fwd_in > 0.08:
		speed = MAX_SPEED * fwd_in
	elif fwd_in < -0.08:
		speed = REV_SPEED * fwd_in
	hull_yaw = wrapf(hull_yaw + turn_in * TURN_SPEED * delta * (1.0 if speed >= 0.0 else -0.75), -PI, PI)
	rotation.y = hull_yaw
	var fwd := Vector3(-sin(hull_yaw), 0.0, -cos(hull_yaw))
	var tv := fwd * speed
	velocity.x = lerpf(velocity.x, tv.x, clampf(3.5 * delta, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, tv.z, clampf(3.5 * delta, 0.0, 1.0))
	if is_on_floor():
		velocity.y = -1.0
	else:
		velocity.y -= GRAVITY * delta
	var before_pos := global_position
	move_and_slide()
	_try_step(fwd, absf(speed))
	# 爬坡辅助：体素地形处处是 1 格台阶，车体又长又宽，被台阶挡住时抬升尝试跨上去
	if absf(speed) > 0.4 and is_on_floor() and _step_cd <= 0.0 and global_position.distance_to(before_pos) < 0.02:
		_try_climb(fwd)
		if absf(speed) > 0.4 and is_on_floor() and _step_cd <= 0.0 and global_position.distance_to(before_pos) < 0.02:
			_try_climb(-fwd)
	# 炮塔/炮管姿态
	if _turret != null:
		_turret.rotation.y = turret_yaw
	if _barrel != null:
		_barrel.rotation.x = turret_pitch
	# 开火
	if has_driver:
		if want_fire and cannon_cd <= 0.0:
			_fire_cannon()
		if want_mg and mg_cd <= 0.0:
			_fire_mg()
		_update_camera(delta)
	elif ai_active and ai_enabled:
		if _ai_want_cannon and cannon_cd <= 0.0:
			_fire_cannon()
		if _ai_want_mg and mg_cd <= 0.0:
			_fire_mg()
	if global_position.y < -10.0 and alive:
		_destroy(null)


func _try_step(fwd: Vector3, speed: float) -> void:
	if _step_cd > 0.0 or not is_on_floor() or speed < 0.2:
		return
	var step_dir := fwd * 0.7
	if not test_move(global_transform, step_dir):
		return
	var up := Vector3(0.0, RAMP_HEIGHT, 0.0)
	if test_move(global_transform, up):
		return
	var t_up := global_transform.translated(up)
	if test_move(t_up, step_dir):
		return
	var from := t_up.origin + step_dir + Vector3(0.0, 0.5, 0.0)
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -1.8, 0.0), Layers.WORLD))
	if hit.is_empty():
		return
	var hp: Vector3 = hit["position"]
	var rest := Vector3(hp.x, hp.y - 0.16, hp.z)
	if not _can_rest_at(rest):
		return
	global_position = rest + Vector3(0.0, 0.05, 0.0)
	velocity.y = maxf(velocity.y, 0.0)
	_step_cd = 0.12


func _can_rest_at(pos: Vector3) -> bool:
	## 坦克包围盒（略缩小 5cm 防擦边误判）放在 pos 静止时是否与世界方块重叠。
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.6, 1.42, 4.7)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis(Vector3.UP, hull_yaw), pos + Vector3(0.0, 0.95, 0.0))
	q.collision_mask = Layers.WORLD
	q.exclude = [get_rid()]
	return space.intersect_shape(q, 1).is_empty()


func _try_climb(dirv: Vector3) -> bool:
	## 跨台阶辅助：体素地形处处 1 格台阶，而坦克车体 4.8m 长几乎无法靠 move_and_slide 骑上台阶。
	## 被挡住时尝试抬升 0.85–1.9m 并向前跨 2.3–3.6m，落到高 0.15–1.55m 的平台上，并用包围盒重叠检测确认可站立。
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	var cur_floor: float = global_position.y + 0.2
	for lift_v in [0.85, 1.2, 1.55, 1.9]:
		var lift: float = float(lift_v)
		var up := Vector3(0.0, lift, 0.0)
		if test_move(global_transform, up):
			continue
		var t_up := global_transform.translated(up)
		for step_v in [2.3, 2.7, 3.1, 3.6]:
			var step: float = float(step_v)
			if test_move(t_up, dirv * step):
				continue
			var from := t_up.origin + dirv * step + Vector3(0.0, 0.3, 0.0)
			var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -(lift + 1.6), 0.0), Layers.WORLD)
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				continue
			var hp: Vector3 = hit["position"]
			var dy := hp.y - cur_floor
			if dy < 0.15 or dy > 1.55:
				continue
			var rest := Vector3(hp.x, hp.y - 0.16, hp.z)
			if not _can_rest_at(rest):
				continue
			global_position = rest + Vector3(0.0, 0.05, 0.0)
			velocity = Vector3.ZERO
			_step_cd = 0.25
			return true
	return false


func _turret_dir() -> Vector3:
	if _barrel != null:
		return (-_barrel.global_transform.basis.z).normalized()
	return (-global_transform.basis.z).normalized()


# ===================================================================== AI 驾驶 / 炮塔
func _ai_update(delta: float) -> Vector2:
	## 坦克 AI：寻路驶向优先据点 + 到点圈内巡逻 + 炮塔自动索敌 + 主炮/机枪开火。返回移动输入。
	_ai_scan_t -= delta
	_ai_flag_t -= delta
	_ai_repath_t -= delta
	if _ai_scan_t <= 0.0:
		_ai_scan_t = 0.32 + randf() * 0.14
		_ai_pick_target()
	if _ai_target != null and not _ai_target_valid(_ai_target):
		_ai_target = null
	_ai_aim_turret(delta)
	if _ai_flag_t <= 0.0:
		_ai_flag_t = 2.4
		_ai_choose_flag()
	_ai_want_cannon = false
	_ai_want_mg = false
	if _ai_target != null:
		var tp := AIVehicleUtils.aim_point(_ai_target)
		var muzzle_pos: Vector3 = _muzzle.global_position if _muzzle != null else global_position + Vector3(0.0, 2.6, 0.0)
		var to: Vector3 = tp - muzzle_pos
		var dist := to.length()
		if dist > 0.5:
			var ang := _turret_dir().angle_to(to.normalized())
			var is_veh: bool = _ai_target.is_in_group("vehicles") or _ai_target.is_in_group("behemoths")
			if ang < deg_to_rad(5.0) and dist < 68.0 and _has_los(muzzle_pos, tp):
				_ai_want_mg = true
			if ang < deg_to_rad(2.8) and dist < 62.0 and _ai_reverse_t <= 0.0 and (is_veh or dist < 50.0) and _has_los(muzzle_pos, tp):
				_ai_want_cannon = true
	return _ai_drive(delta)


func _has_los(from: Vector3, to: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	if space == null:
		return false
	var q := PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD, [get_rid()])
	return space.intersect_ray(q).is_empty()


func _ai_target_valid(e) -> bool:
	if e == null or not is_instance_valid(e) or not AIVehicleUtils.entity_alive(e):
		return false
	if AIVehicleUtils.entity_team(e) == team:
		return false
	return e.global_position.distance_to(global_position) <= 72.0


func _ai_pick_target() -> void:
	## 炮塔索敌：55m 内敌方士兵/载具/巨兽，优先载具/巨兽；50m 内要求视线不被世界方块挡住。
	var space := get_world_3d().direct_space_state
	if space == null:
		return
	var eye := global_position + Vector3(0.0, 2.6, 0.0)
	var best = null
	var best_score := 1.0e9
	for e in get_tree().get_nodes_in_group("soldiers"):
		if e == null or not is_instance_valid(e) or not AIVehicleUtils.entity_alive(e) or AIVehicleUtils.entity_team(e) == team:
			continue
		var ap := AIVehicleUtils.aim_point(e)
		var dist := ap.distance_to(eye)
		if dist > 52.0 or dist < 2.0:
			continue
		var score := dist + 10.0
		if e == _ai_target:
			score *= 0.8
		if score < best_score and AIVehicleUtils.has_los(space, eye, ap, [get_rid()], Layers.WORLD):
			best_score = score
			best = e
	for e in get_tree().get_nodes_in_group("vehicles"):
		if e == null or e == self or not is_instance_valid(e) or not AIVehicleUtils.entity_alive(e) or AIVehicleUtils.entity_team(e) == team:
			continue
		var ap2 := AIVehicleUtils.aim_point(e)
		var dist2 := ap2.distance_to(eye)
		if dist2 > 62.0 or dist2 < 2.0:
			continue
		var score2 := dist2
		if e.is_in_group("behemoths"):
			score2 *= 0.75
		elif e.is_in_group("planes"):
			score2 *= 0.9
		else:
			score2 *= 0.7
		if e == _ai_target:
			score2 *= 0.8
		if score2 < best_score and AIVehicleUtils.has_los(space, eye, ap2, [get_rid()], Layers.WORLD):
			best_score = score2
			best = e
	_ai_target = best


func _ai_aim_turret(delta: float) -> void:
	if _ai_target == null:
		var back := wrapf(0.0 - turret_yaw, -PI, PI)
		turret_yaw = wrapf(turret_yaw + clampf(back, -0.8 * delta, 0.8 * delta), -PI, PI)
		turret_pitch = lerpf(turret_pitch, 0.0, clampf(2.0 * delta, 0.0, 1.0))
		return
	var eye := global_position + Vector3(0.0, 2.4, 0.0)
	var ap := AIVehicleUtils.aim_point(_ai_target)
	var to: Vector3 = ap - eye
	if to.length() < 0.1:
		return
	var want_world_yaw := atan2(-to.x, -to.z)
	var want_turret := wrapf(want_world_yaw - hull_yaw, -PI, PI)
	var want_pitch := clampf(asin(clampf(to.normalized().y, -1.0, 1.0)), -0.14, 0.42)
	var dy := wrapf(want_turret - turret_yaw, -PI, PI)
	turret_yaw = wrapf(turret_yaw + clampf(dy, -3.2 * delta, 3.2 * delta), -PI, PI)
	turret_pitch = lerpf(turret_pitch, want_pitch, clampf(4.0 * delta, 0.0, 1.0))


func _ai_flag_score(f: FlagPoint) -> float:
	var d := Vector2(f.center.x - global_position.x, f.center.z - global_position.z).length()
	var score := d
	var enemy_adv: bool = f.cap_team != "" and f.cap_team != team
	if f.owner_team == team:
		if f.contested or enemy_adv:
			score = d * 0.55 - 30.0
		else:
			score += 120.0
	else:
		if f.contested:
			score -= 22.0
		if f.cap_team == team:
			score -= 14.0
		if enemy_adv:
			score -= 8.0
	score += float((f.flag_id.unicode_at(0) + (0 if team == "blue" else 2)) % 3) * 6.0
	return score


func _ai_flag_stand(f: FlagPoint) -> Vector3:
	var r := minf(f.radius * 0.55, 5.0)
	var a := float((f.flag_id.unicode_at(0) * 37 + (11 if team == "blue" else 47)) % 360) / 57.3
	return f.center + Vector3(cos(a) * r, 0.0, sin(a) * r)


func _ai_choose_flag() -> void:
	if flags.is_empty():
		return
	var best: FlagPoint = null
	var best_score := 1.0e9
	var cur_score := 1.0e9
	for f in flags:
		if f == null:
			continue
		var sc := _ai_flag_score(f)
		if f == _ai_target_flag:
			cur_score = sc
		if sc < best_score:
			best_score = sc
			best = f
	if best == null:
		return
	if _ai_target_flag != null and _ai_target_flag != best and cur_score <= best_score + 12.0:
		return
	if best != _ai_target_flag:
		_ai_target_flag = best
		_ai_stand_pos = _ai_flag_stand(best)
		_ai_repath_t = 0.0
		_ai_path = PackedVector2Array()
		_ai_hold = false


func _ai_drive(delta: float) -> Vector2:
	## 返回移动输入 (x 转向, y 前后)：沿 A* 路径驶向据点站位点，到点圈内缓慢转圈；卡住则倒车转向。
	if _ai_reverse_t > 0.0:
		_ai_reverse_t -= delta
		return Vector2(-_ai_reverse_turn, -1.0)
	if _ai_target_flag == null:
		return Vector2.ZERO
	var sp := _ai_stand_pos if _ai_stand_pos != Vector3.ZERO else _ai_target_flag.center
	var to_sp := Vector3(sp.x - global_position.x, 0.0, sp.z - global_position.z)
	var inside := _ai_target_flag.is_inside(global_position)
	if inside and (to_sp.length() < 2.8 or _ai_hold):
		_ai_hold = true
		var ahead := global_position + Vector3(-sin(hull_yaw), 0.0, -cos(hull_yaw)) * 1.6
		if not _ai_target_flag.is_inside(ahead):
			return Vector2(-0.85, 0.35)
		return Vector2(-0.55, 0.2)
	if _ai_hold and not inside:
		_ai_hold = false
		_ai_repath_t = 0.0
	if _ai_repath_t <= 0.0 or _ai_path.size() == 0:
		_ai_repath_t = 1.9 + randf() * 0.7
		if nav != null:
			_ai_path = nav.find_path(global_position, sp)
		else:
			_ai_path = PackedVector2Array()
		_ai_path_idx = 0
	var dirw := Vector3.ZERO
	if _ai_path.size() > 0 and _ai_path_idx < _ai_path.size():
		while _ai_path_idx < _ai_path.size() - 1:
			var wp: Vector2 = _ai_path[_ai_path_idx]
			if Vector2(wp.x - global_position.x, wp.y - global_position.z).length() < 2.6:
				_ai_path_idx += 1
			else:
				break
		var wp2: Vector2 = _ai_path[_ai_path_idx]
		var to_wp := Vector3(wp2.x - global_position.x, 0.0, wp2.y - global_position.z)
		if to_wp.length() < 2.8:
			if _ai_path_idx < _ai_path.size() - 1:
				_ai_path_idx += 1
			if to_sp.length() < 0.5:
				_ai_hold = true
				return Vector2(-0.5, 0.2)
			dirw = to_sp.normalized()
		else:
			dirw = to_wp.normalized()
		if _ai_path_idx >= _ai_path.size() - 1 and to_sp.length() < 9.0:
			dirw = to_sp.normalized()
	else:
		if to_sp.length() < 0.6:
			_ai_hold = true
			return Vector2(-0.5, 0.2)
		dirw = to_sp.normalized()
	var want_yaw := atan2(-dirw.x, -dirw.z)
	var diff := wrapf(want_yaw - hull_yaw, -PI, PI)
	var turn := clampf(diff * 2.4, -1.0, 1.0)
	var fwd_in := 1.0 if absf(diff) < 0.75 else (0.45 if absf(diff) < 1.25 else 0.0)
	# 卡住检测：每 2 秒位移不足 0.5m → 倒车 1.3s + 重新寻路
	_ai_stuck_t += delta
	if _ai_stuck_t >= 2.0:
		var moved := global_position.distance_to(_ai_last_pos)
		_ai_last_pos = global_position
		_ai_stuck_t = 0.0
		if moved < 0.5:
			_ai_reverse_t = 1.3
			_ai_reverse_turn = 1.0 if randf() < 0.5 else -1.0
			_ai_repath_t = 0.0
			_ai_hold = false
	return Vector2(-turn, fwd_in)


func _fire_cannon() -> void:
	cannon_cd = CANNON_COOLDOWN
	shells_fired += 1
	var muzzle: Vector3 = _muzzle.global_position if _muzzle != null else global_position + Vector3(0.0, 2.5, 0.0)
	var dir := _turret_dir()
	Sfx.play("cannon_tank", randf_range(0.96, 1.04), 0.0)
	# 炮管后坐
	if _barrel != null:
		var tw := create_tween()
		tw.tween_property(_barrel, "position", _barrel_rest + Vector3(0.0, 0.0, 0.55), 0.06)
		tw.tween_property(_barrel, "position", _barrel_rest, 0.38)
	if fx != null:
		fx.spawn_muzzle_smoke(muzzle, dir, 2.2)
	var space := get_world_3d().direct_space_state
	var hit_pos := muzzle + dir * 260.0
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(muzzle, muzzle + dir * 260.0, Layers.SHOOT_MASK, [get_rid()])
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			hit_pos = hit["position"]
			var col = hit.get("collider", null)
			if col != null and col != self and col.has_method("take_damage"):
				var is_veh: bool = col.is_in_group("vehicles")
				col.take_damage(CANNON_DAMAGE * (1.6 if is_veh else 1.0), driver if driver != null else self, "cannon_tank", hit_pos, false)
	if fx != null:
		fx.spawn_explosion(hit_pos, CANNON_RADIUS, world, true, true)
	var cs := get_tree().current_scene
	if cs != null and cs.has_method("net_explosion"):
		cs.net_explosion(hit_pos, CANNON_RADIUS)
	_area_damage(hit_pos, CANNON_RADIUS, CANNON_DAMAGE, "cannon_tank")


func _fire_mg() -> void:
	mg_cd = MG_COOLDOWN
	shots_fired += 1
	var origin: Vector3 = _mg_muzzle.global_position if _mg_muzzle != null else global_position + Vector3(0.0, 2.8, 0.0)
	var dir := _turret_dir()
	var right := dir.cross(Vector3.UP).normalized()
	if right.length() < 0.1:
		right = Vector3.RIGHT
	var up := right.cross(dir).normalized()
	var r := deg_to_rad(2.4) * sqrt(randf())
	var ang := randf() * TAU
	dir = (dir + (right * cos(ang) + up * sin(ang)) * tan(r)).normalized()
	Sfx.play("mg_tank", randf_range(0.94, 1.06), -5.0)
	var space := get_world_3d().direct_space_state
	var end := origin + dir * 170.0
	var hit_pos := end
	if space != null:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, end, Layers.SHOOT_MASK, [get_rid()]))
		if not hit.is_empty():
			hit_pos = hit["position"]
			var col = hit.get("collider", null)
			if col != null and col != self and col.has_method("take_damage"):
				var is_veh: bool = col.is_in_group("vehicles")
				col.take_damage(MG_DAMAGE * (0.5 if is_veh else 1.0), driver if driver != null else self, "mg_tank", hit_pos, false)
			elif fx != null:
				fx.spawn_impact(hit_pos, hit.get("normal", Vector3.UP), "stone", true)
	if fx != null:
		fx.spawn_tracer(origin, hit_pos, Color(1.0, 0.8, 0.4), 0.032)


func _area_damage(pos: Vector3, radius: float, dmg_max: float, weapon_id: String) -> void:
	var shooter = driver if driver != null else self
	for gname in ["soldiers", "vehicles"]:
		for e in get_tree().get_nodes_in_group(gname):
			if e == null or not is_instance_valid(e) or e == self:
				continue
			if driver == null and AIVehicleUtils.entity_team(e) == team:
				continue
			var ep: Vector3 = e.global_position + Vector3(0.0, 1.0, 0.0)
			var d := ep.distance_to(pos)
			if d > radius:
				continue
			var mult := clampf(1.0 - (d - 0.5) / maxf(radius - 0.5, 0.1), 0.12, 1.0)
			var dmg := dmg_max * mult * (1.6 if str(gname) == "vehicles" else 1.0)
			if e.has_method("take_damage"):
				e.take_damage(dmg, shooter, weapon_id, ep, false)


func take_damage(amount: float, attacker = null, weapon_id: String = "", hit_pos: Vector3 = Vector3.ZERO, is_head: bool = false) -> void:
	if not alive:
		return
	# 反载具平衡：RPG 直接命中+溅射合计过高（约 450），对坦克打折让它能扛 2 发；机枪/航弹同理微调
	var mult := 1.0
	if weapon_id == "launcher_rpg":
		mult = 0.55
	elif weapon_id == "behemoth_mg" or weapon_id == "plane_mg":
		mult = 0.5
	elif weapon_id == "behemoth_bomb" or weapon_id == "plane_bomb":
		mult = 0.8
	amount *= mult
	health -= amount
	_last_hit_weapon = weapon_id
	_last_hit_by = attacker
	_hit_flash = 0.12
	if _body_mat != null:
		_body_mat.albedo_color = Color(0.55, 0.42, 0.25) if _hit_flash > 0.0 else Color(0.27, 0.32, 0.21)
	Sfx.play("hit_metal", 0.6, -2.0)
	if health <= 0.0:
		health = 0.0
		_destroy(attacker)


func _destroy(attacker) -> void:
	if not alive:
		return
	alive = false
	ai_active = false
	ai_enabled = false
	if driver != null:
		exit_crew()
	var pos := global_position + Vector3(0.0, 1.4, 0.0)
	if fx != null:
		fx.spawn_explosion(pos, 6.2, world, true, true)
	var cs2 := get_tree().current_scene
	if cs2 != null and cs2.has_method("net_explosion"):
		cs2.net_explosion(pos, 6.2)
	# 殉爆伤害
	var shooter = attacker
	for gname in ["soldiers", "vehicles"]:
		for e in get_tree().get_nodes_in_group(gname):
			if e == null or not is_instance_valid(e) or e == self:
				continue
			var ep: Vector3 = e.global_position + Vector3(0.0, 1.0, 0.0)
			var d := ep.distance_to(pos)
			if d > 7.5:
				continue
			var mult := clampf(1.0 - (d - 0.8) / 6.7, 0.15, 1.0)
			if e.has_method("take_damage"):
				e.take_damage(160.0 * mult, shooter, "tank_explosion", ep, false)
	destroyed.emit(self)
	visible = false
	collision_layer = 0
	collision_mask = 0
	queue_free()
