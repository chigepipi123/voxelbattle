class_name WeaponView
extends SubViewportContainer
## 第一人称武器视图层：透明 SubViewport + own_world_3d + 独立相机 FOV 55 + 暖主光/冷补光。
## 外部 tick 驱动后 _ext_tick=true，_process 不重复推进；动作轨道用 AnimationPlayer + 枪身中心补偿防出画。

const VIEW_FOV := 55.0
const SPRING_K := 230.0
const INSPECT_TIME := 2.8
const MELEE_TIME := 0.5
const EQUIP_TIME := 0.28
const MAX_SHELLS := 14

enum WState { IDLE, RELOAD, INSPECT, MELEE, EQUIP }

# 外部可读状态
var weapon_id := ""
var quality := "high"
var state: int = WState.IDLE
var action_t := 0.0
var action_dur := 0.0
var ads_t := 0.0          # 平滑后的 ADS 进度 0..1
var ads_target := 0.0     # set_ads 写入的目标
var sprinting := false
var sprint_t := 0.0
var move_frac := 0.0

# 节点
var vp: SubViewport
var cam: Camera3D
var key_light: DirectionalLight3D
var rig: Node3D
var anim_root: Node3D
var weapon_root: Node3D
var model: VoxelGunModel
var anim_player: AnimationPlayer
var muzzle_fx: Node3D
var back_fx: Node3D
var flash_light: OmniLight3D
var shells_root: Node3D

# 内部
var _built := false
var _ext_tick := false
var _w: Dictionary = {}
var _hip_pos := Vector3.ZERO
var _ads_pos := Vector3.ZERO
var _hip_quat := Quaternion.IDENTITY
var _c_gun := Vector3.ZERO
var _ads_lin := 0.0
var _time := 0.0
var _flash_t := 0.0
var _rec_pos := Vector3.ZERO
var _rec_pos_vel := Vector3.ZERO
var _rec_rot := Vector3.ZERO
var _rec_rot_vel := Vector3.ZERO
var _sway := Vector2.ZERO
var _sway_target := Vector2.ZERO
var _bob_t := 0.0
var _bob_amp := 0.0
var _was_on_floor := true
var _events: Array = []
var _event_idx := 0
var _action_len := 1.0
var _shell_nodes: Array = []
var _shell_live: Array = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not _built:
		setup("ar_ak", quality)
	else:
		_apply_quality()

func _process(delta: float) -> void:
	if not _ext_tick:
		tick(delta, Vector3.ZERO, true, Vector2.ZERO)

# ---------------- 构建
func _v(x: float, y: float, z: float) -> Vector3:
	return Vector3(x, y, z)

func _euler_q(deg: Vector3) -> Quaternion:
	return Quaternion.from_euler(Vector3(deg_to_rad(deg.x), deg_to_rad(deg.y), deg_to_rad(deg.z)))

func _ensure_built() -> void:
	if _built:
		return
	_built = true
	stretch = true
	stretch_shrink = 1
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 透明视口
	vp = SubViewport.new()
	vp.name = "WeaponVP"
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.handle_input_locally = false
	vp.gui_disable_input = true
	add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CANVAS
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.68, 0.78)
	env.ambient_light_energy = 0.62
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.glow_enabled = false
	var we := WorldEnvironment.new()
	we.name = "VMEnv"
	we.environment = env
	vp.add_child(we)
	# 独立相机
	cam = Camera3D.new()
	cam.name = "VMCamera"
	cam.fov = VIEW_FOV
	cam.near = 0.01
	cam.far = 20.0
	cam.current = true
	vp.add_child(cam)
	# 暖主光/冷补光/暖轮廓光
	key_light = DirectionalLight3D.new()
	key_light.name = "KeyLight"
	key_light.light_color = Color(1.0, 0.91, 0.80)
	key_light.light_energy = 2.5
	key_light.light_specular = 0.8
	key_light.rotation_degrees = Vector3(-40.0,-32.0,0.0)
	key_light.shadow_enabled = true
	key_light.directional_shadow_max_distance = 2.6
	key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key_light.shadow_bias = 0.02
	key_light.shadow_normal_bias = 0.6
	vp.add_child(key_light)
	var fill := DirectionalLight3D.new()
	fill.name = "FillLight"
	fill.light_color = Color(0.58, 0.72, 1.0)
	fill.light_energy = 1.0
	fill.light_specular = 0.35
	fill.rotation_degrees = Vector3(-8.0,58.0,0.0)
	fill.shadow_enabled = false
	vp.add_child(fill)
	var rim := DirectionalLight3D.new()
	rim.name = "RimLight"
	rim.light_color = Color(1.0, 0.72, 0.48)
	rim.light_energy = 1.05
	rim.light_specular = 0.6
	rim.rotation_degrees = Vector3(-16.0,158.0,0.0)
	rim.shadow_enabled = false
	vp.add_child(rim)
	# rig(摆动/后坐) → AnimRoot(动作) → WeaponRoot(腰射/ADS) → Model
	rig = Node3D.new()
	rig.name = "Rig"
	vp.add_child(rig)
	anim_root = Node3D.new()
	anim_root.name = "AnimRoot"
	rig.add_child(anim_root)
	weapon_root = Node3D.new()
	weapon_root.name = "WeaponRoot"
	anim_root.add_child(weapon_root)
	anim_player = AnimationPlayer.new()
	anim_player.name = "AnimPlayer"
	rig.add_child(anim_player)
	anim_player.root_node = NodePath("..")
	shells_root = Node3D.new()
	shells_root.name = "Shells"
	vp.add_child(shells_root)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.014,0.012,0.024)
	for i in MAX_SHELLS:
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.material_override = GunMats.mat("brass")
		mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shells_root.add_child(mi)
		_shell_nodes.append(mi)

