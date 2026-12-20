class_name VoxelBackdrop
extends RefCounted
## 大陆远景（无海）：地图四边外延伸 228m 的皮卡第农田/荒地，与战场同色系自然衔接。
## - 边界高度与体素地形严格同高（无边框土坎），向外 8-70m 平滑过渡到低矮丘陵；
## - 顶点色以 sRGB 调色后转线性（Godot 顶点色为线性空间），边界 10m 内直接取样体素边界顶部方块颜色；
## - 农田拼布（暗橄榄草场/灰褐翻耕地/麦茬/深色林地）+ 犁沟条纹；
## - 少量深色树线/树篱剪影（MultiMesh）+ 雾遮远景；
## - 西侧小溪向北/南延伸；西南远方：燃烧冒烟的亚眠大教堂剪影。

const CELL := 4.0
const OUT := 228.0
const X_MIN := -228.0
const N := 162
const WY_RIVER := 10.08


static func _outer_h(world: VoxelWorld, x: float, z: float) -> float:
	var bx := clampi(int(floor(x)), 0, VoxelWorld.WX - 1)
	var bz := clampi(int(floor(z)), 0, VoxelWorld.WZ - 1)
	var base := float(world.heights[bx * VoxelWorld.WZ + bz] + 1)
	var dx := maxf(0.0, maxf(-x, x - 192.0))
	var dz := maxf(0.0, maxf(-z, z - 192.0))
	var dist := sqrt(dx * dx + dz * dz)
	# 远处低矮起伏丘陵（慢频 fbm + 山脊），离边界越远越高
	var roll := world._fbm(x * 0.011, z * 0.011, 301, 4)
	var ridge := world._fbm(x * 0.021 + 13.0, z * 0.021 + 7.0, 317, 3)
	var far_h := 11.5 + 12.0 * roll + 8.5 * smoothstep(0.45, 0.78, ridge) + 6.0 * smoothstep(40.0, 240.0, dist)
	var t := smoothstep(6.0, 78.0, dist)
	var h := lerpf(base, far_h, t)
	# 溪流只在地图南北两端向外延伸（地图西/东两侧外是农田，不切河谷）
	if z < 0.0 or z > 192.0:
		var sx := world._stream_x(z)
		var dr := absf(x - sx)
		if dr < 20.0:
			var bed := 6.3 + 0.4 * sin(z * 0.17)
			var w := 1.0 - smoothstep(4.0, 18.0, dr)
			h = lerpf(h, minf(h, bed), w)
	return h


static func _border_color(world: VoxelWorld, x: float, z: float) -> Color:
	## 取样最近边界体素柱顶部方块，映射到同色系 sRGB 颜色（保证与地图边缘同色无矩形接缝）。
	var ix := clampi(int(floor(x)), 0, VoxelWorld.WX - 1)
	var iz := clampi(int(floor(z)), 0, VoxelWorld.WZ - 1)
	var ty := world.get_top_solid_y(ix, iz)
	var id := world.get_block(ix, ty, iz)
	match id:
		Blocks.GRASS:
			return Color(0.25, 0.30, 0.17)
		Blocks.MUD, Blocks.WET_DIRT, Blocks.DIRT:
			return Color(0.26, 0.215, 0.155)
		Blocks.DEEP_MUD:
			return Color(0.19, 0.16, 0.13)
		Blocks.SCORCHED:
			return Color(0.15, 0.135, 0.115)
		Blocks.SAND:
			return Color(0.35, 0.32, 0.24)
		Blocks.STONE, Blocks.COBBLE, Blocks.BASALT:
			return Color(0.29, 0.29, 0.28)
		Blocks.GRAVEL:
			return Color(0.30, 0.29, 0.26)
		_:
			return Color(0.25, 0.30, 0.17)


