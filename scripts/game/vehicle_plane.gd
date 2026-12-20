class_name PlaneVehicle
extends CharacterBody3D
## 体素双翼战斗机：程序化模型（木/帆布/金属 + 队色条纹、旋转螺旋桨、前后机枪），AI 沿大环线飞行并攻击/投弹；
## 玩家可互动键登机：座位 0 飞行员（W/S 俯冲/拉升、A/D 或鼠标转向、前机枪），座位 1 后座机枪手（自动驾驶盘旋、瞄准后射机枪）；
## F 切换第一人称座舱 / 第三人称追尾，X 换座；被击毁后坠毁燃烧，由 GameMain 定时重生。

signal destroyed(plane)
signal crew_exited(plane)

const MAX_HEALTH := 180.0
const SPEED := 15.0
const ORBIT_C := Vector3(96.0, 31.0, 96.0)
const ORBIT_R := 66.0
const MG_DAMAGE := 13.0
const MG_COOLDOWN := 0.085
const SEAT_NAMES := ["飞行员", "后座机枪手"]
const BASE_BODY_COL := Color(0.52, 0.36, 0.20)

var team := "blue"
var display_name := "战斗机"
var alive := true
var health := MAX_HEALTH
var max_health := MAX_HEALTH
var world: VoxelWorld = null
var fx: BattleFx = null
var game = null
var kills := 0
var ai_enabled := true
var ai_active := true
var passenger: BattlePlayer = null
var seat := 0
var view_mode := 1
var home_point := Vector3.ZERO
var shots_fired := 0
var bombs_dropped := 0
var ai_state := "orbit"
var touch_ui: TouchUI = null

var _yaw := 0.0
var _pitch := 0.0
var _roll := 0.0
var _orbit_ang := 0.0
var _orbit_dir := 1.0
var _t := 0.0
var _target = null
var _attack_t := 0.0
var _attack_cd := 0.0
var _scan_t := 0.0
var _mg_cd := 0.0
var _burst_n := 0
var _burst_pause := 0.0
var _bomb_cd := 8.0
var _dead_t := 0.0
var _dead_boom_t := 0.0
var _hit_flash := 0.0
var _flashing := false
var _prop: Node3D = null
var _prop_angle := 0.0
var _muzzle: Node3D = null
var _rear_muzzle: Node3D = null
var _body_mat: StandardMaterial3D = null
var _cam: Camera3D = null
var _cam_pos := Vector3.ZERO
var _cam_init := false
var _look_acc := Vector2.ZERO
var _rear_yaw := 0.0
var _rear_pitch := 0.0
var _enter_guard := 0.0
var _initialized := false
var _last_hit_by = null
var _last_hit_weapon := ""


func _ready() -> void:
	if _initialized:
		return
	_initialized = true
	collision_layer = Layers.VEHICLE
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(8.8, 2.8, 7.2)
	cs.shape = shape
	cs.position = Vector3(0.0, 0.3, 0.0)
	add_child(cs)
	add_to_group("vehicles")
	add_to_group("planes")
	_build_model()