func _apply_quality() -> void:
	if not _built:
		return
	var q := quality.to_lower()
	var low := q == "low" or q == "fast"
	stretch = true
	stretch_shrink = 2 if low else 1
	vp.msaa_3d = Viewport.MSAA_DISABLED if (low or q == "medium" or q == "mid") else Viewport.MSAA_2X
	if key_light != null:
		key_light.shadow_enabled = not low

## 初始化/重置武器视图。可重复调用。
func setup(wid: String = "ar_ak", q: String = "high") -> void:
	quality = q
	_ensure_built()
	_apply_quality()
	if not WeaponDB.has_weapon(wid):
		push_warning("[WeaponView] 未知武器: %s，回退 ar_ak" % wid)
		wid = "ar_ak"
	_equip_now(wid)
	if is_inside_tree():
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_apply_transforms()

## 切换武器：立即换模型并播放收枪→举枪过渡（期间仍可开火）。
func set_weapon(id: String) -> void:
	_ensure_built()
	if not WeaponDB.has_weapon(id):
		push_warning("[WeaponView] 未知武器: %s" % id)
		return
	_equip_now(id)
	_begin_action(WState.EQUIP, EQUIP_TIME, "equip", [])

func _equip_now(id: String) -> void:
	anim_player.stop()
	state = WState.IDLE
	action_t = 0.0
	action_dur = 0.0
	_events = []
	_event_idx = 0
	weapon_id = id
	_w = WeaponDB.get_weapon(id)
	if model != null:
		weapon_root.remove_child(model)
		model.queue_free()
		model = null
	model = VoxelGunModel.new()
	model.name = "Model"
	model.build(id)
	var ms: float = float(_w.get("model_scale", 1.0))
	model.scale = Vector3.ONE * ms
	weapon_root.add_child(model)
	_hip_pos = _w.get("hip_pos", Vector3(0.205,-0.19,-0.46))
	_ads_pos = _w.get("ads_pos", Vector3(0.0,-0.13,-0.24))
	var hr: Vector3 = _w.get("hip_rot", Vector3(1.5,8.0,-2.5))
	_hip_quat = _euler_q(hr)
	_c_gun = _hip_pos + _hip_quat * (model.center_local * ms)
	_attach_effects()
	_build_anims()
	_reset_dynamics()
	_snap_rest()
	_apply_transforms()

func _reset_dynamics() -> void:
	_rec_pos = Vector3.ZERO
	_rec_pos_vel = Vector3.ZERO
	_rec_rot = Vector3.ZERO
	_rec_rot_vel = Vector3.ZERO
	_sway = Vector2.ZERO
	_sway_target = Vector2.ZERO
	_bob_amp = 0.0
	ads_t = 0.0
	_ads_lin = 0.0
	ads_target = 0.0
	modulate.a = 1.0
	if rig != null:
		rig.visible = true
	if shells_root != null:
		shells_root.visible = true
	sprint_t = 0.0
	sprinting = false
	_flash_t = 0.0
	if muzzle_fx != null:
		muzzle_fx.visible = false
	if back_fx != null:
		back_fx.visible = false
	if flash_light != null:
		flash_light.light_energy = 0.0

func _attach_effects() -> void:
	var mp: Vector3 = model.muzzle_pos
	var is_rocket := str(_w.get("projectile", "")) == "rocket"
	muzzle_fx = Node3D.new()
	muzzle_fx.name = "MuzzleFlash"
	muzzle_fx.position = mp + Vector3(0.0,0.0,-0.02)
	muzzle_fx.visible = false
	model.add_child(muzzle_fx)
	_add_flash_quad(muzzle_fx, 0.34, "fx_flash", Vector3.ZERO)
	_add_flash_quad(muzzle_fx, 0.20, "fx_glow", Vector3(0.0,0.0,-0.02))
	flash_light = OmniLight3D.new()
	flash_light.name = "MuzzleLight"
	flash_light.position = mp + Vector3(0.0,0.02,0.05)
	flash_light.light_color = Color(1.0, 0.72, 0.42)
	flash_light.light_energy = 0.0
	flash_light.omni_range = 2.2
	flash_light.shadow_enabled = false
	model.add_child(flash_light)
	back_fx = null
	if is_rocket:
		back_fx = Node3D.new()
		back_fx.name = "BackBlast"
		back_fx.position = Vector3(0.0,0.070,0.31)
		back_fx.visible = false
		model.add_child(back_fx)
		_add_flash_quad(back_fx, 0.46, "fx_flash", Vector3.ZERO)
		_add_flash_quad(back_fx, 0.26, "fx_glow", Vector3(0.0,0.0,0.02))

