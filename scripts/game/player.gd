class_name BattlePlayer
extends CharacterBody3D
## 第一人称士兵控制器（玩家和 Bot 共用）：移动/视角/台阶攀爬/冲刺/下蹲/跳跃/血量/受伤回血。
## 武器逻辑委托给 WeaponController（脚本在武器子代理完成后接入，接口见 ARCHITECTURE.md）。

signal died(attacker)
signal health_changed(hp: float)
signal damaged(amount: float, from_pos: Vector3)
signal interact_requested

const WALK_SPEED := 5.0
const SPRINT_SPEED := 7.2
const CROUCH_SPEED := 2.8
const ADS_SPEED := 3.4
const JUMP_VELOCITY := 7.4
const GRAVITY := 20.0
const EYE_STAND := 1.58
const EYE_CROUCH := 1.05
const MOUSE_BASE_SENS := 0.0022
const TOUCH_BASE_SENS := 0.0042
const REGEN_DELAY := 5.0
const REGEN_RATE := 8.0
const REGEN_CAP := 50.0

# ---- 身份/状态 ----
var team := "blue"
var display_name := "士兵"
var is_bot := false
var class_id := "assault"
var alive := true
var health := 100.0
var max_health := 100.0
var spawned := false
var in_vehicle = null
var kills := 0
var deaths := 0
var captures := 0
var score := 0
var last_hit_weapon := ""
var last_hit_by = null
var killed_by_headshot := false
var shake_trauma := 0.0

# ---- 输入（玩家写、武器控制器读；Bot 由 AI 写）----
var input_move := Vector2.ZERO      # x 右移, y 前进 (0..1)
var input_fire := false
var input_fire_edge := false
var input_ads := false
var input_jump_edge := false
var input_crouch_hold := false
var input_crouch_toggle := false
var input_sprint := false
var input_reload_edge := false
var input_interact_edge := false
var input_inspect_edge := false
var input_melee_edge := false
var input_grenade_edge := false
var input_weapon_slot := -1         # 0 主武器 1 副武器 2 特殊装备
var input_gadget_edge := false
var input_weapon_cycle := false
var look_delta_touch := Vector2.ZERO
var _look_delta_mouse := Vector2.ZERO
var control_enabled := true
var touch_mode := false
var touch_ui: TouchUI
var mouse_captured := false

# ---- 镜头/移动 ----
var yaw := 0.0
var pitch := 0.0
var recoil_pitch := 0.0
var recoil_yaw := 0.0
var crouching := false
var sprinting := false
var ads_t := 0.0
var eye_height := EYE_STAND
var _step_cooldown := 0.0
var _step_timer := 0.0
var _land_timer := 0.0
var _regen_timer := 0.0
var _sprint_lock := 0.0

# ---- 节点 ----
var cam: Camera3D
var world: VoxelWorld = null
var fx: BattleFx = null
var weapon_ctrl: Node = null
var weapon_view: Control = null
var visual = null
var _col: CollisionShape3D
var _ray: RayCast3D


func _ready() -> void:
	collision_layer = Layers.SOLDIER
	collision_mask = Layers.SOLDIER_MOVE_MASK
	floor_max_angle = deg_to_rad(48.0)
	floor_snap_length = 0.35
	up_direction = Vector3.UP
	if _col == null:
		_build_nodes()
	if not is_bot and not is_in_group("cam_shake"):
		add_to_group("cam_shake")


func _build_nodes() -> void:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.38
	shape.height = 1.8
	_col = CollisionShape3D.new()
	_col.shape = shape
	_col.position = Vector3(0.0, 0.9, 0.0)
	add_child(_col)
	cam = Camera3D.new()
	cam.name = "Camera"
	cam.position = Vector3(0.0, EYE_STAND, 0.0)
	cam.near = 0.05
	cam.far = 420.0
	cam.fov = Settings.fov
	cam.current = not is_bot
	add_child(cam)
	_ray = RayCast3D.new()
	_ray.enabled = true
	_ray.target_position = Vector3(0.0, -1.4, 0.0)
	_ray.collision_mask = Layers.WORLD
	_ray.position = Vector3(0.0, 1.2, 0.0)
	add_child(_ray)


func setup(p_team: String, p_name: String, p_class: String, p_is_bot: bool = false) -> void:
	team = p_team
	display_name = p_name
	class_id = p_class
	is_bot = p_is_bot


func attach_weapons(view, ctrl: Node) -> void:
	weapon_view = view
	weapon_ctrl = ctrl


func add_soldier_visual() -> void:
	if visual != null and is_instance_valid(visual):
		return
	var sv := SoldierVisual.new()
	sv.name = "SoldierVisual"
	add_child(sv)
	sv.setup(team, class_id, display_name)
	visual = sv
	if cam != null:
		cam.current = false


