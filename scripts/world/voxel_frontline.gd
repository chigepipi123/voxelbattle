class_name VoxelFrontline
extends RefCounted
## 《圣康坦的伤痕》战线装饰：Petticoat Trench 战壕网、东北密集弹坑、铁丝网（铁桩体素 + 细铁丝网格）、
## 木栏栅、焦木枯树/倒木、散落瓦砾与残骸火点。只写体素 / occupied / 无碰撞细网格，不影响地形可走性。

## 战壕折线（之字壕 + 交通壕 + 预备壕）
const TRENCH_LINES := [
	# Petticoat Trench 前线
	[[124, 36], [129, 40], [125, 46], [132, 50], [128, 58], [135, 62], [131, 70], [138, 74], [134, 82]],
	# 支援壕（前线东侧平行）
	[[144, 32], [150, 38], [146, 46], [154, 50], [150, 58], [158, 62], [154, 70], [160, 73]],
	# 交通壕（连接前线 / 支援壕 / 德军基地方向）
	[[132, 50], [140, 49], [146, 46]],
	[[135, 62], [144, 60], [150, 58]],
	[[138, 74], [148, 73], [154, 70]],
	[[154, 50], [158, 53], [161, 56]],
	[[158, 62], [162, 61]],
	# 后方预备壕（德军基地北侧）
	[[166, 36], [172, 40], [176, 46], [182, 42]],
	# 东侧高地（A 东）散兵壕
	[[166, 86], [172, 84], [176, 90], [182, 88]],
]

## 铁丝网线 [x0, z0, x1, z1]（德军前沿、A 炮台外围；遇到道路/建筑/弹坑自动留缺口）
const WIRE_LINES := [
	[114.0, 38.0, 120.0, 46.0],
	[120.0, 46.0, 115.0, 56.0],
	[115.0, 56.0, 119.0, 66.0],
	[119.0, 66.0, 114.0, 76.0],
	[138.0, 88.0, 146.0, 94.0],
	[140.0, 108.0, 148.0, 112.0],
	[156.0, 52.0, 162.0, 44.0],
]

## 木栏栅折线（F 丘脚、英军牧场、南侧田野、B 南农田）
const FENCE_LINES := [
	[[46, 74], [42, 68], [41, 60], [44, 52], [50, 47], [58, 45], [66, 48], [71, 55]],
	[[4, 146], [12, 143], [22, 144], [26, 148]],
	[[5, 178], [12, 180], [20, 179]],
	[[60, 158], [72, 152], [86, 154], [98, 162]],
	[[64, 170], [78, 166], [92, 172]],
	[[106, 140], [116, 142], [126, 148]],
	[[30, 178], [40, 182], [52, 180]],
]

const NATURAL_IDS := [Blocks.GRASS, Blocks.SAND, Blocks.MUD, Blocks.WET_DIRT, Blocks.DEEP_MUD, Blocks.SCORCHED, Blocks.DIRT, Blocks.GRAVEL]


# ---------------------------------------------------------------- 战壕网
static func build_trenches(world: VoxelWorld) -> void:
	## 共享 dug 字典：交叉/重复采样的格子只挖一次，避免把战壕交汇处越挖越深。
	var dug := {}
	for line in TRENCH_LINES:
		var pts: Array = []
		for p in line:
			pts.append(Vector2(float(p[0]), float(p[1])))
		for si in range(pts.size() - 1):
			var a: Vector2 = pts[si]
			var b: Vector2 = pts[si + 1]
			var steps := int(a.distance_to(b) * 2.0) + 1
			for st in range(steps + 1):
				var p2 := a.lerp(b, float(st) / float(steps))
				world._carve_trench(p2.x, p2.y, dug)