func _build_model() -> void:
	var wood := Color(0.52, 0.36, 0.20)
	var wood_dark := Color(0.34, 0.24, 0.14)
	var canvas := Color(0.78, 0.72, 0.54)
	var metal := Color(0.36, 0.38, 0.39)
	var dark := Color(0.13, 0.13, 0.14)
	var tc: Color = Color(0.22, 0.44, 0.86) if team == "blue" else Color(0.84, 0.24, 0.18)
	# 机身（木色 + 帆布蒙皮）
	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = BASE_BODY_COL
	_body_mat.roughness = 0.82
	var hull := AIVehicleUtils.add_box(self, Vector3(1.35, 1.35, 6.0), Vector3(0.0, 0.0, 0.25), wood)
	hull.material_override = _body_mat
	AIVehicleUtils.add_box(self, Vector3(1.4, 0.55, 4.2), Vector3(0.0, 0.55, 0.5), canvas)
	AIVehicleUtils.add_box(self, Vector3(1.55, 1.55, 1.1), Vector3(0.0, 0.0, -2.75), metal, 0.55, 0.45)
	AIVehicleUtils.add_box(self, Vector3(1.1, 1.1, 0.6), Vector3(0.0, 0.0, -3.45), wood_dark)
	# 螺旋桨
	_prop = Node3D.new()
	_prop.name = "Propeller"
	_prop.position = Vector3(0.0, 0.0, -3.82)
	add_child(_prop)
	AIVehicleUtils.add_box(_prop, Vector3(0.26, 3.1, 0.09), Vector3.ZERO, dark)
	AIVehicleUtils.add_box(_prop, Vector3(0.34, 0.34, 0.26), Vector3.ZERO, metal)
	# 双翼 + 队色条纹
	AIVehicleUtils.add_box(self, Vector3(9.4, 0.24, 1.55), Vector3(0.0, -0.25, -0.55), canvas)
	AIVehicleUtils.add_box(self, Vector3(9.4, 0.24, 1.55), Vector3(0.0, 1.35, -0.85), canvas)
	for sx in [-3.35, 3.35]:
		AIVehicleUtils.add_box(self, Vector3(0.95, 0.27, 1.58), Vector3(sx, 1.36, -0.85), tc)
		AIVehicleUtils.add_box(self, Vector3(0.95, 0.27, 1.58), Vector3(sx, -0.24, -0.55), tc)
	# 翼间支柱
	for sx in [-2.9, 2.9]:
		AIVehicleUtils.add_box(self, Vector3(0.14, 1.55, 0.14), Vector3(sx, 0.55, -0.7), wood_dark)
	for sx in [-1.2, 1.2]:
		AIVehicleUtils.add_box(self, Vector3(0.12, 1.55, 0.12), Vector3(sx, 0.55, -0.7), wood_dark)
	# 尾翼十字
	AIVehicleUtils.add_box(self, Vector3(3.5, 0.18, 1.15), Vector3(0.0, 0.22, 3.0), canvas)
	AIVehicleUtils.add_box(self, Vector3(0.18, 1.65, 1.15), Vector3(0.0, 1.0, 3.15), tc)
	# 前/后座舱
	AIVehicleUtils.add_box(self, Vector3(0.95, 0.3, 1.05), Vector3(0.0, 0.78, -0.25), dark)
	AIVehicleUtils.add_box(self, Vector3(0.72, 0.36, 0.1), Vector3(0.0, 1.02, -0.72), Color(0.55, 0.68, 0.72), 0.3, 0.4)
	AIVehicleUtils.add_box(self, Vector3(0.95, 0.3, 1.0), Vector3(0.0, 0.78, 1.15), dark)
	# 前机枪（机头双管）
	for sx in [-0.42, 0.42]:
		AIVehicleUtils.add_box(self, Vector3(0.11, 0.11, 1.1), Vector3(sx, 0.62, -2.55), metal, 0.5, 0.6)
	_muzzle = Node3D.new()
	_muzzle.name = "Muzzle"
	_muzzle.position = Vector3(0.0, 0.62, -3.2)
	add_child(_muzzle)
	# 后座机枪（朝后 +Z）
	AIVehicleUtils.add_box(self, Vector3(0.13, 0.13, 1.2), Vector3(0.0, 1.05, 1.95), metal, 0.5, 0.6)
	AIVehicleUtils.add_box(self, Vector3(0.5, 0.12, 0.12), Vector3(0.0, 1.05, 1.4), dark)
	_rear_muzzle = Node3D.new()
	_rear_muzzle.name = "RearMuzzle"
	_rear_muzzle.position = Vector3(0.0, 1.05, 2.55)
	add_child(_rear_muzzle)
	# 起落架
	for sx in [-1.35, 1.35]:
		AIVehicleUtils.add_box(self, Vector3(0.14, 1.05, 0.14), Vector3(sx, -1.05, -1.45), wood_dark)
		AIVehicleUtils.add_box(self, Vector3(0.56, 0.56, 0.56), Vector3(sx, -1.62, -1.45), dark, 0.9, 0.0)
	AIVehicleUtils.add_box(self, Vector3(0.12, 0.6, 0.12), Vector3(0.0, -0.75, 2.7), wood_dark)
	AIVehicleUtils.add_box(self, Vector3(0.28, 0.28, 0.28), Vector3(0.0, -1.1, 2.7), dark, 0.9, 0.0)
	# 座舱/追尾相机
	_cam = Camera3D.new()
	_cam.name = "PlaneCam"
	_cam.fov = 74.0
	_cam.near = 0.08
	_cam.far = 560.0
	_cam.current = false
	add_child(_cam)


