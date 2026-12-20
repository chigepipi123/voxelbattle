class_name VoxelWorld
extends Node3D
## MC 风格体素大战场：程序化生成地形/河流/石桥/村庄/教堂/风车/战壕/弹坑/碉堡/旗帜/树木，
## 并按 16×16 区块做面剔除网格化（不透明 + 水面两种材质）。

const WX := 192
const WZ := 192
const WY := 48
const CHUNK := 16
const CX := 12
const CZ := 12
const WATER_Y := 9
## 供环境光遮蔽（AO）查询的带 1 格边框的实心方块填充表尺寸
const PAD_SZ := WY + 2
const PAD_SX := (WZ + 2) * PAD_SZ

var blocks: PackedByteArray
var heights: PackedInt32Array
var occupied: PackedByteArray
var rng := RandomNumberGenerator.new()
var opaque_mat: ShaderMaterial
var water_mat: StandardMaterial3D
var clouds_root: Node3D
var stats := {}
var bridge_x := 108
var bridge_zc := 0.0
var bridge_zs := 0
var bridge_ze := 0
var build_collision := true
var chunk_nodes: Dictionary = {}
var capture_points: Array = []
var team_spawns: Dictionary = {}
var map_id := "st_quentin_scar"
var map_title := "圣康坦的伤痕"
var fires: Array = []
var fire_spots: Array = []
var weather: Node3D = null
var _fire_time := 0.0
var solid_pad := PackedByteArray()

# 面枚举：0 +Y, 1 -Y, 2 +X, 3 -X, 4 +Z, 5 -Z
class MeshBuf:
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uv := PackedVector2Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	var count := 0

	func quad(face: int, x: float, y: float, z: float, u0: float, v0: float, u1: float, v1: float, c: Color) -> void:
		var x1 := x + 1.0
		var y1 := y + 1.0
		var z1 := z + 1.0
		var i := count
		match face:
			0:
				pos.append(Vector3(x, y1, z)); pos.append(Vector3(x, y1, z1)); pos.append(Vector3(x1, y1, z1)); pos.append(Vector3(x1, y1, z))
				nrm.append(Vector3(0, 1, 0)); nrm.append(Vector3(0, 1, 0)); nrm.append(Vector3(0, 1, 0)); nrm.append(Vector3(0, 1, 0))
				uv.append(Vector2(u0, v0)); uv.append(Vector2(u0, v1)); uv.append(Vector2(u1, v1)); uv.append(Vector2(u1, v0))
			1:
				pos.append(Vector3(x, y, z)); pos.append(Vector3(x1, y, z)); pos.append(Vector3(x1, y, z1)); pos.append(Vector3(x, y, z1))
				nrm.append(Vector3(0, -1, 0)); nrm.append(Vector3(0, -1, 0)); nrm.append(Vector3(0, -1, 0)); nrm.append(Vector3(0, -1, 0))
				uv.append(Vector2(u0, v0)); uv.append(Vector2(u1, v0)); uv.append(Vector2(u1, v1)); uv.append(Vector2(u0, v1))
			2:
				pos.append(Vector3(x1, y, z)); pos.append(Vector3(x1, y1, z)); pos.append(Vector3(x1, y1, z1)); pos.append(Vector3(x1, y, z1))
				nrm.append(Vector3(1, 0, 0)); nrm.append(Vector3(1, 0, 0)); nrm.append(Vector3(1, 0, 0)); nrm.append(Vector3(1, 0, 0))
				uv.append(Vector2(u0, v1)); uv.append(Vector2(u0, v0)); uv.append(Vector2(u1, v0)); uv.append(Vector2(u1, v1))
			3:
				pos.append(Vector3(x, y, z)); pos.append(Vector3(x, y, z1)); pos.append(Vector3(x, y1, z1)); pos.append(Vector3(x, y1, z))
				nrm.append(Vector3(-1, 0, 0)); nrm.append(Vector3(-1, 0, 0)); nrm.append(Vector3(-1, 0, 0)); nrm.append(Vector3(-1, 0, 0))
				uv.append(Vector2(u0, v1)); uv.append(Vector2(u1, v1)); uv.append(Vector2(u1, v0)); uv.append(Vector2(u0, v0))
			4:
				pos.append(Vector3(x1, y, z1)); pos.append(Vector3(x1, y1, z1)); pos.append(Vector3(x, y1, z1)); pos.append(Vector3(x, y, z1))
				nrm.append(Vector3(0, 0, 1)); nrm.append(Vector3(0, 0, 1)); nrm.append(Vector3(0, 0, 1)); nrm.append(Vector3(0, 0, 1))
				uv.append(Vector2(u0, v1)); uv.append(Vector2(u0, v0)); uv.append(Vector2(u1, v0)); uv.append(Vector2(u1, v1))
			5:
				pos.append(Vector3(x, y, z)); pos.append(Vector3(x, y1, z)); pos.append(Vector3(x1, y1, z)); pos.append(Vector3(x1, y, z))
				nrm.append(Vector3(0, 0, -1)); nrm.append(Vector3(0, 0, -1)); nrm.append(Vector3(0, 0, -1)); nrm.append(Vector3(0, 0, -1))
				uv.append(Vector2(u0, v1)); uv.append(Vector2(u0, v0)); uv.append(Vector2(u1, v0)); uv.append(Vector2(u1, v1))
		col.append(c); col.append(c); col.append(c); col.append(c)
		idx.append(i); idx.append(i + 2); idx.append(i + 1)
		idx.append(i); idx.append(i + 3); idx.append(i + 2)
		count += 4

	func to_mesh(mat: Material) -> ArrayMesh:
		var mesh := ArrayMesh.new()
		if count == 0:
			return mesh
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = pos
		arr[Mesh.ARRAY_NORMAL] = nrm
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_COLOR] = col
		arr[Mesh.ARRAY_INDEX] = idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(0, mat)
		return mesh


func generate() -> Dictionary:
	var t0 := Time.get_ticks_msec()
	blocks = PackedByteArray()
	blocks.resize(WX * WY * WZ)
	heights = PackedInt32Array()
	heights.resize(WX * WZ)
	occupied = PackedByteArray()
	occupied.resize(WX * WZ)
	rng.seed = 20261221
	fires.clear()
	fire_spots.clear()
	solid_pad = PackedByteArray()
	_make_materials()
	_generate_terrain()
	VoxelBackdrop.build(self)   # 大陆远景（取代孤岛海面；含亚眠大教堂远景剪影）
	_build_bridge()             # 双石桥：Windmill Crossing + 南桥
	_build_village()            # Travecy 镇 / 六据点 / 三风车 / 德军基地（VoxelTown）
	_weather_ground()           # 区域做旧：西南绿田、东北焦土泥泞、镇区泥泞
	_build_trenches_and_craters()   # Petticoat Trench 战壕网
	_build_roads()              # 道路网（含 C 凹陷路）
	VoxelGameplay.build_flags(self)
	VoxelGameplay.build_meta(self)
	VoxelFrontline.carve_craters(self)   # 东北/东侧密集弹坑（避开道路/建筑/旗垫/战壕）
	VoxelRuins.mark_keepouts(self)
	VoxelFrontline.build_wire(self)
	VoxelFrontline.build_fences(self)
	VoxelFrontline.build_deadwood(self)
	VoxelDecor.build_trees(self)
	VoxelFrontline.build_scatter(self)
	clouds_root = VoxelDecor.build_clouds(self)
	VoxelDecor.build_smoke(self)
	VoxelAtmosphere.build_fires(self)
	weather = VoxelWeather.build(self)
	var t1 := Time.get_ticks_msec()
	var mstats := VoxelMesher.build_all(self)
	var t2 := Time.get_ticks_msec()
	stats = {
		"gen_ms": t1 - t0,
		"mesh_ms": t2 - t1,
		"opaque_quads": int(mstats["opaque_quads"]),
		"water_quads": int(mstats["water_quads"]),
		"chunks": CX * CZ,
	}
	return stats