# ---------------------------------------------------------------- 东北密集弹坑（道路/旗帜之后调用，自动避开 occupied）
static func carve_craters(world: VoxelWorld) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 550771
	# [x0, x1, z0, z1, 数量, rmin, rmax, dmin, dmax]
	var zones := [
		[106, 162, 26, 90, 34, 2.0, 3.6, 1.1, 1.9],
		[160, 190, 18, 48, 9, 2.0, 3.2, 1.1, 1.7],
		[166, 190, 78, 98, 7, 2.0, 3.2, 1.1, 1.8],
		[100, 132, 44, 62, 7, 1.8, 2.8, 1.0, 1.6],
	]
	for zn in zones:
		var made := 0
		var tries := 0
		while made < int(zn[4]) and tries < 900:
			tries += 1
			var cx := rng.randf_range(float(zn[0]), float(zn[1]))
			var cz := rng.randf_range(float(zn[2]), float(zn[3]))
			var r := rng.randf_range(float(zn[5]), float(zn[6]))
			var depth := rng.randf_range(float(zn[7]), float(zn[8]))
			if not _crater_spot_ok(world, cx, cz):
				continue
			world._crater(cx, cz, r, depth)
			made += 1


static func _crater_spot_ok(world: VoxelWorld, cx: float, cz: float) -> bool:
	var ix := int(round(cx))
	var iz := int(round(cz))
	if ix < 3 or ix >= VoxelWorld.WX - 3 or iz < 3 or iz >= VoxelWorld.WZ - 3:
		return false
	for o in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if world.occupied[(ix + o.x) * VoxelWorld.WZ + (iz + o.y)] == 1:
			return false
	var c2 := Vector2(float(ix), float(iz))
	for p in VoxelGameplay.BLUE_SPAWNS + VoxelGameplay.RED_SPAWNS:
		if c2.distance_to(p) < 5.0:
			return false
	for def in VoxelGameplay.FLAG_DEFS:
		var f: Vector2 = def["flag"]
		if c2.distance_to(f) < 9.0:
			return false
	var top := world.get_top_solid_y(ix, iz)
	if top <= VoxelWorld.WATER_Y + 3 or top > 24:
		return false
	if absf(float(ix) - world._stream_x(float(iz))) < 13.0:
		return false
	if c2.distance_to(Vector2(16, 160)) < 26.0:
		return false
	if c2.distance_to(Vector2(174, 62)) < 22.0:
		return false
	return true


# ---------------------------------------------------------------- 铁丝网
static func build_wire(world: VoxelWorld) -> void:
	var arrs := _new_arrs()
	var phase := 0.0
	for ln in WIRE_LINES:
		_wire_line(world, arrs, float(ln[0]), float(ln[1]), float(ln[2]), float(ln[3]), phase)
		phase += 1.7
	if arrs["pos"].size() > 0:
		world.add_child(make_bar_node(arrs, "BarbedWire", Color(0.19, 0.185, 0.17), 0.40))