func set_context(p_world: VoxelWorld, p_fx: BattleFx) -> void:
	world = p_world
	fx = p_fx


func refill_ammo() -> void:
	if weapon_ctrl != null and weapon_ctrl.has_method("refill_ammo"):
		weapon_ctrl.refill_ammo()


func set_spawn(pos: Vector3, yaw_rad: float) -> void:
	global_position = pos
	yaw = yaw_rad
	pitch = 0.0
	recoil_pitch = 0.0
	recoil_yaw = 0.0
	velocity = Vector3.ZERO
	alive = true
	health = max_health
	spawned = true
	crouching = false
	sprinting = false
	_regen_timer = 0.0
	_apply_camera(0.0)
	if weapon_ctrl != null and weapon_ctrl.has_method("on_spawn"):
		weapon_ctrl.on_spawn()
	health_changed.emit(health)


func _unhandled_input(event: InputEvent) -> void:
	if is_bot or not control_enabled or not alive:
		return
	if touch_mode:
		return
	if event is InputEventMouseMotion and mouse_captured:
		_look_delta_mouse += event.relative
	elif event is InputEventMouseButton and event.pressed and not mouse_captured and event.button_index == MOUSE_BUTTON_LEFT:
		set_mouse_capture(true)


func set_mouse_capture(on: bool) -> void:
	mouse_captured = on
	if is_bot or touch_mode:
		return
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE)


func _gather_input() -> void:
	# 清空边沿输入（在 _physics_process 末尾由使用方清除）
	if is_bot:
		return
	if touch_mode and touch_ui != null:
		input_move = touch_ui.get_move()
		look_delta_touch = touch_ui.consume_look()
		input_fire = touch_ui.is_down("fire")
		input_fire_edge = touch_ui.consume_press("fire") or touch_ui.consume_press("fire_edge") or false
		input_ads = touch_ui.is_down("ads")
		input_jump_edge = touch_ui.consume_press("jump")
		if touch_ui.consume_press("crouch"):
			input_crouch_toggle = not input_crouch_toggle
		input_crouch_hold = input_crouch_toggle
		input_sprint = Settings.touch_auto_sprint and input_move.y > 0.92 and absf(input_move.x) < 0.35
		input_reload_edge = touch_ui.consume_press("reload")
		input_interact_edge = touch_ui.consume_press("interact")
		if input_interact_edge:
			interact_requested.emit()
		input_inspect_edge = touch_ui.consume_press("inspect")
		input_grenade_edge = touch_ui.consume_press("grenade")
		if touch_ui.consume_press("switch"):
			input_weapon_cycle = true
		input_gadget_edge = touch_ui.consume_press("gadget")
		return
	if not control_enabled:
		input_move = Vector2.ZERO
		input_fire = false
		input_ads = false
		input_jump_edge = false
		input_sprint = false
		_look_delta_mouse = Vector2.ZERO
		return
	input_move = Vector2(
		(1.0 if Input.is_action_pressed("move_right") else 0.0) - (1.0 if Input.is_action_pressed("move_left") else 0.0),
		(1.0 if Input.is_action_pressed("move_forward") else 0.0) - (1.0 if Input.is_action_pressed("move_back") else 0.0))
	input_fire = Input.is_action_pressed("fire")
	input_ads = Input.is_action_pressed("ads")
	input_sprint = Input.is_action_pressed("sprint")
	input_crouch_hold = Input.is_action_pressed("crouch")
	input_jump_edge = input_jump_edge or Input.is_action_just_pressed("jump")
	input_reload_edge = input_reload_edge or Input.is_action_just_pressed("reload")
	input_interact_edge = input_interact_edge or Input.is_action_just_pressed("interact")
	if input_interact_edge:
		interact_requested.emit()
	input_inspect_edge = input_inspect_edge or Input.is_action_just_pressed("inspect")
	input_melee_edge = input_melee_edge or Input.is_action_just_pressed("melee")
	input_grenade_edge = input_grenade_edge or Input.is_action_just_pressed("grenade")
	if Input.is_action_just_pressed("weapon_1"):
		input_weapon_slot = 0
	elif Input.is_action_just_pressed("weapon_2"):
		input_weapon_slot = 1
	elif Input.is_action_just_pressed("weapon_3"):
		input_gadget_edge = true


func _clear_edges() -> void:
	input_jump_edge = false
	input_reload_edge = false
	input_interact_edge = false
	input_inspect_edge = false
	input_melee_edge = false
	input_grenade_edge = false
	input_gadget_edge = false
	input_weapon_slot = -1
	input_weapon_cycle = false