func _add_flash_quad(parent: Node3D, sz: float, mat_name: String, off: Vector3) -> void:
	var qm := QuadMesh.new()
	qm.size = Vector2(sz, sz)
	var mi := MeshInstance3D.new()
	mi.mesh = qm
	mi.material_override = GunMats.mat(mat_name)
	mi.position = off
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

# ---------------- 动画（AnimationPlayer + 枪身中心解算）
func _rot_track(anim: Animation, path: String, keys: Array) -> void:
	var ti := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(ti, NodePath(path))
	anim.track_set_interpolation_type(ti, Animation.INTERPOLATION_CUBIC)
	for k in keys:
		anim.rotation_track_insert_key(ti, float(k[0]), _euler_q(k[1]))

func _pos_track(anim: Animation, path: String, keys: Array) -> void:
	var ti := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(ti, NodePath(path))
	anim.track_set_interpolation_type(ti, Animation.INTERPOLATION_CUBIC)
	for k in keys:
		anim.position_track_insert_key(ti, float(k[0]), k[1])

func _vis_track(anim: Animation, path: String, keys: Array) -> void:
	var ti := anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(ti, NodePath(path + ":visible"))
	anim.value_track_set_update_mode(ti, Animation.UPDATE_DISCRETE)
	for k in keys:
		anim.track_insert_key(ti, float(k[0]), bool(k[1]))

## 绕枪身中心 c 旋转并解算平移补偿：任意姿态下枪身中心落在 target，不出画。
func _center_tracks(anim: Animation, specs: Array) -> void:
	var rot_keys: Array = []
	var pos_keys: Array = []
	for s in specs:
		var q := _euler_q(s[2])
		pos_keys.append([s[0], (s[1] as Vector3) - q * _c_gun])
		rot_keys.append([s[0], s[2]])
	_pos_track(anim, "AnimRoot", pos_keys)
	_rot_track(anim, "AnimRoot", rot_keys)

func _build_anims() -> void:
	if anim_player.has_animation_library(""):
		anim_player.remove_animation_library("")
	var lib := AnimationLibrary.new()
	for st in ["mag", "shotgun", "clip", "bolt", "lmg", "lmg_pan", "rpg"]:
		lib.add_animation("reload_" + st, _make_reload(st))
	lib.add_animation("inspect", _make_inspect())
	lib.add_animation("melee", _make_melee())
	lib.add_animation("equip", _make_equip())
	anim_player.add_animation_library("", lib)