func set_spawn(pos: Vector3, yaw_in: float = 0.0, home: Vector3 = Vector3.ZERO) -> void:
	global_position = pos
	home_point = home if home != Vector3.ZERO else pos
	_orbit_ang = atan2(pos.z - ORBIT_C.z, pos.x - ORBIT_C.x) if Vector2(pos.x - ORBIT_C.x, pos.z - ORBIT_C.z).length() > 1.0 else 0.0
	_orbit_dir = -1.0 if team == "blue" else 1.0
	var tan := Vector3(-sin(_orbit_ang), 0.0, cos(_orbit_ang)) * _orbit_dir
	_yaw = atan2(-tan.x, -tan.z) if yaw_in == 0.0 else yaw_in
	_pitch = 0.0
	_roll = -_orbit_dir * 0.32
	health = max_health
	alive = true
	visible = true
	collision_layer = Layers.VEHICLE
	velocity = Vector3.ZERO
	_target = null
	ai_state = "orbit"
	_attack_t = 0.0
	_attack_cd = 0.0
	_scan_t = 0.0
	_mg_cd = 0.0
	_burst_n = 0
	_burst_pause = 0.0
	_bomb_cd = randf_range(5.0, 9.0)
	_dead_t = 0.0
	_hit_flash = 0.0
	_flashing = false
	passenger = null
	seat = 0
	view_mode = 1
	_cam_init = false
	_enter_guard = 0.0
	ai_active = ai_enabled
	_t = randf() * 10.0
	global_transform = Transform3D(Basis.from_euler(Vector3(_pitch, _yaw, _roll)), global_position)
	if _body_mat != null:
		_body_mat.albedo_color = BASE_BODY_COL


func set_ai(on: bool) -> void:
	ai_enabled = on
	ai_active = on and alive and passenger == null


func can_enter(p: BattlePlayer) -> bool:
	return alive and passenger == null and p != null and p.alive and p.in_vehicle == null


func enter(p: BattlePlayer) -> void:
	if not can_enter(p):
		return
	passenger = p
	seat = 0
	view_mode = 1
	ai_active = false
	_target = null
	ai_state = "orbit"
	_cam_init = false
	_enter_guard = 0.4
	_roll = 0.0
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
	p.global_position = global_position
	if touch_ui != null:
		touch_ui.vehicle_mode = true
		touch_ui.release_all()
	if _cam != null:
		_cam.current = true
		_update_camera(0.016, true)
	if not p.touch_mode:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	Sfx.play("tank_engine_start", 1.5, -6.0)
	Sfx.start_loop("tank_engine", -13.0)


func exit_crew() -> void:
	if passenger == null:
		return
	var p := passenger
	passenger = null
	seat = 0
	_cam_init = false
	if _cam != null:
		_cam.current = false
	Sfx.stop_loop("tank_engine")
	if touch_ui != null:
		touch_ui.vehicle_mode = false
		touch_ui.release_all()
	p.in_vehicle = null
	p.set_physics_process(true)
	p.control_enabled = true
	p.touch_mode = Settings.use_touch_ui() or p.touch_mode
	# 跳伞：落到飞机下方最近的安全地面
	var gx := clampi(int(global_position.x), 2, VoxelWorld.WX - 3)
	var gz := clampi(int(global_position.z), 2, VoxelWorld.WZ - 3)
	var sp := VoxelGameplay.find_spawn(world, gx, gz)
	p.global_position = sp
	p.velocity = Vector3.ZERO
	p.eye_height = 1.58
	if p.cam != null:
		p.cam.current = true
	if p.weapon_view != null:
		p.weapon_view.visible = true
	p.set_mouse_capture(not p.touch_mode)
	ai_active = ai_enabled and alive
	ai_state = "orbit"
	_target = null
	crew_exited.emit(self)


func seat_name() -> String:
	return SEAT_NAMES[clampi(seat, 0, SEAT_NAMES.size() - 1)]


func view_name() -> String:
	return "第一人称" if view_mode == 0 else "第三人称"


func cycle_seat() -> void:
	seat = (seat + 1) % SEAT_NAMES.size()
	if seat == 1:
		_rear_yaw = wrapf(_yaw + PI, -PI, PI)
		_rear_pitch = 0.15
	_cam_init = false
	Sfx.play("ui_click", 1.0, -8.0)


func _consume_vehicle_actions() -> void:
	if passenger == null or not is_instance_valid(passenger) or passenger.is_bot:
		return
	var want_view := false
	var want_seat := false
	if passenger.touch_mode and touch_ui != null:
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
	return {
		"title": display_name,
		"hp": health,
		"max_hp": max_health,
		"seat": seat_name(),
		"view": view_name(),
		"weapon": "前机枪 就绪" if seat == 0 else "后座机枪 就绪",
		"weapon_ready": true,
		"weapon_ratio": 1.0,
		"hint": "F 切换视角 · X 换座",
		"help": "W/S 俯冲/拉升 · A/D 转向 · 开火=机枪" if seat == 0 else "自动驾驶盘旋 · 瞄准后射机枪",
	}