static func _outer_color(world: VoxelWorld, x: float, z: float, dist: float) -> Color:
	## 返回线性空间颜色（顶点色为线性）：农田拼布 sRGB 调色后再转线性。
	var fid := world._hash2(int(floor(x / 26.0)), int(floor(z / 21.0)), 331)
	var n := world._fbm(x * 0.045, z * 0.045, 341, 3)
	var c := Color(0.25, 0.30, 0.17)        # 暗橄榄草场
	if fid < 0.28:
		c = Color(0.26, 0.215, 0.155)       # 翻耕泥地
		if int(floor(x / 2.0)) % 2 == 0:
			c = Color(0.215, 0.18, 0.13)
	elif fid < 0.50:
		c = Color(0.31, 0.29, 0.185)        # 枯黄麦茬地
	elif fid < 0.70:
		c = Color(0.235, 0.275, 0.165)      # 暗绿牧场
	elif fid < 0.84:
		c = Color(0.18, 0.205, 0.135)       # 深色林地/休耕
	# 东北侧外围更焦黑（德军后方）
	if x > 120.0 and z < 96.0 and dist > 10.0:
		c = c.lerp(Color(0.165, 0.145, 0.125), 0.7)
	var v := (n - 0.5) * 0.055
	c = Color(clampf(c.r + v, 0.0, 1.0), clampf(c.g + v, 0.0, 1.0), clampf(c.b + v, 0.0, 1.0))
	# 边界 12m 内混入体素边界同色，避免矩形边框
	if dist < 12.0:
		var t := 1.0 - smoothstep(0.0, 12.0, dist)
		c = c.lerp(_border_color(world, x, z), t * 0.92)
	return c.srgb_to_linear()


static func build(world: VoxelWorld) -> Node3D:
	var root := Node3D.new()
	root.name = "Backdrop"
	world.add_child(root)
	var rng := RandomNumberGenerator.new()
	rng.seed = 990021
	# ---- 1) 高度网格缓存 ----
	var gn := N + 1
	var hgrid := PackedFloat32Array()
	hgrid.resize(gn * gn)
	for j in gn:
		var z := X_MIN + float(j) * CELL
		for i in gn:
			var x := X_MIN + float(i) * CELL
			hgrid[j * gn + i] = _outer_h(world, x, z)
	# ---- 2) 远景地形网格（跳过地图内部 48×48 单元） ----
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	var vmap := {}
	for j in N:
		for i in N:
			if i >= 57 and i <= 104 and j >= 57 and j <= 104:
				continue
			var vi := []
			for corner in [[i, j], [i, j + 1], [i + 1, j + 1], [i + 1, j]]:
				var ci: int = corner[0]
				var cj: int = corner[1]
				var key := cj * gn + ci
				if not vmap.has(key):
					var vx := X_MIN + float(ci) * CELL
					var vz := X_MIN + float(cj) * CELL
					var vy: float = hgrid[key]
					var hl: float = hgrid[cj * gn + maxi(ci - 1, 0)]
					var hr: float = hgrid[cj * gn + mini(ci + 1, gn - 1)]
					var hd: float = hgrid[maxi(cj - 1, 0) * gn + ci]
					var hu: float = hgrid[mini(cj + 1, gn - 1) * gn + ci]
					var nv := Vector3(hl - hr, 2.0 * CELL, hd - hu).normalized()
					var dxo := maxf(0.0, maxf(-vx, vx - 192.0))
					var dzo := maxf(0.0, maxf(-vz, vz - 192.0))
					var dist := sqrt(dxo * dxo + dzo * dzo)
					vmap[key] = pos.size()
					pos.append(Vector3(vx, vy, vz))
					nrm.append(nv)
					col.append(_outer_color(world, vx, vz, dist))
				vi.append(int(vmap[key]))
			idx.append(vi[0]); idx.append(vi[2]); idx.append(vi[1])
			idx.append(vi[0]); idx.append(vi[3]); idx.append(vi[2])
	var mesh := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_INDEX] = idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var tmat := StandardMaterial3D.new()
	tmat.albedo_color = Color(1, 1, 1)
	tmat.vertex_color_use_as_albedo = true
	tmat.roughness = 0.95
	tmat.metallic = 0.0
	tmat.metallic_specular = 0.2
	tmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, tmat)
	var tmi := MeshInstance3D.new()
	tmi.name = "OuterTerrain"
	tmi.mesh = mesh
	tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(tmi)
	# ---- 3) 溪流南北延伸水带 ----
	root.add_child(_build_river_extension(world))
	# ---- 4) 深色树线 / 树篱剪影 ----
	_build_silhouettes(world, hgrid, gn, rng, root)
	# ---- 5) 西南远方：燃烧冒烟的亚眠大教堂剪影 ----
	root.add_child(_build_cathedral(world, hgrid, gn))
	return root