func _process(delta: float) -> void:
	if clouds_root != null:
		for c in clouds_root.get_children():
			var n := c as Node3D
			n.position.x += 1.1 * delta
			if n.position.x > 250.0:
				n.position.x = -50.0
	# 火焰闪烁：橙红 OmniLight3D 的能量与位置轻微抖动
	if not fires.is_empty():
		_fire_time += delta
		var t := _fire_time
		for f in fires:
			var l: OmniLight3D = f["light"]
			if not is_instance_valid(l):
				continue
			var ph: float = f["phase"]
			var base: float = f["energy"]
			var fl := 0.80 + 0.20 * sin(t * 11.7 + ph) + 0.11 * sin(t * 23.3 + ph * 1.7) + 0.06 * sin(t * 41.0 + ph * 0.6)
			l.light_energy = base * fl
			l.position = f["base_pos"] + Vector3(sin(t * 17.0 + ph) * 0.07, sin(t * 13.0 + ph * 2.0) * 0.05, cos(t * 19.0 + ph) * 0.07)


func _make_materials() -> void:
	var atlas := VoxelAtlas.build_texture()
	# 不透明块：写实 PBR 着色器（按图集 tile 区分粗糙度/金属度/高光：湿泥反光、金属/玻璃/湿石/木石各自响应）
	opaque_mat = VoxelMaterials.make_voxel_material(atlas)

	# 水面/水洼：低粗糙度 + 金属度反射天空，半透明暗浑水色
	water_mat = StandardMaterial3D.new()
	water_mat.albedo_texture = atlas
	water_mat.vertex_color_use_as_albedo = true
	water_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water_mat.roughness = 0.07
	water_mat.metallic = 0.22
	water_mat.metallic_specular = 0.72
	water_mat.cull_mode = BaseMaterial3D.CULL_DISABLED


# ---------------------------------------------------------------- 基础存取
func get_block(x: int, y: int, z: int) -> int:
	if x < 0 or x >= WX or z < 0 or z >= WZ or y < 0 or y >= WY:
		return 0
	return blocks[(x * WZ + z) * WY + y]


func set_block(x: int, y: int, z: int, id: int) -> void:
	if x < 0 or x >= WX or z < 0 or z >= WZ or y < 0 or y >= WY:
		return
	blocks[(x * WZ + z) * WY + y] = id
	if solid_pad.size() > 0:
		solid_pad[(x + 1) * PAD_SX + (z + 1) * PAD_SZ + (y + 1)] = 1 if (id != 0 and id != Blocks.WATER) else 0


func get_top_solid_y(x: int, z: int) -> int:
	if x < 0 or x >= WX or z < 0 or z >= WZ:
		return 0
	x = clampi(x, 0, WX - 1)
	z = clampi(z, 0, WZ - 1)
	var base := (x * WZ + z) * WY
	for y in range(WY - 1, -1, -1):
		var id := blocks[base + y]
		if id != 0 and id != Blocks.WATER:
			return y
	return 0


func _fill(x0: int, y0: int, z0: int, x1: int, y1: int, z1: int, id: int) -> void:
	for x in range(mini(x0, x1), maxi(x0, x1) + 1):
		for y in range(mini(y0, y1), maxi(y0, y1) + 1):
			for z in range(mini(z0, z1), maxi(z0, z1) + 1):
				set_block(x, y, z, id)


func _flatten(x0: int, z0: int, x1: int, z1: int, target: int, top_id: int = Blocks.GRASS, mark: bool = true) -> void:
	target = clampi(target, 2, WY - 12)
	for x in range(mini(x0, x1), maxi(x0, x1) + 1):
		if x < 0 or x >= WX:
			continue
		for z in range(mini(z0, z1), maxi(z0, z1) + 1):
			if z < 0 or z >= WZ:
				continue
			var base := (x * WZ + z) * WY
			for y in range(target + 1, WY):
				blocks[base + y] = 0
			for y in range(target, -1, -1):
				if blocks[base + y] != 0:
					break
				blocks[base + y] = Blocks.STONE
			blocks[base + target] = top_id
			if mark:
				occupied[x * WZ + z] = 1


# ---------------------------------------------------------------- 噪声
func _hash2(ix: int, iz: int, seed: int) -> float:
	var v := sin(float(ix) * 127.1 + float(iz) * 311.7 + float(seed) * 74.7) * 43758.5453
	return v - floor(v)


func _vnoise(x: float, z: float, seed: int) -> float:
	var x0 := int(floor(x))
	var z0 := int(floor(z))
	var fx := x - x0
	var fz := z - z0
	var sx := fx * fx * (3.0 - 2.0 * fx)
	var sz := fz * fz * (3.0 - 2.0 * fz)
	var a := _hash2(x0, z0, seed)
	var b := _hash2(x0 + 1, z0, seed)
	var c := _hash2(x0, z0 + 1, seed)
	var d := _hash2(x0 + 1, z0 + 1, seed)
	return lerpf(lerpf(a, b, sx), lerpf(c, d, sx), sz)


func _fbm(x: float, z: float, seed: int, oct: int = 4) -> float:
	var s := 0.0
	var amp := 0.5
	var freq := 1.0
	var norm := 0.0
	for i in oct:
		s += amp * _vnoise(x * freq, z * freq, seed + i * 17)
		norm += amp
		amp *= 0.5
		freq *= 2.03
	return s / norm


func _stream_x(z: float) -> float:
	## 西侧小溪（北→南贯穿地图，皮卡第 Windmill Crossing 溪流）：给定 z 返回溪心 x。
	return 33.0 + 0.02 * (z - 90.0) + 3.8 * sin(z * 0.055 + 0.4) + 1.4 * sin(z * 0.14)


func _flat_blend(h: float, fx: float, fz: float, x0: float, z0: float, x1: float, z1: float, target: float, feather: float, strength: float) -> float:
	## 圆角矩形平地混合：距矩形 d 处按 smoothstep 羽化到 target。
	var dx := maxf(0.0, maxf(x0 - fx, fx - x1))
	var dz := maxf(0.0, maxf(z0 - fz, fz - z1))
	var d := sqrt(dx * dx + dz * dz)
	var w := 1.0 - smoothstep(0.0, feather, d)
	return lerpf(h, target, w * strength)