func get_aim_point() -> Vector3:
	return global_position


func _forward_dir() -> Vector3:
	return Vector3(-sin(_yaw) * cos(_pitch), sin(_pitch), -cos(_yaw) * cos(_pitch))


func _terrain_y(x: float, z: float) -> float:
	if world == null:
		return 8.0
	return float(world.get_top_solid_y(clampi(int(x), 0, VoxelWorld.WX - 1), clampi(int(z), 0, VoxelWorld.WZ - 1)))


func _unhandled_input(event: InputEvent) -> void:
	if passenger == null or passenger.touch_mode:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_look_acc += event.relative


func _spin_prop(delta: float) -> void:
	if _prop == null:
		return
	var spd := 46.0 if alive else 14.0
	_prop_angle = wrapf(_prop_angle + spd * delta, -PI, PI)
	_prop.rotation.z = _prop_angle


func _physics_process(delta: float) -> void:
	_t += delta
	_mg_cd = maxf(0.0, _mg_cd - delta)
	_enter_guard = maxf(0.0, _enter_guard - delta)
	_spin_prop(delta)
	if _flashing:
		_hit_flash -= delta
		if _hit_flash <= 0.0:
			_flashing = false
			if _body_mat != null:
				_body_mat.albedo_color = BASE_BODY_COL
	if not alive:
		_update_dead(delta)
		return
	_scan_t -= delta
	_attack_cd = maxf(0.0, _attack_cd - delta)
	if _scan_t <= 0.0:
		_scan_t = 0.42 + randf() * 0.15
		_pick_target()
	if _target != null and not _target_valid(_target):
		_target = null
		if ai_state == "attack":
			ai_state = "return"
			_attack_cd = 1.6
	if passenger != null and is_instance_valid(passenger):
		_handle_passenger(delta)
	elif ai_active and ai_enabled:
		_ai_fly(delta)
	else:
		_steer_toward(_orbit_point(), delta, SPEED)
	# 重新同步碰撞体位置（CharacterBody3D 直接位移后保证射线命中位置正确）
	if alive:
		global_transform = Transform3D(Basis.from_euler(Vector3(_pitch, _yaw, _roll)), global_position)


func _update_dead(delta: float) -> void:
	## 被击毁后的坠毁动画：翻滚下坠 + 连续小爆炸 + 最终爆炸消失。
	if _dead_t < 0.0:
		return
	_dead_t += delta
	_dead_boom_t -= delta
	velocity.y -= 14.0 * delta
	global_position += velocity * delta
	_roll += delta * 4.5
	_pitch = lerpf(_pitch, -0.7, clampf(1.2 * delta, 0.0, 1.0))
	global_transform = Transform3D(Basis.from_euler(Vector3(_pitch, _yaw, _roll)), global_position)
	if _dead_boom_t <= 0.0 and fx != null:
		_dead_boom_t = 0.22
		fx.spawn_explosion(global_position, 1.9, null, false, false)
	if _dead_t >= 1.6 or global_position.y < _terrain_y(global_position.x, global_position.z) + 1.0:
		_dead_t = -1.0
		visible = false
		if fx != null:
			fx.spawn_explosion(global_position, 4.6, world, false, true)


func take_damage(amount: float, attacker = null, weapon_id: String = "", hit_pos: Vector3 = Vector3.ZERO, is_head: bool = false) -> void:
	if not alive:
		return
	_last_hit_by = attacker
	_last_hit_weapon = weapon_id
	health -= amount
	_hit_flash = 0.14
	_flashing = true
	if _body_mat != null:
		_body_mat.albedo_color = Color(0.78, 0.44, 0.26)
	Sfx.play("hit_metal", randf_range(0.9, 1.15), -4.0)
	if health <= 0.0:
		health = 0.0
		_destroy(attacker)


func _destroy(attacker) -> void:
	if not alive:
		return
	alive = false
	ai_active = false
	if passenger != null:
		exit_crew()
	var pos := global_position
	var aname := "-"
	if _last_hit_by != null and is_instance_valid(_last_hit_by):
		aname = str(_last_hit_by.get("display_name")) if _last_hit_by.get("display_name") != null else str(_last_hit_by.name)
	print("[WARFARE] plane down team=%s pos=(%.0f,%.0f,%.0f) by=%s weapon=%s shots=%d bombs=%d" % [team, pos.x, pos.y, pos.z, aname, _last_hit_weapon, shots_fired, bombs_dropped])
	_dead_t = 0.0
	_dead_boom_t = 0.25
	velocity = _forward_dir() * 9.0 + Vector3(0.0, -1.5, 0.0)
	velocity.y = -1.5
	collision_layer = 0
	AIVehicleUtils.explode_ground(game, pos, 5.5, 70.0, team, self, "plane_explosion", fx, world, false, 1.2)
	destroyed.emit(self)


