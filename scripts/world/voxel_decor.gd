class_name VoxelDecor
extends RefCounted
## 体素战场装饰：树木、灰云、烟柱与暗色海面（由 VoxelWorld.generate 调用）。


static func build_trees(world: VoxelWorld) -> void:
	## 只种在仍为草地的位置（泥地不长树）；边缘与外围密度更高，形成远景剪影。
	var placed := 0
	var rng := world.rng
	for attempt in 1700:
		if placed >= 128:
			break
		var x := rng.randi_range(4, VoxelWorld.WX - 5)
		var z := rng.randi_range(4, VoxelWorld.WZ - 5)
		var col := x * VoxelWorld.WZ + z
		if world.occupied[col] == 1:
			continue
		if absf(float(x) - world._stream_x(float(z))) < 11.0:
			continue
		# 东北/东侧德军焦土区几乎不长树（枯木由 VoxelFrontline 负责）
		if x >= 104 and z <= 100:
			if rng.randf() < 0.94:
				continue
		# Travecy 镇与 C/B/D 街区少树
		if x >= 54 and x <= 132 and z >= 76 and z <= 150:
			if rng.randf() < 0.84:
				continue
		var top := world.get_top_solid_y(x, z)
		if top < 11 or top > 32:
			continue
		if world.get_block(x, top, z) != Blocks.GRASS:
			continue
		var dens := world._fbm(float(x) * 0.035, float(z) * 0.035, 41, 3)
		var edge_bonus := 0.0
		if x < 30 or x > 164 or z < 20 or z > 172:
			edge_bonus = 0.42
		# 西南英军农田：树篱/果树稍密，保留绿色农田观感
		if x < 56 and z > 130:
			dens = maxf(dens, 0.42)
		# F 风车丘与 A 高地周边少树
		if x < 72 and z < 80:
			dens *= 0.55
		if rng.randf() > dens + edge_bonus - 0.28:
			continue
		_place_tree(world, x, z, top)
		placed += 1
		for ox in range(-1, 2):
			for oz in range(-1, 2):
				world.occupied[clampi(x + ox, 0, VoxelWorld.WX - 1) * VoxelWorld.WZ + clampi(z + oz, 0, VoxelWorld.WZ - 1)] = 1


static func _place_tree(world: VoxelWorld, x: int, z: int, top: int) -> void:
	var rng := world.rng
	var h := rng.randi_range(4, 6)
	for y in range(top + 1, top + h + 1):
		if world.get_block(x, y, z) == Blocks.AIR:
			world.set_block(x, y, z, Blocks.LOG)
	var cy := top + h
	for dy in range(-2, 3):
		var r := 2
		if dy == 2 or dy == -2:
			r = 1
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				var dist := float(dx * dx + dz * dz) + (dy * 0.8) * (dy * 0.8)
				if dist > float(r * r) + 1.2:
					continue
				var bx := x + dx
				var by := cy + dy
				var bz := z + dz
				if bx < 0 or bx >= VoxelWorld.WX or bz < 0 or bz >= VoxelWorld.WZ or by < 0 or by >= VoxelWorld.WY:
					continue
				if world.get_block(bx, by, bz) == Blocks.AIR:
					world.set_block(bx, by, bz, Blocks.LEAVES)


static func build_clouds(world: VoxelWorld) -> Node3D:
	## 铅灰色低云：压扁、降亮度、略加密，与天空着色器的厚云层呼应。
	var root := Node3D.new()
	root.name = "Clouds"
	world.add_child(root)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.40, 0.42, 0.47)
	mat.roughness = 1.0
	mat.metallic = 0.0
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rng := world.rng
	for i in 16:
		var cloud := Node3D.new()
		cloud.position = Vector3(rng.randf_range(-40.0, 230.0), rng.randf_range(88.0, 112.0), rng.randf_range(-20.0, 230.0))
		var parts := rng.randi_range(3, 5)
		for p in parts:
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(rng.randf_range(14.0, 30.0), rng.randf_range(1.1, 1.9), rng.randf_range(8.0, 15.0))
			mi.mesh = bm
			mi.material_override = mat
			mi.position = Vector3(rng.randf_range(-11.0, 11.0), rng.randf_range(-0.5, 0.6), rng.randf_range(-6.0, 6.0))
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			cloud.add_child(mi)
		root.add_child(cloud)
	return root


static func build_smoke(world: VoxelWorld) -> void:
	## 远处持续烟柱（北山 / 战壕方向）：更粗更浓的黑灰烟。
	var tex: Texture2D = null
	if ResourceLoader.exists("res://assets/textures/fx_smoke.png"):
		tex = load("res://assets/textures/fx_smoke.png")
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(1, 1, 1, 1)
	if tex != null:
		mat.albedo_texture = tex
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_receive_shadows = true
	# [x, z, 体量]：北山碉堡后方、西段战壕、东段战壕、东岭
	var spots := [[120.0, 44.0, 1.02], [162.0, 32.0, 1.06], [176.0, 86.0, 0.96], [142.0, 58.0, 0.90]]
	for s in spots:
		var x := int(s[0])
		var z := int(s[1])
		var sz: float = float(s[2])
		var ty := world.get_top_solid_y(x, z)
		var p := CPUParticles3D.new()
		p.name = "SmokeColumn_%d_%d" % [x, z]
		p.position = Vector3(float(x) + 0.5, float(ty) + 2.0, float(z) + 0.5)
		p.amount = 20
		p.lifetime = 9.0
		p.preprocess = 8.5
		p.randomness = 0.65
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 1.3 * sz
		p.direction = Vector3(0.42, 1.0, 0.20)
		p.spread = 12.0
		p.gravity = Vector3(0.55, 0.55, 0.22)
		p.initial_velocity_min = 1.8 * sz
		p.initial_velocity_max = 3.2 * sz
		p.scale_amount_min = 2.0 * sz
		p.scale_amount_max = 4.0 * sz
		var grad := Gradient.new()
		grad.offsets = PackedFloat32Array([0.0, 0.12, 0.55, 1.0])
		grad.colors = PackedColorArray([
			Color(0.20, 0.18, 0.17, 0.0), Color(0.16, 0.145, 0.14, 0.72),
			Color(0.27, 0.26, 0.25, 0.48), Color(0.42, 0.41, 0.40, 0.0),
		])
		p.color_ramp = grad
		var qm := QuadMesh.new()
		qm.size = Vector2(3.8, 3.8)
		qm.material = mat
		p.mesh = qm
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.visibility_aabb = AABB(Vector3(-12.0, -3.0, -12.0), Vector3(24.0, 44.0, 24.0))
		world.add_child(p)


# 海面（build_ocean）已移除：整张地图改为大陆远景 VoxelBackdrop.build(world) 提供的农田/丘陵大地，
# 只保留地图内的河流与弹坑/低洼水洼。