func _terrain_height(x: int, z: int) -> float:
	## 《战地1》圣康坦的伤痕 1:1 布局地形：皮卡第平原、Travecy 镇、六据点山丘与西侧小溪。
	var fx := float(x)
	var fz := float(z)
	# 基础平原 ~13.5 + 轻微起伏
	var h := 13.4 + 2.4 * (_fbm(fx * 0.026, fz * 0.026, 11, 3) - 0.5) + 1.1 * (_fbm(fx * 0.085, fz * 0.085, 23, 2) - 0.5)
	# 西南农田（英军后方）更平更低
	var sw := (1.0 - smoothstep(58.0, 88.0, fx)) * smoothstep(118.0, 144.0, fz)
	h = lerpf(h, 13.0 + 0.7 * (_fbm(fx * 0.05, fz * 0.05, 31, 2) - 0.5), sw * 0.85)
	# 东北/东侧德军高地（略高，焦土泥泞）
	h += 2.0 * smoothstep(118.0, 142.0, fx) * (1.0 - smoothstep(86.0, 104.0, fz))
	# 西北 F 朗克内农场风车丘（孤立隆起）
	var df := sqrt((fx - 57.0) * (fx - 57.0) + (fz - 64.0) * (fz - 64.0))
	h += 7.9 * (1.0 - smoothstep(8.0, 21.0, df))
	# 东侧 A 冒险农场高地（炮台堡垒）
	var da := sqrt((fx - 154.0) * (fx - 154.0) + (fz - 100.0) * (fz - 100.0))
	h += 7.7 * (1.0 - smoothstep(7.5, 20.0, da))
	# B 修道院西侧小丘（可俯瞰十字路口）
	var db := sqrt((fx - 100.0) * (fx - 100.0) + (fz - 116.0) * (fz - 116.0))
	h += 3.4 * (1.0 - smoothstep(2.0, 8.5, db))
	# 据点/建筑区平地（y≈14 镇子，F/A 丘顶 21，德军基地 16，英军基地 13）
	h = _flat_blend(h, fx, fz, 56.0, 80.0, 104.0, 126.0, 14.0, 12.0, 0.95)    # Travecy 镇
	h = _flat_blend(h, fx, fz, 66.0, 122.0, 100.0, 150.0, 14.0, 9.0, 0.95)     # D 市政厅与院落
	h = _flat_blend(h, fx, fz, 98.0, 62.0, 126.0, 88.0, 14.0, 8.0, 0.95)       # C 凹陷路街区
	h = _flat_blend(h, fx, fz, 106.0, 102.0, 130.0, 130.0, 14.0, 8.0, 0.92)    # B 修道院十字路口
	h = _flat_blend(h, fx, fz, 43.0, 51.0, 64.0, 71.0, 21.0, 5.5, 0.96)        # F 风车丘顶农场院
	h = _flat_blend(h, fx, fz, 148.0, 94.0, 164.0, 108.0, 21.0, 4.0, 0.96)     # A 炮台堡垒台地
	h = _flat_blend(h, fx, fz, 164.0, 50.0, 184.0, 76.0, 16.0, 7.0, 0.95)      # 德军基地（Petticoat 后方）
	h = _flat_blend(h, fx, fz, 8.0, 148.0, 24.0, 176.0, 13.0, 6.5, 0.92)       # 英军基地（西南农场）
	# 西侧小溪下切（北→南）
	var sx := _stream_x(fz)
	var dr := absf(fx - sx)
	if dr < 10.5:
		var wb := 1.0 - smoothstep(4.0, 10.5, dr)
		var bed := 6.2 + 0.5 * sin(fz * 0.17)
		h = lerpf(h, bed, wb)
	# 两座石桥的引道平台（Windmill Crossing z=78 / 南桥 z=128），与桥面 y=13 衔接
	h = _flat_blend(h, fx, fz, 14.0, 75.0, 20.0, 81.0, 13.0, 3.0, 0.95)
	h = _flat_blend(h, fx, fz, 36.0, 75.0, 42.0, 81.0, 13.0, 3.0, 0.95)
	h = _flat_blend(h, fx, fz, 22.0, 125.0, 28.0, 131.0, 13.0, 3.0, 0.95)
	h = _flat_blend(h, fx, fz, 44.0, 125.0, 50.0, 131.0, 13.0, 3.0, 0.95)
	return clampf(h, 3.0, 34.0)


func _generate_terrain() -> void:
	for x in WX:
		for z in WZ:
			var h := int(clampf(round(_terrain_height(x, z)), 3, WY - 8))
			heights[x * WZ + z] = h
			var base := (x * WZ + z) * WY
			var dr := absf(float(x) - _stream_x(float(z)))
			var top_id := Blocks.GRASS
			var under := Blocks.DIRT
			if h <= WATER_Y + 1 or dr < 9.5:
				top_id = Blocks.SAND
				under = Blocks.SAND
				if dr < 4.6:
					top_id = Blocks.GRAVEL if _hash2(x, z, 77) > 0.4 else Blocks.MUD
					under = Blocks.MUD
			if h >= 24:
				top_id = Blocks.STONE
			blocks[base + h] = top_id
			for y in range(maxi(0, h - 3), h):
				blocks[base + y] = under
			for y in range(0, maxi(0, h - 3)):
				blocks[base + y] = Blocks.STONE
			if h < WATER_Y:
				for y in range(h + 1, WATER_Y + 1):
					blocks[base + y] = Blocks.WATER


