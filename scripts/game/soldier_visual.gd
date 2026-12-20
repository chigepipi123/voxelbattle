class_name SoldierVisual
extends Node3D
## MC 方块士兵外观（Bot / 联机远端玩家用）：头、躯干、双臂持枪、双腿、头盔/背包/臂章，队伍配色，
## 行走摆腿动画 + 朝向跟随父节点 yaw、头顶名字牌。
## 性能版：每个部件把多个方块合并成 1 个 ArrayMesh（全身 7 个 MeshInstance 而非 27 个），
## 同队同兵种共享静态网格缓存 + 单一顶点色材质，远处（>78m）隐藏，小部件共用一个材质减少切换。

static var _mesh_cache: Dictionary = {}
static var _vc_mat: StandardMaterial3D = null

class PartBuilder:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	func box(size: Vector3, pos: Vector3, col: Color) -> void:
		var hx := size.x * 0.5
		var hy := size.y * 0.5
		var hz := size.z * 0.5
		# 6 个面，每面 4 顶点 + 2 三角形
		var faces := [
			[Vector3(0, 1, 0), Vector3(-hx, hy, -hz), Vector3(-hx, hy, hz), Vector3(hx, hy, hz), Vector3(hx, hy, -hz)],
			[Vector3(0, -1, 0), Vector3(-hx, -hy, -hz), Vector3(hx, -hy, -hz), Vector3(hx, -hy, hz), Vector3(-hx, -hy, hz)],
			[Vector3(1, 0, 0), Vector3(hx, -hy, -hz), Vector3(hx, hy, -hz), Vector3(hx, hy, hz), Vector3(hx, -hy, hz)],
			[Vector3(-1, 0, 0), Vector3(-hx, -hy, -hz), Vector3(-hx, -hy, hz), Vector3(-hx, hy, hz), Vector3(-hx, hy, -hz)],
			[Vector3(0, 0, 1), Vector3(hx, -hy, hz), Vector3(hx, hy, hz), Vector3(-hx, hy, hz), Vector3(-hx, -hy, hz)],
			[Vector3(0, 0, -1), Vector3(-hx, -hy, -hz), Vector3(-hx, hy, -hz), Vector3(hx, hy, -hz), Vector3(hx, -hy, -hz)],
		]
		for f in faces:
			var n: Vector3 = f[0]
			var base := verts.size()
			verts.append((f[1] as Vector3) + pos)
			verts.append((f[2] as Vector3) + pos)
			verts.append((f[3] as Vector3) + pos)
			verts.append((f[4] as Vector3) + pos)
			for k in 4:
				normals.append(n)
				colors.append(col)
			indices.append(base); indices.append(base + 2); indices.append(base + 1)
			indices.append(base); indices.append(base + 3); indices.append(base + 2)

	func to_mesh() -> ArrayMesh:
		var mesh := ArrayMesh.new()
		if verts.is_empty():
			return mesh
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = normals
		arr[Mesh.ARRAY_COLOR] = colors
		arr[Mesh.ARRAY_INDEX] = indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return mesh


func _mat() -> StandardMaterial3D:
	if _vc_mat == null:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(1, 1, 1)
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = 0.86
		m.metallic = 0.04
		m.metallic_specular = 0.35
		_vc_mat = m
	return _vc_mat


func _part_mesh(part: String, builder: PartBuilder) -> ArrayMesh:
	var key := "%s|%s|%s" % [_team, _class_id, part]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var mesh := builder.to_mesh()
	_mesh_cache[key] = mesh
	return mesh