func _physics_process(delta: float) -> void:
	_step_cooldown = maxf(0.0, _step_cooldown - delta)
	_land_timer = maxf(0.0, _land_timer - delta)
	_sprint_lock = maxf(0.0, _sprint_lock - delta)
	if not alive or not spawned:
		_apply_camera(delta)
		return
	_gather_input()
	# ---- 视角 ----
	var sens := 1.0
	if touch_mode:
		sens = TOUCH_BASE_SENS * Settings.sens_touch
	else:
		sens = MOUSE_BASE_SENS * Settings.sens_mouse
	if ads_t > 0.5:
		sens *= Settings.ads_sens_mult
	var look := look_delta_touch if touch_mode else _look_delta_mouse
	if not touch_mode:
		_look_delta_mouse = Vector2.ZERO
	look_delta_touch = Vector2.ZERO
	if look != Vector2.ZERO and control_enabled:
		yaw -= look.x * sens
		var dy := look.y * sens * (-1.0 if Settings.invert_y else 1.0)
		pitch = clampf(pitch - dy, deg_to_rad(-86.0), deg_to_rad(86.0))
		if weapon_ctrl != null and weapon_ctrl.has_method("on_look"):
			weapon_ctrl.on_look(look)
	# ---- 后坐恢复 ----
	recoil_pitch = lerpf(recoil_pitch, 0.0, clampf(7.0 * delta, 0.0, 1.0))
	recoil_yaw = lerpf(recoil_yaw, 0.0, clampf(7.0 * delta, 0.0, 1.0))
	shake_trauma = maxf(0.0, shake_trauma - delta * 1.6)
	# ---- 蹲/冲刺/ADS ----
	var want_crouch := input_crouch_hold and control_enabled
	if crouching and not want_crouch:
		# 站起前检查头顶
		if not test_move(global_transform, Vector3(0.0, 0.75, 0.0)):
			crouching = false
	elif not crouching and want_crouch:
		crouching = true
	eye_height = lerpf(eye_height, EYE_CROUCH if crouching else EYE_STAND, clampf(12.0 * delta, 0.0, 1.0))
	var moving := input_move.length() > 0.1
	sprinting = control_enabled and input_sprint and moving and input_move.y > 0.3 and not crouching and not input_ads and ads_t < 0.3 and _sprint_lock <= 0.0 and is_on_floor()
	# ---- 移动 ----
	var speed := WALK_SPEED
	var wctrl_ads := input_ads
	if weapon_ctrl != null and weapon_ctrl.has_method("is_ads"):
		wctrl_ads = bool(weapon_ctrl.is_ads())
	ads_t = lerpf(ads_t, 1.0 if (wctrl_ads and control_enabled) else 0.0, clampf(12.0 * delta, 0.0, 1.0))
	if crouching:
		speed = CROUCH_SPEED
	elif sprinting:
		speed = SPRINT_SPEED
	elif ads_t > 0.5:
		speed = ADS_SPEED * 0.8
	if weapon_ctrl != null and weapon_ctrl.has_method("get_move_mult"):
		speed *= float(weapon_ctrl.get_move_mult())
	var wish := Vector3(input_move.x, 0.0, -input_move.y)
	if wish.length() > 1.0:
		wish = wish.normalized()
	var basis_yaw := Basis(Vector3.UP, yaw)
	var dir := basis_yaw * wish
	var target_vel := dir * speed
	var accel := 14.0 if is_on_floor() else 4.0
	velocity.x = lerpf(velocity.x, target_vel.x, clampf(accel * delta, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, target_vel.z, clampf(accel * delta, 0.0, 1.0))
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	if input_jump_edge and is_on_floor() and not crouching and control_enabled:
		velocity.y = JUMP_VELOCITY
		if weapon_ctrl != null and weapon_ctrl.has_method("notify_jump"):
			weapon_ctrl.notify_jump()
		if has_node("/root/Sfx"):
			get_node("/root/Sfx").play("jump", randf_range(0.95, 1.05), -10.0)
	input_jump_edge = false
	move_and_slide()
	_try_step_up(dir, delta)
	# 落地/脚步
	if is_on_floor():
		if _was_airborne:
			_was_airborne = false
			if has_node("/root/Sfx"):
				get_node("/root/Sfx").play("land", randf_range(0.92, 1.06), -8.0)
		var hspeed := Vector2(velocity.x, velocity.z).length()
		if hspeed > 0.8:
			_step_timer -= delta
			if _step_timer <= 0.0:
				_step_timer = clampf(2.6 / maxf(hspeed, 1.0), 0.24, 0.55)
				_play_footstep()
	else:
		_was_airborne = true
	# 掉出世界保护
	if global_position.y < -15.0 and alive:
		die(null)
	# ---- 回血 ----
	_regen_timer += delta
	if _regen_timer >= REGEN_DELAY and health < REGEN_CAP:
		health = minf(REGEN_CAP, health + REGEN_RATE * delta)
		health_changed.emit(health)
	# ---- 武器 ----
	if weapon_ctrl != null and weapon_ctrl.has_method("tick"):
		weapon_ctrl.tick(delta)
	_clear_edges()
	_apply_camera(delta)


var _was_airborne := false


func _play_footstep() -> void:
	var sfx := get_node_or_null("/root/Sfx")
	if sfx == null:
		return
	var bp := global_position + Vector3(0.0, -0.1, 0.0)
	var id := 0
	if has_node("/root") and get_tree().current_scene != null:
		pass
	sfx.play("step_dirt", randf_range(0.9, 1.1), -14.0)


func _try_step_up(dir: Vector3, delta: float) -> void:
	## 体素地形处处是 1 格台阶：向前被挡且上方 1.05m 有空间时，自动抬腿上一格。
	if _step_cooldown > 0.0 or not is_on_floor() or dir.length() < 0.1:
		return
	var step_dir := dir.normalized() * 0.42
	if not test_move(global_transform, step_dir):
		return
	var up := Vector3(0.0, 1.06, 0.0)
	if test_move(global_transform, up):
		return
	var t_up := global_transform.translated(up)
	if test_move(t_up, step_dir):
		return
	# 从抬升后的前方位置向下探地面
	var from := t_up.origin + step_dir + Vector3(0.0, 0.35, 0.0)
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -1.4, 0.0), Layers.WORLD)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return
	global_position = hit["position"] + step_dir * 0.0 + Vector3(0.0, 0.04, 0.0) + step_dir.normalized() * 0.06
	velocity.y = maxf(velocity.y, 0.0)
	_step_cooldown = 0.08


