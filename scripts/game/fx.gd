class_name BattleFx
extends Node3D
## 世界特效：曳光、弹孔、命中碎屑、爆炸（火球/烟/碎块/闪光/镜头震动）、枪口光源。
## 由 GameMain 创建并持有；玩家/武器/Bot/载具通过引用调用。

var _mats: Dictionary = {}
var _holes: Array = []
var _max_holes := 90
var _smoke_tex: Texture2D

const KIND_COLORS := {
	"wood": Color(0.62, 0.45, 0.24),
	"stone": Color(0.62, 0.62, 0.64),
	"metal": Color(0.78, 0.80, 0.84),
	"dirt": Color(0.42, 0.31, 0.20),
	"sand": Color(0.72, 0.64, 0.45),
	"flesh": Color(0.55, 0.12, 0.10),
}


func _ready() -> void:
	if ResourceLoader.exists("res://assets/textures/fx_smoke.png"):
		_smoke_tex = load("res://assets/textures/fx_smoke.png")


func _solid_mat(key: String, color: Color, unshaded: bool = true) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	else:
		m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats[key] = m
	return m


func _smoke_mat(key: String, color: Color) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if _smoke_tex != null:
		m.albedo_texture = _smoke_tex
	_mats[key] = m
	return m


func _free_later(n: Node, t: float) -> void:
	var timer := get_tree().create_timer(t, false)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(n):
			n.queue_free())


# ---------------------------------------------------------------- 曳光
func spawn_tracer(from: Vector3, to: Vector3, color: Color = Color(1.0, 0.82, 0.42), width: float = 0.035) -> void:
	var d := from.distance_to(to)
	if d < 0.5:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(width, width, d)
	mi.mesh = bm
	mi.material_override = _solid_mat("tracer_" + color.to_html(), color)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var up := Vector3.UP if absf((to - from).normalized().y) < 0.95 else Vector3.RIGHT
	mi.look_at_from_position((from + to) * 0.5, to, up)
	_free_later(mi, 0.07)


# ---------------------------------------------------------------- 弹孔
func spawn_bullet_hole(pos: Vector3, normal: Vector3, size: float = 0.16) -> void:
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	q.mesh = qm
	var mat := _solid_mat("hole", Color(0.05, 0.04, 0.035, 0.85))
	if mat.albedo_color.a > 0.9:
		mat.albedo_color.a = 0.85
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	q.material_override = mat
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(q)
	var n := normal.normalized()
	var up := Vector3.UP if absf(n.y) < 0.95 else Vector3.RIGHT
	var x_axis := up.cross(n).normalized()
	var y_axis := n.cross(x_axis).normalized()
	q.global_transform = Transform3D(Basis(x_axis, y_axis, n), pos + n * 0.012)
	_holes.append(q)
	if _holes.size() > _max_holes:
		var old = _holes.pop_front()
		if is_instance_valid(old):
			old.queue_free()