static func _wire_line(world: VoxelWorld, arrs: Dictionary, x0: float, z0: float, x1: float, z1: float, phase: float) -> void:
	var a := Vector2(x0, z0)
	var b := Vector2(x1, z1)
	var length := a.distance_to(b)
	if length < 1.0:
		return
	var dirn := (b - a) / length
	var perp := Vector2(-dirn.y, dirn.x)
	var n_posts := int(length / 4.5) + 1
	var prev_pt := Vector3.ZERO
	var have_prev := false
	for i in n_posts + 1:
		var t := float(i) / float(maxi(1, n_posts))
		var p := a.lerp(b, t) + perp * sin(t * 8.5 + phase) * 0.7
		var wx := clampi(int(round(p.x)), 2, VoxelWorld.WX - 3)
		var wz := clampi(int(round(p.y)), 2, VoxelWorld.WZ - 3)
		var topy := world.get_top_solid_y(wx, wz)
		if topy <= VoxelWorld.WATER_Y + 1 or world.occupied[wx * VoxelWorld.WZ + wz] == 1:
			have_prev = false
			continue
		var top_id := world.get_block(wx, topy, wz)
		if not NATURAL_IDS.has(top_id):
			have_prev = false
			continue
		if world.get_block(wx, topy + 1, wz) != Blocks.AIR or world.get_block(wx, topy + 2, wz) != Blocks.AIR:
			have_prev = false
			continue
		if i % 2 == 0:
			world.set_block(wx, topy + 1, wz, Blocks.METAL)
			world.set_block(wx, topy + 2, wz, Blocks.METAL if (i % 4 != 0) else Blocks.LOG)
		else:
			world.set_block(wx, topy + 1, wz, Blocks.LOG)
		world.occupied[wx * VoxelWorld.WZ + wz] = 1
		var cur := Vector3(float(wx) + 0.5, float(topy) + 1.0, float(wz) + 0.5)
		if have_prev:
			for h in [0.55, 0.95]:
				var pa := prev_pt + Vector3(0, h, 0)
				var pb := cur + Vector3(0, h, 0)
				var mid := (pa + pb) * 0.5 - Vector3(0, 0.09, 0)
				_add_bar(arrs, pa, mid, 0.026, Vector3.UP)
				_add_bar(arrs, mid, pb, 0.026, Vector3.UP)
				var dirv := (pb - pa).normalized()
				_add_bar(arrs, mid - dirv * 0.03 - Vector3(0, 0.11, 0), mid + dirv * 0.03 + Vector3(0, 0.11, 0), 0.022, Vector3.UP)
		prev_pt = cur
		have_prev = true
	var seg := maxi(2, int(length / 1.5))
	for s in seg + 1:
		var q := a.lerp(b, float(s) / float(seg))
		var qx := clampi(int(round(q.x)), 0, VoxelWorld.WX - 1)
		var qz := clampi(int(round(q.y)), 0, VoxelWorld.WZ - 1)
		world.occupied[qx * VoxelWorld.WZ + qz] = 1


# ---------------------------------------------------------------- 木栏栅
static func build_fences(world: VoxelWorld) -> void:
	var arrs := _new_arrs()
	for line in FENCE_LINES:
		_fence_line(world, arrs, line)
	if arrs["pos"].size() > 0:
		world.add_child(make_bar_node(arrs, "WoodFences", Color(0.31, 0.25, 0.165), 0.0))


static func _fence_line(world: VoxelWorld, arrs: Dictionary, line: Array) -> void:
	var prev_post := Vector3.ZERO
	var have_prev := false
	for si in range(line.size() - 1):
		var a := Vector2(float(line[si][0]), float(line[si][1]))
		var b := Vector2(float(line[si + 1][0]), float(line[si + 1][1]))
		var seg_len := a.distance_to(b)
		if seg_len < 0.5:
			continue
		var steps := int(seg_len / 2.6) + 1
		for st in range(steps + 1):
			var p := a.lerp(b, float(st) / float(steps))
			var wx := clampi(int(round(p.x)), 2, VoxelWorld.WX - 3)
			var wz := clampi(int(round(p.y)), 2, VoxelWorld.WZ - 3)
			if world.occupied[wx * VoxelWorld.WZ + wz] == 1:
				have_prev = false
				continue
			if absf(float(wx) - world._stream_x(float(wz))) < 10.5:
				have_prev = false
				continue
			var topy := world.get_top_solid_y(wx, wz)
			if topy <= VoxelWorld.WATER_Y + 1:
				have_prev = false
				continue
			if not NATURAL_IDS.has(world.get_block(wx, topy, wz)):
				have_prev = false
				continue
			if world.get_block(wx, topy + 1, wz) != Blocks.AIR:
				have_prev = false
				continue
			var base := Vector3(float(wx) + 0.5, float(topy) + 1.0, float(wz) + 0.5)
			# 立柱
			_add_bar(arrs, base, base + Vector3(0, 1.15, 0), 0.055, Vector3.RIGHT)
			if have_prev and absf(base.y - prev_post.y) <= 1.6:
				for rh in [0.45, 0.85]:
					_add_bar(arrs, prev_post + Vector3(0, rh, 0), base + Vector3(0, rh, 0), 0.032, Vector3.UP)
			prev_post = base
			have_prev = true
			world.occupied[wx * VoxelWorld.WZ + wz] = 1