# ===================================================================== 玩家乘坐（双座）
func _handle_passenger(delta: float) -> void:
	var p := passenger
	if p == null or not is_instance_valid(p):
		passenger = null
		ai_active = ai_enabled and alive
		return
	_consume_vehicle_actions()
	var mv := Vector2.ZERO
	var look := Vector2.ZERO
	var want_fire := false
	var exit_now := false
	var touch: bool = p.touch_mode and touch_ui != null
	if touch:
		mv = touch_ui.get_move()
		look = touch_ui.consume_look()
		want_fire = touch_ui.is_down("fire")
		if _enter_guard <= 0.0 and touch_ui.consume_press("interact"):
			exit_now = true
	else:
		mv = Vector2(
			(1.0 if Input.is_action_pressed("move_right") else 0.0) - (1.0 if Input.is_action_pressed("move_left") else 0.0),
			(1.0 if Input.is_action_pressed("move_forward") else 0.0) - (1.0 if Input.is_action_pressed("move_back") else 0.0))
		look = _look_acc
		_look_acc = Vector2.ZERO
		want_fire = Input.is_action_pressed("fire")
		if _enter_guard <= 0.0 and Input.is_action_just_pressed("interact"):
			exit_now = true
	if exit_now:
		exit_crew()
		return
	var sens: float = (0.0030 * Settings.sens_touch) if touch else (0.0018 * Settings.sens_mouse)
	var inv := -1.0 if Settings.invert_y else 1.0
	if seat == 0:
		# 飞行员：A/D 或鼠标横向转向，W/S 俯冲/拉升（鼠标上移=拉升）
		_yaw = wrapf(_yaw - mv.x * 1.15 * delta - look.x * sens, -PI, PI)
		_pitch += (-mv.y * 0.85 + look.y * sens * 1.6 * inv) * delta
		_pitch = clampf(_pitch, -0.55, 0.45)
		_roll = lerpf(_roll, clampf(-mv.x * 0.55 - look.x * sens * 3.0, -0.6, 0.6), clampf(4.0 * delta, 0.0, 1.0))
		var terrain := _terrain_y(global_position.x, global_position.z)
		if global_position.y < terrain + 12.0:
			_pitch = lerpf(_pitch, 0.32, clampf(4.0 * delta, 0.0, 1.0))
		elif global_position.y > 42.0:
			_pitch = lerpf(_pitch, -0.28, clampf(4.0 * delta, 0.0, 1.0))
		_apply_flight(delta, SPEED)
		if want_fire and _mg_cd <= 0.0:
			_fire_mg(_forward_dir(), true)
	else:
		# 后座机枪手：自动驾驶保持盘旋；鼠标/触屏旋转后射机枪
		_steer_toward(_orbit_point(), delta, SPEED)
		_rear_yaw = wrapf(_rear_yaw - look.x * sens, -PI, PI)
		_rear_pitch = clampf(_rear_pitch + look.y * sens * 1.5 * inv, -0.5, 0.95)
		if want_fire and _mg_cd <= 0.0:
			var rd := Vector3(-sin(_rear_yaw) * cos(_rear_pitch), sin(_rear_pitch), -cos(_rear_yaw) * cos(_rear_pitch))
			_fire_mg(rd, false)
	_update_camera(delta)


func _update_camera(delta: float, instant: bool = false) -> void:
	## 第三人称追尾（默认，沿枪口朝向，射线防穿墙） / 第一人称座舱视角。
	if _cam == null or not alive:
		return
	var gun_dir := _forward_dir() if seat == 0 else Vector3(-sin(_rear_yaw) * cos(_rear_pitch), sin(_rear_pitch), -cos(_rear_yaw) * cos(_rear_pitch))
	var pivot := global_transform * (Vector3(0.0, 1.08, -0.15) if seat == 0 else Vector3(0.0, 1.12, 1.1))
	var flat := Vector3(gun_dir.x, 0.0, gun_dir.z)
	if flat.length() < 0.05:
		flat = Vector3(-sin(_yaw), 0.0, -cos(_yaw))
	flat = flat.normalized()
	if view_mode == 0:
		var pos := pivot + (global_transform.basis * Vector3(0.0, 0.0, -0.55) if seat == 0 else -flat * 0.25)
		_cam.global_position = pos
		_cam.global_transform.basis = Basis.looking_at(gun_dir, Vector3.UP)
		_cam_pos = pos
		_cam_init = true
		return
	var desired := pivot - flat * 11.0 + Vector3.UP * 3.4
	var space := get_world_3d().direct_space_state
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(pivot, desired, Layers.WORLD, [get_rid()])
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var hp: Vector3 = hit["position"]
			var dirv := (desired - pivot).normalized()
			desired = pivot + dirv * maxf(hp.distance_to(pivot) - 0.5, 1.8)
	if instant or not _cam_init:
		_cam_pos = desired
		_cam_init = true
	else:
		_cam_pos = _cam_pos.lerp(desired, clampf(6.0 * delta, 0.0, 1.0))
	var terrain_floor := _terrain_y(_cam_pos.x, _cam_pos.z) + 1.0
	if _cam_pos.y < terrain_floor:
		_cam_pos.y = terrain_floor
	_cam.global_position = _cam_pos
	_cam.global_transform.basis = Basis.looking_at(gun_dir, Vector3.UP)


