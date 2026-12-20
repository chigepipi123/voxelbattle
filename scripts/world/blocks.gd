class_name Blocks
extends RefCounted
## 方块 ID 与每个面的图集 tile 映射（图集 16×16 tiles，每 tile 16px）。

const AIR := 0
const GRASS := 1
const DIRT := 2
const STONE := 3
const COBBLE := 4
const SAND := 5
const WATER := 6
const PLANKS := 7
const LOG := 8
const LEAVES := 9
const BRICK := 10
const MOSSY := 11
const GRAVEL := 12
const DARK_PLANKS := 13
const BASALT := 14
const MUD := 15
const PLASTER := 16
const TERRACOTTA := 17
const HAY := 18
const METAL := 19
const ROOF := 20
const GLASS := 21
const BLUE_CLOTH := 22
const CANVAS := 23
const RED_CLOTH := 24
const SCORCHED := 25
const DEEP_MUD := 26
const WET_DIRT := 27
const COUNT := 28

const T_TOP := [0, 0, 2, 3, 4, 5, 6, 7, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28]
const T_SIDE := [0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28]
const T_BOTTOM := [0, 2, 2, 3, 4, 5, 6, 7, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28]


static func is_opaque(id: int) -> bool:
	return id != AIR and id != WATER


static func tile_for_face(id: int, face: int) -> int:
	# face: 0 top, 1 bottom, 2..5 sides
	if face == 0:
		return T_TOP[id]
	if face == 1:
		return T_BOTTOM[id]
	return T_SIDE[id]