# ---------------------------------------------------------------- 战地做旧
func _weather_ground() -> void:
	## 按区域做旧：西南英军农田偏绿、Travecy 镇与据点泥泞、东北/东侧德军区焦土烂泥；
	## 跳过 occupied（建筑院落/战壕/道路等）格，低洼平坦处挖 1 格深的水洼。
	var safe := PackedByteArray()
	safe.resize(WX * WZ)
	for p in VoxelGameplay.BLUE_SPAWNS + VoxelGameplay.RED_SPAWNS:
		for dx in range(-3, 4):
			for dz in range(-3, 4):
				safe[clampi(int(p.x) + dx, 0, WX - 1) * WZ + clampi(int(p.y) + dz, 0, WZ - 1)] = 1
	for def in VoxelGameplay.FLAG_DEFS:
		for ckey in ["flag", "center"]:
			var c: Vector2 = def[ckey]
			for dx in range(-5, 6):
				for dz in range(-5, 6):
					safe[clampi(int(c.x) + dx, 0, WX - 1) * WZ + clampi(int(c.y) + dz, 0, WZ - 1)] = 1
	var puddles := 0
	for x in range(2, WX - 2):
		for z in range(2, WZ - 2):
			if occupied[x * WZ + z] == 1:
				continue
			var base := (x * WZ + z) * WY
			var top := -1
			for y in range(WY - 1, 11, -1):
				var bid := blocks[base + y]
				if bid != 0 and bid != Blocks.WATER:
					top = y
					break
			if top < 0:
				continue
			var id := blocks[base + top]
			if id != Blocks.GRASS and id != Blocks.SAND:
				continue
			var fx := float(x)
			var fz := float(z)
			var dr := absf(fx - _stream_x(fz))
			if dr < 11.0:
				if id == Blocks.SAND and _hash2(x, z, 173) < 0.45:
					set_block(x, top, z, Blocks.MUD if _hash2(x, z, 174) < 0.6 else Blocks.GRAVEL)
				continue
			var mud := 0.0
			if x >= 112 and z <= 96:
				mud = 0.86 + 0.14 * _fbm(fx * 0.14, fz * 0.14, 131, 2)
			if x >= 132 and z <= 132:
				mud = maxf(mud, 0.62 + 0.30 * _fbm(fx * 0.10, fz * 0.10, 137, 3))
			if x >= 96 and x <= 130 and z >= 60 and z <= 132:
				mud = maxf(mud, 0.50 + 0.30 * _fbm(fx * 0.11, fz * 0.11, 139, 3))
			var dtx := maxf(0.0, maxf(56.0 - fx, fx - 104.0))
			var dtz := maxf(0.0, maxf(82.0 - fz, fz - 124.0))
			var dt := sqrt(dtx * dtx + dtz * dtz)
			if dt < 22.0:
				var w := 1.0 - smoothstep(6.0, 22.0, dt)
				mud = maxf(mud, (0.34 + 0.34 * _fbm(fx * 0.10, fz * 0.10, 89, 3)) * w)
			if x >= 60 and x <= 104 and z >= 120 and z <= 154:
				mud = maxf(mud, 0.36 + 0.26 * _fbm(fx * 0.12, fz * 0.12, 149, 2))
			var db := sqrt((fx - 100.0) * (fx - 100.0) + (fz - 116.0) * (fz - 116.0))
			if db < 10.0:
				mud = maxf(mud, 0.50 * (1.0 - smoothstep(4.0, 10.0, db)))
			var patch := _fbm(fx * 0.048, fz * 0.048, 71, 4)
			mud = maxf(mud, smoothstep(0.58, 0.74, patch) * (0.35 if (fx < 56.0 and fz > 128.0) else 0.75))
			if fx >= 69.0 and fx <= 85.0 and fz >= 85.0 and fz <= 100.0:
				mud *= 0.12
			if fx < 46.0 and fz > 136.0:
				mud *= 0.30
			if id == Blocks.SAND:
				mud = maxf(mud, 0.42)
			if mud <= 0.05 or _hash2(x, z, 171) > mud:
				continue
			var h1 := _hash2(x, z, 303)
			var n2 := _fbm(fx * 0.21, fz * 0.21, 97, 2)
			var is_safe: bool = safe[x * WZ + z] == 1
			var tid := Blocks.MUD
			if is_safe:
				if h1 < 0.30:
					tid = Blocks.DIRT
				elif h1 < 0.64:
					tid = Blocks.MUD
				elif h1 < 0.80:
					tid = Blocks.GRAVEL
				elif h1 < 0.92:
					tid = Blocks.COBBLE
				else:
					tid = Blocks.SCORCHED
			else:
				var deep_bias := smoothstep(0.46, 0.66, n2)
				if h1 < 0.10 + 0.17 * deep_bias:
					tid = Blocks.DEEP_MUD
				elif h1 < 0.36:
					tid = Blocks.WET_DIRT
				elif h1 < 0.68:
					tid = Blocks.MUD
				elif h1 < 0.86:
					tid = Blocks.SCORCHED
				else:
					tid = Blocks.MUD
			set_block(x, top, z, tid)
			if not is_safe and tid == Blocks.DEEP_MUD and puddles < 130 and blocks[base + top + 1] == 0 and top > 12:
				if n2 > 0.50 and _hash2(x, z, 404) < 0.62:
					var flat := true
					for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						if get_top_solid_y(x + o.x, z + o.y) != top:
							flat = false
							break
					if flat:
						blocks[base + top] = Blocks.WATER
						blocks[base + top + 1] = 0
						puddles += 1


# ---------------------------------------------------------------- 桥 / 路
func _build_bridge() -> void:
	## 两座石桥：西北 Windmill Crossing（bridge_x/zc/zs/ze 所指数值）与南桥；均东西向跨西侧小溪。
	bridge_x = 28
	bridge_zc = 78.0
	bridge_zs = 75
	bridge_ze = 81
	_stone_bridge(28, 78, 7)
	_stone_bridge(36, 128, 7)


func _stone_bridge(cx: int, cz: int, half_len: int) -> void:
	var x0 := cx - half_len
	var x1 := cx + half_len
	var z0 := cz - 3
	var z1 := cz + 3
	var deck_y := 13
	_flatten(x0 - 5, z0, x0 - 1, z1, deck_y)
	_flatten(x1 + 1, z0, x1 + 5, z1, deck_y)
	for x in range(x0, x1 + 1):
		for z in range(z0, z1 + 1):
			set_block(x, deck_y, z, Blocks.MOSSY if ((x * 3 + z) % 7 == 0 or (x + z * 5) % 11 == 0) else Blocks.COBBLE)
			set_block(x, deck_y - 1, z, Blocks.COBBLE)
			set_block(x, deck_y - 2, z, Blocks.COBBLE if (x + z) % 3 != 0 else Blocks.MOSSY)
			for y in range(deck_y + 1, deck_y + 4):
				set_block(x, y, z, 0)
	for x in range(x0, x1 + 1):
		for z in [z0, z1]:
			if (x - x0) % 5 != 2:
				set_block(x, deck_y + 1, z, Blocks.MOSSY if (x + z) % 4 == 0 else Blocks.COBBLE)
			if (x - x0) % 5 == 0:
				set_block(x, deck_y + 1, z, Blocks.COBBLE)
				set_block(x, deck_y + 2, z, Blocks.COBBLE)
				set_block(x, deck_y + 3, z, Blocks.MOSSY)
	for px in [cx - half_len + 3, cx, cx + half_len - 3]:
		for z in range(z0 + 1, z1):
			for y in range(3, deck_y - 2):
				if get_block(px, y, z) == 0 or get_block(px, y, z) == Blocks.WATER:
					set_block(px, y, z, Blocks.MOSSY if y < 6 else Blocks.COBBLE)
	for sx in [x0, x1]:
		for sz in [z0, z1]:
			for y in range(deck_y + 1, deck_y + 4):
				set_block(sx, y, sz, Blocks.COBBLE)
			set_block(sx, deck_y + 4, sz, Blocks.MOSSY)
	for x in range(x0 - 2, x1 + 3):
		for z in range(z0 - 1, z1 + 2):
			occupied[x * WZ + z] = 1


const NATURAL_TOP := [Blocks.GRASS, Blocks.DIRT, Blocks.SAND, Blocks.MUD, Blocks.WET_DIRT, Blocks.DEEP_MUD, Blocks.SCORCHED, Blocks.GRAVEL]


