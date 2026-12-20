class_name VoxelWeather
extends Node3D
## 阴雨天气：跟随当前相机的雨丝粒子（细长浅灰半透明 box，向下+风斜落）。
## Xvfb / headless 下没有相机时自动跳过，不报错。

const RAIN_AMOUNT := 340
const RAIN_HEIGHT := 14.0
const RAIN_RADIUS := 14.0

var _rain: CPUParticles3D = null


static func build(world: Node) -> VoxelWeather:
	var w := VoxelWeather.new()
	w.name = "Weather"
	world.add_child(w)
	return w


func _ready() -> void:
	_rain = CPUParticles3D.new()
	_rain.name = "Rain"
	_rain.amount = RAIN_AMOUNT
	_rain.lifetime = 1.15
	_rain.preprocess = 1.2
	_rain.randomness = 0.55
	_rain.local_coords = false
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(RAIN_RADIUS, 0.5, RAIN_RADIUS)
	_rain.direction = Vector3(0.0, -1.0, 0.0)
	_rain.spread = 2.5
	_rain.gravity = Vector3(0.0, -3.0, 0.0)
	_rain.initial_velocity_min = 15.0
	_rain.initial_velocity_max = 19.5
	_rain.scale_amount_min = 0.8
	_rain.scale_amount_max = 1.25
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.12, 0.85, 1.0])
	grad.colors = PackedColorArray([
		Color(0.78, 0.82, 0.88, 0.0), Color(0.78, 0.82, 0.88, 0.58),
		Color(0.78, 0.82, 0.88, 0.48), Color(0.78, 0.82, 0.88, 0.0),
	])
	_rain.color_ramp = grad
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_receive_shadows = true
	mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.05, 1.25, 0.05)
	bm.material = mat
	_rain.mesh = bm
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain.visibility_aabb = AABB(Vector3(-45.0, -30.0, -45.0), Vector3(90.0, 60.0, 90.0))
	# 风斜：本地 +Y 倒向 -X/-Z，雨丝与下落方向一致
	_rain.rotation = Vector3(0.08, 0.0, -0.17)
	_rain.emitting = true
	add_child(_rain)


func _process(_delta: float) -> void:
	if _rain == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := cam.global_position
	# 相机上方 14m，发射盒逆风略偏移，保证雨幕覆盖镜头四周
	global_position = Vector3(p.x + 1.8, p.y + RAIN_HEIGHT, p.z + 1.0)

## 画质档位：调整雨丝数量（0 = 关闭）。
func set_quality(amount: int, enabled: bool = true) -> void:
	if _rain == null:
		return
	var n := clampi(amount, 1, 600)
	if not enabled or amount <= 0:
		_rain.emitting = false
		_rain.visible = false
		return
	_rain.visible = true
	if _rain.amount != n:
		_rain.amount = n
	_rain.emitting = true
