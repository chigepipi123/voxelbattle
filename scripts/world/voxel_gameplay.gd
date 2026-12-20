class_name VoxelGameplay
extends RefCounted
## 玩法数据与运行时交互：据点旗帜、出生点、据点/出生元数据、体素破坏（carve_sphere）。

## 《战地1》圣康坦的伤痕 征服模式 6 据点（A-F，全部初始中立）
const FLAG_DEFS := [
	{"id": "A", "label": "冒险农场", "flag": Vector2(154, 100), "center": Vector2(154, 100), "radius": 11.0, "team": "neutral"},
	{"id": "B", "label": "修道院", "flag": Vector2(115, 115), "center": Vector2(115, 115), "radius": 10.0, "team": "neutral"},
	{"id": "C", "label": "凹陷路", "flag": Vector2(112, 72), "center": Vector2(112, 72), "radius": 9.0, "team": "neutral"},
	{"id": "D", "label": "市政厅", "flag": Vector2(81, 135), "center": Vector2(81, 135), "radius": 10.0, "team": "neutral"},
	{"id": "E", "label": "贝克草甸", "flag": Vector2(77, 92), "center": Vector2(77, 92), "radius": 9.0, "team": "neutral"},
	{"id": "F", "label": "朗克内农场", "flag": Vector2(58, 65), "center": Vector2(58, 65), "radius": 10.0, "team": "neutral"},
]

const SPAWN_GROUND_IDS := [
	Blocks.GRASS, Blocks.DIRT, Blocks.SAND, Blocks.COBBLE, Blocks.GRAVEL,
	Blocks.MUD, Blocks.PLANKS, Blocks.DARK_PLANKS, Blocks.HAY, Blocks.STONE,
	Blocks.MOSSY, Blocks.SCORCHED, Blocks.BASALT, Blocks.DEEP_MUD, Blocks.WET_DIRT,
]

## 英军（蓝）西南基地：完好风车 + 农舍 + 谷仓（12 个出生点）
const BLUE_SPAWNS := [
	Vector2(14, 146), Vector2(18, 147), Vector2(10, 148), Vector2(20, 151),
	Vector2(22, 155), Vector2(13, 156), Vector2(7, 160), Vector2(8, 163),
	Vector2(18, 165), Vector2(17, 169), Vector2(20, 174), Vector2(6, 172),
]
## 德军（红）东北基地：Petticoat 战壕后方碉堡营地（12 个出生点）
const RED_SPAWNS := [
	Vector2(166, 64), Vector2(168, 68), Vector2(172, 68), Vector2(170, 73),
	Vector2(174, 74), Vector2(166, 70), Vector2(182, 62), Vector2(180, 76),
	Vector2(176, 76), Vector2(168, 50), Vector2(172, 50), Vector2(178, 65),
]


static func build_flags(world: VoxelWorld) -> void:
	for def in FLAG_DEFS:
		_build_flag(world, def)


static func _build_flag(world: VoxelWorld, def: Dictionary) -> void:
	var fx := int(def["flag"].x)
	var fz := int(def["flag"].y)
	var team := str(def["team"])
	var cloth := Blocks.BLUE_CLOTH if team == "blue" else (Blocks.RED_CLOTH if team == "red" else Blocks.CANVAS)
	var yf := clampi(world.get_top_solid_y(fx, fz), 9, 34)
	world._flatten(fx - 3, fz - 3, fx + 3, fz + 3, yf, Blocks.COBBLE)
	# 彩色地标圈
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			if absi(dx) == 2 or absi(dz) == 2:
				world.set_block(fx + dx, yf, fz + dz, cloth)
	# 旗杆与旗面
	for y in range(yf + 1, yf + 8):
		world.set_block(fx, y, fz, Blocks.LOG)
	for fy in [yf + 6, yf + 7]:
		for k in range(1, 5):
			world.set_block(fx + k, fy, fz, cloth)
	# 字母标牌
	var lbl := Label3D.new()
	lbl.name = "FlagLabel_" + str(def["id"])
	lbl.text = str(def["id"])
	lbl.font_size = 140
	lbl.pixel_size = 0.010
	lbl.position = Vector3(float(fx) + 0.5, float(yf) + 10.5, float(fz) + 0.5)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color(1.0, 1.0, 1.0)
	lbl.outline_size = 28
	lbl.outline_modulate = Color(0.05, 0.05, 0.06)
	lbl.shaded = false
	world.add_child(lbl)