func _paint_path(points: Array, width: int, id: int) -> void:
	## 沿折线铺路：只改自然地面（不覆盖建筑/石头/桥面），混合湿土/泥浆/旧石板；标记 occupied 防弹坑/废木覆盖。
	for si in range(points.size() - 1):
		var a: Vector2 = points[si]
		var b: Vector2 = points[si + 1]
		var dir := (b - a)
		var seg_len := dir.length()
		if seg_len < 0.01:
			continue
		dir = dir / seg_len
		var perp := Vector2(-dir.y, dir.x)
		var steps := int(seg_len * 2.0) + 1
		for st in range(steps + 1):
			var p := a.lerp(b, float(st) / float(steps))
			for w in range(-width, width + 1):
				var q := p + perp * float(w)
				var x := int(round(q.x))
				var z := int(round(q.y))
				if x < 1 or x >= WX - 1 or z < 1 or z >= WZ - 1:
					continue
				var y := WY - 1
				while y > 0:
					var bid := get_block(x, y, z)
					if bid != 0 and bid != Blocks.WATER:
						break
					y -= 1
				if y <= WATER_Y:
					continue
				var top := get_block(x, y, z)
				if not NATURAL_TOP.has(top):
					continue
				if occupied[x * WZ + z] == 1 and top != Blocks.GRASS:
					continue
				var place := id
				var hh := _hash2(x, z, 211)
				if id == Blocks.COBBLE:
					if hh < 0.16:
						place = Blocks.MUD
					elif hh < 0.28:
						place = Blocks.WET_DIRT
					elif hh < 0.36:
						place = Blocks.DEEP_MUD
				elif id == Blocks.GRAVEL:
					if hh < 0.22:
						place = Blocks.WET_DIRT
					elif hh < 0.36:
						place = Blocks.MUD
					elif hh < 0.46:
						place = Blocks.COBBLE
				elif id == Blocks.MUD:
					if hh < 0.18:
						place = Blocks.WET_DIRT
					elif hh < 0.30:
						place = Blocks.GRAVEL
				set_block(x, y, z, place)
				occupied[x * WZ + z] = 1


func _build_roads() -> void:
	# 1) 英军基地 → 西北 Windmill Crossing 石桥 → F 朗克内农场
	_paint_path([Vector2(18, 152), Vector2(18, 142), Vector2(20, 130), Vector2(22, 118), Vector2(22, 106), Vector2(22, 96), Vector2(22, 88), Vector2(24, 82), Vector2(28, 78), Vector2(35, 78), Vector2(42, 76), Vector2(48, 73), Vector2(53, 69), Vector2(58, 65)], 1, Blocks.GRAVEL)
	# 2) 英军基地 → 南桥 → D 市政厅后院
	_paint_path([Vector2(20, 154), Vector2(23, 144), Vector2(26, 136), Vector2(30, 131), Vector2(36, 128), Vector2(44, 128), Vector2(54, 131), Vector2(63, 136), Vector2(70, 140), Vector2(75, 142), Vector2(80, 145)], 1, Blocks.GRAVEL)
	# 3) Travecy 主街（横贯中部）：镇西 → 镇中心 → C 凹陷路入口
	_paint_path([Vector2(56, 107), Vector2(62, 106), Vector2(68, 106), Vector2(74, 106), Vector2(80, 106), Vector2(84, 106), Vector2(90, 103), Vector2(96, 98), Vector2(100, 90), Vector2(102, 84)], 1, Blocks.COBBLE)
	# 4) C 凹陷路东端 → 德军基地（Petticoat 后方）
	_paint_path([Vector2(126, 62), Vector2(136, 56), Vector2(148, 52), Vector2(160, 50), Vector2(166, 50), Vector2(170, 54)], 1, Blocks.GRAVEL)
	# 5) D 市政厅西巷 → 镇中心 → E 贝克草甸 → 北田野 → F 农场
	_paint_path([Vector2(81, 135), Vector2(74, 137), Vector2(71, 136), Vector2(71, 132), Vector2(72, 127), Vector2(72, 120), Vector2(73, 114), Vector2(74, 110), Vector2(76, 106), Vector2(77, 101), Vector2(77, 95)], 1, Blocks.GRAVEL)
	_paint_path([Vector2(77, 95), Vector2(75, 88), Vector2(73, 82), Vector2(68, 75), Vector2(62, 69), Vector2(58, 65)], 1, Blocks.GRAVEL)
	# 6) 镇中心 → B 修道院十字路口
	_paint_path([Vector2(84, 106), Vector2(92, 109), Vector2(100, 113), Vector2(108, 115), Vector2(115, 115)], 1, Blocks.COBBLE)
	# 7) B 修道院 → A 冒险农场 → 德军基地
	_paint_path([Vector2(115, 115), Vector2(124, 113), Vector2(134, 110), Vector2(143, 107), Vector2(148, 103), Vector2(151, 100), Vector2(154, 100)], 1, Blocks.GRAVEL)
	_paint_path([Vector2(154, 100), Vector2(152, 94), Vector2(153, 90), Vector2(155, 86), Vector2(160, 80), Vector2(165, 74), Vector2(168, 68), Vector2(170, 62)], 1, Blocks.MUD)
	# 8) B 修道院 → 北接 C 主路 / 南向田野
	_paint_path([Vector2(115, 115), Vector2(110, 108), Vector2(104, 100), Vector2(100, 92), Vector2(100, 86), Vector2(102, 82)], 1, Blocks.GRAVEL)
	_paint_path([Vector2(115, 115), Vector2(116, 124), Vector2(117, 136), Vector2(120, 150), Vector2(124, 166), Vector2(126, 182)], 1, Blocks.GRAVEL)

# ---------------------------------------------------------------- 村庄
func _build_village() -> void:
	## Travecy 镇 / 六据点 / 三风车 / 英军与德军基地（全部由 VoxelTown 生成）。
	VoxelTown.build(self)


