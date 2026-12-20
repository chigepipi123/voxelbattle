extends Node
## VOXEL BATTLEFIELD 入口：生成体素战场、创建天空/相机/UI、支持截图预览（--shot= --view=）与逻辑自测（--selftest）。

var world: VoxelWorld
var cam: PreviewCamera
var ui: PreviewUI
var touch_mode := false
var auto_mode := false
var _shot_path := ""
var _frames := 4
var _frame_count := 0
var _shot_done := false
var _view := 1
var _no_ui := false
var _quality := "high"
var _selftest := false
var _tour := false


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			_shot_path = a.trim_prefix("--shot=")
		elif a.begins_with("--frames="):
			_frames = int(a.trim_prefix("--frames="))
		elif a.begins_with("--view="):
			_view = int(a.trim_prefix("--view="))
		elif a == "--no-ui":
			_no_ui = true
		elif a.begins_with("--quality="):
			_quality = a.trim_prefix("--quality=")
		elif a == "--touch":
			touch_mode = true
		elif a == "--tour":
			_tour = true
		elif a == "--selftest":
			_selftest = true


func _ready() -> void:
	_parse_args()
	if OS.has_feature("mobile") or OS.has_feature("android"):
		touch_mode = true
	auto_mode = _shot_path != "" or _selftest
	if _selftest:
		_run_selftest()
		return

	# ---- 加载画面 ----
	var loading_layer := CanvasLayer.new()
	loading_layer.layer = 10
	add_child(loading_layer)
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.12, 0.19)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	loading_layer.add_child(bg)
	var ll := Label.new()
	ll.text = "正在生成体素战场…"
	ll.add_theme_font_override("font", Fonts.cjk(600))
	ll.add_theme_font_size_override("font_size", 34)
	ll.add_theme_color_override("font_color", Color(0.95, 0.97, 0.98))
	ll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ll.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ll.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	loading_layer.add_child(ll)
	var sub := Label.new()
	sub.text = "VOXEL BATTLEFIELD · 192×192×48"
	sub.add_theme_font_override("font", Fonts.latin("label", 500))
	sub.add_theme_font_size_override("font_size", 20)
	sub.add_theme_color_override("font_color", Color(1.0, 0.66, 0.34))
	sub.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sub.offset_top = 70.0
	loading_layer.add_child(sub)
	await get_tree().process_frame
	await get_tree().process_frame

	# ---- 生成世界 ----
	world = VoxelWorld.new()
	world.name = "VoxelWorld"
	add_child(world)
	var st := world.generate()
	print("VOXEL MAP GENERATED: ", st)
	VoxelSky.build(self, _quality)

	# ---- UI ----
	var ui_layer := CanvasLayer.new()
	ui_layer.layer = 2
	add_child(ui_layer)
	ui = PreviewUI.new()
	ui.name = "PreviewUI"
	ui_layer.add_child(ui)
	ui.show_hud = not _no_ui

	# ---- 相机 ----
	cam = PreviewCamera.new()
	cam.name = "PreviewCamera"
	add_child(cam)
	cam.setup(world, ui, touch_mode, auto_mode)
	cam.jump_to(clampi(_view - 1, 0, cam.views.size() - 1))
	if _tour and not auto_mode:
		cam.start_tour()
	loading_layer.queue_free()

	if _shot_path != "":
		_frames = maxi(_frames, 2)
	else:
		cam.set_view(clampi(_view - 1, 0, cam.views.size() - 1), true)


func _process(_delta: float) -> void:
	if _shot_path != "" and not _shot_done:
		_frame_count += 1
		if _frame_count >= _frames:
			_shot_done = true
			_take_shot()


func _take_shot() -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(_shot_path)
	print("SHOT ", _shot_path, " err=", err, " size=", img.get_size())
	get_tree().quit()


