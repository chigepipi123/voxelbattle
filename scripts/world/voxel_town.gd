class_name VoxelTown
extends RefCounted
## 《战地1》圣康坦的伤痕 1:1 布局建筑群：Travecy 镇、六据点（A 冒险农场 / B 修道院 / C 凹陷路 /
## D 市政厅 / E 贝克草甸 / F 朗克内农场）、三座风车、英军西南基地、德军东北基地与拦阻气球。
## 由 VoxelWorld.generate 调用；所有建筑通过 world._house/_windmill/_church/_bunker/_flatten 生成并标记 occupied。


static func build(world: VoxelWorld) -> void:
	_build_town(world)
	_build_sunken_roads(world)
	_build_hotel_de_ville(world)
	_build_abbey(world)
	_build_venture_farm(world)
	_build_ronquenet_farm(world)
	_build_british_base(world)
	_build_german_base(world)


# ---------------------------------------------------------------- Travecy 镇（中部，y=14）
static func _build_town(world: VoxelWorld) -> void:
	# 镇教堂（钟楼地标，塔顶 y≈40）
	world._church(66, 118)
	# E 贝克草甸（77,92）：草地广场，西/东/南三面民居，南北两侧小巷，北侧开阔田野
	world._house(61, 88, 7, 6, 3, 1, 0.0)
	world._house(61, 97, 7, 6, 3, 1, 0.25)
	world._house(91, 88, 7, 6, 3, 1, 0.0)
	world._house(91, 97, 7, 6, 2, 2, 0.30)
	world._house(70, 102, 7, 5, 3, 1, 0.15)
	world._house(85, 102, 7, 5, 3, 1, 0.35)
	# 镇中心围合街区（南侧靠教堂，东侧靠主街）
	world._house(86, 112, 8, 7, 3, 2, 0.20)
	world._house(87, 121, 8, 6, 3, 1, 0.76)
	# 镇里炸塌的矮墙与瓦砾（E 草甸边缘 / 教堂旁 / 主街）
	VoxelRuins.collapsed_wall(world, 75, 85, 4, true, 2, Blocks.COBBLE)
	VoxelRuins.collapsed_wall(world, 93, 106, 4, false, 2, Blocks.BRICK)
	VoxelRuins.collapsed_wall(world, 57, 100, 4, false, 2, Blocks.BRICK)
	VoxelRuins.rubble_pile(world, 79, 110, 2.0)
	VoxelRuins.rubble_pile(world, 92, 100, 1.8)
	# 镇中心集市摊位/水井点缀（E 草甸南缘）
	world._stall(80, 99, Blocks.RED_CLOTH)
	world._stall(74, 96, Blocks.BLUE_CLOTH)


# ---------------------------------------------------------------- C 凹陷路（112,72）
static func _build_sunken_roads(world: VoxelWorld) -> void:
	# NW 两层无顶砖楼（残墙制高点）
	world._house(104, 66, 8, 7, 2, 2, 0.85)
	# SE 两层无顶砖楼（残墙制高点）
	world._house(121, 76, 8, 7, 2, 2, 0.85)
	# 被掏空的石屋平房
	world._house(109, 85, 8, 6, 3, 1, 0.70)
	# 凹陷路：从镇东北主街下挖 2 格，穿过 C 旗点向东北德军方向延伸
	_sunken_lane(world, [Vector2(102, 82), Vector2(107, 77), Vector2(112, 72), Vector2(116, 68), Vector2(121, 65), Vector2(126, 62)], 1.35, 2)
	# 瓦砾堆与炸塌矮墙
	VoxelRuins.rubble_pile(world, 113, 74, 2.6)
	VoxelRuins.rubble_pile(world, 101, 78, 2.0)
	VoxelRuins.rubble_pile(world, 121, 71, 2.0)
	VoxelRuins.collapsed_wall(world, 114, 76, 4, false, 2, Blocks.BRICK)
	VoxelRuins.collapsed_wall(world, 99, 71, 4, true, 2, Blocks.COBBLE)