func _house(cx: int, cz: int, w: int, d: int, style: int, storeys: int, damage: float) -> void:
	var x0 := cx - w / 2
	var x1 := x0 + w - 1
	var z0 := cz - d / 2
	var z1 := z0 + d - 1
	var yf := clampi(int(round(_terrain_height(cx, cz))), 11, 22)
	_flatten(x0 - 2, z0 - 2, x1 + 2, z1 + 2, yf)
	var wall_h := 4 + (storeys - 1) * 3
	var yw := yf + 1
	var yt := yf + wall_h
	var wall_mat := Blocks.PLANKS
	var trim_mat := Blocks.LOG
	if style == 1:
		wall_mat = Blocks.PLASTER
	elif style == 2:
		wall_mat = Blocks.BRICK
		trim_mat = Blocks.COBBLE
	elif style == 3:
		# 法国皮卡第灰石屋：旧石墙 + 砖石角柱 + 木梁带
		wall_mat = Blocks.COBBLE
		trim_mat = Blocks.BRICK
	# 地板
	for x in range(x0, x1 + 1):
		for z in range(z0, z1 + 1):
			set_block(x, yf, z, Blocks.COBBLE if style != 1 else Blocks.PLANKS)
	# 墙体（空心）
	for y in range(yw, yt + 1):
		for x in range(x0, x1 + 1):
			for z in range(z0, z1 + 1):
				if x != x0 and x != x1 and z != z0 and z != z1:
					continue
				var corner := (x == x0 or x == x1) and (z == z0 or z == z1)
				var id := wall_mat
				if y == yw:
					id = Blocks.STONE if style == 3 else Blocks.COBBLE
				elif corner:
					id = trim_mat
				elif y == yt or (y - yw) % 3 == 2:
					if style != 2 and y == yt:
						id = Blocks.LOG
					elif style == 3 and (y - yw) % 3 == 2:
						id = Blocks.LOG
				# 木骨架竖条
				if style == 1 and not corner and y > yw and y < yt:
					if (x == x0 or x == x1) and ((z - z0) % 3 == 1):
						id = Blocks.LOG
					if (z == z0 or z == z1) and ((x - x0) % 3 == 1):
						id = Blocks.LOG
				set_block(x, y, z, id)
	# 二楼木梁
	if storeys > 1:
		var y_band := yw + 3
		for x in range(x0, x1 + 1):
			set_block(x, y_band, z0, trim_mat)
			set_block(x, y_band, z1, trim_mat)
		for z in range(z0, z1 + 1):
			set_block(x0, y_band, z, trim_mat)
			set_block(x1, y_band, z, trim_mat)
	# 窗（玻璃）
	var rows: Array = [yw + 2]
	if storeys > 1:
		rows.append(yw + 5)
	for y in rows:
		for x in range(x0 + 1, x1):
			if (x - x0) % 3 == 2:
				set_block(x, y, z0, Blocks.GLASS)
				set_block(x, y, z1, Blocks.GLASS)
		for z in range(z0 + 1, z1):
			if (z - z0) % 3 == 2:
				set_block(x0, y, z, Blocks.GLASS)
				set_block(x1, y, z, Blocks.GLASS)
	# 门（朝南 +Z）
	for yy in [yw, yw + 1]:
		set_block(cx, yy, z1, Blocks.DARK_PLANKS)
	set_block(cx, yf, z1 + 1, Blocks.COBBLE)
	# 山墙屋顶（沿 x 收窄）
	var gable_mat := wall_mat if style != 2 else Blocks.PLASTER
	var k := 0
	while true:
		var y := yt + 1 + k
		var xa := x0 + k
		var xb := x1 - k
		if xa > xb or y >= WY:
			break
		for x in range(xa, xb + 1):
			for z in range(z0 - 1, z1 + 2):
				set_block(x, y, z, Blocks.ROOF)
		# 山墙三角面
		for x in range(xa + 1, xb):
			set_block(x, y, z0, gable_mat)
			set_block(x, y, z1, gable_mat)
		k += 1
	# 烟囱
	var chx := x0 + 1
	var chz := z0 + 1
	for y in range(yt + 1, yt + 2 + w / 2 + 1):
		set_block(chx, y, chz, Blocks.COBBLE)
	set_block(chx, yt + 2 + w / 2 + 1, chz, Blocks.BASALT)
	# 战损：球形挖洞 + 瓦砾堆
	if damage > 0.0:
		var n_hits := 1 + int(round(damage * 2.0))
		for i in n_hits:
			var hx := float(cx) + rng.randf_range(-w * 0.38, w * 0.38)
			var hz := float(cz) + rng.randf_range(-d * 0.38, d * 0.38)
			var hy := float(yt) + rng.randf_range(0.5, 2.5)
			_carve_sphere(hx, hy, hz, rng.randf_range(2.0, 2.8 + damage * 1.2))
		# 瓦砾
		for i in 14 + int(damage * 20.0):
			var rx := rng.randi_range(x0 - 2, x1 + 2)
			var rz := rng.randi_range(z0 - 2, z1 + 2)
			var ry := get_top_solid_y(rx, rz)
			if ry >= yf and get_block(rx, ry + 1, rz) == 0:
				set_block(rx, ry + 1, rz, [Blocks.COBBLE, Blocks.ROOF, Blocks.PLASTER, Blocks.BRICK, Blocks.MUD][rng.randi() % 5])
	# 半塌废墟：屋顶掀掉一半/全掀、断墙锯齿、墙体垮角、焦黑痕迹与瓦砾（damage >= 0.6 触发）
	if damage >= 0.6:
		VoxelRuins.ruin_house(self, x0, x1, z0, z1, yf, yw, yt, style, storeys, wall_mat, trim_mat, damage >= 0.80)


func _carve_sphere(cx: float, cy: float, cz: float, r: float) -> void:
	var r2 := r * r
	for x in range(int(floor(cx - r)), int(ceil(cx + r)) + 1):
		if x < 1 or x >= WX - 1:
			continue
		for y in range(maxi(1, int(floor(cy - r))), mini(WY - 1, int(ceil(cy + r))) + 1):
			for z in range(int(floor(cz - r)), int(ceil(cz + r)) + 1):
				if z < 1 or z >= WZ - 1:
					continue
				var dx := float(x) - cx
				var dy := float(y) - cy
				var dz := float(z) - cz
				if dx * dx + dy * dy + dz * dz <= r2:
					if get_block(x, y, z) != Blocks.AIR and get_block(x, y, z) != Blocks.WATER:
						set_block(x, y, z, Blocks.AIR)


