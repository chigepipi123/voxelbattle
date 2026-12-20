extends Node
## 玩家控制器冒烟测试（需以场景运行以加载 autoload）：godot --headless --path . res://tests/test_player.tscn

func _ready() -> void:
	var world := VoxelWorld.new()
	add_child(world)
	var st := world.generate()
	print("world generated: ", st["opaque_quads"], " quads, capture_points=", world.capture_points.size())
	await get_tree().physics_frame
	var p := BattlePlayer.new()
	p.name = "TestPlayer"
	add_child(p)
	p.setup("blue", "Tester", "assault", false)
	p.touch_mode = false
	p.control_enabled = false
	var spawns: Array = world.get_spawn_points("blue")
	print("blue spawns: ", spawns.size(), " first=", spawns[0])
	p.set_spawn(spawns[0], 0.0)
	var ok := true
	for i in 20:
		await get_tree().physics_frame
	print("after settle: pos=", p.global_position, " on_floor=", p.is_on_floor())
	if not p.is_on_floor():
		ok = false
	# 前进 1.5 秒（切到 Bot 注入输入模式，避免被真实键鼠采样覆盖）
	var start: Vector3 = p.global_position
	p.is_bot = true
	p.control_enabled = true
	p.input_move = Vector2(0.0, 1.0)
	for i in 90:
		await get_tree().physics_frame
	var moved := start.distance_to(p.global_position)
	print("walked dist=", moved, " pos=", p.global_position, " on_floor=", p.is_on_floor())
	if moved < 2.0:
		ok = false
	# 跳跃
	p.input_jump_edge = true
	var y0: float = p.global_position.y
	var max_y := y0
	for i in 40:
		await get_tree().physics_frame
		max_y = maxf(max_y, p.global_position.y)
	print("jump peak +", max_y - y0)
	if max_y - y0 < 0.6:
		ok = false
	# 受伤与死亡
	p.take_damage(30.0, null, "ar_ak", p.global_position + Vector3(0, 1.0, 0), false)
	var hp_ok := p.alive and absf(p.health - 70.0) < 0.1
	p.take_damage(100.0, null, "ar_ak")
	await get_tree().physics_frame
	print("health test hp_ok=", hp_ok, " alive_after=", p.alive)
	if not hp_ok or p.alive:
		ok = false
	# 设置系统
	print("settings touch fire label=", Settings.binding_label("fire"), " touch_scale=", Settings.touch_scale)
	Settings.set_binding("jump", KEY_F, false)
	print("rebind jump -> ", Settings.binding_label("jump"))
	Settings.reset_bindings()
	print("TEST_PLAYER ", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)