func _make_reload(style: String) -> Animation:
	var a := Animation.new()
	a.length = 1.0
	a.loop_mode = Animation.LOOP_NONE
	var c := _c_gun
	var mp := "AnimRoot/WeaponRoot/Model/Mag/MagAnim"
	var bp := "AnimRoot/WeaponRoot/Model/Bolt/BoltAnim"
	var z := Vector3.ZERO
	match style:
		"shotgun":
			_center_tracks(a,[
				[0.0,c,z],[0.10,_v(0.085,-0.075,-0.585),_v(-10,14,-24)],[0.74,_v(0.088,-0.082,-0.580),_v(-12,16,-26)],
				[0.86,_v(0.075,-0.062,-0.585),_v(-2,2,-4)],[1.0,c,z],
			])
			_pos_track(a,mp,[[0.0,z],[0.14,_v(0,0,0.025)],[0.22,z],[0.30,_v(0,0,0.025)],[0.38,z],[0.46,_v(0,0,0.025)],[0.54,z],[0.62,_v(0,0,0.025)],[0.70,z],[1.0,z]])
			_rot_track(a,mp,[[0.0,z],[1.0,z]])
			_vis_track(a,mp,[[0.0,true],[1.0,true]])
			_pos_track(a,bp,[[0.0,z],[0.76,z],[0.82,_v(0,0,0.075)],[0.86,_v(0,0,0.075)],[0.94,z],[1.0,z]])
			_rot_track(a,bp,[[0.0,z],[1.0,z]])
		"clip":
			_center_tracks(a,[
				[0.0,c,z],[0.10,_v(0.085,-0.070,-0.585),_v(-10,6,-14)],[0.30,_v(0.080,-0.060,-0.590),_v(-6,4,-10)],
				[0.60,_v(0.085,-0.080,-0.580),_v(-14,6,-16)],[0.76,_v(0.075,-0.060,-0.585),_v(-4,0,-4)],
				[0.86,_v(0.070,-0.052,-0.585),_v(2,0,0)],[1.0,c,z],
			])
			_pos_track(a,mp,[[0.0,z],[0.12,z],[0.25,_v(0,0.10,0)],[0.42,_v(0,0.12,0)],[0.58,z],[1.0,z]])
			_rot_track(a,mp,[[0.0,z],[0.12,z],[0.25,_v(-18,0,0)],[0.42,_v(-10,0,0)],[0.58,z],[1.0,z]])
			_vis_track(a,mp,[[0.0,true],[0.25,true],[0.26,false],[0.41,false],[0.42,true],[1.0,true]])
			_pos_track(a,bp,[[0.0,z],[0.60,z],[0.66,_v(0,0,0.05)],[0.72,_v(0,0,0.05)],[0.80,z],[1.0,z]])
			_rot_track(a,bp,[[0.0,z],[1.0,z]])
		"bolt":
			_center_tracks(a,[
				[0.0,c,z],[0.10,_v(0.085,-0.070,-0.585),_v(-10,8,-16)],[0.30,_v(0.085,-0.064,-0.585),_v(-6,6,-12)],
				[0.62,_v(0.085,-0.070,-0.585),_v(-8,8,-14)],[0.78,_v(0.078,-0.060,-0.585),_v(-3,2,-4)],[1.0,c,z],
			])
			_pos_track(a,mp,[[0.0,z],[0.34,z],[0.40,_v(0,-0.025,0)],[0.50,z],[1.0,z]])
			_rot_track(a,mp,[[0.0,z],[1.0,z]])
			_vis_track(a,mp,[[0.0,true],[1.0,true]])
			_pos_track(a,bp,[[0.0,z],[0.08,z],[0.14,_v(0,0,0.085)],[0.20,_v(0,0,0.085)],[0.26,z],[0.70,z],[0.76,_v(0,0,0.085)],[0.82,_v(0,0,0.085)],[0.90,z],[1.0,z]])
			_rot_track(a,bp,[[0.0,z],[0.05,z],[0.09,_v(0,0,-24)],[0.24,_v(0,0,-24)],[0.28,z],[0.68,z],[0.73,_v(0,0,-24)],[0.88,_v(0,0,-24)],[0.92,z],[1.0,z]])
		"lmg","lmg_pan":
			var pan := style == "lmg_pan"
			_center_tracks(a,[
				[0.0,c,z],[0.10,_v(0.085,-0.085,-0.585),_v(-12,8,-14)],[0.30,_v(0.080,-0.100,-0.580),_v(-18,10,-20)],
				[0.68,_v(0.080,-0.098,-0.580),_v(-16,9,-19)],[0.80,_v(0.078,-0.078,-0.582),_v(-6,3,-9)],
				[0.90,_v(0.072,-0.062,-0.585),_v(-2,0,-3)],[1.0,c,z],
			])
			if pan:
				_pos_track(a,mp,[[0.0,z],[0.20,z],[0.28,_v(0,0.05,0)],[0.44,_v(0,0.22,0.02)],[0.50,_v(0,0.25,0.02)],[0.56,_v(0,0.25,0.02)],[0.62,_v(0,0.18,0.01)],[0.72,z],[1.0,z]])
				_rot_track(a,mp,[[0.0,z],[0.20,z],[0.44,_v(0,0,35)],[0.56,_v(0,0,35)],[0.72,z],[1.0,z]])
				_vis_track(a,mp,[[0.0,true],[0.47,true],[0.48,false],[0.53,false],[0.54,true],[1.0,true]])
			else:
				_pos_track(a,mp,[[0.0,z],[0.22,z],[0.27,_v(-0.02,-0.02,0)],[0.42,_v(-0.13,-0.17,0.03)],[0.50,_v(-0.15,-0.19,0.03)],[0.56,_v(-0.15,-0.19,0.03)],[0.62,_v(-0.10,-0.13,0.02)],[0.74,z],[1.0,z]])
				_rot_track(a,mp,[[0.0,z],[0.22,z],[0.42,_v(0,0,25)],[0.56,_v(0,0,25)],[0.74,z],[1.0,z]])
				_vis_track(a,mp,[[0.0,true],[0.49,true],[0.50,false],[0.55,false],[0.56,true],[1.0,true]])
			_pos_track(a,bp,[[0.0,z],[0.78,z],[0.83,_v(0,0,0.06)],[0.88,_v(0,0,0.06)],[0.93,z],[1.0,z]])
			_rot_track(a,bp,[[0.0,z],[1.0,z]])
		"rpg":
			_center_tracks(a,[
				[0.0,c,z],[0.12,_v(0.100,-0.085,-0.575),_v(-12,10,-14)],[0.34,_v(0.110,-0.095,-0.565),_v(-16,12,-18)],
				[0.62,_v(0.100,-0.090,-0.570),_v(-14,10,-16)],[0.76,_v(0.090,-0.075,-0.578),_v(-6,4,-8)],
				[0.88,_v(0.080,-0.062,-0.585),_v(-2,0,-2)],[1.0,c,z],
			])
			_pos_track(a,mp,[[0.0,_v(0,0,-0.20)],[0.48,_v(0,0,-0.20)],[0.70,z],[0.74,_v(0,0,0.01)],[0.82,z],[1.0,z]])
			_rot_track(a,mp,[[0.0,z],[0.48,z],[0.56,_v(0,-14,0)],[0.68,z],[1.0,z]])
			_vis_track(a,mp,[[0.0,false],[0.47,false],[0.48,true],[1.0,true]])
			_pos_track(a,bp,[[0.0,z],[0.12,z],[0.18,_v(0,0,0.035)],[0.24,_v(0,0,0.035)],[0.30,z],[1.0,z]])
			_rot_track(a,bp,[[0.0,z],[1.0,z]])
		_:  # "mag"：步枪/冲锋枪/手枪
			_center_tracks(a,[
				[0.0,c,z],[0.10,_v(0.080,-0.075,-0.590),_v(-10,6,-12)],[0.24,_v(0.082,-0.088,-0.584),_v(-15,8,-18)],
				[0.62,_v(0.082,-0.086,-0.584),_v(-14,8,-17)],[0.74,_v(0.076,-0.070,-0.588),_v(-6,3,-10)],
				[0.84,_v(0.072,-0.058,-0.590),_v(-2,0,-3)],[0.92,_v(0.074,-0.060,-0.588),_v(-5,0,-6)],[1.0,c,z],
			])
			_pos_track(a,mp,[[0.0,z],[0.24,z],[0.30,_v(0,-0.04,0)],[0.42,_v(0,-0.24,-0.02)],[0.55,_v(0,-0.24,-0.02)],[0.60,_v(0,-0.22,0)],[0.68,z],[1.0,z]])
			_rot_track(a,mp,[[0.0,z],[0.24,z],[0.42,_v(-14,0,6)],[0.55,_v(-14,0,6)],[0.68,z],[1.0,z]])
			_vis_track(a,mp,[[0.0,true],[0.42,true],[0.43,false],[0.54,false],[0.55,true],[1.0,true]])
			_pos_track(a,bp,[[0.0,z],[0.72,z],[0.78,_v(0,0,0.055)],[0.83,_v(0,0,0.055)],[0.88,z],[1.0,z]])
			_rot_track(a,bp,[[0.0,z],[1.0,z]])
	return a