func _church(cx: int, cz: int) -> void:
	var yf := clampi(int(round(_terrain_height(cx, cz))), 11, 22)
	_flatten(cx - 7, cz - 13, cx + 7, cz + 13, yf)
	var yw := yf + 1
	# 中殿地板
	_fill(cx - 4, yf, cz - 10, cx + 4, yf, cz + 5, Blocks.COBBLE)
	# 中殿墙（高 8）
	for y in range(yw, yw + 8):
		for x in range(cx - 4, cx + 5):
			for z in [cz - 10, cz + 5]:
				var id := Blocks.PLASTER
				if y < yw + 2:
					id = Blocks.COBBLE
				elif x == cx - 4 or x == cx + 4:
					id = Blocks.BRICK
				set_block(x, y, z, id)
		for z in range(cz - 10, cz + 6):
			for x in [cx - 4, cx + 4]:
				var id2 := Blocks.PLASTER
				if y < yw + 2:
					id2 = Blocks.COBBLE
				elif (z - cz) % 4 == 2:
					id2 = Blocks.BRICK
				set_block(x, y, z, id2)
	# 高窗（两侧）
	for wz in [cz - 7, cz - 3, cz + 1]:
		for dxw in [0, 1]:
			for y in [yw + 4, yw + 5, yw + 6]:
				set_block(cx - 4, y, wz + dxw, Blocks.GLASS)
				set_block(cx + 4, y, wz + dxw, Blocks.GLASS)
	# 扶壁
	for bz in [cz - 8, cz - 4, cz, cz + 4]:
		for y in range(yw, yw + 5):
			set_block(cx - 5, y, bz, Blocks.COBBLE if y < yw + 3 else Blocks.BRICK)
			set_block(cx + 5, y, bz, Blocks.COBBLE if y < yw + 3 else Blocks.BRICK)
	# 屋顶（沿 x 收窄，沿 z 延伸）
	var y0 := yw + 8
	var k := 0
	while true:
		var y := y0 + k
		var xa := cx - 5 + k
		var xb := cx + 5 - k
		if xa > xb or y >= WY - 2:
			break
		for x in range(xa, xb + 1):
			for z in range(cz - 11, cz + 6):
				set_block(x, y, z, Blocks.ROOF)
		for x in range(xa + 1, xb):
			if k > 0:
				set_block(x, y, cz - 10, Blocks.PLASTER)
				set_block(x, y, cz + 5, Blocks.PLASTER)
		k += 1
	# 钟楼（南端），5×5，高 18
	var tz0 := cz + 6
	var tz1 := cz + 10
	_fill(cx - 2, yw, tz0, cx + 2, yw + 17, tz1, Blocks.PLASTER)
	for y in range(yw, yw + 18):
		var mat := Blocks.PLASTER
		if y < yw + 4:
			mat = Blocks.COBBLE
		elif y >= yw + 14:
			mat = Blocks.BRICK
		elif y % 4 == 1:
			mat = Blocks.BRICK
		for x in range(cx - 2, cx + 3):
			for z in range(tz0, tz1 + 1):
				if x == cx - 2 or x == cx + 2 or z == tz0 or z == tz1:
					var corner := (x == cx - 2 or x == cx + 2) and (z == tz0 or z == tz1)
					set_block(x, y, z, Blocks.COBBLE if corner else mat)
	# 钟楼内部挖空
	_fill(cx - 1, yw, tz0 + 1, cx + 1, yw + 13, tz1 - 1, Blocks.AIR)
	# 钟楼开口（四面）
	for y in [yw + 14, yw + 15]:
		set_block(cx, y, tz1, Blocks.AIR)
		set_block(cx, y, tz0, Blocks.AIR)
		set_block(cx - 2, y, tz0 + 2, Blocks.AIR)
		set_block(cx + 2, y, tz0 + 2, Blocks.AIR)
	# 钟面（正面 +Z）
	for yy in [yw + 10, yw + 11, yw + 12]:
		for xx in [cx - 1, cx, cx + 1]:
			set_block(xx, yy, tz1, Blocks.CANVAS)
	set_block(cx, yw + 11, tz1, Blocks.DARK_PLANKS)
	set_block(cx, yw + 12, tz1, Blocks.DARK_PLANKS)
	# 塔顶四坡
	for k2 in range(4):
		var y2 := yw + 18 + k2
		var r := 3 - k2
		for x in range(cx - r, cx + r + 1):
			for z in range(tz0 + 2 - r, tz0 + 2 + r + 1):
				set_block(x, y2, z, Blocks.TERRACOTTA if k2 % 2 == 0 else Blocks.ROOF)
	# 十字架
	for y3 in range(yw + 22, yw + 26):
		set_block(cx, y3, tz0 + 2, Blocks.LOG)
	set_block(cx - 1, yw + 24, tz0 + 2, Blocks.LOG)
	set_block(cx + 1, yw + 24, tz0 + 2, Blocks.LOG)
	# 教堂门（塔正面底部）
	_fill(cx, yw, tz1, cx, yw + 1, tz1, Blocks.DARK_PLANKS)
	set_block(cx, yf, tz1 + 1, Blocks.COBBLE)


func _windmill(cx: int, cz: int) -> void:
	var yf := clampi(int(round(_terrain_height(cx, cz))), 11, 22)
	_flatten(cx - 5, cz - 5, cx + 5, cz + 5, yf)
	var yw := yf + 1
	# 塔身 5×5
	for y in range(yw, yw + 13):
		for x in range(cx - 2, cx + 3):
			for z in range(cz - 2, cz + 3):
				if x != cx - 2 and x != cx + 2 and z != cz - 2 and z != cz + 2:
					continue
				var id := Blocks.PLASTER
				if y < yw + 5:
					id = Blocks.COBBLE
				elif y % 4 == 0:
					id = Blocks.LOG
				set_block(x, y, z, id)
	_fill(cx - 1, yw, cz - 1, cx + 1, yw + 11, cz + 1, Blocks.AIR)
	set_block(cx, yw, cz + 2, Blocks.DARK_PLANKS)
	set_block(cx, yw + 1, cz + 2, Blocks.DARK_PLANKS)
	# 屋顶（锥形）
	for k in range(4):
		var y := yw + 13 + k
		var r := 3 - k
		for x in range(cx - r, cx + r + 1):
			for z in range(cz - r, cz + r + 1):
				set_block(x, y, z, Blocks.TERRACOTTA if k % 2 == 0 else Blocks.ROOF)
	# 风车叶片（4 条对角臂 + 帆布）
	var hub_y := yw + 10
	var zf := cz + 3
	set_block(cx, hub_y, zf, Blocks.LOG)
	set_block(cx, hub_y, zf + 1, Blocks.METAL)
	for arm in [[1, 1], [-1, 1], [1, -1], [-1, -1]]:
		var dx: int = arm[0]
		var dy: int = arm[1]
		for i in range(1, 8):
			var px := cx + int(round(float(dx) * float(i) * 0.72))
			var py := hub_y + int(round(float(dy) * float(i) * 0.72))
			set_block(px, py, zf, Blocks.PLANKS)
			if i >= 2 and i <= 6:
				for w in [1, 2]:
					var sx := px + int(round(float(-dy) * float(w) * 0.8))
					var sy := py + int(round(float(dx) * float(w) * 0.8))
					set_block(sx, sy, zf, Blocks.CANVAS)


func _field(x0: int, z0: int, x1: int, z1: int) -> void:
	var yf := clampi(int(round(_terrain_height((x0 + x1) / 2, (z0 + z1) / 2))), 11, 22)
	_flatten(x0, z0, x1, z1, yf)
	for x in range(x0, x1 + 1):
		for z in range(z0, z1 + 1):
			if z % 2 == 0:
				set_block(x, yf, z, Blocks.HAY)
			else:
				set_block(x, yf, z, Blocks.MUD)


func _stall(cx: int, cz: int, roof_id: int) -> void:
	var yf := clampi(get_top_solid_y(cx, cz), 11, 22)
	_flatten(cx - 2, cz - 2, cx + 2, cz + 2, yf)
	for sx in [cx - 1, cx + 1]:
		for sz in [cz - 1, cz + 1]:
			for y in range(yf + 1, yf + 4):
				set_block(sx, y, sz, Blocks.LOG)
	for x in range(cx - 2, cx + 3):
		for z in range(cz - 2, cz + 3):
			set_block(x, yf + 4, z, roof_id)
	set_block(cx, yf + 1, cz, Blocks.PLANKS)
	for x in [cx - 1, cx + 1]:
		set_block(x, yf + 1, cz, Blocks.HAY)


func _well(cx: int, cz: int) -> void:
	var yf := clampi(get_top_solid_y(cx, cz), 11, 22)
	_flatten(cx - 2, cz - 2, cx + 2, cz + 2, yf)
	for x in range(cx - 1, cx + 2):
		for z in range(cz - 1, cz + 2):
			if x == cx and z == cz:
				set_block(x, yf, z, Blocks.WATER)
				set_block(x, yf - 1, z, Blocks.WATER)
			else:
				set_block(x, yf, z, Blocks.COBBLE)
				set_block(x, yf + 1, z, Blocks.COBBLE)
	for sx in [cx - 1, cx + 1]:
		for sz in [cz - 1, cz + 1]:
			for y in range(yf + 1, yf + 5):
				set_block(sx, y, sz, Blocks.LOG)
	for x in range(cx - 2, cx + 3):
		for z in range(cz - 2, cz + 3):
			set_block(x, yf + 5, z, Blocks.ROOF)