static func find_spawn(world: VoxelWorld, x: int, z: int) -> Vector3:
	var px := clampi(x, 2, VoxelWorld.WX - 3)
	var pz := clampi(z, 2, VoxelWorld.WZ - 3)
	for y in range(VoxelWorld.WY - 3, 1, -1):
		var id := world.get_block(px, y, pz)
		if id == Blocks.AIR or id == Blocks.WATER:
			continue
		if SPAWN_GROUND_IDS.has(id) and world.get_block(px, y + 1, pz) == Blocks.AIR and world.get_block(px, y + 2, pz) == Blocks.AIR:
			return Vector3(float(px) + 0.5, float(y) + 1.02, float(pz) + 0.5)
	# 退路：直接用最高实心方块之上
	var top := world.get_top_solid_y(px, pz)
	return Vector3(float(px) + 0.5, float(top) + 1.05, float(pz) + 0.5)


static func build_meta(world: VoxelWorld) -> void:
	world.capture_points.clear()
	for def in FLAG_DEFS:
		var c: Vector2 = def["center"]
		var f: Vector2 = def["flag"]
		var gy := world.get_top_solid_y(int(round(c.x)), int(round(c.y)))
		world.capture_points.append({
			"id": str(def["id"]),
			"label": str(def["label"]),
			"center": Vector3(c.x, float(gy) + 0.5, c.y),
			"flag_pos": Vector3(f.x, float(world.get_top_solid_y(int(f.x), int(f.y))) + 1.0, f.y),
			"radius": float(def["radius"]),
			"initial_team": str(def["team"]),
		})
	world.team_spawns = {"blue": [], "red": []}
	for p in BLUE_SPAWNS:
		world.team_spawns["blue"].append(find_spawn(world, int(p.x), int(p.y)))
	for p in RED_SPAWNS:
		world.team_spawns["red"].append(find_spawn(world, int(p.x), int(p.y)))


static func carve_sphere(world: VoxelWorld, center: Vector3, radius: float, scorch: bool = true) -> int:
	## 球形体素破坏：删除球内方块、边缘概率性焦化，并重建受影响区块（含碰撞体）。
	var r := minf(radius, 6.0)
	var r2 := r * r
	var dirty := {}
	var removed := 0
	var x0 := int(floor(center.x - r))
	var x1 := int(ceil(center.x + r))
	var y0 := int(floor(center.y - r))
	var y1 := int(ceil(center.y + r))
	var z0 := int(floor(center.z - r))
	var z1 := int(ceil(center.z + r))
	var rim2 := (r + 0.9) * (r + 0.9)
	for x in range(x0, x1 + 1):
		if x < 1 or x >= VoxelWorld.WX - 1:
			continue
		for z in range(z0, z1 + 1):
			if z < 1 or z >= VoxelWorld.WZ - 1:
				continue
			for y in range(maxi(1, y0), mini(VoxelWorld.WY - 1, y1) + 1):
				var dx := float(x) + 0.5 - center.x
				var dy := float(y) + 0.5 - center.y
				var dz := float(z) + 0.5 - center.z
				var d2 := dx * dx + dy * dy + dz * dz
				if d2 > rim2:
					continue
				var id := world.get_block(x, y, z)
				if id == Blocks.AIR or id == Blocks.WATER:
					continue
				if d2 <= r2:
					if y <= 1:
						continue
					world.set_block(x, y, z, Blocks.AIR)
					removed += 1
					dirty[(z >> 4) * VoxelWorld.CX + (x >> 4)] = true
				elif scorch and (x * 7 + y * 13 + z * 5) % 3 == 0:
					world.set_block(x, y, z, Blocks.SCORCHED)
					dirty[(z >> 4) * VoxelWorld.CX + (x >> 4)] = true
	for key in dirty.keys():
		VoxelMesher.rebuild_chunk(world, int(key) % VoxelWorld.CX, int(key) / VoxelWorld.CX)
	return removed