# ===================================================================== 飞行与武器
func _orbit_point() -> Vector3:
	_orbit_ang = atan2(global_position.z - ORBIT_C.z, global_position.x - ORBIT_C.x)
	var ahead := _orbit_ang + _orbit_dir * 0.42
	return Vector3(ORBIT_C.x + cos(ahead) * ORBIT_R, ORBIT_C.y + sin(_t * 0.6) * 1.0, ORBIT_C.z + sin(ahead) * ORBIT_R)


func _apply_flight(delta: float, speed: float) -> void:
	var fwd := _forward_dir()
	velocity = fwd * speed
	global_position += velocity * delta
	# 地图边界 / 高度安全钳制
	global_position.x = clampf(global_position.x, 5.0, VoxelWorld.WX - 5.0)
	global_position.z = clampf(global_position.z, 5.0, VoxelWorld.WZ - 5.0)
	var min_y := _terrain_y(global_position.x, global_position.z) + 10.0
	if global_position.y < min_y:
		global_position.y = min_y
		_pitch = maxf(_pitch, 0.12)
	elif global_position.y > 44.0:
		global_position.y = 44.0
		_pitch = minf(_pitch, -0.08)
	global_transform = Transform3D(Basis.from_euler(Vector3(_pitch, _yaw, _roll)), global_position)


func _steer_toward(target: Vector3, delta: float, speed: float) -> void:
	var to := target - global_position
	if to.length() < 0.2:
		_apply_flight(delta, speed)
		return
	var min_y := _terrain_y(global_position.x, global_position.z) + 11.5
	var bias := Vector3.ZERO
	if global_position.x < 13.0:
		bias.x += 1.0
	elif global_position.x > VoxelWorld.WX - 13.0:
		bias.x -= 1.0
	if global_position.z < 13.0:
		bias.z += 1.0
	elif global_position.z > VoxelWorld.WZ - 13.0:
		bias.z -= 1.0
	if global_position.y < min_y + 3.0:
		bias.y += 1.2
	elif global_position.y > 43.0:
		bias.y -= 0.7
	var dir := to.normalized() + bias
	if dir.length() < 0.05:
		dir = to.normalized()
	dir = dir.normalized()
	var want_pitch := clampf(asin(clampf(dir.y, -1.0, 1.0)), -0.45, 0.38)
	var want_yaw := atan2(-dir.x, -dir.z)
	var dy := wrapf(want_yaw - _yaw, -PI, PI)
	var yaw_step := clampf(dy, -1.35 * delta, 1.35 * delta)
	_yaw = wrapf(_yaw + yaw_step, -PI, PI)
	_pitch = lerpf(_pitch, want_pitch, clampf(2.0 * delta, 0.0, 1.0))
	var roll_target := clampf((yaw_step / maxf(delta, 0.001)) * 0.45, -0.6, 0.6)
	_roll = lerpf(_roll, roll_target, clampf(3.0 * delta, 0.0, 1.0))
	_apply_flight(delta, speed)


