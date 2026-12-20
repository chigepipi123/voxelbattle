class_name BotNav
extends RefCounted
## Bot 寻路网格：2m 一格的 AStarGrid2D + 体素地面高度表（不依赖 NavigationServer 烘焙）。

const CELL := 2
const WALK_IDS := [
	Blocks.GRASS, Blocks.DIRT, Blocks.STONE, Blocks.COBBLE, Blocks.SAND,
	Blocks.GRAVEL, Blocks.MUD, Blocks.PLANKS, Blocks.DARK_PLANKS, Blocks.HAY,
	Blocks.MOSSY, Blocks.SCORCHED, Blocks.BASALT, Blocks.DEEP_MUD, Blocks.WET_DIRT,
]

var gw := 0
var gh := 0
var astar := AStarGrid2D.new()
var heights := PackedInt32Array()
var walk := PackedByteArray()
var world: VoxelWorld = null


func build(p_world: VoxelWorld) -> void:
	world = p_world
	gw = VoxelWorld.WX / CELL
	gh = VoxelWorld.WZ / CELL
	heights.resize(gw * gh)
	walk.resize(gw * gh)
	astar = AStarGrid2D.new()
	astar.region = Rect2i(0, 0, gw, gh)
	astar.cell_size = Vector2(1, 1)
	astar.offset = Vector2.ZERO
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()
	for gz in gh:
		for gx in gw:
			var wx := gx * CELL + 1
			var wz := gz * CELL + 1
			var top := world.get_top_solid_y(wx, wz)
			var id := world.get_block(wx, top, wz)
			var ok := WALK_IDS.has(id) and top > VoxelWorld.WATER_Y 				and world.get_block(wx, top + 1, wz) == Blocks.AIR 				and world.get_block(wx, top + 2, wz) == Blocks.AIR
			heights[gz * gw + gx] = top
			walk[gz * gw + gx] = 1 if ok else 0
			astar.set_point_solid(Vector2i(gx, gz), not ok)


func cell_of(pos: Vector3) -> Vector2i:
	return Vector2i(clampi(int(pos.x) / CELL, 0, gw - 1), clampi(int(pos.z) / CELL, 0, gh - 1))


func cell_center(c: Vector2i) -> Vector2:
	return Vector2(float(c.x * CELL + 1), float(c.y * CELL + 1))


func nearest_walkable(c: Vector2i, max_r: int = 7) -> Vector2i:
	c = Vector2i(clampi(c.x, 0, gw - 1), clampi(c.y, 0, gh - 1))
	if walk[c.y * gw + c.x] == 1:
		return c
	for r in range(1, max_r + 1):
		for dz in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if absi(dx) != r and absi(dz) != r:
					continue
				var nx := c.x + dx
				var nz := c.y + dz
				if nx < 0 or nx >= gw or nz < 0 or nz >= gh:
					continue
				if walk[nz * gw + nx] == 1:
					return Vector2i(nx, nz)
	return c


func find_path(from: Vector3, to: Vector3) -> PackedVector2Array:
	var a := nearest_walkable(cell_of(from))
	var b := nearest_walkable(cell_of(to))
	var pts := astar.get_point_path(a, b)
	var out := PackedVector2Array()
	for p in pts:
		var gx := int(round(p.x))
		var gz := int(round(p.y))
		out.append(Vector2(float(gx * CELL + 1), float(gz * CELL + 1)))
	return out


func height_at_world(x: float, z: float) -> int:
	var gx := clampi(int(x) / CELL, 0, gw - 1)
	var gz := clampi(int(z) / CELL, 0, gh - 1)
	return heights[gz * gw + gx]


func is_walkable_world(x: float, z: float) -> bool:
	var gx := clampi(int(x) / CELL, 0, gw - 1)
	var gz := clampi(int(z) / CELL, 0, gh - 1)
	return walk[gz * gw + gx] == 1
