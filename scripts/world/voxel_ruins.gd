class_name VoxelRuins
extends RefCounted
## 村庄废墟：半塌民居、炸塌矮墙、瓦砾堆（由 VoxelWorld.generate 调用，只写体素与 occupied）。

const WALL_IDS := [Blocks.PLANKS, Blocks.PLASTER, Blocks.BRICK, Blocks.LOG, Blocks.COBBLE, Blocks.GLASS, Blocks.DARK_PLANKS, Blocks.MOSSY, Blocks.SCORCHED]
const GROUND_IDS := [Blocks.GRASS, Blocks.SAND, Blocks.MUD, Blocks.WET_DIRT, Blocks.DEEP_MUD, Blocks.SCORCHED, Blocks.DIRT, Blocks.GRAVEL]


static func mark_keepouts(world: VoxelWorld) -> void:
	## 把出生点与据点中心周围标记为 occupied，避免枯树/残骸堵住出生与占点。
	for team in ["blue", "red"]:
		for sp in world.get_spawn_points(team):
			_mark_disc(world, int(sp.x), int(sp.z), 2)
	for def in VoxelGameplay.FLAG_DEFS:
		for ckey in ["flag", "center"]:
			var c: Vector2 = def[ckey]
			_mark_disc(world, int(c.x), int(c.y), 3)


static func _mark_disc(world: VoxelWorld, cx: int, cz: int, r: int) -> void:
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			if dx * dx + dz * dz > r * r + 1:
				continue
			var x := cx + dx
			var z := cz + dz
			if x < 0 or x >= VoxelWorld.WX or z < 0 or z >= VoxelWorld.WZ:
				continue
			world.occupied[x * VoxelWorld.WZ + z] = 1


static func _wallish(id: int) -> bool:
	return WALL_IDS.has(id)


static func _carve_ball(world: VoxelWorld, c: Vector3, r: float) -> void:
	var r2 := r * r
	for x in range(int(floor(c.x - r)), int(ceil(c.x + r)) + 1):
		if x < 1 or x >= VoxelWorld.WX - 1:
			continue
		for y in range(maxi(2, int(floor(c.y - r))), mini(VoxelWorld.WY - 1, int(ceil(c.y + r))) + 1):
			for z in range(int(floor(c.z - r)), int(ceil(c.z + r)) + 1):
				if z < 1 or z >= VoxelWorld.WZ - 1:
					continue
				var dx := float(x) + 0.5 - c.x
				var dy := float(y) + 0.5 - c.y
				var dz := float(z) + 0.5 - c.z
				if dx * dx + dy * dy + dz * dz > r2:
					continue
				var id := world.get_block(x, y, z)
				if id != Blocks.AIR and id != Blocks.WATER:
					world.set_block(x, y, z, Blocks.AIR)