# ---------------------------------------------------------------- 枯木 / 倒木 / 炮火树桩
static func build_deadwood(world: VoxelWorld) -> void:
	var rng := world.rng
	# 1) 东北德军区焦土上的枯木/倒木/树桩
	var placed := 0
	for attempt in 800:
		if placed >= 40:
			break
		var x := rng.randi_range(104, 188)
		var z := rng.randi_range(22, 100)
		if world.occupied[x * VoxelWorld.WZ + z] == 1:
			continue
		var top := world.get_top_solid_y(x, z)
		if top <= VoxelWorld.WATER_Y + 2:
			continue
		var tid := world.get_block(x, top, z)
		if not NATURAL_IDS.has(tid):
			continue
		if world.get_block(x, top + 1, z) != Blocks.AIR:
			continue
		var kind := rng.randi() % 10
		if kind < 4:
			_burnt_stump(world, x, top, z)
		elif kind < 7:
			_fallen_log(world, x, top, z)
		else:
			_dead_tree(world, x, top, z, rng.randi_range(4, 7))
		placed += 1
	# 2) 废墟/镇子边缘的枯树（C/B/D 周边）
	var near := 0
	for attempt in 500:
		if near >= 8:
			break
		var x2 := rng.randi_range(88, 140)
		var z2 := rng.randi_range(58, 150)
		if world.occupied[x2 * VoxelWorld.WZ + z2] == 1:
			continue
		var top2 := world.get_top_solid_y(x2, z2)
		if top2 <= VoxelWorld.WATER_Y + 2 or top2 > 22:
			continue
		if not NATURAL_IDS.has(world.get_block(x2, top2, z2)) or world.get_block(x2, top2 + 1, z2) != Blocks.AIR:
			continue
		if rng.randf() < 0.5:
			_burnt_stump(world, x2, top2, z2)
		else:
			_dead_tree(world, x2, top2, z2, rng.randi_range(4, 6))
		_mark_disc(world, x2, z2, 1)
		near += 1
	# 3) 地图边缘 / 远景枯树剪影
	var extra := 0
	for attempt in 1400:
		if extra >= 26:
			break
		var x3 := rng.randi_range(4, VoxelWorld.WX - 5)
		var z3 := rng.randi_range(4, VoxelWorld.WZ - 5)
		var edge := x3 < 26 or x3 > 168 or z3 < 24 or z3 > 168
		var east_ridge := x3 > 150 and z3 < 94
		if not edge and not east_ridge:
			continue
		if world.occupied[x3 * VoxelWorld.WZ + z3] == 1:
			continue
		if absf(float(x3) - world._stream_x(float(z3))) < 11.0:
			continue
		var top3 := world.get_top_solid_y(x3, z3)
		if top3 < 11 or top3 > 26:
			continue
		var tid3 := world.get_block(x3, top3, z3)
		if tid3 == Blocks.WATER or tid3 == Blocks.LEAVES or tid3 == Blocks.LOG:
			continue
		if not NATURAL_IDS.has(tid3) and tid3 != Blocks.STONE and tid3 != Blocks.BASALT:
			continue
		if world.get_block(x3, top3 + 1, z3) != Blocks.AIR:
			continue
		_dead_tree(world, x3, top3, z3, rng.randi_range(5, 9))
		_mark_disc(world, x3, z3, 1)
		extra += 1


static func _mark_disc(world: VoxelWorld, cx: int, cz: int, r: int) -> void:
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			var x := cx + dx
			var z := cz + dz
			if x < 0 or x >= VoxelWorld.WX or z < 0 or z >= VoxelWorld.WZ:
				continue
			world.occupied[x * VoxelWorld.WZ + z] = 1