static func _sunken_lane(world: VoxelWorld, pts: Array, halfw: float, depth: int) -> void:
	## 凹陷路：沿折线下挖 depth 格（两端 4-6m 缓坡），路面混合湿土/泥浆/旧石板，标记 occupied 防弹坑覆盖。
	var seen := {}
	var total := 0.0
	for si in range(pts.size() - 1):
		total += (pts[si + 1] as Vector2).distance_to(pts[si])
	for si in range(pts.size() - 1):
		var a: Vector2 = pts[si]
		var b: Vector2 = pts[si + 1]
		var seg_len := a.distance_to(b)
		if seg_len < 0.01:
			continue
		var steps := int(seg_len * 3.0) + 1
		for st in range(steps + 1):
			var t := float(st) / float(steps)
			var p := a.lerp(b, t)
			var along := t * seg_len
			var d_start := along
			for k in range(si):
				d_start += (pts[k + 1] as Vector2).distance_to(pts[k])
			var d_end := total - d_start
			var dpt := depth
			var edge := minf(d_start, d_end)
			if edge < 2.2:
				dpt = 0
			elif edge < 4.2:
				dpt = 1
			var r := int(ceil(halfw)) + 1
			for dx in range(-r, r + 1):
				for dz in range(-r, r + 1):
					var x := int(round(p.x)) + dx
					var z := int(round(p.y)) + dz
					if x < 2 or x >= VoxelWorld.WX - 2 or z < 2 or z >= VoxelWorld.WZ - 2:
						continue
					var d := Vector2(float(x), float(z)).distance_to(p)
					if d > halfw + 0.35:
						continue
					var key := z * VoxelWorld.WX + x
					if seen.has(key):
						continue
					seen[key] = true
					if dpt <= 0:
						continue
					var top := world.get_top_solid_y(x, z)
					if top <= VoxelWorld.WATER_Y + 2:
						continue
					var floor_y := maxi(1, top - dpt)
					for y in range(floor_y + 1, top + 4):
						world.set_block(x, y, z, Blocks.AIR)
					var h := world._hash2(x, z, 733)
					var fid := Blocks.MUD
					if h < 0.30:
						fid = Blocks.WET_DIRT
					elif h < 0.44:
						fid = Blocks.COBBLE
					elif h < 0.56:
						fid = Blocks.DEEP_MUD
					world.set_block(x, floor_y, z, fid)
					world.occupied[x * VoxelWorld.WZ + z] = 1


# ---------------------------------------------------------------- D 市政厅（81,135）
static func _build_hotel_de_ville(world: VoxelWorld) -> void:
	# 市政厅大楼（两层灰石楼）
	world._house(80, 128, 13, 7, 3, 2, 0.30)
	# 带围墙的后院（石板院落）
	world._flatten(74, 133, 89, 143, 14, Blocks.COBBLE)
	var gates: Array = []
	for gx in range(74, 87):
		gates.append(Vector2i(gx, 132))
	for gx in range(78, 83):
		gates.append(Vector2i(gx, 144))
	for gz in range(136, 139):
		gates.append(Vector2i(73, gz))
		gates.append(Vector2i(90, gz))
	VoxelRuins.low_wall_rect(world, 73, 132, 90, 144, 3, Blocks.COBBLE, gates)
	# 东侧谷仓
	world._house(97, 134, 8, 9, 0, 1, 0.15)
	# 西侧民居（与后院夹出一条南北小巷）
	world._house(66, 136, 8, 8, 3, 1, 0.35)
	# 南侧两栋民居夹出小巷（通往后院南门）
	world._house(74, 148, 7, 6, 3, 1, 0.40)
	world._house(86, 148, 7, 6, 3, 1, 0.50)
	# 后院火盆（氛围火光，同时为巷战提供暖光）
	world.fire_spots.append({"pos": Vector3(88.5, 15.10, 142.5), "scale": 0.85})
	# 院落残骸/木箱
	world.set_block(75, 15, 137, Blocks.LOG)
	world.set_block(76, 15, 137, Blocks.PLANKS)
	world.set_block(75, 16, 137, Blocks.DARK_PLANKS)
	VoxelRuins.collapsed_wall(world, 62, 143, 4, true, 2, Blocks.COBBLE)
	VoxelRuins.rubble_pile(world, 92, 143, 2.2)