static func ruin_house(world: VoxelWorld, x0: int, x1: int, z0: int, z1: int, yf: int, yw: int, yt: int, style: int, storeys: int, wall_mat: int, trim_mat: int, fire: bool = true) -> void:
	## 半塌民居：屋顶掀掉一侧 + 木梁骨架、山墙与墙顶断口、垮角、熏黑、室内焦土瓦砾、屋外瓦砾堆，并登记火焰点。
	var rng := world.rng
	var cx := (x0 + x1) / 2
	var cz := (z0 + z1) / 2
	var ww := x1 - x0 + 1
	var dd := z1 - z0 + 1
	var gable_mat := wall_mat if style != 2 else Blocks.PLASTER
	# 1) 大洞：在墙体/上层再轰 1-2 发
	var hits := 2 if storeys > 1 else 1
	for i in hits:
		var hx := float(cx) + rng.randf_range(-ww * 0.28, ww * 0.28)
		var hz := float(cz) + rng.randf_range(-dd * 0.28, dd * 0.28)
		var hy := float(yw) + rng.randf_range(float(yt - yw) * 0.45, float(yt - yw) + 1.2)
		_carve_ball(world, Vector3(hx, hy, hz), 2.4 + rng.randf_range(0.0, 0.9))
	# 2) 屋顶半塌：掀掉一侧屋面（40%-60%），保留 LOG 椽条骨架
	# 无顶残楼（两层砖楼重创）：屋顶全掀，只留稀疏焦木椽条，残墙作制高点
	var roofless := storeys >= 2 and fire
	var west_side := rng.randf() < 0.5
	var span := int(round(float(ww) * clampf(0.42 + rng.randf_range(-0.04, 0.08), 0.38, 0.60)))
	var from_x := x0 if west_side else x1 - span + 1
	var to_x := x0 + span - 1 if west_side else x1
	if roofless:
		west_side = true
		from_x = x0
		to_x = x1
	for x in range(from_x, to_x + 1):
		for z in range(z0 - 1, z1 + 2):
			for y in range(yt + 1, VoxelWorld.WY):
				if world.get_block(x, y, z) == Blocks.ROOF:
					world.set_block(x, y, z, Blocks.AIR)
	for z in range(z0 + 1, z1, 2):
		for x in range(from_x, to_x + 1):
			if roofless and (x * 3 + z) % 5 != 0:
				continue
			if world.get_block(x, yt + 1, z) == Blocks.AIR:
				world.set_block(x, yt + 1, z, Blocks.SCORCHED if (x + z) % 6 == 0 else Blocks.LOG)
	# 山墙三角面在缺口一侧削掉（留断口）
	var gy := yt + 1
	var k := 0
	while gy < VoxelWorld.WY - 2:
		var xa := x0 + k
		var xb := x1 - k
		if xa > xb:
			break
		if world.get_block((xa + xb) / 2, gy, z0) == Blocks.ROOF and world.get_block((xa + xb) / 2, gy, z1) == Blocks.ROOF:
			break
		for z in [z0, z1]:
			for x in range(xa, xb + 1):
				if (west_side and x <= to_x) or ((not west_side) and x >= from_x):
					var b := world.get_block(x, gy, z)
					if b != Blocks.AIR and b != Blocks.ROOF:
						world.set_block(x, gy, z, Blocks.AIR)
		gy += 1
		k += 1
	# 3) 缺口侧墙顶削成锯齿（1-3 格）
	for x in range(from_x, to_x + 1):
		var drop := 1 + int(rng.randf() * 2.6)
		for z in [z0, z1]:
			for y in range(yt - drop + 1, yt + 1):
				var id := world.get_block(x, y, z)
				if _wallish(id) or id == gable_mat:
					world.set_block(x, y, z, Blocks.AIR)
	# 4) 墙体垮角：缺口侧的一个角塌到只剩墙基
	var corner_x := x0 if west_side else x1
	var corner_z := z0 if rng.randf() < 0.5 else z1
	for dx in range(0, 4):
		for dz in range(0, 4):
			if dx + dz > 4:
				continue
			var x := corner_x + (dx if corner_x == x0 else -dx)
			var z := corner_z + (dz if corner_z == z0 else -dz)
			for y in range(yw + 1, yt + 2):
				var id2 := world.get_block(x, y, z)
				if not _wallish(id2):
					continue
				var is_corner_col := (x == x0 or x == x1) and (z == z0 or z == z1)
				if is_corner_col:
					if y > yw + 1:
						world.set_block(x, y, z, Blocks.AIR)
				elif dx + dz <= 2 or (x * 3 + y + z) % 4 != 0:
					world.set_block(x, y, z, Blocks.AIR)
	# 5) 熏黑痕迹：缺口侧与垮角附近残留墙块概率换 SCORCHED
	for x in range(x0, x1 + 1):
		for z in range(z0, z1 + 1):
			if x != x0 and x != x1 and z != z0 and z != z1:
				continue
			for y in range(yw + 1, yt + 2):
				var id3 := world.get_block(x, y, z)
				if not _wallish(id3):
					continue
				var hn := world._hash2(x * 3 + y, z * 5 + y, 501)
				var near_gap := (west_side and x <= to_x + 1) or ((not west_side) and x >= from_x - 1)
				if near_gap and hn < (0.30 if roofless else 0.40):
					world.set_block(x, y, z, Blocks.SCORCHED)
				elif hn < 0.10 or (world._hash2(x, z, 502) < 0.35 and hn < 0.24):
					world.set_block(x, y, z, Blocks.SCORCHED)
	# 6) 室内焦土与瓦砾
	for x in range(x0 + 1, x1):
		for z in range(z0 + 1, z1):
			var top := world.get_top_solid_y(x, z)
			if top < yf:
				continue
			if top == yf:
				var hf := world._hash2(x, z, 503)
				if hf < 0.30:
					world.set_block(x, yf, z, Blocks.MUD)
				elif hf < 0.55:
					world.set_block(x, yf, z, Blocks.SCORCHED)
				elif hf < 0.66:
					world.set_block(x, yf, z, Blocks.DEEP_MUD)
			var hr := world._hash2(x, z, 504)
			if hr < 0.20 and world.get_block(x, top + 1, z) == Blocks.AIR:
				world.set_block(x, top + 1, z, [Blocks.COBBLE, Blocks.BRICK, Blocks.PLASTER, Blocks.ROOF, Blocks.DARK_PLANKS, Blocks.LOG, Blocks.SCORCHED][rng.randi() % 7])
				if hr < 0.07 and world.get_block(x, top + 2, z) == Blocks.AIR:
					world.set_block(x, top + 2, z, [Blocks.COBBLE, Blocks.BRICK, Blocks.ROOF][rng.randi() % 3])
	# 7) 屋外瓦砾堆（垮角外侧 + 缺口侧）与倒下的焦梁
	var ox := corner_x + (-2 if corner_x == x0 else 2)
	rubble_pile(world, clampi(ox, 2, VoxelWorld.WX - 3), corner_z, 2.6)
	rubble_pile(world, (from_x + to_x) / 2, cz, 2.4)
	for i in 3:
		var bx := rng.randi_range(x0 - 2, x1 + 1)
		var bz := rng.randi_range(z0 - 2, z1 + 1)
		if bx < 1 or bx >= VoxelWorld.WX - 3 or bz < 1 or bz >= VoxelWorld.WZ - 3:
			continue
		var by := world.get_top_solid_y(bx, bz) + 1
		var along_x := rng.randf() < 0.5
		var blen := rng.randi_range(2, 4)
		for j in blen:
			var tx := bx + (j if along_x else 0)
			var tz := bz + (0 if along_x else j)
			if world.get_block(tx, by, tz) == Blocks.AIR:
				world.set_block(tx, by, tz, Blocks.LOG if j == 0 else Blocks.SCORCHED)
				world.occupied[tx * VoxelWorld.WZ + tz] = 1
	# 8) 登记火焰点（室内中心，取最终地面高度）
	var fy := world.get_top_solid_y(cx, cz)
	if fy < yf:
		fy = yf
	if fire:
		world.fire_spots.append({"pos": Vector3(float(cx) + 0.5, float(fy) + 1.05, float(cz) + 0.5), "scale": 1.35 if storeys > 1 else 1.1})