func _make_inspect() -> Animation:
	var a := Animation.new()
	a.length = INSPECT_TIME
	a.loop_mode = Animation.LOOP_NONE
	var c := _c_gun
	var z := Vector3.ZERO
	var mp := "AnimRoot/WeaponRoot/Model/Mag/MagAnim"
	var bp := "AnimRoot/WeaponRoot/Model/Bolt/BoltAnim"
	_center_tracks(a,[
		[0.0,c,z],[0.28,_v(0.045,-0.020,-0.590),_v(4,34,12)],[0.80,_v(0.030,-0.012,-0.600),_v(6,42,16)],
		[1.20,_v(0.020,-0.016,-0.590),_v(2,-36,-14)],[1.65,_v(0.020,-0.020,-0.590),_v(-2,-44,-18)],
		[2.00,_v(0.045,-0.045,-0.560),_v(-20,-8,-2)],[2.30,_v(0.050,-0.040,-0.575),_v(-12,6,4)],
		[2.55,c,z],[INSPECT_TIME,c,z],
	])
	_pos_track(a,bp,[[0.0,z],[0.42,z],[0.50,_v(0,0,0.05)],[0.58,_v(0,0,0.05)],[0.68,z],[INSPECT_TIME,z]])
	_rot_track(a,bp,[[0.0,z],[INSPECT_TIME,z]])
	_pos_track(a,mp,[[0.0,z],[2.00,z],[2.08,_v(0,-0.035,0)],[2.22,z],[INSPECT_TIME,z]])
	_rot_track(a,mp,[[0.0,z],[2.00,z],[2.08,_v(-8,0,0)],[2.22,z],[INSPECT_TIME,z]])
	_vis_track(a,mp,[[0.0,true],[INSPECT_TIME,true]])
	return a

func _make_melee() -> Animation:
	var a := Animation.new()
	a.length = MELEE_TIME
	a.loop_mode = Animation.LOOP_NONE
	var c := _c_gun
	var z := Vector3.ZERO
	_center_tracks(a,[
		[0.0,c,z],[0.10,_v(0.055,-0.060,-0.560),_v(-8,20,14)],[0.26,_v(0.010,-0.030,-0.560),_v(6,-28,-22)],
		[0.36,_v(0.025,-0.050,-0.560),_v(4,-18,-12)],[MELEE_TIME,c,z],
	])
	return a

func _make_equip() -> Animation:
	var a := Animation.new()
	a.length = EQUIP_TIME
	a.loop_mode = Animation.LOOP_NONE
	var c := _c_gun
	_center_tracks(a,[
		[0.0,c + _v(0.02,-0.34,0.06),_v(-46,12,-10)],[0.19,c + _v(0.0,0.012,0.0),_v(3,-2,1)],
		[0.24,c + _v(0.0,-0.006,0.0),_v(-1,0,0)],[EQUIP_TIME,c,Vector3.ZERO],
	])
	return a

