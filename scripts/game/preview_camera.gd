class_name PreviewCamera
extends Camera3D
## 预览相机：6 个预设视角 + 自由飞行（键鼠 / 触屏）+ 自动巡游。

const FLY_SPEED := 16.0
const BOOST_MULT := 2.6
const LOOK_SENS := 0.0022
const TOUCH_LOOK_SENS := 0.0040
const PITCH_LIM := 1.45
const HOLD_TIME := 3.5
const MOVE_TIME := 4.8

var world: VoxelWorld
var ui: PreviewUI
var views: Array = []
var idx := 0
var pos := Vector3.ZERO
var yaw := 0.0
var pitch := 0.0
var touch_mode := false
var auto_mode := false
var tour_active := false
var _tour_t := 0.0
var _tour_phase := 0
var _tour_dur := MOVE_TIME
var _from_pos := Vector3.ZERO
var _from_yaw := 0.0
var _from_pitch := 0.0
var _to_pos := Vector3.ZERO
var _to_yaw := 0.0
var _to_pitch := 0.0
var _mouse_captured := false
var _look := Vector2.ZERO


func setup(w: VoxelWorld, ui_: PreviewUI, touch_mode_: bool, auto_: bool) -> void:
	world = w
	ui = ui_
	touch_mode = touch_mode_
	auto_mode = auto_
	fov = 72.0
	near = 0.1
	far = 520.0
	current = true
	_build_views()
	if ui != null:
		ui.cam = self
		ui.touch_mode = touch_mode
	set_view(0, true)
	if not touch_mode and not auto_mode:
		_set_capture(true)
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func _build_views() -> void:
	views.clear()
	var h := func(x: int, z: int, add: float) -> float:
		return float(world.get_top_solid_y(x, z)) + add
	# 圣康坦的伤痕 1:1 地图取景：总览 / 镇主街 / B 修道院 / A 冒险农场 / F 朗克内农场 / 英军基地 / 德军战壕气球 / 风车渡口
	views.append({"name": "① 高空总览 · OVERVIEW", "pos": Vector3(22.0, 60.0, 184.0), "target": Vector3(104.0, 12.0, 84.0)})
	views.append({"name": "② 贝克草甸与镇中心 · TOWN SQUARE", "pos": Vector3(82.0, h.call(82, 86, 3.0), 86.0), "target": Vector3(75.0, 15.0, 106.0)})
	views.append({"name": "③ 特拉西修道院 · TRAVECY ABBEY (B)", "pos": Vector3(101.0, 21.5, 105.0), "target": Vector3(115.0, 15.5, 121.0)})
	views.append({"name": "④ 冒险农场炮台 · VENTURE FARM (A)", "pos": Vector3(137.0, 31.0, 117.0), "target": Vector3(158.0, 22.0, 101.0)})
	views.append({"name": "⑤ 朗克内农场 · RONQUENET FARM (F)", "pos": Vector3(80.0, 27.0, 90.0), "target": Vector3(55.0, 23.0, 62.0)})
	views.append({"name": "⑥ 英军西南基地 · BRITISH BASE", "pos": Vector3(36.0, 22.0, 178.0), "target": Vector3(13.0, 16.0, 158.0)})
	views.append({"name": "⑦ 德军战壕与气球 · PETTICOAT TRENCH", "pos": Vector3(136.0, 29.0, 104.0), "target": Vector3(164.0, 22.0, 58.0)})
	views.append({"name": "⑧ 风车渡口石桥 · WINDMILL CROSSING", "pos": Vector3(16.5, 17.6, 79.5), "target": Vector3(40.0, 18.0, 73.0)})


func _pose_of(i: int) -> Dictionary:
	var v: Dictionary = views[i]
	var p: Vector3 = v["pos"]
	var d: Vector3 = (v["target"] - p).normalized()
	return {"pos": p, "yaw": atan2(-d.x, -d.z), "pitch": asin(clampf(d.y, -1.0, 1.0))}


func _set_capture(on: bool) -> void:
	if touch_mode or auto_mode:
		_mouse_captured = false
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		return
	_mouse_captured = on
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE)


func _unhandled_input(event: InputEvent) -> void:
	if auto_mode or touch_mode:
		return
	if event is InputEventMouseMotion and _mouse_captured:
		_look += event.relative
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed and not _mouse_captured:
			_set_capture(true)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				_set_capture(false)
			KEY_T:
				toggle_tour()
			KEY_1:
				jump_to(0)
			KEY_2:
				jump_to(1)
			KEY_3:
				jump_to(2)
			KEY_4:
				jump_to(3)
			KEY_5:
				jump_to(4)
			KEY_6:
				jump_to(5)