static func rubble_pile(world: VoxelWorld, cx: int, cz: int, radius: float) -> void:
	## 瓦砾堆：在自然地面（草/泥）上堆 1-2 格高的碎石、断砖、破瓦与焦木；不覆盖已有建筑/摊位。
	var rng := world.rng
	var r := int(ceil(radius))
	var mats := [Blocks.COBBLE, Blocks.BRICK, Blocks.PLASTER, Blocks.ROOF, Blocks.MUD, Blocks.DARK_PLANKS, Blocks.SCORCHED, Blocks.STONE]
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			var d := sqrt(float(dx * dx + dz * dz))
			if d > radius:
				continue
			var x := cx + dx
			var z := cz + dz
			if x < 1 or x >= VoxelWorld.WX - 1 or z < 1 or z >= VoxelWorld.WZ - 1:
				continue
			var top := world.get_top_solid_y(x, z)
			if top <= VoxelWorld.WATER_Y + 1:
				continue
			var tid := world.get_block(x, top, z)
			if not GROUND_IDS.has(tid):
				continue
			if world.get_block(x, top + 1, z) != Blocks.AIR:
				continue
			var chance := 0.95 - d / (radius + 0.4) * 0.62
			if world._hash2(x, z, 601) > chance:
				continue
			if tid == Blocks.GRASS or tid == Blocks.SAND:
				world.set_block(x, top, z, Blocks.MUD if world._hash2(x, z, 602) > 0.4 else Blocks.SCORCHED)
			world.set_block(x, top + 1, z, mats[rng.randi() % mats.size()])
			world.occupied[x * VoxelWorld.WZ + z] = 1
			if d < radius * 0.5 and world._hash2(x, z, 603) < 0.42 and world.get_block(x, top + 2, z) == Blocks.AIR:
				world.set_block(x, top + 2, z, mats[rng.randi() % 5])


