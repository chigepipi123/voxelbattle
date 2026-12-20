class_name Layers
extends RefCounted
## 物理碰撞层约定（全局统一）
## bit0 = WORLD 静态世界（体素地形/建筑/桥）
## bit1 = SOLDIER 士兵（玩家与 bot 的 CharacterBody3D）
## bit2 = VEHICLE 载具（坦克等）
## bit3 = PROP 可交互/动态物体（补给箱、可拾取物等）

const WORLD := 1
const SOLDIER := 2
const VEHICLE := 4
const PROP := 8

const MASK_WORLD := 1
const MASK_SOLDIER := 2
const MASK_VEHICLE := 4
const MASK_PROP := 8
const SHOOT_MASK := 1 | 2 | 4 | 8
const SOLDIER_MOVE_MASK := 1 | 4 | 8
const VEHICLE_MOVE_MASK := 1 | 2 | 4 | 8