# ---------------------------------------------------------------- B 特拉西修道院（115,115）
static func _build_abbey(world: VoxelWorld) -> void:
	# 北侧受损农舍（在修道院以北、修道院十字路口北）
	world._house(120, 108, 8, 6, 3, 1, 0.45)
	# 南侧受损农舍
	world._house(125, 132, 9, 6, 3, 1, 0.55)
	# 修道院石砌台基（比路口高 1 格）
	world._flatten(108, 118, 124, 128, 15, Blocks.COBBLE)
	var b := 16  # 台基上方第一层
	# 中殿围墙（x 110..122, z 120..126），高低参差的残墙 + 缺口
	var n_heights := [8, 6, 4, 5, 7, 8, 6, 3, 0, 4, 5, 6, 7]
	for i in 13:
		var x := 110 + i
		var hh: int = n_heights[i]
		for y in range(0, hh):
			world.set_block(x, b + y, 120, _abbey_mat(x, y, 120))
	var s_heights := [5, 7, 8, 5, 3, 0, 0, 3, 5, 6, 7, 5, 4]
	for i in 13:
		var x := 110 + i
		var hh: int = s_heights[i]
		for y in range(0, hh):
			world.set_block(x, b + y, 126, _abbey_mat(x, y, 126))
	# 西山墙（带拱门，高 8-10）与扶壁柱
	var w_heights := [8, 9, 10, 9, 10, 9, 8]
	for i in 7:
		var z := 120 + i
		var hh: int = w_heights[i]
		for y in range(0, hh):
			if z >= 122 and z <= 124 and y < 3:
				continue  # 拱门洞
			world.set_block(110, b + y, z, _abbey_mat(110, y, z))
	for bz in [120, 126]:
		for y in range(0, 7):
			world.set_block(109, b + y, bz, Blocks.COBBLE if y % 3 != 2 else Blocks.MOSSY)
	# 东山墙（带高窗）与半圆后殿
	var e_heights := [6, 7, 5, 4, 5, 7, 6]
	for i in 7:
		var z := 120 + i
		var hh: int = e_heights[i]
		for y in range(0, hh):
			if z == 123 and y >= 2 and y <= 4:
				continue
			world.set_block(122, b + y, z, _abbey_mat(122, y, z))
	for dx in range(0, 4):
		for dz in range(-3, 4):
			var d := sqrt(float(dx * dx + dz * dz))
			if d < 2.0 or d > 2.9:
				continue
			var x2 := 123 + dx
			var z2 := 123 + dz
			if x2 < 1 or x2 >= VoxelWorld.WX - 1 or z2 < 1 or z2 >= VoxelWorld.WZ - 1:
				continue
			var hh2 := 3 + (1 if (dx + dz) % 2 == 0 else 0)
			for y in range(0, hh2):
				world.set_block(x2, b + y, z2, _abbey_mat(x2, y, z2))
	# 中殿石柱（一根断柱）
	for pc in [[113, 6], [116, 3], [119, 5]]:
		var px: int = pc[0]
		for y in range(0, int(pc[1])):
			world.set_block(px, b + y, 123, Blocks.MOSSY if y == int(pc[1]) - 1 else Blocks.COBBLE)
	# 塌落焦木梁（横在台基上）
	for x in range(112, 117):
		world.set_block(x, b, 122, Blocks.SCORCHED if (x == 112 or x == 116) else Blocks.LOG)
	for x in range(117, 121):
		world.set_block(x, b, 121, Blocks.LOG if x != 120 else Blocks.SCORCHED)
	world.set_block(114, b + 1, 122, Blocks.DARK_PLANKS)
	world.set_block(118, b + 1, 121, Blocks.LOG)
	# 台基上的碎瓦砾
	for x in range(110, 123):
		for z in range(120, 127):
			if world.get_block(x, b, z) == Blocks.AIR and world._hash2(x, z, 811) < 0.16:
				world.set_block(x, b, z, [Blocks.COBBLE, Blocks.BRICK, Blocks.ROOF, Blocks.MOSSY][int(world._hash2(x, z, 812) * 4.0) % 4])
	# 修道院外瓦砾堆
	VoxelRuins.rubble_pile(world, 109, 125, 2.4)
	VoxelRuins.rubble_pile(world, 122, 130, 2.2)
	VoxelRuins.collapsed_wall(world, 119, 128, 4, true, 2, Blocks.COBBLE)
	# 修道院余火（塌落木梁处）
	world.fire_spots.append({"pos": Vector3(117.5, 16.20, 122.0), "scale": 1.05})