func _add_part(parent: Node3D, mesh: ArrayMesh, pos: Vector3, cast_shadow: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat()
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 78.0
	mi.visibility_range_end_margin = 6.0
	parent.add_child(mi)
	return mi

var _owner = null
var _team := "blue"
var _class_id := "assault"
var _display_name := ""
var _leg_l: MeshInstance3D = null
var _leg_r: MeshInstance3D = null
var _arm_l: MeshInstance3D = null
var _arm_r: MeshInstance3D = null
var _head: MeshInstance3D = null
var _torso: MeshInstance3D = null
var _gun: MeshInstance3D = null
var _phase := 0.0
var _bob := 0.0
var _label: Label3D = null


func setup(team: String, class_id: String, display_name: String) -> void:
	_team = team
	_class_id = class_id
	_display_name = display_name
	_owner = get_parent()
	_build()
	if _owner != null:
		rotation.y = float(_owner.yaw)


func _build() -> void:
	var is_blue := _team == "blue"
	var jacket_col := Color(0.20, 0.31, 0.52) if is_blue else Color(0.52, 0.22, 0.18)
	var jacket := jacket_col
	var jacket_dark := jacket_col.darkened(0.28)
	var pants := Color(0.20, 0.22, 0.24) if is_blue else Color(0.26, 0.22, 0.19)
	var skin := Color(0.82, 0.65, 0.51)
	var helmet := Color(0.23, 0.27, 0.24) if is_blue else Color(0.27, 0.24, 0.21)
	var boots := Color(0.10, 0.09, 0.08)
	var wood := Color(0.48, 0.32, 0.18)
	var steel := Color(0.22, 0.24, 0.27)
	var strap := Color(0.30, 0.24, 0.16)
	var accent := Color(0.95, 0.95, 0.92) if _class_id == "medic" else (Color(0.85, 0.70, 0.25) if _class_id == "support" else jacket_col.lightened(0.35))
	var eye := Color(0.07, 0.06, 0.06)
	var mouth := Color(0.35, 0.20, 0.16)

	# 躯干（合并：外套/腰带/肩章/背包等）
	var tb := PartBuilder.new()
	tb.box(Vector3(0.62, 0.74, 0.34), Vector3.ZERO, jacket)
	tb.box(Vector3(0.66, 0.12, 0.36), Vector3(0.0, -0.30, 0.0), jacket_dark)
	tb.box(Vector3(0.64, 0.10, 0.34), Vector3(0.0, 0.30, 0.0), accent)
	if _class_id == "support":
		tb.box(Vector3(0.44, 0.52, 0.22), Vector3(0.0, 0.02, 0.28), strap)
		tb.box(Vector3(0.20, 0.16, 0.06), Vector3(0.0, 0.08, 0.41), accent)
	elif _class_id == "medic":
		tb.box(Vector3(0.34, 0.36, 0.16), Vector3(0.0, 0.02, 0.25), accent)
		tb.box(Vector3(0.05, 0.16, 0.03), Vector3(0.0, 0.05, 0.34), Color(0.75, 0.15, 0.12))
		tb.box(Vector3(0.16, 0.05, 0.03), Vector3(0.0, 0.05, 0.34), Color(0.75, 0.15, 0.12))
	elif _class_id == "assault":
		tb.box(Vector3(0.09, 0.09, 0.86), Vector3(0.18, 0.22, 0.30), steel)
		tb.box(Vector3(0.13, 0.13, 0.16), Vector3(0.18, 0.22, 0.76), Color(0.62, 0.30, 0.16))
		tb.box(Vector3(0.36, 0.30, 0.12), Vector3(0.0, 0.05, 0.24), strap)
	else:
		tb.box(Vector3(0.32, 0.28, 0.12), Vector3(0.0, 0.06, 0.24), strap)
	_torso = _add_part(self, _part_mesh("torso", tb), Vector3(0.0, 1.08, 0.0), true)

	# 头 + 头盔
	var hb := PartBuilder.new()
	hb.box(Vector3(0.46, 0.46, 0.46), Vector3.ZERO, skin)
	hb.box(Vector3(0.50, 0.22, 0.50), Vector3(0.0, 0.17, 0.0), helmet)
	hb.box(Vector3(0.52, 0.08, 0.20), Vector3(0.0, 0.10, 0.26), helmet)
	hb.box(Vector3(0.10, 0.06, 0.02), Vector3(-0.11, 0.01, -0.235), eye)
	hb.box(Vector3(0.10, 0.06, 0.02), Vector3(0.11, 0.01, -0.235), eye)
	hb.box(Vector3(0.20, 0.04, 0.02), Vector3(0.0, -0.13, -0.235), mouth)
	_head = _add_part(self, _part_mesh("head", hb), Vector3(0.0, 1.66, 0.0), true)

	# 腿（每个腿的方块围绕髋部枢轴）
	var leg_b := PartBuilder.new()
	leg_b.box(Vector3(0.27, 0.62, 0.29), Vector3(0.0, -0.31, 0.0), pants)
	leg_b.box(Vector3(0.29, 0.16, 0.34), Vector3(0.0, -0.64, -0.02), boots)
	var leg_mesh := _part_mesh("leg", leg_b)
	_leg_l = _add_part(self, leg_mesh, Vector3(-0.16, 0.72, 0.0), true)
	_leg_r = _add_part(self, leg_mesh, Vector3(0.16, 0.72, 0.0), true)

	# 双臂（肩部枢轴；前伸手臂的方块以手臂局部坐标摆放）
	var arm_b := PartBuilder.new()
	arm_b.box(Vector3(0.22, 0.62, 0.24), Vector3(0.0, -0.26, -0.06), jacket)
	arm_b.box(Vector3(0.20, 0.16, 0.20), Vector3(0.0, -0.58, -0.14), skin)
	var arm_mesh := _part_mesh("arm", arm_b)
	_arm_r = _add_part(self, arm_mesh, Vector3(0.43, 1.34, 0.0), true)
	_arm_l = _add_part(self, arm_mesh, Vector3(-0.43, 1.34, 0.0), true)
	_arm_r.rotation.x = deg_to_rad(62.0)
	_arm_l.rotation.x = deg_to_rad(74.0)
	_arm_l.rotation.y = deg_to_rad(22.0)

	# 简易体素枪（朝 -Z 前方，合并）
	var gb := PartBuilder.new()
	var barrel_len := 0.62 if _class_id != "scout" else 0.86
	gb.box(Vector3(0.09, 0.12, 0.46), Vector3(0.0, 0.0, 0.0), steel)
	gb.box(Vector3(0.05, 0.05, barrel_len), Vector3(0.0, 0.03, -0.23 - barrel_len * 0.5), steel)
	gb.box(Vector3(0.08, 0.10, 0.28), Vector3(0.0, -0.02, 0.34), wood)
	gb.box(Vector3(0.07, 0.22, 0.10), Vector3(0.0, -0.15, -0.04), steel)
	if _class_id == "support":
		gb.box(Vector3(0.03, 0.20, 0.03), Vector3(0.0, -0.12, -0.44), steel)
		gb.box(Vector3(0.03, 0.20, 0.03), Vector3(0.0, -0.12, -0.60), steel)
	elif _class_id == "scout":
		gb.box(Vector3(0.07, 0.07, 0.30), Vector3(0.0, 0.14, -0.06), steel)
	_gun = _add_part(self, _part_mesh("gun", gb), Vector3(0.30, 1.22, -0.42), false)

	# 头顶名字牌
	_label = Label3D.new()
	_label.name = "NameTag"
	_label.text = _display_name
	_label.font_size = 40
	_label.pixel_size = 0.0042
	_label.position = Vector3(0.0, 2.22, 0.0)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.modulate = Color(0.55, 0.78, 1.0) if is_blue else Color(1.0, 0.62, 0.52)
	_label.outline_size = 14
	_label.outline_modulate = Color(0.03, 0.03, 0.04, 0.9)
	_label.no_depth_test = false
	_label.shaded = false
	_label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_label.visibility_range_end = 34.0
	_label.visibility_range_end_margin = 4.0
	_label.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(_label)


func _process(delta: float) -> void:
	if _owner == null or not is_instance_valid(_owner):
		return
	rotation.y = float(_owner.yaw)
	var show_body: bool = bool(_owner.alive) and bool(_owner.spawned) and _owner.in_vehicle == null
	if visible != show_body:
		visible = show_body
	if not show_body:
		return
	var speed := Vector2(_owner.velocity.x, _owner.velocity.z).length()
	if speed > 0.4 and _owner.is_on_floor():
		_phase += delta * (5.0 + speed * 1.25)
		var sw := clampf(speed / 6.0, 0.25, 1.0) * 0.62
		_leg_l.rotation.x = sin(_phase) * sw
		_leg_r.rotation.x = -sin(_phase) * sw
		_bob += delta * (8.0 + speed * 1.4)
	else:
		_phase = lerp_angle(_phase, 0.0, clampf(8.0 * delta, 0.0, 1.0))
		_leg_l.rotation.x = lerpf(_leg_l.rotation.x, 0.0, clampf(10.0 * delta, 0.0, 1.0))
		_leg_r.rotation.x = lerpf(_leg_r.rotation.x, 0.0, clampf(10.0 * delta, 0.0, 1.0))
	_torso.position.y = 1.08 + sin(_bob) * 0.018
	_head.position.y = 1.66 + sin(_bob) * 0.014
	if _owner.crouching:
		_torso.position.y -= 0.22
		_head.position.y -= 0.22
		_gun.position.y = 1.00
	else:
		_gun.position.y = 1.22
	var pitch: float = clampf(float(_owner.pitch), -0.7, 0.7)
	_head.rotation.x = pitch * 0.5
	_gun.rotation.x = pitch
	_arm_r.rotation.x = deg_to_rad(62.0) + pitch * 0.85
	_arm_l.rotation.x = deg_to_rad(74.0) + pitch * 0.85