# ---------------------------------------------------------------- 工事
func _build_bunkers() -> void:
	## 碉堡现由 VoxelTown 在德军基地 / A 冒险农场中生成。
	pass


func _bunker(cx: int, cz: int, wall_mat: int, on_hill: bool) -> void:
	var yf := clampi(int(round(_terrain_height(cx, cz))), 10, 32)
	_flatten(cx - 5, cz - 4, cx + 5, cz + 4, yf)
	var yw := yf + 1
	# 7×5 碉堡，高 3，顶盖金属
	for y in range(yw, yw + 3):
		for x in range(cx - 3, cx + 4):
			for z in range(cz - 2, cz + 3):
				if x != cx - 3 and x != cx + 3 and z != cz - 2 and z != cz + 2:
					continue
				set_block(x, y, z, wall_mat if (x + y + z) % 5 != 0 else Blocks.MOSSY)
	_fill(cx - 2, yw, cz - 1, cx + 2, yw + 2, cz + 1, Blocks.AIR)
	for x in range(cx - 4, cx + 5):
		for z in range(cz - 3, cz + 4):
			set_block(x, yw + 3, z, Blocks.METAL if (x + z) % 4 != 0 else Blocks.BASALT)
	# 射击孔（朝南 +Z）
	for x in [cx - 1, cx, cx + 1]:
		set_block(x, yw + 1, cz + 2, Blocks.AIR)
	# 门（朝北 -Z）
	_fill(cx, yw, cz - 2, cx, yw + 1, cz - 2, Blocks.AIR)
	# 沙袋掩体
	for x in range(cx - 5, cx + 6):
		if absi(x - cx) > 1 and (x + cz) % 3 != 0:
			var ty := get_top_solid_y(x, cz + 4)
			set_block(x, ty + 1, cz + 4, Blocks.SAND)
			if x % 2 == 0:
				set_block(x, ty + 2, cz + 4, Blocks.SAND)


func _build_trenches_and_craters() -> void:
	## Petticoat Trench 战壕网（无人区弹坑由 VoxelFrontline.carve_craters 在道路/旗帜之后生成）。
	VoxelFrontline.build_trenches(self)


func _carve_trench(px: float, pz: float, dug: Dictionary = {}) -> void:
	for dx in range(-3, 4):
		for dz in range(-3, 4):
			var d := sqrt(float(dx * dx + dz * dz))
			if d > 2.7:
				continue
			var x := int(round(px)) + dx
			var z := int(round(pz)) + dz
			if x < 1 or x >= WX - 1 or z < 1 or z >= WZ - 1:
				continue
			var tkey := x * WZ + z
			if dug.has(tkey):
				continue
			dug[tkey] = true
			# 计算地面高度时跳过沙袋，避免路径重复采样时把沙袋一层层垒高
			var top := WY - 1
			var cbase := (x * WZ + z) * WY
			while top > 0:
				var bid0 := blocks[cbase + top]
				if bid0 != 0 and bid0 != Blocks.WATER and bid0 != Blocks.SAND:
					break
				top -= 1
			if top <= WATER_Y + 1:
				continue
			occupied[x * WZ + z] = 1
			if d <= 1.55:
				for y in range(top - 1, mini(WY - 1, top + 3) + 1):
					set_block(x, y, z, Blocks.AIR)
				var floor_y := top - 2
				var fid := Blocks.MUD
				if d <= 0.75 and (x + z) % 2 == 0:
					fid = Blocks.DARK_PLANKS
				elif _hash2(x, z, 55) > 0.72:
					fid = Blocks.PLANKS
				set_block(x, floor_y, z, fid)
			elif d <= 2.3:
				# 沙袋胸墙
				if _hash2(x, z, 91) > 0.38 and get_block(x, top + 1, z) == Blocks.AIR:
					set_block(x, top + 1, z, Blocks.SAND)
					if _hash2(x, z, 92) > 0.72 and get_block(x, top + 2, z) == Blocks.AIR:
						set_block(x, top + 2, z, Blocks.SAND)


func _crater(cx: float, cz: float, r: float, depth: float, pond: float = -1.0) -> void:
	## 弹坑：下切 + 焦化坑沿。pond > 0 指定积水水位；默认对较深弹坑自动在坑底积水。
	var wl := -1
	if pond > 0.0:
		wl = int(round(pond))
	elif depth >= 1.45:
		wl = get_top_solid_y(clampi(int(round(cx)), 0, WX - 1), clampi(int(round(cz)), 0, WZ - 1)) - 2
	for dx in range(-int(r) - 2, int(r) + 3):
		for dz in range(-int(r) - 2, int(r) + 3):
			var d := sqrt(float(dx * dx + dz * dz))
			if d > r + 1.3:
				continue
			var x := int(round(cx)) + dx
			var z := int(round(cz)) + dz
			if x < 1 or x >= WX - 1 or z < 1 or z >= WZ - 1:
				continue
			var top := get_top_solid_y(x, z)
			if top <= WATER_Y:
				continue
			if d <= r:
				occupied[x * WZ + z] = 1
				var cut := int(round(1.0 + depth * (1.0 - d / r)))
				cut = mini(cut, 6)
				var floor_y := maxi(1, top - cut)
				for y in range(floor_y + 1, mini(WY - 1, top + 4) + 1):
					set_block(x, y, z, Blocks.AIR)
				var lvl := wl
				if lvl > 0:
					lvl = mini(lvl, top - 1)
				if lvl > 0 and floor_y < lvl:
					for y in range(floor_y + 1, lvl + 1):
						set_block(x, y, z, Blocks.WATER)
					set_block(x, floor_y, z, Blocks.DEEP_MUD if d < r * 0.6 else Blocks.MUD)
				else:
					var fid := Blocks.MUD
					if d < r * 0.42:
						fid = Blocks.SCORCHED
					elif _hash2(x, z, 33) > 0.74:
						fid = Blocks.DEEP_MUD
					elif _hash2(x, z, 34) > 0.86:
						fid = Blocks.BASALT
					set_block(x, floor_y, z, fid)
			elif d <= r + 0.9:
				var tid := get_block(x, top, z)
				if tid == Blocks.GRASS or tid == Blocks.SAND or tid == Blocks.MUD or tid == Blocks.WET_DIRT:
					var hh := _hash2(x, z, 46)
					if hh < 0.55:
						set_block(x, top, z, Blocks.SCORCHED)
					elif hh < 0.85:
						set_block(x, top, z, Blocks.DEEP_MUD)
			elif _hash2(x, z, 44) > 0.58:
				if get_block(x, top + 1, z) == Blocks.AIR:
					var hh2 := _hash2(x, z, 45)
					var rb := Blocks.MUD
					if hh2 > 0.74:
						rb = Blocks.COBBLE
					elif hh2 > 0.46:
						rb = Blocks.DEEP_MUD
					set_block(x, top + 1, z, rb)


# ---------------------------------------------------------------- 旗帜 / 树 / 云


func carve_sphere(center: Vector3, radius: float, scorch: bool = true) -> int:
	return VoxelGameplay.carve_sphere(self, center, radius, scorch)


func get_spawn_points(team: String) -> Array:
	return team_spawns.get(team, [])