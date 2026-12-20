class_name VoxelGunModel
extends Node3D
## 程序化体素像素枪模（不依赖任何外部模型/贴图）：用 GunParts.DATA 的方块数据拼出 11 把枪，
## 材质全部来自 GunMats（16×16 像素质感 + Nearest 过滤），并附两条方块手臂（橄榄绿袖子 + 肤色手）。
##
## 坐标：+X 右 / +Y 上 / -Z 枪口方向；原点在机匣/握把附近。
## 可动子节点（WeaponView 的动画轨道按固定路径寻址）：
##   Mag/MagAnim        弹匣（AK 弯匣、圆弹鼓、弹链盒、顶装弹盘、漏夹、火箭弹……）
##   Bolt/BoltAnim      枪栓 / 拉机柄 / 泵动护木 / 手枪滑套
##   Trigger/TriggerAnim 扳机
## 标记：Muzzle(Marker3D + muzzle_pos)、EjectPoint(Marker3D + eject_pos)、sight_local（瞄具在模型空间的位置）。

const MAT_MAP := {
	"s": "steel", "d": "dark", "b": "bright", "w": "wood", "k": "wood_dark",
	"p": "polymer", "o": "olive", "r": "brass", "u": "rubber", "h": "red_hull",
	"t": "rocket", "g": "glass", "x": "reddot", "y": "reticle_dark",
}
const TRIGGER_BOX := ["b", 0.007, 0.020, 0.008, 0.0, -0.008, 0.0, 12.0, 0.0, 0.0]

var weapon_id := ""
var muzzle: Marker3D
var muzzle_pos := Vector3.ZERO
var eject_point: Marker3D
var eject_pos := Vector3.ZERO
var mag: Node3D
var bolt: Node3D
var trigger: Node3D
var mag_anim: Node3D
var bolt_anim: Node3D
var trigger_anim: Node3D
var sight_local := Vector3.ZERO
var center_local := Vector3.ZERO
var gun_length := 0.0
var bounds := AABB()
var mesh_count := 0
var gun_mesh_count := 0
var tri_count := 0
var arm_scale := 1.0

var _parts_root: Node3D
var _origin := Vector3.ZERO
var _track := true
var _lo := Vector3(1e9, 1e9, 1e9)
var _hi := Vector3(-1e9, -1e9, -1e9)


func _init(id: String = "") -> void:
	if id != "":
		build(id)


## 构建（或重建）指定武器模型；返回自身引用，便于 chain 调用。
func build(id: String) -> VoxelGunModel:
	_clear()
	weapon_id = id
	var d: Dictionary = GunParts.DATA.get(id, {})
	if d.is_empty():
		push_warning("[VoxelGunModel] 未知武器 id: %s" % id)
		return self
	sight_local = d["sight"]
	muzzle_pos = d["muzzle"]
	eject_pos = d.get("eject", Vector3.ZERO)
	arm_scale = float(d.get("arm_scale", 1.0))
	_lo = Vector3(1e9, 1e9, 1e9)
	_hi = Vector3(-1e9, -1e9, -1e9)

	# ---- 静态枪身 ----
	_parts_root = Node3D.new()
	_parts_root.name = "Gun"
	add_child(_parts_root)
	_origin = Vector3.ZERO
	_track = true
	_add_parts(_parts_root, d.get("parts", []))

	# ---- 弹匣 ----
	mag = Node3D.new()
	mag.name = "Mag"
	mag.position = d.get("mag_at", Vector3.ZERO)
	add_child(mag)
	mag_anim = _wrap_anim(mag, "MagAnim")
	_origin = mag.position
	_add_parts(mag_anim, d.get("mag", []))

	# ---- 枪栓 / 拉机柄 / 护木 / 滑套 ----
	bolt = Node3D.new()
	bolt.name = "Bolt"
	bolt.position = d.get("bolt_at", Vector3.ZERO)
	add_child(bolt)
	bolt_anim = _wrap_anim(bolt, "BoltAnim")
	_origin = bolt.position
	_add_parts(bolt_anim, d.get("bolt", []))

	# ---- 扳机 ----
	trigger = Node3D.new()
	trigger.name = "Trigger"
	trigger.position = d.get("trig_at", Vector3(0.0, -0.04, -0.04))
	add_child(trigger)
	trigger_anim = _wrap_anim(trigger, "TriggerAnim")
	_origin = trigger.position
	_add_box(trigger_anim, TRIGGER_BOX)

	# ---- 标记点 ----
	muzzle = Marker3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = muzzle_pos
	add_child(muzzle)
	eject_point = Marker3D.new()
	eject_point.name = "EjectPoint"
	eject_point.position = eject_pos
	add_child(eject_point)

	# ---- 包围盒（仅枪身，不含手臂）----
	bounds = AABB(_lo, _hi - _lo)
	center_local = bounds.get_center()
	gun_length = bounds.size.z
	gun_mesh_count = mesh_count

	# ---- 方块手臂（不参与枪身包围盒）----
	_origin = Vector3.ZERO
	_track = false
	_build_arms(d)
	_track = true

	_count_faces()
	return self


func _clear() -> void:
	for c in get_children():
		remove_child(c)
		c.free()
	muzzle = null
	eject_point = null
	mag = null
	bolt = null
	trigger = null
	mag_anim = null
	bolt_anim = null
	trigger_anim = null
	_parts_root = null
	mesh_count = 0
	gun_mesh_count = 0
	tri_count = 0
	weapon_id = ""
	sight_local = Vector3.ZERO
	center_local = Vector3.ZERO
	gun_length = 0.0
	bounds = AABB()