func add_recoil(pitch_deg: float, yaw_deg: float) -> void:
	recoil_pitch += deg_to_rad(pitch_deg)
	recoil_yaw += deg_to_rad(yaw_deg)


func _apply_camera(delta: float) -> void:
	if cam == null:
		return
	cam.position = Vector3(0.0, eye_height, 0.0)
	var sh := shake_trauma * shake_trauma
	cam.rotation = Vector3(pitch + recoil_pitch + randf_range(-1.0, 1.0) * sh * 0.05, yaw + recoil_yaw + randf_range(-1.0, 1.0) * sh * 0.05, randf_range(-1.0, 1.0) * sh * 0.025)
	var base_fov := Settings.fov
	var ads_fov := base_fov * 0.75
	if weapon_ctrl != null and weapon_ctrl.has_method("get_ads_fov"):
		ads_fov = float(weapon_ctrl.get_ads_fov())
	var target_fov := lerpf(base_fov, ads_fov, ads_t)
	cam.fov = lerpf(cam.fov, target_fov, clampf(14.0 * delta, 0.0, 1.0))


func get_aim_origin() -> Vector3:
	return cam.global_position if cam != null else global_position + Vector3(0.0, eye_height, 0.0)


func get_aim_dir() -> Vector3:
	if cam == null:
		return Vector3.FORWARD
	return -cam.global_transform.basis.z


func take_damage(amount: float, attacker, weapon_id: String = "", hit_pos: Vector3 = Vector3.ZERO, is_head: bool = false) -> void:
	if not alive:
		return
	health -= amount
	_regen_timer = 0.0
	last_hit_weapon = weapon_id
	last_hit_by = attacker
	killed_by_headshot = is_head
	var from_pos := global_position
	if attacker is Node3D:
		from_pos = attacker.global_position
	if not is_bot:
		shake_trauma = minf(1.0, shake_trauma + clampf(amount / 55.0, 0.08, 0.5))
	damaged.emit(amount, from_pos)
	health_changed.emit(health)
	if has_node("/root/Sfx"):
		get_node("/root/Sfx").play("hit_flesh", randf_range(0.92, 1.08), -4.0)
	if health <= 0.0:
		health = 0.0
		die(attacker)


func die(attacker) -> void:
	if not alive:
		return
	alive = false
	input_fire = false
	velocity = Vector3.ZERO
	if weapon_ctrl != null and weapon_ctrl.has_method("on_death"):
		weapon_ctrl.on_death()
	if has_node("/root/Sfx"):
		get_node("/root/Sfx").play("death", 1.0, -3.0)
	died.emit(attacker)


func heal(amount: float) -> void:
	if not alive:
		return
	health = minf(max_health, health + amount)
	_regen_timer = 0.0
	health_changed.emit(health)


func is_headshot(hit_pos: Vector3) -> bool:
	var local_y := hit_pos.y - global_position.y
	return local_y > 1.28

func add_shake(amount: float, origin: Vector3) -> void:
	if is_bot:
		return
	var d := global_position.distance_to(origin)
	if d > 32.0:
		return
	shake_trauma = minf(1.0, shake_trauma + amount * clampf(1.0 - d / 32.0, 0.0, 1.0))