func _fire_mg(aim_dir: Vector3, front: bool) -> void:
	shots_fired += 1
	_mg_cd = MG_COOLDOWN
	var origin: Vector3 = (_muzzle.global_position if _muzzle != null else global_position) if front else (_rear_muzzle.global_position if _rear_muzzle != null else global_position)
	var dir := aim_dir.normalized()
	var up_ref := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
	var right := dir.cross(up_ref).normalized()
	var up := right.cross(dir).normalized()
	var r := deg_to_rad(1.3) * sqrt(randf())
	var ang := randf() * TAU
	dir = (dir + (right * cos(ang) + up * sin(ang)) * tan(r)).normalized()
	Sfx.play("shot_lmg" if front else "mg_tank", randf_range(1.06, 1.2) if front else randf_range(1.2, 1.35), -7.0 if front else -9.0)
	var space := get_world_3d().direct_space_state
	var hit_pos := origin + dir * 150.0
	if space != null:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + dir * 150.0, Layers.SHOOT_MASK, [get_rid()]))
		if not hit.is_empty():
			hit_pos = hit["position"]
			var col = hit.get("collider", null)
			if col != null and col != self and col != passenger and col.has_method("take_damage") and AIVehicleUtils.entity_alive(col):
				if AIVehicleUtils.entity_team(col) != team:
					var is_veh: bool = col.is_in_group("vehicles") or col.is_in_group("behemoths")
					col.take_damage(MG_DAMAGE * (0.5 if is_veh else 1.0), passenger if (passenger != null and is_instance_valid(passenger)) else self, "plane_mg", hit_pos, false)
			elif fx != null:
				fx.spawn_impact(hit_pos, hit.get("normal", Vector3.UP), "stone", false)
	if fx != null:
		fx.spawn_tracer(origin, hit_pos, Color(1.0, 0.85, 0.45), 0.045)


func _target_valid(e) -> bool:
	if e == null or not is_instance_valid(e) or not AIVehicleUtils.entity_alive(e):
		return false
	return AIVehicleUtils.entity_team(e) != team


func _pick_target() -> void:
	## 索敌：优先敌方飞机/巨兽（<92m），其次地面敌方士兵/坦克（<72m，水平 <58m）。
	var best = null
	var best_score := 1.0e9
	for e in get_tree().get_nodes_in_group("vehicles"):
		if e == null or e == self or not is_instance_valid(e) or not _target_valid(e):
			continue
		if not (e.is_in_group("planes") or e.is_in_group("behemoths")):
			continue
		var ap := AIVehicleUtils.aim_point(e)
		var dist := ap.distance_to(global_position)
		if dist > 92.0 or dist < 4.0:
			continue
		var sc := dist * (0.45 if e.is_in_group("behemoths") else 0.75)
		if e == _target:
			sc *= 0.8
		if sc < best_score:
			best_score = sc
			best = e
	for e in get_tree().get_nodes_in_group("vehicles"):
		if e == null or e == self or not is_instance_valid(e) or not _target_valid(e):
			continue
		if e.is_in_group("planes") or e.is_in_group("behemoths"):
			continue
		var ap2 := AIVehicleUtils.aim_point(e)
		var hd2 := Vector2(ap2.x - global_position.x, ap2.z - global_position.z).length()
		var d2 := ap2.distance_to(global_position)
		if d2 > 76.0 or hd2 > 58.0:
			continue
		var sc2 := d2 * 0.9 + 6.0
		if e == _target:
			sc2 *= 0.8
		if sc2 < best_score:
			best_score = sc2
			best = e
	for e in get_tree().get_nodes_in_group("soldiers"):
		if e == null or not is_instance_valid(e) or not _target_valid(e):
			continue
		var ap3 := AIVehicleUtils.aim_point(e)
		var hd3 := Vector2(ap3.x - global_position.x, ap3.z - global_position.z).length()
		var d3 := ap3.distance_to(global_position)
		if d3 > 74.0 or hd3 > 56.0:
			continue
		var sc3 := d3 + 14.0
		if e == _target:
			sc3 *= 0.8
		if sc3 < best_score:
			best_score = sc3
			best = e
	_target = best


func _attack_ready() -> bool:
	if _target == null or _attack_cd > 0.0:
		return false
	if not _target_valid(_target):
		return false
	var ap := AIVehicleUtils.aim_point(_target)
	var d := ap.distance_to(global_position)
	if _target.is_in_group("planes") or _target.is_in_group("behemoths"):
		return d < 88.0
	var hd := Vector2(ap.x - global_position.x, ap.z - global_position.z).length()
	return d < 72.0 and hd < 56.0


func _ai_mg_burst(ap: Vector3) -> void:
	## AI 机枪点射：6-9 发短点射 + 0.25-0.45s 间隔，带 1.3° 散布。
	if _burst_pause > 0.0 or _mg_cd > 0.0:
		return
	var origin: Vector3 = _muzzle.global_position if _muzzle != null else global_position
	var dir: Vector3 = (ap - origin).normalized()
	_fire_mg(dir, true)
	_burst_n += 1
	if _burst_n >= 7:
		_burst_n = 0
		_burst_pause = randf_range(0.22, 0.42)