func _run_selftest() -> void:
	world = VoxelWorld.new()
	add_child(world)
	var st := world.generate()
	print("SELFTEST STATS: ", st)
	var ok := true
	var checks := []
	checks.append(["opaque_quads>20000", int(st["opaque_quads"]) > 20000])
	checks.append(["opaque_quads<190000", int(st["opaque_quads"]) < 190000])
	checks.append(["water_quads>500", int(st["water_quads"]) > 500])
	checks.append(["water_quads<6000", int(st["water_quads"]) < 6000])
	# ---- 圣康坦的伤痕 1:1 地标检查 ----
	checks.append(["Travecy 镇中心平地 (78,106)≈14", absi(world.heights[78 * VoxelWorld.WZ + 106] - 14) <= 1])
	var sx := int(round(world._stream_x(100.0)))
	checks.append(["西侧小溪水面 (stream_x(100),WATER_Y,100)", world.get_block(sx, VoxelWorld.WATER_Y, 100) == Blocks.WATER])
	checks.append(["Windmill Crossing 桥面 top=13", world.get_top_solid_y(world.bridge_x, int(round(world.bridge_zc))) == 13])
	checks.append(["F 朗克内农场风车塔顶>30", world.get_top_solid_y(58, 59) > 30])
	checks.append(["A 冒险农场高地台地 (152,106)>=20", world.get_top_solid_y(152, 106) >= 20])
	checks.append(["B 修道院残墙 (110,123)>=18", world.get_top_solid_y(110, 123) >= 18])
	checks.append(["C 凹陷路下挖 (110,72) 低洼可通行", world.get_top_solid_y(110, 72) <= 13 and world.get_block(110, 14, 72) == Blocks.AIR])
	checks.append(["D 市政厅后院石板地 (85,141)==14", world.get_top_solid_y(85, 141) == 14])
	checks.append(["E 贝克草甸高度 (77,92)≈14", absi(world.heights[77 * VoxelWorld.WZ + 92] - 14) <= 1])
	checks.append(["英军基地风车塔顶>=30", world.get_top_solid_y(16, 160) >= 30])
	checks.append(["德军拦阻气球存在 (175,37,66)", world.get_block(175, 37, 66) != Blocks.AIR])
	checks.append(["大陆远景 Backdrop 存在且无 Ocean", world.get_node_or_null("Backdrop") != null and world.get_node_or_null("Ocean") == null])
	# ---- 碰撞体与射线检测 ----
	await get_tree().physics_frame
	var space := get_viewport().world_3d.direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(78.5, 30.0, 106.5), Vector3(78.5, 0.0, 106.5), Layers.WORLD))
	checks.append(["raycast hits town ground", not hit.is_empty()])
	if not hit.is_empty():
		print("  ray hit y=", hit["position"].y)
	# ---- 体素破坏测试（镇中心主街）----
	var removed := world.carve_sphere(Vector3(78.0, 15.0, 106.0), 2.2)
	checks.append(["carve_sphere removed blocks", removed > 5])
	print("  carved blocks=", removed)
	# ---- 6 据点（A-F 全中立）与出生点 ----
	checks.append(["capture_points == 6", world.capture_points.size() == 6])
	var all_neutral := true
	var ids := []
	for cp in world.capture_points:
		ids.append(str(cp["id"]))
		if str(cp["initial_team"]) != "neutral":
			all_neutral = false
	checks.append(["6 据点 A-F 全部初始中立", all_neutral and ids == ["A", "B", "C", "D", "E", "F"]])
	checks.append(["blue spawns >= 10 (英军西南)", world.get_spawn_points("blue").size() >= 10])
	checks.append(["red spawns >= 10 (德军东北)", world.get_spawn_points("red").size() >= 10])
	checks.append(["chunk_nodes populated", world.chunk_nodes.size() >= 140])
	checks.append(["chunk collision bodies", world.chunk_nodes.size() > 0 and world.chunk_nodes.values().all(func(e): return e.has("body"))])
	for c in checks:
		print("  ", "PASS " if c[1] else "FAIL ", c[0])
		if not c[1]:
			ok = false
	print("SELFTEST ", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)