static func _abbey_mat(x: int, y: int, z: int) -> int:
	var h := fposmod(sin(float(x * 7 + y * 13 + z * 5)) * 43758.5453, 1.0)
	if h < 0.42:
		return Blocks.COBBLE
	elif h < 0.68:
		return Blocks.MOSSY
	elif h < 0.86:
		return Blocks.BRICK
	elif h < 0.95:
		return Blocks.STONE
	return Blocks.SCORCHED


# ---------------------------------------------------------------- A 冒险农场（154,100，东侧高地炮台堡垒）
static func _build_venture_farm(world: VoxelWorld) -> void:
	# 高地台地（y=21，表面翻起的泥地）
	world._flatten(148, 94, 164, 108, 21, Blocks.MUD)
	# 占领圈东北的混凝土碉堡
	world._bunker(162, 93, Blocks.BASALT, true)
	# 半倒塌风车（A 点地标）
	world._windmill(160, 104)
	_ruin_windmill(world, 160, 104)
	# 沙袋炮位（西侧）与机枪位
	_gun_emplacement(world, 149, 99, 2.2, true)
	_gun_emplacement(world, 156, 95, 1.6, false)
	# 炸塌矮墙与瓦砾
	VoxelRuins.collapsed_wall(world, 152, 105, 4, true, 2, Blocks.COBBLE)
	VoxelRuins.rubble_pile(world, 157, 101, 2.0)
	VoxelRuins.rubble_pile(world, 151, 96, 1.8)


static func _ruin_windmill(world: VoxelWorld, cx: int, cz: int) -> void:
	## 半塌风车：掀掉东半屋顶、拆掉西侧两只叶片、塔身轰开缺口并熏黑，原地瓦砾 + 火焰。
	var yf := clampi(int(round(world._terrain_height(cx, cz))), 11, 30)
	var yw := yf + 1
	var zf := cz + 3
	for k in range(0, 4):
		var y := yw + 13 + k
		var r := 3 - k
		for x in range(cx - r, cx + r + 1):
			if x < cx:
				continue
			for z in range(cz - r, cz + r + 1):
				var bid := world.get_block(x, y, z)
				if bid == Blocks.TERRACOTTA or bid == Blocks.ROOF:
					world.set_block(x, y, z, Blocks.AIR)
	for arm in [[-1, 1], [-1, -1]]:
		var dx: int = arm[0]
		var dy: int = arm[1]
		for i in range(1, 8):
			var px := cx + int(round(float(dx) * float(i) * 0.72))
			var py := yw + 10 + int(round(float(dy) * float(i) * 0.72))
			world.set_block(px, py, zf, Blocks.AIR)
			for w in [1, 2]:
				var sx := px + int(round(float(-dy) * float(w) * 0.8))
				var sy := py + int(round(float(dx) * float(w) * 0.8))
				world.set_block(sx, sy, zf, Blocks.AIR)
	for y in range(yw + 6, yw + 13):
		for x in range(cx - 2, cx + 3):
			for z in range(cz - 2, cz + 3):
				if x != cx - 2 and x != cx + 2 and z != cz - 2 and z != cz + 2:
					continue
				if (x >= cx + 1 or z <= cz - 1) and world._hash2(x * 3 + y, z * 5, 901) < 0.55:
					world.set_block(x, y, z, Blocks.AIR)
				elif world._hash2(x + y, z, 902) < 0.35:
					world.set_block(x, y, z, Blocks.SCORCHED)
	for o in [[-3, 1], [-2, 2], [0, 3], [-1, 3], [2, -3], [3, -1], [-3, 0], [3, 1]]:
		var rx := cx + int(o[0])
		var rz := cz + int(o[1])
		var ty := world.get_top_solid_y(rx, rz)
		if world.get_block(rx, ty + 1, rz) == Blocks.AIR and ty > 10:
			world.set_block(rx, ty + 1, rz, [Blocks.COBBLE, Blocks.PLASTER, Blocks.TERRACOTTA, Blocks.LOG, Blocks.ROOF][int(world._hash2(rx, rz, 903) * 5.0) % 5])
	world.occupied[cx * VoxelWorld.WZ + (cz + 2)] = 1
	world.fire_spots.append({"pos": Vector3(float(cx) + 0.5, float(yf) + 1.2, float(cz) + 2.0), "scale": 1.15})