# ---------------- 对外接口
## 开火：后坐弹簧（后退+上跳+横摆）、枪口焰、短命 OmniLight、抛壳小方块。
func on_fire() -> void:
	if not _built or _w.is_empty():
		return
	if state == WState.INSPECT or state == WState.MELEE:
		_cancel_action()
	var ads_k := lerpf(1.0, 0.70, ads_t)
	var pitch := float(_w.get("recoil_pitch", 1.2))
	var yaw := float(_w.get("recoil_yaw", 0.5))
	var kick_p := 0.30 + 0.22 * pitch
	var kick_r := 0.24 + 0.26 * pitch
	_rec_pos_vel += Vector3(randf_range(-0.05, 0.05), randf_range(-0.02, 0.03), kick_p * randf_range(0.85, 1.15) * ads_k)
	_rec_rot_vel += Vector3(kick_r * randf_range(0.85, 1.15), (randf_range(-1.0, 1.0) * deg_to_rad(yaw) * 0.9 + 0.06), randf_range(-1.0, 1.0) * deg_to_rad(yaw) * 0.5) * ads_k
	var fs: float = float(_w.get("flash_scale", 1.0)) * randf_range(0.82, 1.22)
	if muzzle_fx != null:
		muzzle_fx.visible = true
		muzzle_fx.scale = Vector3.ONE * fs
		muzzle_fx.rotation.z = randf() * TAU
	if back_fx != null:
		back_fx.visible = true
		back_fx.scale = Vector3.ONE * fs * randf_range(0.9, 1.15)
		back_fx.rotation.z = randf() * TAU
	_flash_t = 0.055
	if flash_light != null:
		flash_light.light_energy = 4.2 * fs
	if bool(_w.get("eject", true)):
		_eject_shell()
	if str(_w.get("projectile", "")) == "rocket":
		_set_rocket_loaded(false)

## 换弹：按 duration 播放对应枪型动画（mag/shotgun/clip/bolt/lmg/lmg_pan/rpg），事件安全调 /root/Sfx。
func start_reload(duration: float) -> void:
	if not _built or _w.is_empty():
		return
	var dur := maxf(duration, 0.25)
	var style := str(_w.get("reload_style", "mag"))
	_begin_action(WState.RELOAD, dur, "reload_" + style, _reload_events(style))

## 检视：枪抬到屏幕中央左右展示（拉栓、弹匣微动），不出画。
func play_inspect() -> void:
	if not _built or _w.is_empty():
		return
	if state == WState.RELOAD or state == WState.EQUIP or state == WState.MELEE:
		return
	_begin_action(WState.INSPECT, INSPECT_TIME, "inspect", [_ev(0.40, "bolt"), _ev(0.58, "bolt_close"), _ev(2.06, "mag_out", 0.8), _ev(2.22, "mag_in", 0.9)])

## 近战：枪托横挥 0.5s（换弹/切枪时忽略）。
func play_melee() -> void:
	if not _built or _w.is_empty():
		return
	if state == WState.RELOAD or state == WState.EQUIP:
		return
	_begin_action(WState.MELEE, MELEE_TIME, "melee", [])

## 设置 ADS 目标 0..1，平滑在 tick() 中按 ads_time 推进。
func set_ads(t: float) -> void:
	ads_target = clampf(t, 0.0, 1.0)

## 冲刺姿态开关。
func set_sprint(on: bool) -> void:
	sprinting = on