func _wrap_anim(parent: Node3D, anim_name: String) -> Node3D:
	var n := Node3D.new()
	n.name = anim_name
	parent.add_child(n)
	return n


func _add_parts(parent: Node3D, arr: Array) -> void:
	for e in arr:
		_add_box(parent, e)


func _add_box(parent: Node3D, e: Array) -> MeshInstance3D:
	var size := Vector3(float(e[1]), float(e[2]), float(e[3]))
	var pos := Vector3(float(e[4]), float(e[5]), float(e[6]))
	var rot := Vector3.ZERO
	if e.size() >= 10:
		rot = Vector3(float(e[7]), float(e[8]), float(e[9]))
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = GunMats.mat(str(MAT_MAP.get(str(e[0]), "steel")))
	mi.position = pos
	mi.rotation_degrees = rot
	parent.add_child(mi)
	mesh_count += 1
	if _track:
		_expand(pos + _origin, size, rot)
	return mi


## 把一个方块的中心与尺寸（含旋转）并入枪身包围盒。
func _expand(center: Vector3, size: Vector3, rot_deg: Vector3) -> void:
	var b := Basis.from_euler(Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z)))
	var h := size * 0.5
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var p := center + b * Vector3(h.x * sx, h.y * sy, h.z * sz)
				_lo = _lo.min(p)
				_hi = _hi.max(p)


# ===================================================================== 方块手臂
func _build_arms(d: Dictionary) -> void:
	var hands: Array = d.get("hands", [Vector3(0.0, -0.05, 0.04), Vector3(0.0, 0.0, -0.28)])
	var hr: Vector3 = hands[0]
	var hl: Vector3 = hands[1]
	var elbows: Array = d.get("elbows", [])
	var er: Vector3 = elbows[0] if elbows.size() > 0 else hr + Vector3(0.10, -0.32, 0.26)
	var el: Vector3 = elbows[1] if elbows.size() > 1 else hl + Vector3(-0.12, -0.30, 0.23)
	var k := arm_scale
	var arms := Node3D.new()
	arms.name = "Arms"
	add_child(arms)
	# 右手：掌 + 包住握把前侧的手指 + 拇指
	_arm_box(arms, "skin", hr, Vector3(0.052, 0.062, 0.070) * k)
	_arm_box(arms, "skin", hr + Vector3(0.0, 0.006, -0.038) * k, Vector3(0.052, 0.050, 0.026) * k)
	_arm_box(arms, "skin", hr + Vector3(-0.027, 0.022, -0.006) * k, Vector3(0.020, 0.024, 0.044) * k)
	_sleeve(arms, hr, er, k, 0.076, 0.012)
	# 左手：托举护木/前握把
	_arm_box(arms, "skin", hl, Vector3(0.054, 0.046, 0.082) * k)
	_arm_box(arms, "skin", hl + Vector3(0.004, -0.026, -0.004) * k, Vector3(0.058, 0.024, 0.072) * k)
	_arm_box(arms, "skin", hl + Vector3(0.030, 0.016, -0.010) * k, Vector3(0.018, 0.022, 0.042) * k)
	_sleeve(arms, hl, el, k, 0.070, -0.012)


func _arm_box(parent: Node3D, mat_name: String, pos: Vector3, size: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = GunMats.mat(mat_name)
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	mesh_count += 1
	return mi


## 方块袖子：从手腕沿前臂方向一直伸到肘部（肘部在屏幕外），带一圈袖口。
func _sleeve(parent: Node3D, hand: Vector3, elbow: Vector3, k: float, width: float, side: float) -> void:
	var wrist := hand + Vector3(side, -0.040, 0.045) * k
	var dv := elbow - wrist
	var length := dv.length()
	if length < 0.01:
		return
	var f := dv / length
	var up := Vector3.UP
	if absf(f.y) > 0.95:
		up = Vector3.BACK
	var x := up.cross(f).normalized()
	var y := f.cross(x).normalized()
	var basis := Basis(x, y, f)
	_arm_box_xf(parent, "sleeve", Transform3D(basis, (wrist + elbow) * 0.5), Vector3(width * k, width * k, length))
	_arm_box_xf(parent, "cuff", Transform3D(basis, wrist + f * (0.030 * k)), Vector3(width * 1.14 * k, width * 1.14 * k, 0.036 * k))


func _arm_box_xf(parent: Node3D, mat_name: String, xf: Transform3D, size: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = GunMats.mat(mat_name)
	mi.transform = xf
	parent.add_child(mi)
	mesh_count += 1
	return mi


# ===================================================================== 统计 / 查询
func _count_faces() -> void:
	tri_count = 0
	mesh_count = 0
	_count_walk(self)


func _count_walk(n: Node) -> void:
	for c in n.get_children():
		if c is MeshInstance3D:
			mesh_count += 1
			var m: Mesh = (c as MeshInstance3D).mesh
			if m != null:
				tri_count += m.get_faces().size() / 3
		_count_walk(c)


## 三角面总数（BoxMesh 每个 12 个三角面）。
func get_face_count() -> int:
	return tri_count


## 枪身包围盒（模型空间，不含手臂）。
func get_gun_bounds() -> AABB:
	return bounds


## 瞄具点（模型空间）。
func get_sight_local() -> Vector3:
	return sight_local