static func low_wall_rect(world: VoxelWorld, x0: int, z0: int, x1: int, z1: int, h: int, mat_id: int, gates: Array = []) -> void:
	## 围出矩形矮墙（gates 为 Vector2i(x,z) 缺口/门洞格）；不覆盖已有建筑地板。
	for x in range(x0, x1 + 1):
		for z in range(z0, z1 + 1):
			if x != x0 and x != x1 and z != z0 and z != z1:
				continue
			if x < 1 or x >= VoxelWorld.WX - 1 or z < 1 or z >= VoxelWorld.WZ - 1:
				continue
			if gates.has(Vector2i(x, z)):
				continue
			var top := world.get_top_solid_y(x, z)
			if top <= VoxelWorld.WATER_Y + 1:
				continue
			if not GROUND_IDS.has(world.get_block(x, top, z)):
				continue
			if world.get_block(x, top + 1, z) != Blocks.AIR:
				continue
			for y in range(1, h + 1):
				if world.get_block(x, top + y, z) == Blocks.AIR:
					var bid := mat_id
					if y == h and (x * 5 + z * 3) % 4 == 0:
						bid = Blocks.SCORCHED
					world.set_block(x, top + y, z, bid)
			world.occupied[x * VoxelWorld.WZ + z] = 1


static func collapsed_wall(world: VoxelWorld, x: int, z: int, length: int, along_x: bool, height: int, mat_id: int) -> void:
	## 炸塌的矮墙：沿 x 或 z 的 1 格厚残墙，顶缘锯齿，两端塌低，墙根散落断砖。
	var rng := world.rng
	for i in length:
		var wx := x + (i if along_x else 0)
		var wz := z + (0 if along_x else i)
		if wx < 1 or wx >= VoxelWorld.WX - 1 or wz < 1 or wz >= VoxelWorld.WZ - 1:
			continue
		var top := world.get_top_solid_y(wx, wz)
		if top <= VoxelWorld.WATER_Y + 1:
			continue
		if not GROUND_IDS.has(world.get_block(wx, top, wz)):
			continue
		if world.get_block(wx, top + 1, wz) != Blocks.AIR:
			continue
		var edge := mini(i, length - 1 - i)
		var hh := clampi(1 + edge + rng.randi_range(0, 1), 1, height)
		if rng.randf() < 0.10:
			hh = 0
		for y in range(1, hh + 1):
			var bid := mat_id
			if y == 1 and rng.randf() < 0.5:
				bid = Blocks.COBBLE
			if y == hh and rng.randf() < 0.30:
				bid = Blocks.SCORCHED
			if rng.randf() < 0.12:
				bid = Blocks.SCORCHED
			world.set_block(wx, top + y, wz, bid)
		if hh > 0:
			world.occupied[wx * VoxelWorld.WZ + wz] = 1
			if rng.randf() < 0.55:
				var sx := wx + ((1 if rng.randf() < 0.5 else -1) if not along_x else 0)
				var sz := wz + ((1 if rng.randf() < 0.5 else -1) if along_x else 0)
				if sx > 0 and sx < VoxelWorld.WX - 1 and sz > 0 and sz < VoxelWorld.WZ - 1:
					if world.get_block(sx, top + 1, sz) == Blocks.AIR and world.get_top_solid_y(sx, sz) == top:
						world.set_block(sx, top + 1, sz, [Blocks.COBBLE, Blocks.BRICK, Blocks.PLASTER, Blocks.ROOF][rng.randi() % 4])