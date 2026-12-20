class_name VoxelProjectile
extends Node3D
## 投掷物/火箭：RPG-7 火箭弹（直线飞行 + 直接命中/爆炸溅射 + 体素破坏）与破片手雷（弹跳 + 引信 + 爆炸）。
## 由 WeaponController / Bot / 载具创建；加入场景树后自动飞行。

const ROCKET_SPEED := 36.0
const ROCKET_MAX_LIFE := 5.0
const GRENADE_FUSE := 3.0
const GRENADE_GRAVITY := 14.0

var mode := "rocket"        # "rocket" | "grenade"
var velocity := Vector3.ZERO
var gravity := 0.0
var fuse_time := 3.0
var alive_time := 0.0
var shooter = null
var team := "blue"
var weapon_id := "launcher_rpg"
var world: VoxelWorld = null
var fx: BattleFx = null
var team_check := false

var explosion_radius := 4.4
var max_damage := 120.0
var _exclude: Array = []
var _bounce_cd := 0.0
var _smoke: CPUParticles3D = null
var _light: OmniLight3D = null


func launch(p_mode: String, p_pos: Vector3, p_vel: Vector3, p_shooter, p_team: String, p_world: VoxelWorld, p_fx: BattleFx) -> void:
	mode = p_mode
	velocity = p_vel
	global_position = p_pos
	shooter = p_shooter
	team = p_team
	world = p_world
	fx = p_fx
	if mode == "rocket":
		weapon_id = "launcher_rpg"
		gravity = 0.0
		fuse_time = ROCKET_MAX_LIFE
		explosion_radius = 4.6
		max_damage = 125.0
	else:
		weapon_id = "grenade"
		gravity = GRENADE_GRAVITY
		fuse_time = GRENADE_FUSE
		explosion_radius = 4.0
		max_damage = 110.0
	if p_shooter != null and p_shooter is CollisionObject3D:
		_exclude = [p_shooter.get_rid()]
	_build_visual()


func _build_visual() -> void:
	if mode == "rocket":
		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.10, 0.10, 0.62)
		body.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.32, 0.38, 0.26)
		mat.roughness = 0.7
		body.material_override = mat
		add_child(body)
		var tip := MeshInstance3D.new()
		var tm := BoxMesh.new()
		tm.size = Vector3(0.13, 0.13, 0.16)
		tip.mesh = tm
		var mat2 := StandardMaterial3D.new()
		mat2.albedo_color = Color(0.70, 0.24, 0.16)
		tip.material_override = mat2
		tip.position = Vector3(0.0, 0.0, -0.36)
		add_child(tip)
		_light = OmniLight3D.new()
		_light.light_color = Color(1.0, 0.6, 0.28)
		_light.light_energy = 2.2
		_light.omni_range = 4.5
		_light.position = Vector3(0.0, 0.0, 0.55)
		add_child(_light)
		_smoke = CPUParticles3D.new()
		_smoke.amount = 14
		_smoke.lifetime = 0.9
		_smoke.local_coords = false
		_smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		_smoke.emission_sphere_radius = 0.08
		_smoke.direction = Vector3(0.0, 0.4, 1.0)
		_smoke.spread = 22.0
		_smoke.initial_velocity_min = 0.6
		_smoke.initial_velocity_max = 1.6
		_smoke.gravity = Vector3(0.0, 0.6, 0.0)
		_smoke.scale_amount_min = 1.2
		_smoke.scale_amount_max = 2.2
		var qm := QuadMesh.new()
		qm.size = Vector2(0.7, 0.7)
		var sm := StandardMaterial3D.new()
		sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		sm.billboard_keep_scale = true
		sm.vertex_color_use_as_albedo = true
		sm.albedo_color = Color(1, 1, 1, 1)
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		if ResourceLoader.exists("res://assets/textures/fx_smoke.png"):
			sm.albedo_texture = load("res://assets/textures/fx_smoke.png")
		qm.material = sm
		_smoke.mesh = qm
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.2, 0.7, 1.0])
		g.colors = PackedColorArray([Color(0.75, 0.72, 0.68, 0.0), Color(0.65, 0.62, 0.58, 0.55), Color(0.55, 0.53, 0.50, 0.32), Color(0.5, 0.5, 0.5, 0.0)])
		_smoke.color_ramp = g
		_smoke.position = Vector3(0.0, 0.0, 0.5)
		add_child(_smoke)
		_smoke.emitting = true
	else:
		var body := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.15, 0.17, 0.15)
		body.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.24, 0.28, 0.20)
		mat.roughness = 0.6
		body.material_override = mat
		add_child(body)
		var cap := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(0.07, 0.07, 0.07)
		cap.mesh = cm
		var mat2 := StandardMaterial3D.new()
		mat2.albedo_color = Color(0.55, 0.52, 0.36)
		cap.material_override = mat2
		cap.position = Vector3(0.0, 0.11, 0.0)
		add_child(cap)