static func _sample_h(hgrid: PackedFloat32Array, gn: int, x: float, z: float) -> float:
	var fx := clampf((x - X_MIN) / CELL, 0.0, float(gn - 1) - 0.001)
	var fz := clampf((z - X_MIN) / CELL, 0.0, float(gn - 1) - 0.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - float(i)
	var tz := fz - float(j)
	var h00: float = hgrid[j * gn + i]
	var h10: float = hgrid[j * gn + i + 1]
	var h01: float = hgrid[(j + 1) * gn + i]
	var h11: float = hgrid[(j + 1) * gn + i + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


static func _build_river_extension(world: VoxelWorld) -> MeshInstance3D:
	## 溪流沿 _stream_x(z) 向北（z<0）与向南（z>192）延伸到雾中。
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var idx := PackedInt32Array()
	for side in [-1, 1]:
		var za := 0.0 if side < 0 else 192.0
		var zb := -OUT if side < 0 else 192.0 + OUT
		var steps := int(round(absf(zb - za) / 4.0))
		for s in steps:
			var z0 := za + float(s) * 4.0 * (1.0 if side > 0 else -1.0)
			var z1 := za + float(s + 1) * 4.0 * (1.0 if side > 0 else -1.0)
			var zl := minf(z0, z1)
			var zr := maxf(z0, z1)
			var xl := world._stream_x(zl)
			var xr := world._stream_x(zr)
			var base := pos.size()
			pos.append(Vector3(xl - 9.5, WY_RIVER, zl))
			pos.append(Vector3(xl + 9.5, WY_RIVER, zl))
			pos.append(Vector3(xr + 9.5, WY_RIVER, zr))
			pos.append(Vector3(xr - 9.5, WY_RIVER, zr))
			for k in 4:
				nrm.append(Vector3.UP)
			idx.append(base); idx.append(base + 2); idx.append(base + 1)
			idx.append(base); idx.append(base + 3); idx.append(base + 2)
	var mesh := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_INDEX] = idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.085, 0.15, 0.18)
	mat.roughness = 0.08
	mat.metallic = 0.25
	mat.metallic_specular = 0.72
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.name = "OuterRiver"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _build_silhouettes(world: VoxelWorld, hgrid: PackedFloat32Array, gn: int, rng: RandomNumberGenerator, root: Node3D) -> void:
	## 深色树线 + 田界树篱（少量、成簇、暗色线性顶点色）：不铺满圆包，只在田界与远处林带点缀。
	var tree_t: Array = []
	var tree_c: Array = []
	var hedge_t: Array = []
	var hedge_c: Array = []
	var outside := func(x: float, z: float) -> float:
		if x > -6.0 and x < 198.0 and z > -6.0 and z < 198.0:
			return -1.0
		var dxo := maxf(0.0, maxf(-x, x - 192.0))
		var dzo := maxf(0.0, maxf(-z, z - 192.0))
		return sqrt(dxo * dxo + dzo * dzo)
	# ---- 1) 远处林带 / 树丛（低频噪声选点，只在离边界 18m 外的林带斑块） ----
	var tries := 0
	while tree_t.size() < 240 and tries < 2600:
		tries += 1
		var x := rng.randf_range(-215.0, 407.0)
		var z := rng.randf_range(-215.0, 407.0)
		var dist: float = outside.call(x, z)
		if dist < 16.0:
			continue
		if (z < 12.0 or z > 180.0) and absf(x - world._stream_x(z)) < 15.0:
			continue
		var dens := world._fbm(x * 0.016 + 5.0, z * 0.016 + 3.0, 353, 3)
		if dens < 0.58:
			continue
		var g := _sample_h(hgrid, gn, x, z)
		var rx := rng.randf_range(1.6, 2.6)
		var ry := rng.randf_range(2.2, 3.8)
		tree_t.append(Transform3D(Basis.IDENTITY.scaled(Vector3(rx, ry, rx)), Vector3(x, g + ry * 0.72, z)))
		var tint := rng.randf()
		var sc := Color(0.13, 0.17, 0.105).lerp(Color(0.18, 0.20, 0.12), tint)
		if rng.randf() < 0.22:
			sc = Color(0.15, 0.125, 0.10)
		if x > 120.0 and z < 110.0:
			sc = sc.lerp(Color(0.12, 0.105, 0.09), 0.55)
		tree_c.append(sc.srgb_to_linear())
	# ---- 2) 田界树篱（细长矮盒，沿近似网格的田界断续分布；边界外 5-10m 处不规则点缀遮缝） ----
	tries = 0
	while hedge_t.size() < 170 and tries < 1600:
		tries += 1
		var x2 := rng.randf_range(-170.0, 360.0)
		var z2 := rng.randf_range(-170.0, 360.0)
		var dist2: float = outside.call(x2, z2)
		if dist2 < 5.0:
			continue
		if (z2 < 12.0 or z2 > 180.0) and absf(x2 - world._stream_x(z2)) < 17.0:
			continue
		# 靠近边界：断续环绕但不连续（约 45% 概率）；远处：按噪声成网
		if dist2 < 22.0:
			if rng.randf() > 0.40:
				continue
		elif world._fbm(x2 * 0.028, z2 * 0.028, 361, 2) < 0.52:
			continue
		var g2 := _sample_h(hgrid, gn, x2, z2)
		var along_x := rng.randf() < 0.5
		var ln := rng.randf_range(9.0, 18.0)
		var hh := rng.randf_range(1.5, 2.6)
		var th := rng.randf_range(1.8, 2.8)
		var sc2 := Vector3(ln if along_x else th, hh, th if along_x else ln)
		hedge_t.append(Transform3D(Basis.IDENTITY.scaled(sc2), Vector3(x2, g2 + hh * 0.42, z2)))
		var hc := Color(0.135, 0.17, 0.105).lerp(Color(0.185, 0.19, 0.12), rng.randf())
		if x2 > 120.0 and z2 < 110.0:
			hc = hc.lerp(Color(0.13, 0.115, 0.095), 0.6)
		hedge_c.append(hc.srgb_to_linear())
	# ---- 组合 MultiMesh ----
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1, 1, 1)
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.metallic = 0.0
	mat.metallic_specular = 0.05
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var blob := SphereMesh.new()
	blob.radius = 1.0
	blob.height = 2.0
	blob.radial_segments = 6
	blob.rings = 3
	blob.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = blob
	mm.instance_count = tree_t.size()
	for i in tree_t.size():
		mm.set_instance_transform(i, tree_t[i])
		mm.set_instance_color(i, tree_c[i])
	var tmi := MultiMeshInstance3D.new()
	tmi.name = "TreeLines"
	tmi.multimesh = mm
	tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(tmi)
	var box := BoxMesh.new()
	box.size = Vector3(1, 1, 1)
	box.material = mat
	var hm := MultiMesh.new()
	hm.transform_format = MultiMesh.TRANSFORM_3D
	hm.use_colors = true
	hm.mesh = box
	hm.instance_count = hedge_t.size()
	for i in hedge_t.size():
		hm.set_instance_transform(i, hedge_t[i])
		hm.set_instance_color(i, hedge_c[i])
	var hmi := MultiMeshInstance3D.new()
	hmi.name = "Hedges"
	hmi.multimesh = hm
	hmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(hmi)