static func _burnt_stump(world: VoxelWorld, x: int, top: int, z: int) -> void:
	var rng := world.rng
	var h := rng.randi_range(1, 3)
	for y in range(top + 1, top + h + 1):
		world.set_block(x, y, z, Blocks.SCORCHED if (y == top + h or rng.randf() < 0.45) else Blocks.LOG)
	if rng.randf() < 0.5 and world.get_block(x + 1, top + h, z) == Blocks.AIR:
		world.set_block(x + 1, top + h, z, Blocks.LOG)
	if rng.randf() < 0.35 and world.get_block(x, top + h + 1, z) == Blocks.AIR:
		world.set_block(x, top + h + 1, z, Blocks.LEAVES)
	if rng.randf() < 0.5:
		world.set_block(x, top, z, Blocks.SCORCHED)
	world.occupied[x * VoxelWorld.WZ + z] = 1


static func _fallen_log(world: VoxelWorld, x: int, top: int, z: int) -> void:
	var rng := world.rng
	var along_x := rng.randf() < 0.6
	var length := rng.randi_range(3, 5)
	for i in length:
		var lx := x + (i if along_x else 0)
		var lz := z + (0 if along_x else i)
		if lx < 1 or lx >= VoxelWorld.WX - 1 or lz < 1 or lz >= VoxelWorld.WZ - 1:
			break
		if i > 0 and world.occupied[lx * VoxelWorld.WZ + lz] == 1:
			break
		var ty := world.get_top_solid_y(lx, lz)
		if ty <= VoxelWorld.WATER_Y + 1:
			break
		if world.get_block(lx, ty + 1, lz) != Blocks.AIR:
			break
		world.set_block(lx, ty + 1, lz, Blocks.SCORCHED if (i == 0 or i == length - 1) else Blocks.LOG)
		world.occupied[lx * VoxelWorld.WZ + lz] = 1
	if world.get_block(x, top + 2, z) == Blocks.AIR and rng.randf() < 0.6:
		world.set_block(x, top + 2, z, Blocks.LOG)


static func _dead_tree(world: VoxelWorld, x: int, top: int, z: int, h: int) -> void:
	var rng := world.rng
	for y in range(top + 1, top + h + 1):
		if world.get_block(x, y, z) != Blocks.AIR:
			break
		var bid := Blocks.LOG
		if y >= top + h - 1 or rng.randf() < 0.18:
			bid = Blocks.SCORCHED
		world.set_block(x, y, z, bid)
	var branches := rng.randi_range(1, 3)
	var dirs := [[1, 0], [-1, 0], [0, 1], [0, -1], [1, 1], [-1, -1], [1, -1], [-1, 1]]
	for b in branches:
		var by := top + rng.randi_range(maxi(2, h - 3), h)
		var dd: Array = dirs[rng.randi() % dirs.size()]
		var bx := x + int(dd[0])
		var bz := z + int(dd[1])
		if bx < 1 or bx >= VoxelWorld.WX - 1 or bz < 1 or bz >= VoxelWorld.WZ - 1:
			continue
		if world.get_block(bx, by, bz) == Blocks.AIR:
			world.set_block(bx, by, bz, Blocks.LOG if rng.randf() < 0.7 else Blocks.SCORCHED)
		if rng.randf() < 0.45:
			var bx2 := bx + int(dd[0])
			var bz2 := bz + int(dd[1])
			if bx2 > 0 and bx2 < VoxelWorld.WX - 1 and bz2 > 0 and bz2 < VoxelWorld.WZ - 1 and world.get_block(bx2, by + 1, bz2) == Blocks.AIR:
				world.set_block(bx2, by + 1, bz2, Blocks.SCORCHED)
	if rng.randf() < 0.5:
		var ly := top + h
		for o in [[1, 0], [0, 1], [-1, 0], [0, -1]]:
			if rng.randf() < 0.4:
				var lx := x + int(o[0])
				var lz := z + int(o[1])
				if lx > 0 and lx < VoxelWorld.WX - 1 and lz > 0 and lz < VoxelWorld.WZ - 1 and world.get_block(lx, ly, lz) == Blocks.AIR:
					world.set_block(lx, ly, lz, Blocks.LEAVES)
	world.occupied[x * VoxelWorld.WZ + z] = 1