## 每帧驱动：Sway / Bob / 后坐恢复 / ADS / 动作推进 / 枪口焰 / 弹壳。
func tick(delta: float, velocity: Vector3, on_floor: bool, look_delta: Vector2) -> void:
	_ext_tick = true
	# 钳制时间步：首帧/卡顿帧 delta 过大时，显式欧拉积分会把后坐力弹簧算发散（枪被甩出画面）
	delta = clampf(delta, 0.0, 0.05)
	if not _built:
		return
	delta = clampf(delta, 0.0, 0.1)
	_time += delta
	# ---- 移动量 ----
	var spd := Vector2(velocity.x, velocity.z).length()
	move_frac = lerpf(move_frac, clampf(spd / 4.6, 0.0, 1.5), 1.0 - exp(-delta * 10.0))
	if on_floor and not _was_on_floor:
		var k := clampf(absf(velocity.y) / 9.0, 0.0, 1.0)
		_rec_pos_vel.y -= 0.22 * k
		_rec_rot_vel.x -= 0.12 * k
	_was_on_floor = on_floor
	# ---- 动作状态机 ----
	if state != WState.IDLE:
		action_t += delta
		var p := clampf(action_t / action_dur, 0.0, 1.0)
		while _event_idx < _events.size() and p >= float(_events[_event_idx]["t"]):
			var ev: Dictionary = _events[_event_idx]
			_play_sfx(str(ev["key"]), float(ev.get("p", 1.0)) * randf_range(0.97, 1.03), float(ev.get("v", -4.0)))
			_event_idx += 1
		anim_player.seek(p * _action_len, true)
		if action_t >= action_dur:
			_end_action()
	# ---- ADS / 冲刺 ----
	var at: float = maxf(0.06, float(_w.get("ads_time", 0.22)))
	var want_ads := ads_target if (state == WState.IDLE and not sprinting) else 0.0
	_ads_lin = move_toward(_ads_lin, want_ads, delta / at)
	ads_t = smoothstep(0.0, 1.0, _ads_lin)
	# 狙击镜开镜：隐藏枪模（SubViewport 透明背景，只留世界画面），由 HUD 圆形镜筒遮罩接管画面
	var scope_hide: bool = str(_w.get("scope", "none")) == "scope" and ads_t > 0.74
	if rig != null and rig.visible == scope_hide:
		rig.visible = not scope_hide
	if shells_root != null and shells_root.visible == scope_hide:
		shells_root.visible = not scope_hide
	var want_sp := 1.0 if (sprinting and state == WState.IDLE and ads_t < 0.5) else 0.0
	sprint_t = lerpf(sprint_t, want_sp, 1.0 - exp(-delta * 9.0))
	if absf(sprint_t - want_sp) < 0.002:
		sprint_t = want_sp
	# ---- Sway（视角拖动滞后）----
	_sway_target += Vector2(-look_delta.x * 0.85, -look_delta.y * 0.85)
	_sway_target = _sway_target.limit_length(0.16)
	_sway_target *= exp(-delta * 6.5)
	_sway = _sway.lerp(_sway_target, 1.0 - exp(-delta * 15.0))
	# ---- Bob ----
	var bob_target := (minf(move_frac, 1.2) if on_floor else 0.0) * (1.0 - 0.72 * ads_t) * (1.0 - 0.5 * sprint_t)
	_bob_amp = lerpf(_bob_amp, bob_target, 1.0 - exp(-delta * 8.0))
	_bob_t += delta * (6.5 + 2.5 * minf(move_frac, 1.2) + 1.5 * sprint_t)
	# ---- 后坐力弹簧 ----
	var c := 15.0 + float(_w.get("recoil_recover", 7.0))
	_rec_pos_vel += (-_rec_pos * SPRING_K - _rec_pos_vel * c) * delta
	_rec_pos += _rec_pos_vel * delta
	_rec_rot_vel += (-_rec_rot * SPRING_K - _rec_rot_vel * c) * delta
	_rec_rot += _rec_rot_vel * delta
	# ---- 枪口焰 / 弹壳 ----
	if _flash_t > 0.0:
		_flash_t -= delta
		if flash_light != null:
			flash_light.light_energy = maxf(0.0, flash_light.light_energy - delta * 90.0)
		if _flash_t <= 0.0:
			if muzzle_fx != null:
				muzzle_fx.visible = false
			if back_fx != null:
				back_fx.visible = false
			if flash_light != null:
				flash_light.light_energy = 0.0
	_update_shells(delta)
	_apply_transforms()

func _apply_transforms() -> void:
	if anim_root == null or weapon_root == null:
		return
	weapon_root.position = _hip_pos.lerp(_ads_pos, ads_t)
	weapon_root.quaternion = _hip_quat.slerp(Quaternion.IDENTITY, ads_t)
	var ads_damp := lerpf(1.0, 0.22, ads_t)
	var bob_x := sin(_bob_t) * 0.011 * _bob_amp
	var bob_y := absf(cos(_bob_t)) * 0.009 * _bob_amp
	var breath_y := sin(_time * 1.5) * 0.0022 * (1.0 - 0.6 * ads_t)
	var breath_rx := sin(_time * 1.05 + 0.5) * 0.0030
	var sway_pos := Vector3(-_sway.x * 0.030, _sway.y * 0.022, 0.0) * ads_damp
	var sway_rot := Vector3(_sway.y * 0.85, _sway.x * 0.85, _sway.x * 0.32) * ads_damp
	var sp_pos := Vector3(-0.035,-0.055,0.030) * sprint_t
	var sp_rot := Vector3(-0.34,0.42,0.12) * sprint_t
	rig.position = Vector3(bob_x, bob_y + breath_y, 0.0) + sway_pos + sp_pos + _rec_pos
	rig.rotation = Vector3(breath_rx, 0.0, 0.0) + sway_rot + sp_rot + _rec_rot

# ---------------- 内部实现
func _ev(t: float, key: String, p: float = 1.0) -> Dictionary:
	return {"t": t, "key": key, "p": p}

