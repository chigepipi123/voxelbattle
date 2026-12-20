class_name FlagPoint
extends Node3D
## 单个据点：占领逻辑 + 世界内旗面/占领圈可视化。
## 状态：owner_team(blue/red/neutral) + cap_team/cap_progress(当前争夺进度) + contested。

signal owner_changed(flag: FlagPoint, old_owner: String, new_owner: String)

const CAPTURE_RATE := 0.115     # 1 人每秒推进量（约 8.7s 占领）
const EXTRA_RATE := 0.035       # 每多 1 人加速
const MAX_RATE_MULT := 2.2
const DECAY_RATE := 0.12        # 无人时进度回落速度

const TEAM_COLORS := {
	"blue": Color(0.20, 0.40, 0.80),
	"red": Color(0.80, 0.24, 0.18),
	"neutral": Color(0.86, 0.84, 0.76),
}

var flag_id := "A"
var label := "教堂"
var center := Vector3.ZERO
var radius := 8.0
var initial_team := "neutral"
var owner_team := "neutral"
var cap_team := ""
var cap_progress := 0.0
var contested := false
var blue_count := 0
var red_count := 0

var _banner: MeshInstance3D = null
var _banner_mat: StandardMaterial3D = null
var _ring: MeshInstance3D = null
var _ring_mat: StandardMaterial3D = null
var _label3d: Label3D = null
var _last_visual_owner := ""
var _last_visual_team := "?"
var _last_contested := false
var _pulse := 0.0


func setup(def: Dictionary) -> void:
	flag_id = str(def["id"])
	label = str(def["label"])
	center = def["center"]
	radius = float(def["radius"])
	initial_team = str(def.get("initial_team", "neutral"))
	owner_team = initial_team
	cap_team = ""
	cap_progress = 0.0
	name = "Flag_" + flag_id
	_build_visual(def)
	_update_visual(true)


func _build_visual(def: Dictionary) -> void:
	var fp: Vector3 = def.get("flag_pos", center)
	# 旗面覆盖层（盖住世界静态旗面，按归属变色）
	_banner = MeshInstance3D.new()
	_banner.name = "Banner"
	var bm := BoxMesh.new()
	bm.size = Vector3(4.10, 2.10, 0.26)
	_banner.mesh = bm
	_banner_mat = StandardMaterial3D.new()
	_banner_mat.albedo_color = TEAM_COLORS["neutral"]
	_banner_mat.roughness = 0.85
	_banner_mat.metallic = 0.0
	_banner.material_override = _banner_mat
	_banner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_banner.position = Vector3(fp.x + 3.0, fp.y + 6.0, fp.z + 0.5)
	add_child(_banner)
	# 占领圈
	_ring = MeshInstance3D.new()
	_ring.name = "Ring"
	var tm := TorusMesh.new()
	tm.inner_radius = maxf(radius - 0.20, 0.5)
	tm.outer_radius = radius + 0.20
	tm.rings = 48
	tm.ring_segments = 4
	_ring.mesh = tm
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.albedo_color = Color(0.9, 0.9, 0.9, 0.45)
	_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ring.material_override = _ring_mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.position = Vector3(center.x, center.y + 0.56, center.z)
	add_child(_ring)


func reset(team: String) -> void:
	owner_team = team
	cap_team = ""
	cap_progress = 0.0
	contested = false
	blue_count = 0
	red_count = 0
	_update_visual(true)


func is_inside(pos: Vector3) -> bool:
	var dx := pos.x - center.x
	var dz := pos.z - center.z
	if dx * dx + dz * dz > radius * radius:
		return false
	return absf(pos.y - center.y) <= 10.0


func tick(delta: float, b_count: int, r_count: int) -> void:
	blue_count = b_count
	red_count = r_count
	contested = b_count > 0 and r_count > 0
	# 若己方已占领且没有敌方在场上，进度清空
	if contested:
		pass
	else:
		var adv := ""
		var n := 0
		if b_count > 0 and r_count == 0:
			adv = "blue"
			n = b_count
		elif r_count > 0 and b_count == 0:
			adv = "red"
			n = r_count
		if adv == "":
			# 无人：进度回落
			if cap_progress > 0.0:
				cap_progress = maxf(0.0, cap_progress - DECAY_RATE * delta)
				if cap_progress <= 0.0:
					cap_team = ""
		elif owner_team == adv:
			# 己方已占领：清掉敌方残留进度
			if cap_progress > 0.0:
				cap_progress = maxf(0.0, cap_progress - DECAY_RATE * 2.0 * delta)
				if cap_progress <= 0.0:
					cap_team = ""
		else:
			var rate := minf(CAPTURE_RATE + EXTRA_RATE * float(maxi(n - 1, 0)), CAPTURE_RATE * MAX_RATE_MULT)
			if cap_team != adv:
				# 先抵消对方正在进行的进度
				cap_progress -= rate * delta
				if cap_progress <= 0.0:
					cap_progress = 0.0
					cap_team = adv
			else:
				cap_progress += rate * delta
				if cap_progress >= 1.0:
					cap_progress = 0.0
					cap_team = ""
					if owner_team != adv:
						var old := owner_team
						owner_team = adv
						owner_changed.emit(self, old, owner_team)
	_update_visual(false)


func _process(delta: float) -> void:
	_pulse += delta
	if _ring_mat != null:
		var a := 0.42
		if contested:
			a = 0.55 + 0.30 * sin(_pulse * 7.0)
			_ring_mat.albedo_color = Color(1.0, 0.62, 0.26, a)
		elif cap_team != "":
			a = 0.55 + 0.25 * sin(_pulse * 6.0)
			var c: Color = TEAM_COLORS.get(cap_team, Color.WHITE)
			_ring_mat.albedo_color = Color(c.r, c.g, c.b, a)
		else:
			var c2: Color = TEAM_COLORS.get(owner_team, Color.WHITE)
			_ring_mat.albedo_color = Color(c2.r, c2.g, c2.b, a)


func _update_visual(force: bool) -> void:
	if _banner_mat == null:
		return
	if not force and owner_team == _last_visual_owner and cap_team == _last_visual_team and contested == _last_contested:
		return
	_last_visual_owner = owner_team
	_last_visual_team = cap_team
	_last_contested = contested
	var c: Color = TEAM_COLORS.get(owner_team, TEAM_COLORS["neutral"])
	_banner_mat.albedo_color = c


func progress_signed() -> float:
	## 给 HUD 的占领进度：+ 表示英方推进，- 表示德方推进
	if cap_team == "blue":
		return cap_progress
	if cap_team == "red":
		return -cap_progress
	return 0.0