static func _build_cathedral(world: VoxelWorld, hgrid: PackedFloat32Array, gn: int) -> Node3D:
	## 西南远方：亚眠大教堂剪影（哥特式双塔 + 交叉尖塔 + 中殿 + 后殿），屋顶起火冒烟，雾中可见。
	var root := Node3D.new()
	root.name = "AmiensCathedral"
	var cx := -72.0
	var cz := 236.0
	var gy := _sample_h(hgrid, gn, cx, cz)
	root.position = Vector3(cx, gy - 1.0, cz)
	root.rotation_degrees = Vector3(0.0, 28.0, 0.0)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.23, 0.21, 0.195)
	stone.roughness = 0.95
	stone.metallic = 0.0
	stone.metallic_specular = 0.15
	var roofmat := StandardMaterial3D.new()
	roofmat.albedo_color = Color(0.16, 0.145, 0.155)
	roofmat.roughness = 0.9
	var firemat := StandardMaterial3D.new()
	firemat.albedo_color = Color(1.0, 0.45, 0.14)
	firemat.emission_enabled = true
	firemat.emission = Color(1.0, 0.42, 0.12)
	firemat.emission_energy_multiplier = 3.2
	firemat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var add_box := func(size: Vector3, pos: Vector3, mat: Material) -> void:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		mi.mesh = bm
		mi.material_override = mat
		mi.position = pos
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	var add_cone := func(r: float, h: float, pos: Vector3, mat: Material) -> void:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.12
		cm.bottom_radius = r
		cm.height = h
		cm.radial_segments = 4
		cm.rings = 1
		mi.mesh = cm
		mi.material_override = mat
		mi.position = pos
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	add_box.call(Vector3(16, 21, 36), Vector3(0, 10.5, 0), stone)
	add_box.call(Vector3(6, 12, 32), Vector3(10.5, 6, 0), stone)
	add_box.call(Vector3(6, 12, 32), Vector3(-10.5, 6, 0), stone)
	add_box.call(Vector3(27, 20, 9), Vector3(0, 10, -3), stone)
	add_box.call(Vector3(13, 19, 40), Vector3(0, 9.5, 0), roofmat)
	add_box.call(Vector3(25, 2.5, 10), Vector3(0, 20.4, -3), roofmat)
	var apse := MeshInstance3D.new()
	var apm := CylinderMesh.new()
	apm.top_radius = 5.5
	apm.bottom_radius = 6.5
	apm.height = 18.0
	apm.radial_segments = 8
	apm.rings = 1
	apse.mesh = apm
	apse.material_override = stone
	apse.position = Vector3(0, 9, -20)
	apse.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(apse)
	for sx in [-6.5, 6.5]:
		add_box.call(Vector3(8, 34, 9), Vector3(sx, 17, 19), stone)
		add_cone.call(5.2, 16.0, Vector3(sx, 42, 19), roofmat)
	add_cone.call(3.4, 21.0, Vector3(0, 31.5, -3), roofmat)
	add_box.call(Vector3(6, 2.2, 9), Vector3(2, 21.4, 8), firemat)
	add_box.call(Vector3(4, 1.8, 6), Vector3(-3, 21.2, 14), firemat)
	add_box.call(Vector3(1.6, 5.5, 1.6), Vector3(1, 25.5, 8), firemat)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.45, 0.16)
	light.light_energy = 6.0
	light.omni_range = 44.0
	light.omni_attenuation = 1.2
	light.shadow_enabled = false
	light.position = Vector3(1, 22, 10)
	root.add_child(light)
	var smoke := CPUParticles3D.new()
	smoke.name = "CathedralSmoke"
	smoke.amount = 22
	smoke.lifetime = 11.0
	smoke.preprocess = 10.0
	smoke.randomness = 0.6
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 2.4
	smoke.direction = Vector3(0.42, 1.0, 0.22)
	smoke.spread = 13.0
	smoke.gravity = Vector3(0.5, 0.55, 0.2)
	smoke.initial_velocity_min = 2.4
	smoke.initial_velocity_max = 4.2
	smoke.scale_amount_min = 3.0
	smoke.scale_amount_max = 6.2
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.10, 0.38, 0.72, 1.0])
	grad.colors = PackedColorArray([
		Color(0.85, 0.36, 0.12, 0.0), Color(0.45, 0.26, 0.18, 0.78), Color(0.16, 0.15, 0.15, 0.66),
		Color(0.24, 0.235, 0.235, 0.42), Color(0.42, 0.41, 0.40, 0.0),
	])
	smoke.color_ramp = grad
	var tex: Texture2D = null
	if ResourceLoader.exists("res://assets/textures/fx_smoke.png"):
		tex = load("res://assets/textures/fx_smoke.png")
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	smat.billboard_keep_scale = true
	smat.vertex_color_use_as_albedo = true
	smat.albedo_color = Color(1, 1, 1, 1)
	if tex != null:
		smat.albedo_texture = tex
	smat.cull_mode = BaseMaterial3D.CULL_DISABLED
	smat.disable_receive_shadows = true
	var qm := QuadMesh.new()
	qm.size = Vector2(6.5, 6.5)
	qm.material = smat
	smoke.mesh = qm
	smoke.position = Vector3(1.0, 27.0, 8.0)
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke.visibility_aabb = AABB(Vector3(-20, -4, -20), Vector3(40, 70, 40))
	root.add_child(smoke)
	return root