static func _gun_emplacement(world: VoxelWorld, cx: int, cz: int, radius: float, big: bool) -> void:
	## 沙袋炮位/机枪位：西半圈沙袋胸墙（开口朝东）+ 金属炮管。
	var gy := world.get_top_solid_y(cx, cz)
	var rr := int(ceil(radius)) + 1
	for dz in range(-rr, rr + 1):
		for dx in range(-rr, rr + 1):
			if dx > 0:
				continue
			var d := sqrt(float(dx * dx + dz * dz))
			if d < radius - 0.7 or d > radius + 0.25:
				continue
			var x := cx + dx
			var z := cz + dz
			if x < 2 or x >= VoxelWorld.WX - 2 or z < 2 or z >= VoxelWorld.WZ - 2:
				continue
			var top := world.get_top_solid_y(x, z)
			if top <= VoxelWorld.WATER_Y + 1 or world.get_block(x, top + 1, z) != Blocks.AIR:
				continue
			if not VoxelGameplay.SPAWN_GROUND_IDS.has(world.get_block(x, top, z)):
				continue
			world.set_block(x, top + 1, z, Blocks.SAND)
			if (dx + dz) % 2 == 0:
				world.set_block(x, top + 2, z, Blocks.SAND)
			world.occupied[x * VoxelWorld.WZ + z] = 1
	if big:
		world.set_block(cx, gy + 1, cz, Blocks.METAL)
		world.set_block(cx - 1, gy + 1, cz, Blocks.DARK_PLANKS)
		world.set_block(cx - 2, gy + 1, cz, Blocks.METAL)
		world.set_block(cx - 3, gy + 1, cz, Blocks.METAL)
		world.set_block(cx, gy + 2, cz, Blocks.DARK_PLANKS)
	else:
		world.set_block(cx, gy + 1, cz, Blocks.METAL)
		world.set_block(cx - 1, gy + 1, cz, Blocks.DARK_PLANKS)
		world.set_block(cx, gy + 2, cz, Blocks.DARK_PLANKS)
	world.occupied[cx * VoxelWorld.WZ + cz] = 1


# ---------------------------------------------------------------- F 朗克内农场（58,65，西北孤立小丘）
static func _build_ronquenet_farm(world: VoxelWorld) -> void:
	world._flatten(46, 52, 64, 71, 21, Blocks.GRASS)
	world._house(49, 57, 7, 7, 0, 1, 0.12)     # 北侧谷仓（木）
	world._windmill(58, 59)                     # 完好风车（丘顶地标）
	world._house(51, 69, 7, 6, 3, 1, 0.15)     # 院落农舍（灰石）
	# 干草垛
	for o in [[62, 69], [63, 69], [62, 69]]:
		var x: int = o[0]
		var z: int = o[1]
		var ty := world.get_top_solid_y(x, z)
		if world.get_block(x, ty + 1, z) == Blocks.AIR:
			world.set_block(x, ty + 1, z, Blocks.HAY)
			if x == 62 and z == 69:
				world.set_block(x, ty + 2, z, Blocks.HAY)
			world.occupied[x * VoxelWorld.WZ + z] = 1
	VoxelRuins.collapsed_wall(world, 60, 70, 4, true, 2, Blocks.COBBLE)
	VoxelRuins.rubble_pile(world, 55, 66, 1.8)


# ---------------------------------------------------------------- 英军西南基地（y=13）
static func _build_british_base(world: VoxelWorld) -> void:
	world._house(9, 152, 7, 6, 3, 1, 0.0)       # 完好农舍
	world._windmill(16, 160)                    # 完好风车（英军地标）
	world._house(10, 172, 7, 6, 0, 1, 0.0)     # 木谷仓
	for o in [[22, 166], [23, 168], [21, 170]]:
		var x: int = o[0]
		var z: int = o[1]
		var ty := world.get_top_solid_y(x, z)
		if world.get_block(x, ty + 1, z) == Blocks.AIR:
			world.set_block(x, ty + 1, z, Blocks.HAY)
			if (x + z) % 2 == 0:
				world.set_block(x, ty + 2, z, Blocks.HAY)
			world.occupied[x * VoxelWorld.WZ + z] = 1
	# 农具木箱
	world.set_block(21, 14, 157, Blocks.PLANKS)
	world.set_block(21, 15, 157, Blocks.DARK_PLANKS)
	world.set_block(6, 14, 160, Blocks.LOG)