func _reload_events(style: String) -> Array:
	match style:
		"shotgun":
			return [_ev(0.10, "mag_out", 0.9), _ev(0.20, "mag_in", 1.05), _ev(0.36, "mag_in"), _ev(0.52, "mag_in", 0.95), _ev(0.68, "mag_in", 1.08), _ev(0.82, "pump", 0.96), _ev(0.90, "pump", 1.04)]
		"clip":
			return [_ev(0.14, "mag_out", 0.95), _ev(0.42, "mag_in"), _ev(0.68, "bolt"), _ev(0.80, "bolt_close")]
		"bolt":
			return [_ev(0.10, "bolt"), _ev(0.26, "bolt_close"), _ev(0.38, "mag_out", 0.9), _ev(0.46, "mag_in"), _ev(0.72, "bolt"), _ev(0.90, "bolt_close")]
		"lmg", "lmg_pan":
			return [_ev(0.24, "mag_out"), _ev(0.44, "mag_out", 0.8), _ev(0.72, "mag_in"), _ev(0.82, "bolt"), _ev(0.92, "bolt_close")]
		"rpg":
			return [_ev(0.10, "mag_out", 0.9), _ev(0.58, "rpg_load"), _ev(0.74, "mag_in", 0.85), _ev(0.82, "bolt")]
		_:
			return [_ev(0.26, "mag_out"), _ev(0.40, "mag_out", 0.82), _ev(0.66, "mag_in"), _ev(0.80, "bolt"), _ev(0.90, "bolt_close")]

func _play_sfx(key: String, pitch: float = 1.0, vol_db: float = -4.0) -> void:
	var s := get_node_or_null("/root/Sfx")
	if s != null and s.has_method("play"):
		s.play(key, pitch, vol_db)

func _begin_action(st: int, dur: float, anim_name: String, events: Array) -> void:
	if not is_inside_tree():
		_snap_rest()
		return
	state = st
	action_t = 0.0
	action_dur = maxf(dur, 0.05)
	_events = events
	_event_idx = 0
	if anim_player.has_animation(anim_name):
		# 注意：Godot 4.8 里 pause() 后 current_animation 会清空，动画长度必须事先缓存；
		# 之后每帧用 seek(t, true) 确定性地驱动轨道（不依赖引擎帧间隔）。
		_action_len = anim_player.get_animation(anim_name).length
		anim_player.play(anim_name)
		anim_player.seek(0.0, true)
		anim_player.pause()

func _end_action() -> void:
	state = WState.IDLE
	action_t = 0.0
	action_dur = 0.0
	anim_player.stop()
	_snap_rest()

func _cancel_action() -> void:
	if state == WState.IDLE:
		return
	anim_player.stop()
	_end_action()

func _snap_rest() -> void:
	anim_root.position = Vector3.ZERO
	anim_root.quaternion = Quaternion.IDENTITY
	if model != null:
		if model.mag_anim != null:
			model.mag_anim.position = Vector3.ZERO
			model.mag_anim.quaternion = Quaternion.IDENTITY
			model.mag_anim.visible = true
		if model.bolt_anim != null:
			model.bolt_anim.position = Vector3.ZERO
			model.bolt_anim.quaternion = Quaternion.IDENTITY
		if model.trigger_anim != null:
			model.trigger_anim.position = Vector3.ZERO
			model.trigger_anim.quaternion = Quaternion.IDENTITY

func _set_rocket_loaded(loaded: bool) -> void:
	if model != null and model.mag_anim != null:
		model.mag_anim.visible = loaded

func _eject_shell() -> void:
	var node: MeshInstance3D = null
	for n in _shell_nodes:
		if not n.visible:
			node = n
			break
	if node == null:
		return
	var is_red := str(_w.get("cls", "")) == "shotgun"
	node.material_override = GunMats.mat("red_hull" if is_red else "brass")
	node.scale = Vector3(1.4,1.4,1.4) if is_red else Vector3.ONE
	node.visible = true
	if model.is_inside_tree():
		node.position = model.eject_point.global_position
	else:
		node.position = weapon_root.position + model.eject_point.position * float(_w.get("model_scale", 1.0))
	node.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
	_shell_live.append({
		"node": node,
		"vel": Vector3(randf_range(0.65, 1.05), randf_range(0.55, 1.0), randf_range(0.06, 0.32)),
		"spin": Vector3(randf_range(-16, 16), randf_range(-16, 16), randf_range(-16, 16)),
		"life": randf_range(0.6, 0.85),
	})

func _update_shells(delta: float) -> void:
	var i := 0
	while i < _shell_live.size():
		var s: Dictionary = _shell_live[i]
		s["life"] = float(s["life"]) - delta
		var node: MeshInstance3D = s["node"]
		var v: Vector3 = s["vel"]
		v.y -= 5.5 * delta
		s["vel"] = v
		node.position += v * delta
		var sp: Vector3 = s["spin"]
		node.rotation += sp * delta
		if float(s["life"]) <= 0.0:
			node.visible = false
			_shell_live.remove_at(i)
		else:
			i += 1

## 当前枪身中心在相机空间的位置（自测用）。
func get_gun_center_camera() -> Vector3:
	if model == null or not model.is_inside_tree():
		return Vector3.ZERO
	return model.to_global(model.center_local)