# ---------------------------------------------------------------- 散落瓦砾 / 残骸火点
static func build_scatter(world: VoxelWorld) -> void:
	var rng := world.rng
	var mats := [Blocks.DARK_PLANKS, Blocks.PLANKS, Blocks.LOG, Blocks.COBBLE, Blocks.BRICK, Blocks.SCORCHED, Blocks.ROOF, Blocks.SCORCHED]
	var placed := 0
	for attempt in 1000:
		if placed >= 84:
			break
		var x := rng.randi_range(96, 188)
		var z := rng.randi_range(22, 112)
		if world.occupied[x * VoxelWorld.WZ + z] == 1:
			continue
		var top := world.get_top_solid_y(x, z)
		if top <= VoxelWorld.WATER_Y + 2:
			continue
		var tid := world.get_block(x, top, z)
		if not NATURAL_IDS.has(tid):
			continue
		if world.get_block(x, top + 1, z) != Blocks.AIR:
			continue
		if tid == Blocks.GRASS or tid == Blocks.SAND:
			world.set_block(x, top, z, Blocks.MUD if attempt % 3 == 0 else (Blocks.SCORCHED if attempt % 3 == 1 else Blocks.WET_DIRT))
		world.set_block(x, top + 1, z, mats[rng.randi() % mats.size()])
		world.occupied[x * VoxelWorld.WZ + z] = 1
		placed += 1
		if rng.randf() < 0.35:
			var nx := x + rng.randi_range(-1, 1)
			var nz := z + rng.randi_range(-1, 1)
			if nx > 1 and nx < VoxelWorld.WX - 2 and nz > 1 and nz < VoxelWorld.WZ - 2 and world.occupied[nx * VoxelWorld.WZ + nz] == 0:
				var ntop := world.get_top_solid_y(nx, nz)
				if ntop > VoxelWorld.WATER_Y + 2 and world.get_block(nx, ntop + 1, nz) == Blocks.AIR and NATURAL_IDS.has(world.get_block(nx, ntop, nz)):
					world.set_block(nx, ntop + 1, nz, mats[rng.randi() % mats.size()])
					world.occupied[nx * VoxelWorld.WZ + nz] = 1
	# 残骸火点：A 炮台台地 + 无人区弹坑带
	_wreck(world, 149, 106, true)
	_wreck(world, 124, 52, false)