func _physics_process(delta: float) -> void:
	alive_time += delta
	_bounce_cd = maxf(0.0, _bounce_cd - delta)
	if alive_time >= fuse_time:
		_explode(global_position)
		return
	if gravity != 0.0:
		velocity.y -= gravity * delta
	var from := global_position
	var to := global_position + velocity * delta
	var space := get_world_3d().direct_space_state
	if space == null:
		global_position = to
		return
	var q := PhysicsRayQueryParameters3D.create(from, to, Layers.SHOOT_MASK, _exclude)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		global_position = to
		if mode == "rocket" and velocity.length() > 0.1:
			var up := Vector3.UP if absf(velocity.normalized().y) < 0.95 else Vector3.RIGHT
			look_at(global_position + velocity, up)
		return
	var col = hit.get("collider", null)
	var hp: Vector3 = hit["position"]
	var hn: Vector3 = hit.get("normal", Vector3.UP)
	if mode == "rocket":
		if col != null and col != shooter and col.has_method("take_damage"):
			var is_veh: bool = col.is_in_group("vehicles")
			var head: bool = (not is_veh) and col.has_method("is_headshot") and col.is_headshot(hp)
			var direct := max_damage * (2.0 if is_veh else 1.0) * (1.4 if head else 1.0)
			col.take_damage(direct, shooter, weapon_id, hp, head)
		var dirn := velocity.normalized() if velocity.length() > 0.01 else Vector3.UP
		_explode(hp - dirn * 0.28)
	else:
		# 手雷：碰到士兵/载具也弹开
		if hn.length() > 0.1:
			velocity = velocity.bounce(hn) * 0.36
			if velocity.length() < 0.7:
				velocity = Vector3.ZERO
		global_position = hp + hn * 0.14
		if _bounce_cd <= 0.0 and velocity.length() > 1.2:
			_bounce_cd = 0.16
			var sfx := get_node_or_null("/root/Sfx")
			if sfx != null:
				sfx.play("grenade_bounce", randf_range(0.9, 1.1), -6.0)


func _explode(pos: Vector3) -> void:
	if fx != null and is_instance_valid(fx):
		fx.spawn_explosion(pos, explosion_radius, world, true, true)
	var cs := get_tree().current_scene
	if cs != null and cs.has_method("net_explosion"):
		cs.net_explosion(pos, explosion_radius)
	_apply_area_damage(pos)
	queue_free()


func _apply_area_damage(pos: Vector3) -> void:
	var r := explosion_radius
	for gname in ["soldiers", "vehicles"]:
		for e in get_tree().get_nodes_in_group(gname):
			if e == null or not is_instance_valid(e):
				continue
			var ep: Vector3 = e.global_position + Vector3(0.0, 1.0, 0.0)
			var d := ep.distance_to(pos)
			if d > r:
				continue
			var mult := clampf(1.0 - (d - 0.5) / maxf(r - 0.5, 0.1), 0.12, 1.0)
			var dmg := max_damage * mult
			var is_veh: bool = str(gname) == "vehicles"
			if is_veh:
				dmg *= 1.8
			if e.has_method("take_damage"):
				e.take_damage(dmg, shooter, weapon_id, ep, false)