# ---------------------------------------------------------------- 命中粒子
func spawn_impact(pos: Vector3, normal: Vector3, kind: String = "stone", sound: bool = true) -> void:
	var col: Color = KIND_COLORS.get(kind, KIND_COLORS["stone"])
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 9
	p.lifetime = 0.42
	p.explosiveness = 0.92
	p.randomness = 0.5
	p.direction = normal.normalized() if normal.length() > 0.01 else Vector3.UP
	p.spread = 58.0
	p.initial_velocity_min = 2.2
	p.initial_velocity_max = 6.0
	p.gravity = Vector3(0.0, -13.0, 0.0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var bm := BoxMesh.new()
	bm.size = Vector3(0.07, 0.07, 0.07)
	p.mesh = bm
	p.material_override = _solid_mat("deb_" + kind, col)
	p.position = pos + normal.normalized() * 0.05
	add_child(p)
	p.emitting = true
	_free_later(p, 0.9)
	if kind == "metal" or kind == "stone" or kind == "wood" or kind == "dirt" or kind == "flesh":
		# 少量火星/碎屑高亮颗粒（金属）
		if kind == "metal":
			var s := CPUParticles3D.new()
			s.one_shot = true
			s.amount = 6
			s.lifetime = 0.25
			s.explosiveness = 1.0
			s.direction = normal.normalized()
			s.spread = 70.0
			s.initial_velocity_min = 3.0
			s.initial_velocity_max = 8.0
			s.gravity = Vector3(0.0, -8.0, 0.0)
			s.scale_amount_min = 0.5
			s.scale_amount_max = 1.0
			var bm2 := BoxMesh.new()
			bm2.size = Vector3(0.04, 0.04, 0.10)
			s.mesh = bm2
			s.material_override = _solid_mat("spark", Color(1.0, 0.78, 0.36))
			s.position = pos + normal.normalized() * 0.04
			add_child(s)
			s.emitting = true
			_free_later(s, 0.6)
	if sound:
		var sfx := get_node_or_null("/root/Sfx")
		if sfx != null and sfx.has("hit_" + kind):
			sfx.play("hit_" + kind, randf_range(0.9, 1.12), -7.0)


# ---------------------------------------------------------------- 爆炸
func spawn_explosion(pos: Vector3, radius: float, world = null, carve: bool = true, shake: bool = true) -> void:
	var big := radius >= 3.0
	# 1) 闪光
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.66, 0.32)
	light.light_energy = 9.0 if big else 5.0
	light.omni_range = radius * 4.5
	light.position = pos + Vector3(0.0, 0.6, 0.0)
	add_child(light)
	var tw := create_tween()
	tw.tween_property(light, "light_energy", 0.0, 0.28)
	tw.tween_callback(light.queue_free)
	# 2) 火球
	var fire := CPUParticles3D.new()
	fire.one_shot = true
	fire.amount = 18 if big else 10
	fire.lifetime = 0.55
	fire.explosiveness = 0.9
	fire.spread = 180.0
	fire.direction = Vector3.UP
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fire.emission_sphere_radius = radius * 0.28
	fire.initial_velocity_min = 1.5
	fire.initial_velocity_max = 5.0 if big else 3.6
	fire.gravity = Vector3(0.0, 2.5, 0.0)
	fire.scale_amount_min = 0.9
	fire.scale_amount_max = 1.9 if big else 1.4
	var qm := QuadMesh.new()
	qm.size = Vector2(1.3, 1.3)
	qm.material = _smoke_mat("fire", Color(1.0, 0.88, 0.72))
	fire.mesh = qm
	fire.color_ramp = _make_ramp([0.0, 0.25, 0.65, 1.0], [Color(1.0, 0.92, 0.55, 0.0), Color(1.0, 0.72, 0.28, 0.95), Color(1.0, 0.34, 0.10, 0.75), Color(0.25, 0.12, 0.08, 0.0)])
	fire.position = pos + Vector3(0.0, 0.35, 0.0)
	add_child(fire)
	fire.emitting = true
	_free_later(fire, 1.0)
	# 3) 烟柱
	var smoke := CPUParticles3D.new()
	smoke.one_shot = true
	smoke.amount = 16 if big else 9
	smoke.lifetime = 2.8
	smoke.explosiveness = 0.72
	smoke.randomness = 0.6
	smoke.direction = Vector3(0.2, 1.0, 0.1)
	smoke.spread = 38.0
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = radius * 0.35
	smoke.initial_velocity_min = 0.8
	smoke.initial_velocity_max = 2.4
	smoke.gravity = Vector3(0.35, 1.2, 0.15)
	smoke.scale_amount_min = 1.5
	smoke.scale_amount_max = 3.2 if big else 2.4
	var qm2 := QuadMesh.new()
	qm2.size = Vector2(1.15, 1.15)
	qm2.material = _smoke_mat("smoke_dark", Color(0.30, 0.28, 0.27))
	smoke.mesh = qm2
	smoke.color_ramp = _make_ramp([0.0, 0.2, 0.7, 1.0], [Color(0.20, 0.18, 0.16, 0.0), Color(0.22, 0.20, 0.18, 0.75), Color(0.42, 0.40, 0.38, 0.45), Color(0.5, 0.5, 0.5, 0.0)])
	smoke.position = pos + Vector3(0.0, 0.4, 0.0)
	add_child(smoke)
	smoke.emitting = true
	_free_later(smoke, 3.8)
	# 4) 碎块
	var deb := CPUParticles3D.new()
	deb.one_shot = true
	deb.amount = 22 if big else 12
	deb.lifetime = 1.1
	deb.explosiveness = 0.95
	deb.spread = 75.0
	deb.direction = Vector3.UP
	deb.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	deb.emission_sphere_radius = radius * 0.2
	deb.initial_velocity_min = 3.5
	deb.initial_velocity_max = 9.0 if big else 6.0
	deb.gravity = Vector3(0.0, -16.0, 0.0)
	deb.scale_amount_min = 0.7
	deb.scale_amount_max = 1.8
	var bm := BoxMesh.new()
	bm.size = Vector3(0.16, 0.16, 0.16)
	deb.mesh = bm
	deb.material_override = _solid_mat("deb_expl", Color(0.36, 0.30, 0.24))
	deb.position = pos + Vector3(0.0, 0.5, 0.0)
	add_child(deb)
	deb.emitting = true
	_free_later(deb, 1.6)
	# 5) 体素破坏 + 震动 + 声音
	if carve and world != null and world.has_method("carve_sphere"):
		world.carve_sphere(pos, minf(radius * 0.78, 3.8))
	if shake:
		get_tree().call_group("cam_shake", "add_shake", 0.8 if big else 0.45, pos)
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.play("explosion_large" if big else "explosion_small", randf_range(0.92, 1.08), 0.0)


func _make_ramp(offsets: Array, colors: Array) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offsets)
	g.colors = PackedColorArray(colors)
	return g


func spawn_impact_blood(pos: Vector3, dir: Vector3) -> void:
	spawn_impact(pos, dir, "flesh", false)


func spawn_muzzle_smoke(pos: Vector3, dir: Vector3, scale_k: float = 1.0) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 8
	p.lifetime = 1.0
	p.explosiveness = 0.9
	p.randomness = 0.5
	p.direction = dir.normalized() if dir.length() > 0.01 else Vector3.FORWARD
	p.spread = 22.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 4.6 * scale_k
	p.gravity = Vector3(0.0, 0.5, 0.0)
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.9 * scale_k
	p.damping_min = 1.5
	p.damping_max = 2.5
	var qm := QuadMesh.new()
	qm.size = Vector2(0.85, 0.85)
	qm.material = _smoke_mat("muzzle_smoke", Color(0.78, 0.76, 0.72))
	p.mesh = qm
	p.color_ramp = _make_ramp([0.0, 0.15, 0.65, 1.0], [Color(0.9, 0.88, 0.82, 0.0), Color(0.82, 0.80, 0.76, 0.55), Color(0.65, 0.64, 0.62, 0.32), Color(0.6, 0.6, 0.6, 0.0)])
	p.position = pos
	add_child(p)
	p.emitting = true
	_free_later(p, 1.6)


func clear_all() -> void:
	for c in get_children():
		c.queue_free()
	_holes.clear()