func _try_drop_bomb() -> bool:
	## 投弹：找 38m 水平内最密集的敌方地面目标，按自由落体时间解算水平初速，让炸弹正好落在目标点。
	if global_position.y < 14.0:
		return false
	var ground_soldiers: Array = []
	for e in get_tree().get_nodes_in_group("soldiers"):
		if e == null or not is_instance_valid(e) or not _target_valid(e):
			continue
		if Vector2(e.global_position.x - global_position.x, e.global_position.z - global_position.z).length() <= 38.0:
			ground_soldiers.append(e)
	var ground_veh: Array = []
	for e in get_tree().get_nodes_in_group("vehicles"):
		if e == null or e == self or not is_instance_valid(e) or not _target_valid(e):
			continue
		if e.is_in_group("planes") or e.is_in_group("behemoths"):
			continue
		if Vector2(e.global_position.x - global_position.x, e.global_position.z - global_position.z).length() <= 38.0:
			ground_veh.append(e)
	if ground_soldiers.is_empty() and ground_veh.is_empty():
		return false
	var best = null
	var best_score := -1.0
	for e in ground_soldiers + ground_veh:
		var cnt := 0.0
		for o in ground_soldiers + ground_veh:
			if o.global_position.distance_to(e.global_position) <= 9.0:
				cnt += 1.0
		if e.is_in_group("vehicles"):
			cnt += 1.5
		if cnt > best_score:
			best_score = cnt
			best = e
	if best == null:
		return false
	var tp: Vector3 = best.global_position
	# 预判目标移动（约 1.4s 后的位置）
	var tv := Vector3.ZERO
	if "velocity" in best:
		tv = best.velocity * 0.9
	var tx := clampf(tp.x + tv.x, 4.0, VoxelWorld.WX - 4.0)
	var tz := clampf(tp.z + tv.z, 4.0, VoxelWorld.WZ - 4.0)
	var gy := _terrain_y(tx, tz) + 1.0
	var start := global_position + Vector3(0.0, -2.4, 0.0) - _forward_dir() * 0.8
	var fall_h: float = maxf(start.y - gy, 3.0)
	var t_fall := sqrt(2.0 * fall_h / AIVehicleUtils.BOMB_GRAVITY)
	if t_fall < 0.4:
		return false
	var vx := (tx - start.x) / t_fall
	var vz := (tz - start.z) / t_fall
	if Vector2(vx, vz).length() > 26.0:
		return false
	AIVehicleUtils.drop_bomb(self, start, Vector3(vx, 0.0, vz), team, self, "plane_bomb", 5.0, 90.0, fx, world, game, 1.5)
	bombs_dropped += 1
	return true


func _ai_fly(delta: float) -> void:
	## AI 飞行：环线巡航 → 发现目标进入攻击航线（俯冲/对准 + 机枪扫射）→ 脱离返航；每 8-12s 投弹一次。
	_burst_pause = maxf(0.0, _burst_pause - delta)
	_bomb_cd -= delta
	if ai_state == "attack":
		_attack_t -= delta
		if _target == null or _attack_t <= 0.0:
			ai_state = "return"
			_attack_cd = 1.8
		else:
			var ap := AIVehicleUtils.aim_point(_target)
			var is_air: bool = _target.is_in_group("planes") or _target.is_in_group("behemoths")
			_steer_toward(ap, delta, SPEED)
			var fwd := _forward_dir()
			var to := ap - global_position
			var dist := to.length()
			if dist > 4.0 and dist < 98.0:
				var ang := fwd.angle_to(to.normalized())
				if ang < deg_to_rad(11.0 if is_air else 9.0):
					_ai_mg_burst(ap)
			if not is_air:
				var hd := Vector2(ap.x - global_position.x, ap.z - global_position.z).length()
				if hd < 9.0 or dist < 9.0:
					ai_state = "return"
					_attack_cd = 1.8
	if ai_state != "attack":
		_steer_toward(_orbit_point(), delta, SPEED)
		if ai_state == "return":
			var hd2 := Vector2(global_position.x - ORBIT_C.x, global_position.z - ORBIT_C.z).length()
			if absf(hd2 - ORBIT_R) < 10.0:
				ai_state = "orbit"
		if _attack_ready():
			var is_air2: bool = _target.is_in_group("planes") or _target.is_in_group("behemoths")
			ai_state = "attack"
			_attack_t = 6.0 if is_air2 else 4.4
		else:
			if _bomb_cd <= 0.0:
				if _try_drop_bomb():
					_bomb_cd = randf_range(8.0, 12.0)
				else:
					_bomb_cd = 1.6