static func _wreck(world: VoxelWorld, cx: int, cz: int, big: bool) -> void:
	## 焦黑残骸：铁皮 + 断木 + 焦土，并登记一处火焰点（避开出生点）。
	var rng := world.rng
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			if dx * dx + dz * dz > 5:
				continue
			var x := cx + dx
			var z := cz + dz
			if x < 1 or x >= VoxelWorld.WX - 1 or z < 1 or z >= VoxelWorld.WZ - 1:
				continue
			var near_spawn := false
			for p in VoxelGameplay.BLUE_SPAWNS + VoxelGameplay.RED_SPAWNS:
				if Vector2(float(x), float(z)).distance_to(p) < 1.8:
					near_spawn = true
					break
			if near_spawn:
				continue
			var ty := world.get_top_solid_y(x, z)
			if ty <= VoxelWorld.WATER_Y + 1:
				continue
			if rng.randf() < 0.5:
				world.set_block(x, ty, z, Blocks.SCORCHED)
			var hr := world._hash2(x, z, 701)
			if hr < 0.42 and world.get_block(x, ty + 1, z) == Blocks.AIR:
				var bid := Blocks.DARK_PLANKS
				if hr < 0.12:
					bid = Blocks.METAL
				elif hr < 0.24:
					bid = Blocks.LOG
				world.set_block(x, ty + 1, z, bid)
				world.occupied[x * VoxelWorld.WZ + z] = 1
	if big:
		for o in [[0, 0], [1, 0], [-1, 0], [0, 1], [0, -1]]:
			var x2 := clampi(cx + int(o[0]), 1, VoxelWorld.WX - 2)
			var z2 := clampi(cz + int(o[1]), 1, VoxelWorld.WZ - 2)
			var ty2 := world.get_top_solid_y(x2, z2)
			if ty2 > VoxelWorld.WATER_Y + 1 and world.get_block(x2, ty2 + 2, z2) == Blocks.AIR:
				world.set_block(x2, ty2 + 2, z2, Blocks.METAL if (int(o[0]) + int(o[1])) % 2 == 0 else Blocks.SCORCHED)
	var fy := world.get_top_solid_y(cx, cz)
	world.fire_spots.append({"pos": Vector3(float(cx) + 0.5, float(fy) + 1.15, float(cz) + 0.5), "scale": 1.2 if big else 1.0})


# ---------------------------------------------------------------- 细杆/铁线网格工具
static func _new_arrs() -> Dictionary:
	return {"pos": PackedVector3Array(), "nrm": PackedVector3Array(), "uv": PackedVector2Array(), "idx": PackedInt32Array()}


static func make_bar_node(arrs: Dictionary, node_name: String, color: Color, metallic: float) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = arrs["pos"]
	arrays[Mesh.ARRAY_NORMAL] = arrs["nrm"]
	arrays[Mesh.ARRAY_TEX_UV] = arrs["uv"]
	arrays[Mesh.ARRAY_INDEX] = arrs["idx"]
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.55 if metallic > 0.2 else 0.88
	mat.metallic = metallic
	mat.metallic_specular = 0.5
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _add_bar(arrs: Dictionary, a: Vector3, b: Vector3, thick: float, up_hint: Vector3) -> void:
	_add_prism(arrs, a, b, thick, up_hint)
	_add_prism(arrs, a, b, thick, Vector3.RIGHT if absf(up_hint.x) < 0.5 else Vector3.FORWARD)


static func _add_prism(arrs: Dictionary, a: Vector3, b: Vector3, thick: float, up_hint: Vector3) -> void:
	var d := b - a
	if d.length() < 0.001:
		return
	var dirv := d.normalized()
	var side := dirv.cross(up_hint)
	if side.length() < 0.05:
		side = dirv.cross(Vector3.BACK)
	side = side.normalized() * thick
	var up := side.cross(dirv).normalized() * thick
	var p0 := a + side + up
	var p1 := a - side + up
	var p2 := a - side - up
	var p3 := a + side - up
	var p4 := b + side + up
	var p5 := b - side + up
	var p6 := b - side - up
	var p7 := b + side - up
	var n_side := side.normalized()
	var n_up := up.normalized()
	_emit_quad(arrs, p0, p1, p5, p4, n_up)
	_emit_quad(arrs, p2, p3, p7, p6, -n_up)
	_emit_quad(arrs, p1, p2, p6, p5, -n_side)
	_emit_quad(arrs, p3, p0, p4, p7, n_side)


static func _emit_quad(arrs: Dictionary, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, n: Vector3) -> void:
	var base: int = arrs["pos"].size()
	for p in [p0, p1, p2, p3]:
		arrs["pos"].append(p)
		arrs["nrm"].append(n)
		arrs["uv"].append(Vector2.ZERO)
	arrs["idx"].append(base)
	arrs["idx"].append(base + 1)
	arrs["idx"].append(base + 2)
	arrs["idx"].append(base)
	arrs["idx"].append(base + 2)
	arrs["idx"].append(base + 3)