func set_view(i: int, immediate: bool = false) -> void:
	idx = wrapi(i, 0, views.size())
	if immediate:
		var p := _pose_of(idx)
		pos = p["pos"]
		yaw = p["yaw"]
		pitch = p["pitch"]
		_apply()
	else:
		jump_to(idx)


func jump_to(i: int) -> void:
	tour_active = false
	idx = wrapi(i, 0, views.size())
	var p := _pose_of(idx)
	pos = p["pos"]
	yaw = p["yaw"]
	pitch = p["pitch"]
	_apply()


func start_tour() -> void:
	if views.is_empty():
		return
	tour_active = true
	_tour_phase = 0
	_tour_t = 0.0
	idx = wrapi(idx + 1, 0, views.size())
	_begin_transition(idx, MOVE_TIME)


func toggle_tour() -> void:
	if tour_active:
		tour_active = false
	else:
		start_tour()


func _begin_transition(i: int, dur: float) -> void:
	idx = wrapi(i, 0, views.size())
	var p := _pose_of(idx)
	_from_pos = pos
	_from_yaw = yaw
	_from_pitch = pitch
	_to_pos = p["pos"]
	_to_yaw = p["yaw"]
	_to_pitch = p["pitch"]
	_tour_phase = 1
	_tour_t = 0.0
	_tour_dur = dur


func _process(delta: float) -> void:
	if auto_mode:
		_apply()
		return
	# 触屏按钮（巡游/视角）在任何时候都要响应
	var ui_tour := false
	var ui_view := false
	if touch_mode and ui != null:
		ui_tour = ui.consume("tour")
		ui_view = ui.consume("view")
	if ui_tour:
		toggle_tour()
	if ui_view:
		jump_to((idx + 1) % views.size())
		_apply()
		return
	if tour_active:
		if touch_mode and ui != null and ui.has_manual_input():
			tour_active = false
		else:
			_tour_t += delta
			if _tour_phase == 0:
				if _tour_t >= HOLD_TIME:
					_begin_transition((idx + 1) % views.size(), MOVE_TIME)
			else:
				var t := clampf(_tour_t / _tour_dur, 0.0, 1.0)
				var s := t * t * (3.0 - 2.0 * t)
				pos = _from_pos.lerp(_to_pos, s)
				yaw = lerp_angle(_from_yaw, _to_yaw, s)
				pitch = lerpf(_from_pitch, _to_pitch, s)
				if t >= 1.0:
					_tour_phase = 0
					_tour_t = 0.0
			_apply()
			return
	# 自由飞行
	if touch_mode and ui != null:
		var look := ui.get_look()
		var mv := ui.get_move()
		var alt := ui.get_alt()
		yaw -= look.x * TOUCH_LOOK_SENS
		pitch = clampf(pitch - look.y * TOUCH_LOOK_SENS, -PITCH_LIM, PITCH_LIM)
		if mv.length() > 0.01 or absf(alt) > 0.01:
			var b := Basis.from_euler(Vector3(0.0, yaw, 0.0))
			var fwd_h := -b.z
			var right_h := b.x
			var move_w := fwd_h * mv.y + right_h * mv.x
			if move_w.length() > 1.0:
				move_w = move_w.normalized()
			pos += move_w * FLY_SPEED * delta + Vector3.UP * alt * FLY_SPEED * 0.65 * delta
	else:
		var look2 := _look
		_look = Vector2.ZERO
		yaw -= look2.x * LOOK_SENS
		pitch = clampf(pitch - look2.y * LOOK_SENS, -PITCH_LIM, PITCH_LIM)
		var m := Vector2(
			(1.0 if Input.is_key_pressed(KEY_D) else 0.0) - (1.0 if Input.is_key_pressed(KEY_A) else 0.0),
			(1.0 if Input.is_key_pressed(KEY_W) else 0.0) - (1.0 if Input.is_key_pressed(KEY_S) else 0.0))
		var v := 0.0
		if Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_E):
			v += 1.0
		if Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_Q):
			v -= 1.0
		var speed := FLY_SPEED * (BOOST_MULT if Input.is_key_pressed(KEY_CTRL) else 1.0)
		var b2 := Basis.from_euler(Vector3(pitch, yaw, 0.0))
		var fwd := -b2.z
		var right := Basis.from_euler(Vector3(0.0, yaw, 0.0)).x
		var mv3 := fwd * m.y + right * m.x + Vector3.UP * v
		if mv3.length() > 1.0:
			mv3 = mv3.normalized()
		pos += mv3 * speed * delta
	pos.x = clampf(pos.x, -40.0, VoxelWorld.WX + 40.0)
	pos.z = clampf(pos.z, -40.0, VoxelWorld.WZ + 40.0)
	pos.y = clampf(pos.y, 1.5, 140.0)
	_apply()


func _apply() -> void:
	transform = Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0.0)), pos)