# ---------------------------------------------------------------- 德军东北基地（y=16，Petticoat 后方）
static func _build_german_base(world: VoxelWorld) -> void:
	world._bunker(174, 60, Blocks.BASALT, true)     # 混凝土碉堡
	world._bunker(180, 70, Blocks.COBBLE, false)    # 石砌碉堡
	world._house(168, 55, 8, 5, 0, 1, 0.20)         # 兵营木屋
	world._house(179, 53, 7, 5, 0, 1, 0.10)         # 兵营木屋
	# 拦阻气球（浮空体素气球 + 缆绳）
	_balloon(world, 175.0, 37.0, 66.0, 6.5, 3.2, 3.2)
	_balloon(world, 183.0, 38.0, 44.0, 5.0, 2.6, 2.6)
	var arrs := {"pos": PackedVector3Array(), "nrm": PackedVector3Array(), "uv": PackedVector2Array(), "idx": PackedInt32Array()}
	for ap in [[175, 66, 34.2], [183, 44, 35.8]]:
		var ax: int = ap[0]
		var az: int = ap[1]
		var by: float = float(ap[2])
		var ty := world.get_top_solid_y(ax, az)
		world.set_block(ax, ty + 1, az, Blocks.LOG)
		world.set_block(ax, ty + 2, az, Blocks.LOG)
		world.set_block(ax, ty + 3, az, Blocks.METAL)
		world.occupied[ax * VoxelWorld.WZ + az] = 1
		VoxelFrontline._add_bar(arrs, Vector3(float(ax) + 0.5, float(ty) + 3.5, float(az) + 0.5), Vector3(float(ax) + 0.5, by, float(az) + 0.5), 0.04, Vector3.RIGHT)
	# 斜拉副缆
	VoxelFrontline._add_bar(arrs, Vector3(175.5, 34.2, 66.5), Vector3(170.5, 17.2, 64.5), 0.032, Vector3.RIGHT)
	VoxelFrontline._add_bar(arrs, Vector3(183.5, 35.8, 44.5), Vector3(188.5, 17.2, 46.5), 0.032, Vector3.RIGHT)
	world.add_child(VoxelFrontline.make_bar_node(arrs, "BarrageCables", Color(0.15, 0.14, 0.13), 0.45))
	# 补给箱与基地篝火
	world.set_block(171, 17, 65, Blocks.PLANKS)
	world.set_block(172, 17, 65, Blocks.DARK_PLANKS)
	world.set_block(171, 18, 65, Blocks.HAY)
	world.fire_spots.append({"pos": Vector3(169.5, 17.10, 67.5), "scale": 1.0})


static func _balloon(world: VoxelWorld, cx: float, cy: float, cz: float, rx: float, ry: float, rz: float) -> void:
	## 浮空拦阻气球：体素椭球（帆布 + 深色腰带 + 尾翼 + 吊舱）。
	for x in range(int(floor(cx - rx)) - 1, int(ceil(cx + rx)) + 2):
		for y in range(int(floor(cy - ry)), int(ceil(cy + ry)) + 1):
			for z in range(int(floor(cz - rz)), int(ceil(cz + rz)) + 1):
				if x < 1 or x >= VoxelWorld.WX - 1 or z < 1 or z >= VoxelWorld.WZ - 1 or y < 1 or y >= VoxelWorld.WY:
					continue
				var dx := (float(x) + 0.5 - cx) / rx
				var dy := (float(y) + 0.5 - cy) / ry
				var dz := (float(z) + 0.5 - cz) / rz
				if dx * dx + dy * dy + dz * dz > 1.0:
					continue
				var bid := Blocks.CANVAS
				if absf(float(y) + 0.5 - cy) < 0.7 and absf(dz) < 0.95:
					bid = Blocks.DARK_PLANKS
				world.set_block(x, y, z, bid)
	var tx := int(round(cx + rx)) + 1
	var ty := int(round(cy))
	var tz := int(round(cz))
	for d in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
		world.set_block(tx, ty + d.y, tz + d.x, Blocks.CANVAS)
		world.set_block(tx, ty + d.y * 2, tz + d.x * 2, Blocks.CANVAS)
	world.set_block(int(round(cx)) - 1, ty - int(ceil(ry)) - 1, int(round(cz)), Blocks.DARK_PLANKS)
	world.set_block(int(round(cx)), ty - int(ceil(ry)) - 1, int(round(cz)), Blocks.DARK_PLANKS)