extends Node
## 《VOXEL BATTLEFIELD · 体素战场》游戏总控：
## 主菜单 → 部署（兵种/武器/重生点）→ 战斗（玩家 + Bot + 征服模式 + HUD/触屏）→ 暂停/设置 → 结算。

const CLASS_NAMES := {"assault": "突击兵", "medic": "医疗兵", "support": "支援兵", "scout": "侦察兵"}
const CLASS_SPECIAL := {"assault": "launcher_rpg", "medic": "", "support": "", "scout": ""}
const CLASS_GADGET := {"assault": "", "medic": "medkit", "support": "ammo_box", "scout": ""}
const MULTIPLAYER_PORT := 27015

var state := "loading"
var world: VoxelWorld = null
var fx: BattleFx = null
var conquest: Conquest = null
var nav: BotNav = null
var player: BattlePlayer = null
var weapon_ctrl: WeaponController = null
var weapon_view: WeaponView = null
var bots: Array = []
var tanks: Array = []
var planes: Array = []
var behemoths: Array = []
var touch_ui: TouchUI = null
var hud: GameHud = null
var menu_ui: MainMenuUI = null
var deploy_ui: DeployUI = null
var overlay_ui: PauseResultUI = null
var settings_ui: SettingsUI = null
var fly_cam: Camera3D = null
var deploy_cam: Camera3D = null
var behemoth_cam: Camera3D = null
var ui_layer: CanvasLayer = null
var hud_layer: CanvasLayer = null
var settings_layer: CanvasLayer = null
var loading_layer: CanvasLayer = null
var _sky_res: Dictionary = {}
var _cam_far := 340.0

var touch_mode := false
var local_team := "blue"
var selected_class := "assault"
var selected_primary := "ar_ak"
var spawn_options: Array = []
var selected_spawn_idx := 0
var bots_per_team := 6
var killfeed: Array = []
var announcement: Dictionary = {}
var round_time := 0.0
var stats_local := {"kills": 0, "deaths": 0, "captures": 0}
var player_vehicle = null
var is_online := false
var is_host := false
var peer: ENetMultiplayerPeer = null
var net: NetSync = null
var _online_host_arg := false
var _online_join_arg := ""
var _nettest_hit := false
var _nettest_hit_done := false
var _intro_test := false
var _flow_test := false
var _behemoth_fast := false
var _behemoth_fast_done := false
var _behemoth_used := {"blue": false, "red": false}
var _tank_respawn_used := {"blue": 0, "red": 0}
var _tank_respawns: Array = []
var _plane_respawns: Array = []
var _tank_respawn_limit := 2
var _behemoth_intro_t := 0.0
var _behemoth_intro_behemoth = null
var _behemoth_intro_team := ""
var _behemoth_intro_flags: Array = []
var _behemoth_intro_done := false
var _pending_remote_intro = null
var _warfare_debug_hit := false
var _behemoth_sync_t := 0.0
var _airfield_nodes: Array = []
var _wf_stats := {"tank_spawned": 0, "tank_destroyed": 0, "tank_moved_max": 0.0, "tank_shells": 0, "tank_shots": 0, "plane_spawned": 0, "plane_destroyed": 0, "plane_shots": 0, "plane_bombs": 0, "plane_moved_max": 0.0}
var _wf_move_t := 0.0
var _wf_test_secs := 0.0
var _flow_t := 0.0
var _flow_step := 0

var _pending_respawns: Array = []
var _respawn_delay := -1.0
var _fly_t := 0.0
var _settings_from := ""
var _in_match := false
var _flag_credit: Dictionary = {}     # flag_id -> {"owner": old_owner, "inside": bool}
var _auto_play := false
var _auto_deploy := false
var _autotest_seconds := 0.0
var _test_t := 0.0
var _game_shot := ""
var _game_shot_at := 3.0
var _shot_state := "play"
var _shot_elapsed := 0.0
var _shot_frames := 0
var _no_intro := false
var _force_intro := false
var _intro_t := 0.0
var _intro_event_flags: Array = []
var intro_ui: IntroCinematic = null
var behemoth_intro_ui: BehemothIntro = null

const INTRO_DURATION := 8.4
const BEHEMOTH_INTRO_DURATION := 5.2
const WEAPON_EXTRA_NAMES := {
	"cannon_tank": "坦克主炮", "mg_tank": "坦克机枪", "plane_mg": "飞机机枪",
	"plane_bomb": "航空炸弹", "behemoth_mg": "飞艇机枪", "behemoth_bomb": "飞艇炸弹",
	"behemoth_explosion": "巨兽爆炸", "tank_explosion": "坦克殉爆", "plane_explosion": "飞机坠毁",
	"melee": "近战", "grenade": "手雷",
}
const BEHEMOTH_INTRO_EVENTS := [
	{"t": 0.0, "sfx": "explosion_large", "pitch": 0.48, "vol": -7.0},
	{"t": 0.45, "sfx": "round_start", "pitch": 0.55, "vol": -3.0},
	{"t": 2.1, "sfx": "explosion_large", "pitch": 0.42, "vol": -10.0},
	{"t": 3.6, "sfx": "cannon_tank", "pitch": 0.6, "vol": -12.0},
]
const INTRO_EVENTS := [
	{"t": 2.35, "sfx": "explosion_large", "pitch": 0.72, "vol": -15.0},
	{"t": 4.55, "sfx": "explosion_large", "pitch": 0.80, "vol": -16.0},
	{"t": 6.25, "sfx": "explosion_small", "pitch": 0.70, "vol": -14.0},
	{"t": 7.05, "sfx": "explosion_large", "pitch": 0.65, "vol": -13.0},
]
var _shot_taken := false
var _fps_acc := 0.0
var _fps_frames := 0


# ===================================================================== 启动
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_parse_args()
	if _force_touch_arg:
		Settings.force_touch_ui = true
	touch_mode = Settings.use_touch_ui()
	_build_loading()
	await get_tree().process_frame
	await get_tree().process_frame
	_build_world()
	_build_ui()
	if not Settings.quality_changed.is_connected(_apply_quality):
		Settings.quality_changed.connect(_apply_quality)
	_apply_quality()
	_finish_loading()
	await get_tree().process_frame
	if _online_host_arg:
		_on_host_game()
		if _auto_deploy:
			_deploy_local()
	elif _online_join_arg != "":
		_on_join_game(_online_join_arg, MULTIPLAYER_PORT)
	elif _auto_play or _autotest_seconds > 0.0:
		_start_match()
		if _auto_deploy:
			_deploy_local()
	else:
		_enter_menu()


var _force_touch_arg := false


func _parse_args() -> void:
	var _args_list := OS.get_cmdline_user_args()
	for a in _args_list:
		if a.begins_with("--game-shot="):
			_game_shot = a.trim_prefix("--game-shot=")
		elif a.begins_with("--shot-at="):
			_game_shot_at = float(a.trim_prefix("--shot-at="))
		elif a.begins_with("--shot-state="):
			_shot_state = a.trim_prefix("--shot-state=")
		elif a.begins_with("--shot-frames="):
			_shot_frames = int(a.trim_prefix("--shot-frames="))
	for a in _args_list:
		if a.begins_with("--quality="):
			Settings.quality = a.trim_prefix("--quality=")
		elif a == "--no-intro":
			_no_intro = true
		elif a == "--intro":
			_force_intro = true
		elif a == "--online-host":
			_online_host_arg = true
		elif a.begins_with("--online-join="):
			_online_join_arg = a.trim_prefix("--online-join=")
		elif a == "--nettest-hit":
			_nettest_hit = true
		elif a == "--introotest":
			_intro_test = true
			_auto_play = true
			_auto_deploy = false
			_force_intro = true
		elif a == "--flowtest":
			_flow_test = true
			_auto_play = true
			_auto_deploy = true
		elif a == "--mobile-profile":
			VoxelSky.force_mobile_profile = true
		elif a == "--behemoth-fast":
			_behemoth_fast = true
	if _game_shot != "":
		if _shot_state == "menu":
			_auto_play = false
			_auto_deploy = false
		elif _shot_state == "intro":
			_auto_play = true
			_auto_deploy = false
			_force_intro = true
		else:
			_auto_play = true
			_auto_deploy = (_shot_state == "play")
	for a in _args_list:
		if a.begins_with("--bots="):
			bots_per_team = clampi(int(a.trim_prefix("--bots=")), 0, 12)
		elif a.begins_with("--team="):
			local_team = a.trim_prefix("--team=")
		elif a.begins_with("--class="):
			selected_class = a.trim_prefix("--class=")
		elif a.begins_with("--weapon="):
			selected_primary = a.trim_prefix("--weapon=")
		elif a == "--touch":
			_force_touch_arg = true
		elif a == "--auto":
			_auto_play = true
			_auto_deploy = true
		elif a == "--auto-deploy":
			_auto_play = true
			_auto_deploy = true
		elif a.begins_with("--autotest="):
			_autotest_seconds = float(a.trim_prefix("--autotest="))
			_auto_play = true
			_auto_deploy = true
		elif a.begins_with("--game-shot="):
			_game_shot = a.trim_prefix("--game-shot=")
		elif a.begins_with("--shot-at="):
			_game_shot_at = float(a.trim_prefix("--shot-at="))
		elif a.begins_with("--shot-state="):
			_shot_state = a.trim_prefix("--shot-state=")
		if a == "--class=medic" or a == "--class=support" or a == "--class=scout":
			pass
	if not CLASS_PRIMARY.has(selected_class):
		selected_class = "assault"
	if not (CLASS_PRIMARY[selected_class] as Array).has(selected_primary):
		selected_primary = str((CLASS_PRIMARY[selected_class] as Array)[0])


const CLASS_PRIMARY := {
	"assault": ["ar_ak", "ar_m4"],
	"medic": ["smg_mp18", "smg_thompson", "rifle_garand"],
	"support": ["lmg_mg42", "lmg_lewis"],
	"scout": ["sniper_kar98", "shotgun_spas"],
}


func _build_loading() -> void:
	loading_layer = CanvasLayer.new()
	loading_layer.layer = 20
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
	sub.text = "VOXEL BATTLEFIELD · 192×192×48 · 首次生成约 2 秒"
	sub.add_theme_font_override("font", Fonts.latin("label", 500))
	sub.add_theme_font_size_override("font_size", 20)
	sub.add_theme_color_override("font_color", Color(1.0, 0.66, 0.34))
	sub.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sub.offset_top = 70.0
	loading_layer.add_child(sub)


## 应用当前画质档位（启动时 + 设置里切换时实时生效）：3D 渲染比例、阴影/云层/泛光/雾、雨丝、火光数、火焰粒子、相机视距、武器视图。
func _apply_quality() -> void:
	if world == null or _sky_res.is_empty():
		return
	var q: String = Settings.quality
	var prof: Dictionary = VoxelSky.apply_profile(_sky_res, q)
	_sky_res["profile"] = prof
	var vp := get_viewport()
	if vp != null:
		vp.scaling_3d_scale = float(prof.get("scale", 1.0))
		vp.msaa_3d = Viewport.MSAA_DISABLED
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if bool(prof.get("ssaa", true)) else Viewport.SCREEN_SPACE_AA_DISABLED
	_cam_far = float(prof.get("far", 300.0))
	if world.weather != null and world.weather.has_method("set_quality"):
		world.weather.call("set_quality", int(prof.get("rain", 300)), int(prof.get("rain", 300)) > 0)
	var max_l: int = int(prof.get("fire_lights", 99))
	for i in world.fires.size():
		var l = world.fires[i].get("light")
		if l != null and is_instance_valid(l):
			l.visible = i < max_l
	var pf: float = float(prof.get("particles", 1.0))
	for c in world.get_children():
		if str(c.name).begins_with("Fire_"):
			for pc in c.get_children():
				if pc is CPUParticles3D:
					if not pc.has_meta("_base_amount"):
						pc.set_meta("_base_amount", (pc as CPUParticles3D).amount)
					var base_a: int = int(pc.get_meta("_base_amount"))
					(pc as CPUParticles3D).amount = maxi(1, int(round(float(base_a) * pf)))
					(pc as CPUParticles3D).emitting = pf > 0.05
	if weapon_view != null:
		var wq: String = "low" if (VoxelSky.is_mobile_platform() or q in ["low", "fast"]) else q
		weapon_view.quality = wq
		if weapon_view.has_method("_apply_quality"):
			weapon_view.call("_apply_quality")
	if player != null and player.cam != null:
		player.cam.far = _cam_far
	print("[Game] 画质档=%s 3D渲染比例=%.2f 视距=%.0fm 阴影=%s 雨量=%d 火光=%d" % [str(prof.get("name", q)), vp.scaling_3d_scale, _cam_far, str(prof.get("shadow", true)), int(prof.get("rain", 0)), max_l])


func _finish_loading() -> void:
	if loading_layer != null:
		loading_layer.queue_free()
		loading_layer = null


func _build_world() -> void:
	world = VoxelWorld.new()
	world.name = "VoxelWorld"
	add_child(world)
	var st := world.generate()
	print("[Game] 地图生成: ", st)
	_sky_res = VoxelSky.build(self, Settings.quality)
	fx = BattleFx.new()
	fx.name = "Fx"
	add_child(fx)
	conquest = Conquest.new()
	conquest.name = "Conquest"
	add_child(conquest)
	conquest.setup(world)
	conquest.flag_changed.connect(_on_flag_changed)
	conquest.round_ended.connect(_on_round_ended)
	conquest.tick_event.connect(_on_capture_tick)
	conquest.tickets_changed.connect(_on_tickets_changed)
	nav = BotNav.new()
	nav.build(world)
	net = NetSync.new()
	net.name = "NetSync"
	net.game = self
	add_child(net)
	fly_cam = Camera3D.new()
	fly_cam.name = "FlyCam"
	fly_cam.fov = 68.0
	fly_cam.far = 520.0
	fly_cam.current = true
	add_child(fly_cam)
	deploy_cam = Camera3D.new()
	deploy_cam.name = "DeployCam"
	deploy_cam.fov = 62.0
	deploy_cam.far = 420.0
	add_child(deploy_cam)
	behemoth_cam = Camera3D.new()
	behemoth_cam.name = "BehemothCam"
	behemoth_cam.fov = 58.0
	behemoth_cam.near = 0.1
	behemoth_cam.far = 680.0
	behemoth_cam.current = false
	add_child(behemoth_cam)


func _build_ui() -> void:
	hud_layer = CanvasLayer.new()
	hud_layer.layer = 2
	add_child(hud_layer)
	weapon_view = WeaponView.new()
	weapon_view.name = "WeaponView"
	weapon_view.quality = Settings.quality
	weapon_view.visible = false
	hud_layer.add_child(weapon_view)
	hud = GameHud.new()
	hud.name = "GameHud"
	hud.game = self
	hud.visible = false
	hud_layer.add_child(hud)
	touch_ui = TouchUI.new()
	touch_ui.name = "TouchUI"
	hud_layer.add_child(touch_ui)
	touch_ui.pause_pressed.connect(_on_pause_requested)

	ui_layer = CanvasLayer.new()
	ui_layer.layer = 3
	ui_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(ui_layer)
	deploy_ui = DeployUI.new()
	deploy_ui.name = "DeployUI"
	ui_layer.add_child(deploy_ui)
	deploy_ui.deploy_requested.connect(_on_deploy_requested)
	deploy_ui.spawn_selected.connect(_on_spawn_selected)
	deploy_ui.back_to_menu.connect(_on_back_to_menu)
	menu_ui = MainMenuUI.new()
	menu_ui.name = "MenuUI"
	ui_layer.add_child(menu_ui)
	menu_ui.start_single.connect(_on_start_single)
	menu_ui.host_game.connect(_on_host_game)
	menu_ui.join_game.connect(_on_join_game)
	menu_ui.open_settings.connect(func() -> void: _open_settings("menu"))
	menu_ui.quit_game.connect(func() -> void: get_tree().quit())
	overlay_ui = PauseResultUI.new()
	overlay_ui.name = "OverlayUI"
	ui_layer.add_child(overlay_ui)
	overlay_ui.resume_game.connect(_resume_from_pause)
	overlay_ui.open_settings.connect(func() -> void: _open_settings("pause"))
	overlay_ui.restart_match.connect(_on_restart_match)
	overlay_ui.back_to_menu.connect(_on_back_to_menu)
	intro_ui = IntroCinematic.new()
	intro_ui.name = "IntroUI"
	ui_layer.add_child(intro_ui)
	behemoth_intro_ui = BehemothIntro.new()
	behemoth_intro_ui.name = "BehemothIntroUI"
	ui_layer.add_child(behemoth_intro_ui)

	settings_layer = CanvasLayer.new()
	settings_layer.layer = 6
	settings_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(settings_layer)
	settings_ui = SettingsUI.new()
	settings_ui.name = "SettingsUI"
	settings_layer.add_child(settings_ui)
	settings_ui.setup(true)
	settings_ui.closed.connect(_on_settings_closed)


# ===================================================================== 菜单/设置
func _enter_menu() -> void:
	get_tree().paused = false
	_cleanup_match()
	_clear_ghosts()
	if net != null and net.is_active():
		net.close_peer()
	is_online = false
	is_host = false
	state = "menu"
	_hide_gameplay_ui()
	fly_cam.current = true
	menu_ui.open()
	if not touch_mode:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Sfx.stop_all()
	Sfx.start_loop("amb_wind", -14.0)
	Sfx.start_loop("amb_battle", -16.0)


func _hide_gameplay_ui() -> void:
	if hud != null:
		hud.visible = false
	if touch_ui != null:
		touch_ui.set_active(false)
	if weapon_view != null and not (state == "paused" or state == "result"):
		weapon_view.visible = false
	if deploy_ui != null:
		deploy_ui.visible = false
	if menu_ui != null:
		menu_ui.close()
	if overlay_ui != null:
		overlay_ui.hide_panel()


func _hide_menus() -> void:
	menu_ui.close()
	deploy_ui.visible = false
	overlay_ui.hide_panel()


func _on_start_single() -> void:
	Sfx.play("ui_confirm", 1.0, -4.0)
	_start_match()


func _on_host_game() -> void:
	menu_ui.set_msg("正在创建房间…")
	var err := net.start_host(MULTIPLAYER_PORT)
	if err != OK:
		menu_ui.set_msg("创建房间失败（端口 %d 被占用？）" % MULTIPLAYER_PORT)
		return
	is_online = true
	is_host = true
	_no_intro = true
	menu_ui.set_msg("房间已创建：本机 IP %s : %d（局域网可加入）" % [_local_ip(), MULTIPLAYER_PORT])
	print("[Net] 房间已创建，本机 IP %s:%d" % [_local_ip(), MULTIPLAYER_PORT])
	_start_match()


func _on_join_game(ip: String, port: int) -> void:
	menu_ui.set_msg("正在连接 %s:%d …" % [ip, port])
	var err := net.start_client(ip, port)
	if err != OK:
		menu_ui.set_msg("连接失败（错误码 %d）" % err)
		return
	is_online = true
	is_host = false


func _local_ip() -> String:
	var ips := IP.get_local_addresses()
	for a in ips:
		if a.begins_with("192.168.") or a.begins_with("10.") or (a.begins_with("172.") and not a.begins_with("172.17.")):
			return a
	return "127.0.0.1"


func _open_settings(from: String) -> void:
	_settings_from = from
	if from == "menu":
		menu_ui.visible = false
	elif from == "pause":
		overlay_ui.visible = false
	settings_ui.visible = true
	settings_ui.open("controls")


func _on_settings_closed() -> void:
	# 画质变更后应用到武器视图
	if weapon_view != null:
		weapon_view.quality = Settings.quality
	if _settings_from == "menu":
		menu_ui.open()
	elif _settings_from == "pause":
		overlay_ui.show_pause()


func _begin_intro() -> void:
	state = "intro"
	_intro_t = 0.0
	_intro_event_flags.clear()
	for e in INTRO_EVENTS:
		_intro_event_flags.append(false)
	deploy_ui.visible = false
	menu_ui.close()
	overlay_ui.hide_panel()
	hud.visible = false
	touch_ui.set_active(false)
	weapon_view.visible = false
	if player != null:
		player.control_enabled = false
		player.set_mouse_capture(false)
	if not touch_mode:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	fly_cam.current = true
	intro_ui.start()
	Sfx.stop_all()
	Sfx.start_loop("amb_wind", -12.0)
	Sfx.start_loop("amb_battle", -8.0)
	Sfx.play("round_start", 1.0, -4.0)


func _finish_intro() -> void:
	if state != "intro":
		return
	if intro_ui != null:
		intro_ui.stop()
	Sfx.stop_loop("amb_battle")
	Sfx.start_loop("amb_battle", -11.0)
	_open_deploy("menu")
	if _intro_test:
		var ok := state == "deploy" and deploy_ui.visible and _in_match
		print("[INTRO_TEST] state=%s deploy_visible=%s -> %s" % [state, str(deploy_ui.visible), "PASS" if ok else "FAIL"])
		get_tree().quit(0 if ok else 1)


func _update_intro(delta: float) -> void:
	_intro_t += delta
	for i in INTRO_EVENTS.size():
		if not bool(_intro_event_flags[i]) and _intro_t >= float(INTRO_EVENTS[i]["t"]):
			_intro_event_flags[i] = true
			Sfx.play(str(INTRO_EVENTS[i]["sfx"]), float(INTRO_EVENTS[i]["pitch"]), float(INTRO_EVENTS[i]["vol"]))
	var t := _intro_t
	var pos := Vector3.ZERO
	var tgt := Vector3.ZERO
	if t < 1.25:
		pos = Vector3(152.0, 36.0, 60.0)
		tgt = Vector3(84.0, 13.0, 28.0)
	elif t < 3.55:
		var a := clampf((t - 1.25) / (3.55 - 1.25), 0.0, 1.0)
		a = a * a * (3.0 - 2.0 * a)
		pos = Vector3(152.0, 36.0, 60.0).lerp(Vector3(134.0, 28.0, 50.0), a)
		tgt = Vector3(84.0, 13.0, 28.0)
	elif t < 5.65:
		var a2 := clampf((t - 3.55) / (5.65 - 3.55), 0.0, 1.0)
		a2 = a2 * a2 * (3.0 - 2.0 * a2)
		pos = Vector3(128.0, 24.0, 104.0).lerp(Vector3(112.0, 20.0, 96.0), a2)
		tgt = Vector3(106.0, 12.0, 68.0)
	else:
		var a3 := clampf((t - 5.65) / (7.9 - 5.65), 0.0, 1.0)
		a3 = a3 * a3 * (3.0 - 2.0 * a3)
		pos = Vector3(116.0, 22.0, 158.0).lerp(Vector3(133.0, 27.0, 157.0), a3)
		tgt = Vector3(136.0, 23.0, 141.0)
	fly_cam.global_position = pos
	fly_cam.look_at(tgt, Vector3.UP)
	if intro_ui != null:
		intro_ui.t = _intro_t
	if _intro_t >= INTRO_DURATION:
		_finish_intro()


func _cleanup_match() -> void:
	_in_match = false
	if intro_ui != null:
		intro_ui.stop()
	if behemoth_intro_ui != null:
		behemoth_intro_ui.stop()
	if behemoth_cam != null:
		behemoth_cam.current = false
	_behemoth_intro_behemoth = null
	_behemoth_intro_t = 0.0
	_pending_remote_intro = null
	_tank_respawns.clear()
	_plane_respawns.clear()
	_clear_planes()
	_clear_behemoths()
	if player != null and is_instance_valid(player):
		player.spawned = false
		player.alive = false
		player.control_enabled = false
		if player.cam != null:
			player.cam.current = false
		player.set_mouse_capture(false)
	if player != null and is_instance_valid(player) and player.in_vehicle != null and is_instance_valid(player.in_vehicle):
		player.in_vehicle.exit_crew()
		player.set_physics_process(true)
	_clear_bots()
	_clear_tanks()
	_pending_respawns.clear()
	_respawn_delay = -1.0
	player_vehicle = null


func _clear_bots() -> void:
	for b in bots:
		if is_instance_valid(b):
			b.queue_free()
	bots.clear()
	_pending_respawns.clear()


func _local_name() -> String:
	var n := Settings.player_name.strip_edges()
	return n if n != "" else "士兵"


func _ensure_player() -> void:
	if player != null and is_instance_valid(player):
		return
	player = BattlePlayer.new()
	player.name = "LocalPlayer"
	player.setup(local_team, _local_name(), selected_class, false)
	player.set_context(world, fx)
	add_child(player)
	weapon_ctrl = WeaponController.new()
	weapon_ctrl.name = "WeaponController"
	player.add_child(weapon_ctrl)
	weapon_ctrl.setup(player, weapon_view, world, fx)
	player.attach_weapons(weapon_view, weapon_ctrl)
	player.touch_ui = touch_ui
	player.touch_mode = touch_mode
	player.died.connect(_on_player_died)
	player.damaged.connect(func(amount: float, _from: Vector3) -> void: hud.on_damage(amount))
	weapon_ctrl.hit_confirmed.connect(_on_hit_confirmed)
	player.add_to_group("soldiers")
	player.set_meta("net_id", "peer:1")
	player.cam.current = false
	player.interact_requested.connect(_on_player_interact)


func _start_match() -> void:
	if _in_match:
		_cleanup_match()
	if is_online:
		_no_intro = true
	get_tree().paused = false
	_in_match = true
	selected_spawn_idx = 0
	round_time = 0.0
	_test_t = 0.0
	_shot_taken = false
	killfeed.clear()
	announcement = {}
	_flag_credit.clear()
	_pending_respawns.clear()
	_respawn_delay = -1.0
	_tank_respawns.clear()
	_plane_respawns.clear()
	_tank_respawn_used = {"blue": 0, "red": 0}
	_behemoth_used = {"blue": false, "red": false}
	_behemoth_fast_done = false
	_behemoth_intro_done = false
	_behemoth_intro_behemoth = null
	_behemoth_intro_t = 0.0
	_pending_remote_intro = null
	_warfare_debug_hit = false
	_behemoth_sync_t = 0.0
	_wf_stats = {"tank_spawned": 0, "tank_destroyed": 0, "tank_moved_max": 0.0, "tank_shells": 0, "tank_shots": 0, "plane_spawned": 0, "plane_destroyed": 0, "plane_shots": 0, "plane_bombs": 0, "plane_moved_max": 0.0}
	_wf_move_t = 0.0
	stats_local = {"kills": 0, "deaths": 0, "captures": 0}
	conquest.reset_match()
	_ensure_player()
	player.team = local_team
	player.display_name = _local_name()
	player.class_id = selected_class
	player.kills = 0
	player.deaths = 0
	player.captures = 0
	player.score = 0
	player.alive = false
	player.spawned = false
	player.control_enabled = false
	player.cam.current = false
	player.set_mouse_capture(false)
	weapon_view.visible = false
	_clear_bots()
	_clear_tanks()
	_clear_planes()
	_clear_behemoths()
	if is_online and is_host:
		_clear_ghosts()
	_spawn_bots()
	_spawn_tanks()
	_spawn_planes()
	_hide_menus()
	hud.visible = false
	touch_ui.set_active(false)
	state = "deploy"
	deploy_cam.current = true
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Sfx.stop_all()
	Sfx.start_loop("amb_wind", -13.0)
	Sfx.start_loop("amb_battle", -11.0)
	if _force_intro or (not _auto_play and not _no_intro):
		_begin_intro()
	else:
		Sfx.play("round_start", 1.0, -5.0)
		_open_deploy("menu")


func _spawn_bots() -> void:
	if is_online and not is_host:
		return
	var classes := ["assault", "medic", "support", "scout"]
	for team in ["blue", "red"]:
		var spawns: Array = world.get_spawn_points(team)
		for i in bots_per_team:
			var cid: String = classes[(i + (0 if team == "blue" else 1)) % 4]
			var bot := BotSoldier.new()
			var nm := "%s·%s-%02d" % ["英" if team == "blue" else "德", str(CLASS_NAMES[cid]), i + 1]
			bot.setup_bot(team, nm, cid, world, fx, conquest.flags, nav, 1000 + i * 37 + (0 if team == "blue" else 500))
			bot.name = "Bot_%s_%d" % [team, i]
			add_child(bot)
			bot.add_to_group("soldiers")
			bot.set_meta("net_id", "bot:%s_%d" % [team, i])
			bot.died.connect(_on_bot_died.bind(bot))
			bot.cam.current = false
			var sp: Vector3 = spawns[i % spawns.size()]
			sp = VoxelGameplay.find_spawn(world, int(sp.x) + (i % 3) - 1, int(sp.z))
			var dir := Vector3(96.0, 0.0, 96.0) - sp
			bot.set_spawn(sp, atan2(-dir.x, -dir.z) + randf_range(-0.4, 0.4))
			bots.append(bot)


func _clear_tanks() -> void:
	for t in tanks:
		if is_instance_valid(t):
			t.queue_free()
	tanks.clear()
	_tank_respawns.clear()


func _spawn_tanks() -> void:
	if is_online:
		return
	for team in ["blue", "red"]:
		_spawn_tank(team)


func _spawn_tank(team: String) -> TankVehicle:
	## 动态出生点：取该队出生点列表第 1 个，外移 4m 并通过 find_spawn 落到安全地面（不硬编码旧坐标）。
	var t := TankVehicle.new()
	t.team = team
	t.display_name = "英军坦克" if team == "blue" else "德军坦克"
	t.world = world
	t.fx = fx
	t.nav = nav
	t.flags = conquest.flags
	t.game = self
	t.name = "Tank_%s_%d" % [team, tanks.size()]
	add_child(t)
	var sp := _team_vehicle_spawn(team)
	var dir := Vector3(96.0, 0.0, 96.0) - sp
	t.set_spawn(sp, atan2(-dir.x, -dir.z))
	t.set_ai(true)
	t.set_meta("spawn_pos", t.global_position)
	t.destroyed.connect(_on_tank_destroyed)
	tanks.append(t)
	_wf_stats["tank_spawned"] = int(_wf_stats["tank_spawned"]) + 1
	print("[WARFARE] tank spawned team=%s pos=(%.0f,%.0f,%.0f) ai=%s" % [team, sp.x, sp.y, sp.z, str(t.ai_active)])
	return t


func _team_first_spawn(team: String) -> Vector3:
	## 该队第 1 个出生点（地图/队伍自适应；无出生点时退回地图中心）。
	var spawns: Array = world.get_spawn_points(team)
	if spawns.size() > 0:
		return spawns[0]
	return Vector3(96.0, 20.0, 96.0)


func _team_vehicle_spawn(team: String) -> Vector3:
	## 坦克出生点：出生点外移 4-5m，选第一个高度与出生点一致（不在屋顶/坑里）的安全落点。
	var base := _team_first_spawn(team)
	var best := VoxelGameplay.find_spawn(world, int(base.x), int(base.z))
	for off_v in [Vector2(4, 4), Vector2(-4, 4), Vector2(4, -4), Vector2(-4, -4), Vector2(5, 0), Vector2(-5, 0), Vector2(0, 5), Vector2(0, -5), Vector2(4, 0), Vector2(-4, 0)]:
		var ov: Vector2 = off_v
		var p := VoxelGameplay.find_spawn(world, int(base.x + ov.x), int(base.z + ov.y))
		if absf(p.y - base.y) <= 2.5:
			return p
	return best


func _on_tank_destroyed(tank) -> void:
	if is_instance_valid(tank):
		var team := str(tank.team)
		var shells: int = tank.shells_fired
		var shots: int = tank.shots_fired
		_wf_stats["tank_destroyed"] = int(_wf_stats["tank_destroyed"]) + 1
		_wf_stats["tank_shells"] = int(_wf_stats["tank_shells"]) + shells
		_wf_stats["tank_shots"] = int(_wf_stats["tank_shots"]) + shots
		tanks.erase(tank)
		print("[WARFARE] tank destroyed team=%s shells=%d shots=%d t=%.1f" % [team, shells, shots, round_time])
		if not is_online and int(_tank_respawn_used.get(team, 0)) < _tank_respawn_limit:
			var delay := randf_range(20.0, 25.0)
			_tank_respawns.append({"team": team, "t": delay})
			print("[WARFARE] tank respawn scheduled team=%s in %.1fs" % [team, delay])
	_sync_killfeed("%s 被击毁" % ("英军坦克" if tank.team == "blue" else "德军坦克"), Color(1.0, 0.68, 0.35))
	_sync_announce("%s 被击毁！" % ("英军坦克" if tank.team == "blue" else "德军坦克"), Color(1.0, 0.68, 0.35))


func _clear_planes() -> void:
	for p in planes:
		if is_instance_valid(p):
			p.queue_free()
	planes.clear()
	_plane_respawns.clear()
	for n in _airfield_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_airfield_nodes.clear()


func _spawn_planes() -> void:
	if is_online:
		return
	for team in ["blue", "red"]:
		_spawn_plane(team)


func _spawn_plane(team: String) -> PlaneVehicle:
	var pl := PlaneVehicle.new()
	pl.team = team
	pl.display_name = "英军战斗机" if team == "blue" else "德军战斗机"
	pl.world = world
	pl.fx = fx
	pl.game = self
	pl.name = "Plane_%s_%d" % [team, planes.size()]
	add_child(pl)
	var home0 := _team_first_spawn(team)
	var home := VoxelGameplay.find_spawn(world, int(home0.x), int(home0.z))
	var pos := home + Vector3(0.0, 30.0, 0.0)
	pl.set_spawn(pos, 0.0, home)
	pl.set_ai(true)
	pl.set_meta("spawn_pos", pos)
	pl.destroyed.connect(_on_plane_destroyed)
	planes.append(pl)
	_build_airfield_marker(team, home)
	_wf_stats["plane_spawned"] = int(_wf_stats["plane_spawned"]) + 1
	print("[WARFARE] plane spawned team=%s pos=(%.0f,%.0f,%.0f) home=(%.0f,%.0f,%.0f)" % [team, pos.x, pos.y, pos.z, home.x, home.y, home.z])
	return pl


func _build_airfield_marker(team: String, pos: Vector3) -> void:
	## 基地停机坪标记：木铺板 + 队色旗 + 沙袋 + Label3D 提示；玩家站在停机坪上按互动键即可登机。
	for n in _airfield_nodes:
		if is_instance_valid(n) and str(n.get_meta("team", "")) == team:
			return
	var n := Node3D.new()
	n.name = "Airfield_" + team
	n.set_meta("team", team)
	add_child(n)
	n.global_position = Vector3(pos.x, pos.y - 1.0, pos.z)
	var tc: Color = Color(0.22, 0.44, 0.86) if team == "blue" else Color(0.84, 0.24, 0.18)
	var wood := Color(0.44, 0.34, 0.22)
	var canvas := Color(0.80, 0.76, 0.62)
	for ix in range(-2, 3):
		for iz in range(-2, 3):
			if (ix + iz) % 2 != 0:
				continue
			AIVehicleUtils.add_box(n, Vector3(1.9, 0.1, 1.9), Vector3(float(ix) * 2.0, 0.05, float(iz) * 2.0), wood, 0.9, 0.0)
	AIVehicleUtils.add_box(n, Vector3(0.16, 4.4, 0.16), Vector3(2.8, 2.2, -2.8), wood, 0.9, 0.0)
	AIVehicleUtils.add_box(n, Vector3(1.4, 0.85, 0.08), Vector3(3.55, 3.8, -2.8), tc, 0.8, 0.0)
	AIVehicleUtils.add_box(n, Vector3(3.4, 0.6, 0.5), Vector3(-3.2, 0.3, 2.9), canvas, 0.95, 0.0)
	AIVehicleUtils.add_box(n, Vector3(2.2, 0.6, 0.5), Vector3(3.1, 0.3, 2.9), canvas, 0.95, 0.0)
	var lbl := Label3D.new()
	lbl.text = "英军机场 · 互动登机" if team == "blue" else "德军机场 · 互动登机"
	lbl.font_size = 64
	lbl.pixel_size = 0.013
	lbl.position = Vector3(0.0, 3.2, 0.0)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = tc.lightened(0.35)
	lbl.outline_size = 18
	lbl.outline_modulate = Color(0.04, 0.05, 0.06)
	lbl.shaded = false
	lbl.no_depth_test = true
	n.add_child(lbl)
	_airfield_nodes.append(n)


func _on_plane_destroyed(plane) -> void:
	if not is_instance_valid(plane):
		return
	var team := str(plane.team)
	var tname := "英军战斗机" if team == "blue" else "德军战斗机"
	_wf_stats["plane_destroyed"] = int(_wf_stats["plane_destroyed"]) + 1
	_wf_stats["plane_shots"] = int(_wf_stats["plane_shots"]) + plane.shots_fired
	_wf_stats["plane_bombs"] = int(_wf_stats["plane_bombs"]) + plane.bombs_dropped
	print("[WARFARE] plane destroyed team=%s shots=%d bombs=%d t=%.1f" % [team, plane.shots_fired, plane.bombs_dropped, round_time])
	if not _plane_respawns.any(func(it): return it["plane"] == plane):
		_plane_respawns.append({"plane": plane, "t": randf_range(26.0, 29.0)})
	_sync_killfeed("%s 被击毁" % tname, Color(1.0, 0.7, 0.4))
	_sync_announce("%s 被击落！" % tname, Color(1.0, 0.7, 0.4))


func _respawn_plane(plane) -> void:
	if plane == null or not is_instance_valid(plane):
		return
	var team := str(plane.team)
	var home0 := _team_first_spawn(team)
	var home := VoxelGameplay.find_spawn(world, int(home0.x), int(home0.z))
	var pos := home + Vector3(0.0, 30.0, 0.0)
	plane.set_spawn(pos, 0.0, home)
	plane.set_ai(true)
	plane.set_meta("spawn_pos", pos)
	print("[WARFARE] plane respawned team=%s pos=(%.0f,%.0f,%.0f) t=%.1f" % [team, pos.x, pos.y, pos.z, round_time])


func _on_player_interact() -> void:
	if state != "playing" or not _in_match or player == null or not player.alive:
		return
	if player.in_vehicle != null:
		return
	var best: TankVehicle = null
	var best_d := 5.0
	for t in tanks:
		if is_instance_valid(t) and t.alive and t.can_enter(player):
			var d := player.global_position.distance_to(t.global_position)
			if d < best_d:
				best_d = d
				best = t
	if best != null:
		best.enter(player)
		announcement = {"text": "已进入坦克 — 开火=主炮 · 瞄准键=机枪 · 互动=下车", "color": Color(1.0, 0.86, 0.55), "t": 0.0}
		return
	# 登机：靠近飞机本体，或站在己方机场停机坪上按互动键
	for plv in planes:
		if not is_instance_valid(plv) or not plv.alive or not plv.can_enter(player) or str(plv.team) != str(player.team):
			continue
		var d2: float = player.global_position.distance_to(plv.global_position)
		var d_home: float = Vector2(player.global_position.x - plv.home_point.x, player.global_position.z - plv.home_point.z).length()
		if d2 < 9.0 or d_home < 11.0:
			plv.enter(player)
			announcement = {"text": "已登机 — W/S 俯冲/拉升 · A/D 转向 · 开火=机枪 · F 视角 · X 换座 · 互动=跳伞", "color": Color(1.0, 0.86, 0.55), "t": 0.0}
			return


func _build_spawn_options(team: String) -> Array:
	var out: Array = []
	var bases: Array = world.get_spawn_points(team)
	if bases.size() > 0:
		var best: Vector3 = bases[0]
		var best_score := -1.0
		for sp in bases:
			var md := 1.0e9
			for f in conquest.flags:
				if f.owner_team != team:
					md = minf(md, Vector2(sp.x - f.center.x, sp.z - f.center.z).length())
			if md > best_score:
				best_score = md
				best = sp
		out.append({"name": "大本营 · 后方", "pos": best})
	for f in conquest.flags:
		if f.owner_team == team:
			var sp2 := VoxelGameplay.find_spawn(world, int(f.center.x) + 2, int(f.center.z) + 3)
			out.append({"name": "据点 %s · %s" % [f.flag_id, f.label], "pos": sp2})
	return out


func _flags_info() -> Array:
	var arr: Array = []
	for f in conquest.flags:
		arr.append({"id": f.flag_id, "label": f.label, "owner": f.owner_team, "cap_team": f.cap_team, "cap_progress": f.cap_progress, "contested": f.contested})
	return arr


func _open_deploy(reason: String) -> void:
	if not _in_match:
		return
	spawn_options = _build_spawn_options(local_team)
	if spawn_options.is_empty():
		var bases: Array = world.get_spawn_points(local_team)
		spawn_options = [{"name": "大本营", "pos": bases[0] if bases.size() > 0 else Vector3(118.0, 16.0, 157.0)}]
	selected_spawn_idx = clampi(selected_spawn_idx, 0, spawn_options.size() - 1)
	state = "deploy"
	hud.visible = false
	touch_ui.set_active(false)
	weapon_view.visible = false
	player.control_enabled = false
	player.set_mouse_capture(false)
	if not touch_mode:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	deploy_ui.open(spawn_options, selected_class, selected_primary, reason, stats_local, _flags_info(), conquest.tickets.duplicate(), local_team)
	_show_deploy_cam()


func _show_deploy_cam() -> void:
	if spawn_options.is_empty():
		return
	var idx := clampi(selected_spawn_idx, 0, spawn_options.size() - 1)
	var pos: Vector3 = spawn_options[idx]["pos"]
	deploy_cam.global_position = pos + Vector3(11.0, 19.0, 13.0)
	deploy_cam.look_at(pos + Vector3(0.0, 1.2, 0.0), Vector3.UP)
	deploy_cam.current = true
	if player != null:
		player.cam.current = false


func _on_spawn_selected(idx: int) -> void:
	selected_spawn_idx = clampi(idx, 0, maxi(spawn_options.size() - 1, 0))
	if state == "deploy":
		_show_deploy_cam()


func _on_deploy_requested(spawn_idx: int, class_id: String, primary_id: String) -> void:
	selected_class = class_id
	selected_primary = primary_id
	selected_spawn_idx = clampi(spawn_idx, 0, maxi(spawn_options.size() - 1, 0))
	_deploy_local()


func _deploy_local() -> void:
	if spawn_options.is_empty() or player == null:
		return
	var opt: Dictionary = spawn_options[clampi(selected_spawn_idx, 0, spawn_options.size() - 1)]
	var pos: Vector3 = opt["pos"]
	player.team = local_team
	player.display_name = _local_name()
	player.class_id = selected_class
	player.is_bot = false
	player.touch_mode = touch_mode
	player.touch_ui = touch_ui
	var special := str(CLASS_SPECIAL.get(selected_class, ""))
	var gadget := str(CLASS_GADGET.get(selected_class, ""))
	if weapon_ctrl != null:
		weapon_ctrl.set_loadout(selected_primary, special, gadget)
	var dir := Vector3(96.0, 0.0, 96.0) - pos
	var yaw := atan2(-dir.x, -dir.z)
	player.control_enabled = true
	player.set_spawn(pos, yaw)
	player.cam.current = true
	deploy_cam.current = false
	weapon_view.visible = true
	deploy_ui.visible = false
	hud.visible = true
	touch_ui.set_active(touch_mode)
	if not touch_mode:
		player.set_mouse_capture(true)
	state = "playing"
	_respawn_delay = -1.0
	Sfx.play("respawn", 1.0, -5.0)
	announcement = {"text": "已部署 — 占领据点，消耗敌方兵力票！", "color": Color(0.95, 0.97, 0.98), "t": 0.0}
	if is_online and not is_host and net != null:
		net.send_spawn(pos, selected_class, selected_primary)
		net.send_state(player.global_position, player.yaw, player.pitch, player.velocity)


# ===================================================================== 战斗事件
func _on_player_damaged(amount: float, _from: Vector3) -> void:
	hud.on_damage(amount)


func _on_hit_confirmed(_killed: bool, _headshot: bool) -> void:
	if player != null:
		stats_local["kills"] = player.kills


func _handle_kill(victim, attacker) -> void:
	if victim == null or not is_instance_valid(victim):
		return
	if victim != player:
		victim.deaths += 1
	var wid := str(victim.last_hit_weapon)
	var cmb := false
	var atk_ok: bool = attacker != null and is_instance_valid(attacker) and attacker != victim and (attacker is BattlePlayer or attacker is SoldierGhost or (attacker is Node3D and attacker.is_in_group("vehicles")))
	if atk_ok and str(attacker.get("team")) != str(victim.get("team")):
		cmb = true
		if "kills" in attacker:
			attacker.kills += 1
		conquest.register_kill(str(attacker.get("team")), str(victim.get("team")))
		var wn := _weapon_display_name(wid)
		var head_txt := " · 爆头" if victim.killed_by_headshot else ""
		var col: Color = BtnKit.COL_BLUE.lightened(0.3) if str(attacker.get("team")) == "blue" else BtnKit.COL_RED.lightened(0.3)
		var aname := str(attacker.get("display_name")) if attacker.get("display_name") != null else "载具"
		_sync_killfeed("%s  [%s]  %s%s" % [aname, wn, victim.display_name, head_txt], col)
	else:
		_sync_killfeed("%s 阵亡" % victim.display_name, Color(0.82, 0.84, 0.88))
	if player != null:
		stats_local["kills"] = player.kills
		stats_local["deaths"] = player.deaths
		stats_local["captures"] = player.captures


func _on_player_died(attacker) -> void:
	if not _in_match:
		return
	player.deaths += 1
	_handle_kill(player, attacker)
	player.set_mouse_capture(false)
	player.control_enabled = false
	touch_ui.set_active(false)
	weapon_view.visible = false
	hud.visible = true
	_respawn_delay = 1.4


func _on_bot_died(attacker, bot) -> void:
	if not _in_match:
		return
	_handle_kill(bot, attacker)
	_pending_respawns.append({"bot": bot, "t": randf_range(3.0, 5.5)})


func _respawn_bot(bot) -> void:
	if bot == null or not is_instance_valid(bot) or not _in_match:
		return
	var opts := _build_spawn_options(bot.team)
	if opts.is_empty():
		var bases: Array = world.get_spawn_points(bot.team)
		opts = [{"pos": bases[0] if bases.size() > 0 else Vector3(118.0, 16.0, 157.0)}]
	var opt: Dictionary = opts[randi() % opts.size()]
	var base_pos: Vector3 = opt["pos"]
	var pos := VoxelGameplay.find_spawn(world, int(base_pos.x) + randi_range(-2, 2), int(base_pos.z) + randi_range(-2, 2))
	var dir := Vector3(96.0, 0.0, 96.0) - pos
	bot.reset_ai()
	bot.set_spawn(pos, atan2(-dir.x, -dir.z) + randf_range(-0.5, 0.5))


func _on_flag_changed(flag: FlagPoint, _old_owner: String, new_owner: String) -> void:
	var tname := "英军" if new_owner == "blue" else ("德军" if new_owner == "red" else "中立")
	var col: Color = BtnKit.COL_BLUE if new_owner == "blue" else (BtnKit.COL_RED if new_owner == "red" else Color(0.85, 0.85, 0.85))
	_sync_announce("%s 占领了据点 %s · %s" % [tname, flag.flag_id, flag.label], col.lightened(0.25))
	_sync_killfeed("%s 占领据点 %s · %s" % [tname, flag.flag_id, flag.label], col.lightened(0.25))
	Sfx.play("capture_done" if new_owner == local_team else "enemy_capture", 1.0, -4.0)
	if new_owner != "neutral":
		for s in get_tree().get_nodes_in_group("soldiers"):
			if s != null and is_instance_valid(s) and s.alive and s.team == new_owner and flag.is_inside(s.global_position):
				s.captures += 1
				if s == player:
					stats_local["captures"] = player.captures
					_sync_announce("你协助占领了据点 %s · %s！" % [flag.flag_id, flag.label], col.lightened(0.35))


func _on_capture_tick(flag: FlagPoint, _team: String) -> void:
	if player != null and player.alive:
		var d := Vector2(flag.center.x - player.global_position.x, flag.center.z - player.global_position.z).length()
		if d < 24.0:
			Sfx.play("capture_tick", 1.0, -13.0)


func _on_tickets_changed(_b: float, _r: float) -> void:
	pass


func _on_round_ended(winner: String) -> void:
	_end_match(winner)


func _end_match(winner: String) -> void:
	if state == "result":
		return
	if state == "behemoth_intro":
		if behemoth_intro_ui != null:
			behemoth_intro_ui.stop()
		if behemoth_cam != null:
			behemoth_cam.current = false
		Sfx.stop_loop("tank_engine")
	state = "result"
	get_tree().paused = false
	conquest.running = false
	if player != null:
		player.control_enabled = false
		player.set_mouse_capture(false)
	touch_ui.set_active(false)
	weapon_view.visible = false
	hud.visible = false
	Sfx.stop_loop("amb_battle")
	Sfx.play("victory" if winner == local_team else "defeat", 1.0, -2.0)
	var counts := conquest.team_flag_counts()
	overlay_ui.show_result(winner, local_team, stats_local, conquest.tickets.duplicate(), round_time, int(counts["blue"]), int(counts["red"]))
	if is_online and is_host and net != null:
		net.broadcast_round_end(winner, conquest.tickets.duplicate(), round_time, int(counts["blue"]), int(counts["red"]))


func add_killfeed(text: String, color: Color) -> void:
	killfeed.append({"text": text, "color": color, "t": 0.0})
	while killfeed.size() > 10:
		killfeed.pop_front()


# ===================================================================== 暂停 / 设置 / 流程
func _on_pause_requested() -> void:
	if state != "playing":
		return
	state = "paused"
	player.control_enabled = false
	player.set_mouse_capture(false)
	touch_ui.set_active(false)
	weapon_view.visible = false
	hud.visible = false
	overlay_ui.show_pause()
	get_tree().paused = true


func _resume_from_pause() -> void:
	if state != "paused":
		return
	get_tree().paused = false
	overlay_ui.hide_panel()
	state = "playing"
	hud.visible = true
	weapon_view.visible = true
	player.control_enabled = true
	touch_ui.set_active(touch_mode)
	if not touch_mode and player != null:
		player.set_mouse_capture(true)


func _on_restart_match() -> void:
	if is_online and not is_host:
		if net != null:
			net.request_restart()
		return
	get_tree().paused = false
	overlay_ui.hide_panel()
	if is_online and is_host:
		if net != null:
			net.broadcast_restart()
	_start_match()


func _on_back_to_menu() -> void:
	get_tree().paused = false
	overlay_ui.hide_panel()
	_enter_menu()


func _unhandled_input(event: InputEvent) -> void:
	if state == "intro":
		var skip := false
		if event is InputEventKey and event.pressed and not event.echo:
			skip = true
		elif event is InputEventMouseButton and event.pressed:
			skip = true
		elif event is InputEventScreenTouch and event.pressed:
			skip = true
		if skip and _intro_t > 0.45:
			get_viewport().set_input_as_handled()
			_finish_intro()
		return
	if state == "behemoth_intro":
		var skip2 := false
		if event is InputEventKey and event.pressed and not event.echo:
			skip2 = true
		elif event is InputEventMouseButton and event.pressed:
			skip2 = true
		elif event is InputEventScreenTouch and event.pressed:
			skip2 = true
		if skip2 and _behemoth_intro_t > 0.45:
			get_viewport().set_input_as_handled()
			_finish_behemoth_intro()
		return
	if event.is_action_pressed("pause") and not event.is_echo():
		if state == "playing":
			get_viewport().set_input_as_handled()
			_on_pause_requested()
		elif state == "paused" and overlay_ui.visible:
			get_viewport().set_input_as_handled()
			_resume_from_pause()


# ===================================================================== 帧更新
func _physics_process(delta: float) -> void:
	if state == "playing" and _in_match and not (is_online and not is_host):
		conquest.tick(delta, get_tree().get_nodes_in_group("soldiers"))


func _process(delta: float) -> void:
	var qcam := get_viewport().get_camera_3d()
	if qcam != null and absf(qcam.far - _cam_far) > 0.5:
		qcam.far = _cam_far
	if state == "intro":
		_update_intro(delta)
		return
	if net != null:
		net.tick(delta)
	if touch_ui != null and player != null and is_instance_valid(player):
		touch_ui.vehicle_mode = player.in_vehicle != null and is_instance_valid(player.in_vehicle)
	if state == "behemoth_intro":
		_update_behemoth_intro(delta)
		return
	if state == "menu":
		_fly_t += delta
		var c := Vector3(118.0, 17.0, 110.0)
		var ang := _fly_t * 0.05 + 0.7
		fly_cam.global_position = c + Vector3(cos(ang) * 56.0, 25.0 + sin(_fly_t * 0.1) * 3.0, sin(ang) * 56.0)
		fly_cam.look_at(c + Vector3(0.0, 2.5, 0.0), Vector3.UP)
	if not announcement.is_empty():
		announcement["t"] = float(announcement.get("t", 0.0)) + delta
		if float(announcement["t"]) > 4.0:
			announcement = {}
	for e in killfeed:
		e["t"] = float(e.get("t", 0.0)) + delta
	while killfeed.size() > 0 and float(killfeed[0].get("t", 0.0)) > 9.0:
		killfeed.pop_front()
	if _game_shot != "" and not _shot_taken:
		if state == _shot_state:
			if _shot_frames > 0:
				_shot_elapsed += 1.0
			else:
				_shot_elapsed += delta
			if _shot_elapsed >= _game_shot_at:
				_shot_taken = true
				_save_game_shot()
	if _flow_test:
		_flow_test_step(delta)
	if state == "paused" or state == "result":
		return
	if _respawn_delay > 0.0:
		_respawn_delay -= delta
		if _respawn_delay <= 0.0:
			_respawn_delay = -1.0
			if _in_match and state == "playing":
				_open_deploy("阵亡")
	if state == "playing" and _in_match:
		round_time += delta
		_update_warfare(delta)
		for i in range(_pending_respawns.size() - 1, -1, -1):
			var item: Dictionary = _pending_respawns[i]
			item["t"] = float(item["t"]) - delta
			if float(item["t"]) <= 0.0:
				_pending_respawns.remove_at(i)
				_respawn_bot(item["bot"])
		if _nettest_hit and not _nettest_hit_done and is_online and not is_host and round_time > 1.2 and player != null and player.alive:
			for s in get_tree().get_nodes_in_group("soldiers"):
				if s is SoldierGhost and s.alive and s.spawned and s.team != local_team and str(s.get_meta("net_id", "")).begins_with("bot:"):
					_nettest_hit_done = true
					print("[NETTEST] client hit -> ", s.get_meta("net_id"), " pos=", s.global_position)
					s.take_damage(999.0, player, "ar_ak", s.global_position + Vector3(0.0, 1.2, 0.0), false)
					break
		if _autotest_seconds > 0.0:
			_test_t += delta
			if _test_t >= _autotest_seconds:
				_finish_autotest()
	# 自动测试：若玩家阵亡进入部署界面，自动重新部署
	if _autotest_seconds > 0.0 and state == "deploy" and _test_t > 0.1 and deploy_ui.visible:
		_deploy_local()


func _save_game_shot() -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(_game_shot)
	print("[Game] SHOT ", _game_shot, " err=", err, " size=", img.get_size())
	get_tree().quit()


func _finish_autotest() -> void:
	_wf_test_secs = _test_t
	_autotest_seconds = 0.0
	var alive_bots := 0
	for b in bots:
		if is_instance_valid(b) and b.alive and b.spawned:
			alive_bots += 1
	var bi := int(ceil(float(conquest.tickets["blue"])))
	var ri := int(ceil(float(conquest.tickets["red"])))
	var fc: Dictionary = conquest.team_flag_counts()
	var summary := "[AUTOTEST] t=%.1f state=%s tickets=blue:%d red:%d flags=blue:%d red:%d neutral:%d bots=%d alive_bots=%d kills=%d deaths=%d captures=%d" % [
		_test_t, state, bi, ri, int(fc["blue"]), int(fc["red"]), int(fc["neutral"]),
		bots.size(), alive_bots, int(stats_local.get("kills", 0)), int(stats_local.get("deaths", 0)), int(stats_local.get("captures", 0))]
	print(summary)
	var tk := 0
	var td := 0
	for b in bots:
		if is_instance_valid(b):
			tk += b.kills
			td += b.deaths
	print("[AUTOTEST] bot_kills=%d bot_deaths=%d killfeed=%d" % [tk, td, killfeed.size()])
	for b in bots:
		if is_instance_valid(b):
			var tf: String = b.target_flag.flag_id if b.target_flag != null else "-"
			print("[BOT] %s alive=%s pos=(%.0f,%.0f,%.0f) fsm=%s target=%s K=%d D=%d path=%d/%d has_enemy=%s" % [b.display_name, str(b.alive), b.global_position.x, b.global_position.y, b.global_position.z, b.fsm, tf, b.kills, b.deaths, b._path_idx, b._path.size(), str(b._enemy != null)])
	var min_d := 999.0
	for a in bots:
		if a == null or not is_instance_valid(a) or not a.alive or not a.spawned:
			continue
		for b in bots:
			if b == a or b == null or not is_instance_valid(b) or not b.alive or not b.spawned:
				continue
			var dd := Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z).length()
			if dd < min_d:
				min_d = dd
	print("[AUTOTEST] min_bot_dist=%.2fm" % min_d)
	var ghosts := 0
	for s in get_tree().get_nodes_in_group("soldiers"):
		if s is SoldierGhost and is_instance_valid(s):
			ghosts += 1
	print("[AUTOTEST] state=%s online=%s host=%s ghosts=%d" % [state, str(is_online), str(is_host), ghosts])
	for s in get_tree().get_nodes_in_group("soldiers"):
		if s is SoldierGhost:
			print("[NETTEST] ghost net_id=%s team=%s alive=%s spawned=%s pos=%s hp=%.0f K=%d D=%d C=%d" % [s.net_id, s.team, str(s.alive), str(s.spawned), str(s.global_position), s.health, s.kills, s.deaths, s.captures])
	var ok := _in_match and (bots.size() > 0 or ghosts > 0 or state == "deploy") and ((round_time > 0.4 or not conquest.running) or state == "deploy" or state == "result")
	ok = _print_warfare_summary(ok)
	print("[AUTOTEST] ", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)


# ===================================================================== 联机（ENet 房间骨架）
func _create_server(port: int) -> int:
	if peer != null:
		peer.close()
		peer = null
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_server(port, 8)
	if err != OK:
		peer = null
		return err
	multiplayer.multiplayer_peer = peer
	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	print("[Net] 服务器已启动，端口 ", port, " 本机 IP: ", _local_ip())
	return OK


func _join_server(ip: String, port: int) -> int:
	if peer != null:
		peer.close()
		peer = null
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, port)
	if err != OK:
		peer = null
		return err
	multiplayer.multiplayer_peer = peer
	if not multiplayer.connected_to_server.is_connected(_on_connected_to_server):
		multiplayer.connected_to_server.connect(_on_connected_to_server)
		multiplayer.connection_failed.connect(_on_connection_failed)
		multiplayer.server_disconnected.connect(_on_server_disconnected)
	return OK


func _on_peer_connected(id: int) -> void:
	print("[Net] peer connected: ", id)
	add_killfeed("玩家 #%d 加入了房间" % id, Color(0.7, 0.9, 1.0))


func _on_peer_disconnected(id: int) -> void:
	print("[Net] peer disconnected: ", id)


func _on_connected_to_server() -> void:
	print("[Net] connected to server")
	if menu_ui != null:
		menu_ui.set_msg("已连接到主机")


func _on_connection_failed() -> void:
	print("[Net] connection failed")
	if menu_ui != null:
		menu_ui.set_msg("连接失败：检查 IP / 端口 / 是否同一局域网")


func _on_server_disconnected() -> void:
	print("[Net] server disconnected")
	if state == "playing" or state == "paused":
		_enter_menu()

func _flow_test_step(delta: float) -> void:
	if state == "paused" or state == "result":
		return
	if state != "playing":
		return
	_flow_t += delta
	if _flow_step == 0 and _flow_t > 1.0:
		_flow_step = 1
		_on_pause_requested()
		var ok1: bool = state == "paused" and get_tree().paused and overlay_ui.visible
		print("[FLOW_TEST] pause: state=%s paused=%s overlay=%s -> %s" % [state, str(get_tree().paused), str(overlay_ui.visible), "PASS" if ok1 else "FAIL"])
		_resume_from_pause()
		var ok2: bool = state == "playing" and not get_tree().paused and player.control_enabled
		print("[FLOW_TEST] resume: state=%s paused=%s control=%s -> %s" % [state, str(get_tree().paused), str(player.control_enabled), "PASS" if ok2 else "FAIL"])
		if not (ok1 and ok2):
			get_tree().quit(1)
	elif _flow_step == 1 and _flow_t > 2.2:
		_flow_step = 2
		_end_match("blue")
		var ok3: bool = state == "result" and overlay_ui.visible
		print("[FLOW_TEST] result: state=%s overlay=%s -> %s" % [state, str(overlay_ui.visible), "PASS" if ok3 else "FAIL"])
		print("[FLOW_TEST] ", "PASS" if ok3 else "FAIL")
		get_tree().quit(0 if ok3 else 1)


# ===================================================================== 联机回调（NetSync 调用）
func _sync_killfeed(text: String, color: Color) -> void:
	add_killfeed(text, color)
	if is_online and is_host and net != null:
		net.broadcast_killfeed(text, color)


func _sync_announce(text: String, color: Color) -> void:
	announcement = {"text": text, "color": color, "t": 0.0}
	if is_online and is_host and net != null:
		net.broadcast_announce(text, color)


func _clear_ghosts() -> void:
	for s in get_tree().get_nodes_in_group("soldiers"):
		if s is SoldierGhost and is_instance_valid(s):
			s.queue_free()


func _find_soldier_by_net(nid: String):
	for s in get_tree().get_nodes_in_group("soldiers"):
		if s != null and is_instance_valid(s) and s.has_meta("net_id") and str(s.get_meta("net_id")) == nid:
			return s
	return null


func _peer_team_assign(id: int) -> String:
	if net._peer_team.has(id):
		return str(net._peer_team[id])
	var cb := 1 if local_team == "blue" else 0
	var cr := 1 if local_team == "red" else 0
	for k in net._peer_team.keys():
		if str(net._peer_team[k]) == "blue":
			cb += 1
		else:
			cr += 1
	var t := "blue" if cb <= cr else "red"
	net._peer_team[id] = t
	return t


func net_explosion(pos: Vector3, radius: float) -> void:
	if net == null or not net.is_active():
		return
	if is_host:
		net.broadcast_explosion(pos, radius)
	else:
		net.send_explosion(pos, radius)


func net_request_hit(target_id: String, dmg: float, weapon_id: String, hit_pos: Vector3, is_head: bool) -> void:
	if is_online and not is_host and net != null:
		net.send_hit(target_id, dmg, weapon_id, hit_pos, is_head)


func net_on_client_hello(id: int, p_name: String, p_class: String, p_primary: String) -> void:
	if not is_host or net == null:
		return
	var team := _peer_team_assign(id)
	var nid := "peer:%d" % id
	var g = _find_soldier_by_net(nid)
	if g == null:
		g = SoldierGhost.new()
		add_child(g)
		g.setup_ghost(nid, team, p_name, p_class, false, true)
		g.set_meta("net_id", nid)
		g.add_to_group("soldiers")
		g.ghost_died.connect(_on_ghost_died)
	else:
		g.team = team
		g.display_name = p_name
		g.class_id = p_class
	_sync_killfeed("玩家 %s 加入了战斗（%s）" % [p_name, "英军" if team == "blue" else "德军"], Color(0.72, 0.88, 1.0))
	net.send_welcome(id, team, bots_per_team)
	net.match_t = NetSync.MATCH_INTERVAL


func net_on_peer_left(id: int) -> void:
	if not is_host:
		return
	var nid := "peer:%d" % id
	var g = _find_soldier_by_net(nid)
	if g != null and is_instance_valid(g):
		_sync_killfeed("%s 离开了战斗" % g.display_name, Color(0.82, 0.84, 0.88))
		g.queue_free()
	if net != null:
		net._peer_team.erase(id)


func net_on_client_spawn(id: int, pos: Vector3, class_id: String, primary_id: String) -> void:
	if not is_host:
		return
	var g = _find_soldier_by_net("peer:%d" % id)
	if g == null:
		return
	g.class_id = class_id
	g.alive = true
	g.spawned = true
	g.health = g.max_health
	g.global_position = pos
	g.velocity = Vector3.ZERO
	g.last_hit_weapon = ""
	g.last_hit_by = null
	g.killed_by_headshot = false


func net_on_client_state(id: int, pos: Vector3, yaw_v: float, pitch_v: float, vel: Vector3) -> void:
	if not is_host:
		return
	var g = _find_soldier_by_net("peer:%d" % id)
	if g != null and g.alive and g.spawned:
		g.global_position = pos
		g.yaw = yaw_v
		g.pitch = pitch_v
		g.velocity = vel


func net_on_client_hit(peer_id: int, target_id: String, dmg: float, weapon_id: String, hit_pos: Vector3, is_head: bool) -> void:
	if not is_host:
		return
	var attacker = _find_soldier_by_net("peer:%d" % peer_id)
	if attacker == null or not is_instance_valid(attacker):
		return
	var target = _find_soldier_by_net(target_id)
	if target == null or target == attacker or not target.alive:
		return
	var was_alive: bool = target.alive
	target.take_damage(clampf(dmg, 0.0, 400.0), attacker, weapon_id, hit_pos, is_head)
	var killed: bool = was_alive and not target.alive
	if net != null:
		net.send_hit_ack(peer_id, killed, is_head)


func net_on_client_explosion(peer_id: int, pos: Vector3, radius: float) -> void:
	if not is_host:
		return
	if fx != null:
		fx.spawn_explosion(pos, radius, world, true, true)
	if net != null:
		net.broadcast_explosion(pos, radius, peer_id)


func _on_ghost_died(attacker, ghost) -> void:
	if not is_host:
		return
	ghost.deaths += 1
	_handle_kill(ghost, attacker)
	if ghost.net_id.begins_with("peer:"):
		var pid := int(ghost.net_id.trim_prefix("peer:"))
		if pid != 1 and net != null:
			var wn := "阵亡"
			if WeaponDB.has_weapon(ghost.last_hit_weapon):
				wn = str(WeaponDB.get_weapon(ghost.last_hit_weapon).get("name", ghost.last_hit_weapon))
			elif ghost.last_hit_weapon == "melee":
				wn = "近战"
			elif ghost.last_hit_weapon == "grenade":
				wn = "手雷"
			var kn := "敌人"
			if attacker != null and is_instance_valid(attacker):
				kn = str(attacker.display_name)
			net.send_you_died(pid, kn, wn)


func net_broadcast_snapshot() -> void:
	if not is_host or net == null:
		return
	var arr: Array = []
	for s in get_tree().get_nodes_in_group("soldiers"):
		if s == null or not is_instance_valid(s) or not s.has_meta("net_id"):
			continue
		arr.append([str(s.get_meta("net_id")), s.team, s.display_name, s.class_id, s.alive, s.spawned, s.global_position, s.yaw, s.pitch, s.kills, s.deaths, s.captures, s.health])
	if arr.size() > 0:
		net.rpc("cli_snapshot", arr)


func net_broadcast_match_state() -> void:
	if not is_host or net == null:
		return
	var fa: Array = []
	for f in conquest.flags:
		fa.append([f.flag_id, f.owner_team, f.cap_team, f.cap_progress, f.contested])
	net.rpc("cli_match_state", conquest.tickets.duplicate(), fa, round_time)


func net_send_local_state() -> void:
	if player == null or not player.alive or not player.spawned or state != "playing":
		return
	if net != null and is_online and not is_host:
		net.send_state(player.global_position, player.yaw, player.pitch, player.velocity)


func net_on_snapshot(payload: Array) -> void:
	if player == null or net == null:
		return
	var own_id: String = net.my_net_id
	for e in payload:
		if e.size() < 13:
			continue
		var id := str(e[0])
		var team := str(e[1])
		var nm := str(e[2])
		var cls := str(e[3])
		var alive_: bool = bool(e[4])
		var spawned_: bool = bool(e[5])
		var pos: Vector3 = e[6]
		var yw: float = float(e[7])
		var pt: float = float(e[8])
		var k: int = int(e[9])
		var d_: int = int(e[10])
		var c_: int = int(e[11])
		var hp: float = float(e[12])
		if id == own_id:
			stats_local["kills"] = k
			stats_local["deaths"] = d_
			stats_local["captures"] = c_
			player.kills = k
			player.captures = c_
			if player.alive and spawned_:
				if hp < player.health - 0.5:
					hud.on_damage(player.health - hp)
				player.health = hp
			elif not alive_ and player.alive:
				net_on_you_died("", "")
			continue
		var g = _find_soldier_by_net(id)
		if g == null:
			g = SoldierGhost.new()
			add_child(g)
			g.setup_ghost(id, team, nm, cls, id.begins_with("bot:"), false)
			g.set_meta("net_id", id)
			g.add_to_group("soldiers")
		g.team = team
		g.display_name = nm
		g.class_id = cls
		g.apply_state(pos, yw, pt, alive_, spawned_, hp, k, d_, c_)


func net_on_match_state(tickets: Dictionary, flags_arr: Array, rtime: float) -> void:
	if is_host:
		return
	conquest.tickets["blue"] = float(tickets.get("blue", 0.0))
	conquest.tickets["red"] = float(tickets.get("red", 0.0))
	for it in flags_arr:
		if it.size() < 5:
			continue
		var f: FlagPoint = conquest.get_flag(str(it[0]))
		if f != null:
			f.owner_team = str(it[1])
			f.cap_team = str(it[2])
			f.cap_progress = float(it[3])
			f.contested = bool(it[4])
			f._update_visual(true)
	round_time = rtime


func net_on_welcome(team: String, bots: int) -> void:
	if not is_online or is_host:
		return
	local_team = team
	bots_per_team = bots
	_client_begin_match()
	if _auto_deploy:
		_deploy_local()


func _client_begin_match() -> void:
	_in_match = true
	_no_intro = true
	get_tree().paused = false
	round_time = 0.0
	killfeed.clear()
	announcement = {}
	stats_local = {"kills": 0, "deaths": 0, "captures": 0}
	_clear_bots()
	_clear_tanks()
	_clear_ghosts()
	_clear_planes()
	_clear_behemoths()
	_tank_respawns.clear()
	_plane_respawns.clear()
	_tank_respawn_used = {"blue": 0, "red": 0}
	_behemoth_used = {"blue": false, "red": false}
	_behemoth_intro_done = false
	_behemoth_intro_behemoth = null
	_pending_remote_intro = null
	_wf_stats = {"tank_spawned": 0, "tank_destroyed": 0, "tank_moved_max": 0.0, "tank_shells": 0, "tank_shots": 0, "plane_spawned": 0, "plane_destroyed": 0, "plane_shots": 0, "plane_bombs": 0, "plane_moved_max": 0.0}
	conquest.reset_match()
	conquest.running = false
	_ensure_player()
	player.team = local_team
	player.display_name = _local_name()
	player.class_id = selected_class
	player.alive = false
	player.spawned = false
	player.control_enabled = false
	player.cam.current = false
	player.set_mouse_capture(false)
	player.set_meta("net_id", net.my_net_id)
	weapon_view.visible = false
	_hide_menus()
	hud.visible = false
	touch_ui.set_active(false)
	state = "deploy"
	deploy_cam.current = true
	if not touch_mode:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Sfx.stop_all()
	Sfx.start_loop("amb_wind", -13.0)
	Sfx.start_loop("amb_battle", -11.0)
	_open_deploy("menu")


func net_on_you_died(killer: String, weapon: String) -> void:
	if player == null or not player.alive:
		return
	player.alive = false
	player.velocity = Vector3.ZERO
	player.control_enabled = false
	player.set_mouse_capture(false)
	touch_ui.set_active(false)
	weapon_view.visible = false
	hud.visible = true
	player.deaths += 1
	stats_local["deaths"] = player.deaths
	_sync_announce("你被 %s 击杀 [%s]" % [killer if killer != "" else "敌军", weapon if weapon != "" else "火力"], Color(1.0, 0.55, 0.45))
	_respawn_delay = 1.4


func net_on_round_end(winner: String, tickets: Dictionary, rtime: float, bf: int, rf: int) -> void:
	if state == "result":
		return
	state = "result"
	get_tree().paused = false
	conquest.running = false
	if player != null:
		player.control_enabled = false
		player.set_mouse_capture(false)
	touch_ui.set_active(false)
	weapon_view.visible = false
	hud.visible = false
	Sfx.stop_loop("amb_battle")
	Sfx.play("victory" if winner == local_team else "defeat", 1.0, -2.0)
	overlay_ui.show_result(winner, local_team, stats_local, tickets, rtime, bf, rf)


func net_on_remote_explosion(pos: Vector3, radius: float) -> void:
	if fx != null:
		fx.spawn_explosion(pos, radius, world, true, true)


func net_on_restart() -> void:
	if is_host:
		return
	overlay_ui.hide_panel()
	_client_begin_match()
	if net != null:
		net.send_hello()


func net_on_hit_ack(killed: bool, head: bool) -> void:
	if killed and weapon_ctrl != null:
		weapon_ctrl.hit_confirm_time = 0.32
		weapon_ctrl.hit_confirm_kill = true
		weapon_ctrl.hit_confirm_head = head


func net_on_disconnected(msg: String) -> void:
	is_online = false
	is_host = false
	if net != null:
		net.close_peer()
	_clear_ghosts()
	_enter_menu()
	if menu_ui != null:
		menu_ui.set_msg(msg)

# ===================================================================== 战争巨兽 / AI 载具（坦克 · 飞机）
func _weapon_display_name(wid: String) -> String:
	if WeaponDB.has_weapon(wid):
		return str(WeaponDB.get_weapon(wid).get("name", wid))
	return str(WEAPON_EXTRA_NAMES.get(wid, wid if wid != "" else "火力"))


func _smooth01(x: float) -> float:
	var a := clampf(x, 0.0, 1.0)
	return a * a * (3.0 - 2.0 * a)


func _nearest_enemy_centroid(team: String) -> Vector3:
	var sum := Vector3.ZERO
	var n := 0
	for s in get_tree().get_nodes_in_group("soldiers"):
		if s == null or not is_instance_valid(s) or not s.alive or not s.spawned:
			continue
		if str(s.get("team")) == team:
			continue
		sum += s.global_position
		n += 1
	if n == 0:
		return Vector3(96.0, 0.0, 60.0)
	return sum / float(n)


func _update_warfare(delta: float) -> void:
	## 战斗中每帧维护：坦克/飞机重生、巨兽触发、联机巨兽状态同步、调试快测伤害。
	if _autotest_seconds > 0.0:
		_wf_move_t -= delta
		if _wf_move_t <= 0.0:
			_wf_move_t = 0.25
			for t in tanks:
				if is_instance_valid(t):
					var d0: float = t.global_position.distance_to(t.get_meta("spawn_pos", t.global_position))
					_wf_stats["tank_moved_max"] = maxf(float(_wf_stats["tank_moved_max"]), d0)
			for plv in planes:
				if is_instance_valid(plv):
					var d1: float = plv.global_position.distance_to(plv.get_meta("spawn_pos", plv.global_position))
					_wf_stats["plane_moved_max"] = maxf(float(_wf_stats["plane_moved_max"]), d1)
	for i in range(_tank_respawns.size() - 1, -1, -1):
		var item: Dictionary = _tank_respawns[i]
		item["t"] = float(item["t"]) - delta
		if float(item["t"]) <= 0.0:
			_tank_respawns.remove_at(i)
			var team := str(item["team"])
			_tank_respawn_used[team] = int(_tank_respawn_used.get(team, 0)) + 1
			_spawn_tank(team)
			_sync_announce("%s坦克重新部署！" % ("英军" if team == "blue" else "德军"), Color(1.0, 0.86, 0.55))
	for i in range(_plane_respawns.size() - 1, -1, -1):
		var it2: Dictionary = _plane_respawns[i]
		it2["t"] = float(it2["t"]) - delta
		if float(it2["t"]) <= 0.0:
			_plane_respawns.remove_at(i)
			_respawn_plane(it2["plane"])
	if not (is_online and not is_host):
		if _behemoth_fast and not _behemoth_fast_done and round_time >= 3.0:
			_behemoth_fast_done = true
			_trigger_behemoth("blue", false, Vector3.ZERO, false)
		for t in ["blue", "red"]:
			if bool(_behemoth_used.get(t, false)):
				continue
			var other := "red" if t == "blue" else "blue"
			var mine := float(conquest.tickets[t])
			var theirs := float(conquest.tickets[other])
			if mine <= 120.0 or (theirs - mine) >= 120.0:
				_trigger_behemoth(t, false, Vector3.ZERO, false)
				break
	if is_online and is_host and net != null and net.is_active():
		_behemoth_sync_t -= delta
		if _behemoth_sync_t <= 0.0:
			_behemoth_sync_t = 0.22
			var peers := multiplayer.get_peers()
			if peers.size() > 0:
				for bm in behemoths:
					if is_instance_valid(bm) and not bm.remote_mode:
						for p in peers:
							rpc_id(p, "cli_behemoth_state", str(bm.team), bm.global_position, bm._yaw, bm.health, bm.alive)
	if _pending_remote_intro != null and state == "playing" and is_instance_valid(_pending_remote_intro):
		var pbm = _pending_remote_intro
		_pending_remote_intro = null
		_begin_behemoth_intro(pbm)
	if _behemoth_fast and _autotest_seconds > 0.0 and not _warfare_debug_hit:
		for bm in behemoths:
			if is_instance_valid(bm) and bm.alive and bm.damage_taken <= 0.0 and round_time > 6.5:
				var before: float = bm.health
				bm.take_damage(180.0, player, "launcher_rpg", bm.global_position, false)
				_warfare_debug_hit = true
				print("[WARFARE] behemoth test damage: hp %.0f -> %.0f (taken=%.0f)" % [before, bm.health, bm.damage_taken])


func _trigger_behemoth(team: String, remote_only: bool = false, remote_pos: Vector3 = Vector3.ZERO, remote_immediate: bool = false) -> void:
	if bool(_behemoth_used.get(team, false)):
		return
	_behemoth_used[team] = true
	var bm := BehemothAirship.new()
	bm.team = team
	bm.display_name = "齐柏林飞艇 L30"
	bm.world = world
	bm.fx = fx
	bm.game = self
	bm.name = "Behemoth_" + team + ("_r" if remote_only else "")
	bm.remote_mode = remote_only
	add_child(bm)
	var start_pos := Vector3(-16.0, BehemothAirship.ALTITUDE, 96.0)
	var immediate := false
	if remote_only:
		start_pos = remote_pos
		immediate = remote_immediate
	elif _behemoth_fast and team == "blue":
		# 调试快触发：直接放到战场上空敌军最密集的方位（环线半径上），便于立即验证炮塔/投弹
		var focus := _nearest_enemy_centroid(team)
		var ang := atan2(focus.z - BehemothAirship.ORBIT_CENTER.y, focus.x - BehemothAirship.ORBIT_CENTER.x)
		start_pos = Vector3(BehemothAirship.ORBIT_CENTER.x + cos(ang) * BehemothAirship.ORBIT_R, BehemothAirship.ALTITUDE, BehemothAirship.ORBIT_CENTER.y + sin(ang) * BehemothAirship.ORBIT_R)
		immediate = true
	bm.set_spawn(start_pos, -PI * 0.5, immediate)
	behemoths.append(bm)
	if not remote_only:
		bm.destroyed.connect(_on_behemoth_destroyed)
		print("[WARFARE] behemoth spawned team=%s pos=(%.1f,%.1f,%.1f) fast=%s orbit_immediate=%s t=%.1f" % [team, start_pos.x, start_pos.y, start_pos.z, str(_behemoth_fast), str(immediate), round_time])
		if is_online and is_host and net != null and net.is_active():
			for p in multiplayer.get_peers():
				rpc_id(p, "cli_behemoth_event", team, start_pos, immediate)
		_begin_behemoth_intro(bm)
	else:
		print("[WARFARE] remote behemoth spawned team=%s pos=(%.1f,%.1f,%.1f)" % [team, start_pos.x, start_pos.y, start_pos.z])
		if state == "playing":
			_begin_behemoth_intro(bm)
		else:
			_pending_remote_intro = bm


func _begin_behemoth_intro(bm) -> void:
	## 巨兽出场动画：切到独立跟拍相机 + 冻结本地玩家输入/触屏/HUD + 播放 BehemothIntro 覆盖层。
	if state != "playing" or bm == null or not is_instance_valid(bm):
		return
	_behemoth_intro_behemoth = bm
	if "combat_enabled" in bm:
		bm.combat_enabled = false
	_behemoth_intro_team = str(bm.team)
	_behemoth_intro_t = 0.0
	_behemoth_intro_flags.clear()
	for e in BEHEMOTH_INTRO_EVENTS:
		_behemoth_intro_flags.append(false)
	state = "behemoth_intro"
	if player != null and is_instance_valid(player):
		player.control_enabled = false
		player.set_mouse_capture(false)
	touch_ui.set_active(false)
	weapon_view.visible = false
	hud.visible = false
	if not touch_mode:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if behemoth_cam != null:
		behemoth_cam.current = true
		_update_behemoth_cam(0.0)
	if behemoth_intro_ui != null:
		behemoth_intro_ui.start(str(bm.team), str(bm.display_name), str(bm.team) == local_team)
	Sfx.start_loop("tank_engine", -6.0)
	print("[WARFARE] behemoth intro start team=%s state=%s t=%.1f" % [_behemoth_intro_team, state, round_time])


func _update_behemoth_cam(t: float) -> void:
	var bm = _behemoth_intro_behemoth
	if behemoth_cam == null or bm == null or not is_instance_valid(bm):
		return
	var ship: Vector3 = bm.global_position
	var fwd: Vector3 = bm.global_transform.basis * Vector3(0.0, 0.0, -1.0)
	fwd.y = 0.0
	if fwd.length() < 0.1:
		fwd = Vector3(1.0, 0.0, 0.0)
	fwd = fwd.normalized()
	var right: Vector3 = fwd.cross(Vector3.UP).normalized()
	var up := Vector3.UP
	# 三段跟拍机位（相对飞艇偏移）：侧前远景 → 侧下近景（压过头顶）→ 正前低机位英雄镜头
	var o1 := fwd * 34.0 + right * 22.0 - up * 6.0
	var o2 := fwd * 14.0 + right * 27.0 - up * 9.0
	var o3 := fwd * 36.0 + right * 8.0 - up * 10.0
	var off := o1
	if t < 1.7:
		off = o1.lerp(o2, _smooth01(t / 1.7))
	elif t < 3.7:
		off = o2.lerp(o3, _smooth01((t - 1.7) / 2.0))
	else:
		off = o3 + fwd * (t - 3.7) * 2.2
	var pos := ship + off
	pos += right * sin(t * 0.9) * 0.6 + up * sin(t * 1.3 + 0.6) * 0.35
	behemoth_cam.global_position = pos
	var look_pt: Vector3 = ship + up * (1.5 if t > 3.4 else -0.5) + fwd * (4.0 if t > 3.4 else 0.0)
	behemoth_cam.look_at(look_pt, Vector3.UP)


func _update_behemoth_intro(delta: float) -> void:
	_behemoth_intro_t += delta
	for i in BEHEMOTH_INTRO_EVENTS.size():
		if not bool(_behemoth_intro_flags[i]) and _behemoth_intro_t >= float(BEHEMOTH_INTRO_EVENTS[i]["t"]):
			_behemoth_intro_flags[i] = true
			Sfx.play(str(BEHEMOTH_INTRO_EVENTS[i]["sfx"]), float(BEHEMOTH_INTRO_EVENTS[i]["pitch"]), float(BEHEMOTH_INTRO_EVENTS[i]["vol"]))
	_update_behemoth_cam(_behemoth_intro_t)
	if behemoth_intro_ui != null:
		behemoth_intro_ui.t = _behemoth_intro_t
	if _behemoth_intro_t >= BEHEMOTH_INTRO_DURATION:
		_finish_behemoth_intro()


func _finish_behemoth_intro() -> void:
	## 结束动画：恢复战斗状态、玩家控制/相机（坦克乘员切回 tank.cam）/触屏/鼠标捕获/HUD。
	if state != "behemoth_intro":
		return
	if behemoth_intro_ui != null:
		behemoth_intro_ui.stop()
	if behemoth_cam != null:
		behemoth_cam.current = false
	Sfx.stop_loop("tank_engine")
	state = "playing"
	_behemoth_intro_done = true
	if _behemoth_intro_behemoth != null and is_instance_valid(_behemoth_intro_behemoth) and "combat_enabled" in _behemoth_intro_behemoth:
		_behemoth_intro_behemoth.combat_enabled = true
	var in_tank: bool = player != null and is_instance_valid(player) and player.in_vehicle != null and is_instance_valid(player.in_vehicle)
	if player != null and is_instance_valid(player):
		if in_tank:
			player.cam.current = false
			if player.in_vehicle.cam != null:
				player.in_vehicle.cam.current = true
			weapon_view.visible = false
			player.control_enabled = false
			Sfx.start_loop("tank_engine", -9.0)
		else:
			player.cam.current = true
			player.control_enabled = player.alive
			weapon_view.visible = player.alive and player.spawned
			if player.alive:
				player.set_mouse_capture(not player.touch_mode)
	hud.visible = true
	touch_ui.set_active(touch_mode and player != null and player.alive)
	var tname := "英军" if _behemoth_intro_team == "blue" else "德军"
	var col: Color = BtnKit.COL_BLUE if _behemoth_intro_team == "blue" else BtnKit.COL_RED
	_sync_announce("%s战争巨兽 齐柏林飞艇 L30 已抵达战场！" % tname, col.lightened(0.3))
	_sync_killfeed("%s巨兽 齐柏林飞艇 L30 进入战场" % tname, col.lightened(0.3))
	Sfx.play("respawn", 0.8, -6.0)
	print("[WARFARE] behemoth intro finished t=%.2f state=%s player_in_vehicle=%s" % [_behemoth_intro_t, state, str(in_tank)])


func _on_behemoth_destroyed(bm, attacker, weapon_id: String) -> void:
	var tname := "英军" if str(bm.get("team")) == "blue" else "德军"
	var who := tname
	var col: Color = BtnKit.COL_BLUE if str(bm.get("team")) == "blue" else BtnKit.COL_RED
	if attacker != null and is_instance_valid(attacker):
		if attacker.get("display_name") != null and str(attacker.get("display_name")) != "":
			who = str(attacker.get("display_name"))
		var at := str(attacker.get("team"))
		if at == "blue":
			col = BtnKit.COL_BLUE
		elif at == "red":
			col = BtnKit.COL_RED
		if "kills" in attacker:
			attacker.kills += 1
	var wn := _weapon_display_name(weapon_id)
	var msg := ""
	if attacker != null and is_instance_valid(attacker):
		msg = "%s 使用 %s 击毁了%s战争巨兽 齐柏林飞艇 L30！" % [who, wn, tname]
	else:
		msg = "%s战争巨兽 齐柏林飞艇 L30 坠毁！" % tname
	if attacker == player and player != null:
		stats_local["kills"] = player.kills
	print("[WARFARE] behemoth destroyed team=%s by=%s weapon=%s dmg_taken=%.0f shots=%d bombs=%d t=%.1f" % [str(bm.get("team")), who, weapon_id, float(bm.get("damage_taken")), int(bm.get("shots_fired")), int(bm.get("bombs_dropped")), round_time])
	_sync_announce(msg, col.lightened(0.3))
	_sync_killfeed(msg, col.lightened(0.3))


func _clear_behemoths() -> void:
	for b in behemoths:
		if is_instance_valid(b):
			b.queue_free()
	behemoths.clear()
	_pending_remote_intro = null


func _print_warfare_summary(ok: bool) -> bool:
	## 自动测试收尾：打印 [WARFARE] 载具/巨兽状态并校验（不通过则整项 FAIL）。
	var wf_ok := true
	var live_shells := 0
	var live_shots := 0
	for t in tanks:
		if not is_instance_valid(t):
			continue
		var sp0: Vector3 = t.get_meta("spawn_pos", t.global_position)
		var mv: float = t.global_position.distance_to(sp0)
		_wf_stats["tank_moved_max"] = maxf(float(_wf_stats["tank_moved_max"]), mv)
		live_shells += t.shells_fired
		live_shots += t.shots_fired
		var tf: String = t._ai_target_flag.flag_id if t._ai_target_flag != null else "-"
		print("[WARFARE] tank team=%s alive=%s pos=(%.0f,%.0f,%.0f) moved=%.1f ai=%s flag=%s target=%s shells=%d shots=%d" % [str(t.team), str(t.alive), t.global_position.x, t.global_position.y, t.global_position.z, mv, str(t.ai_active), tf, ("yes" if t._ai_target != null else "no"), t.shells_fired, t.shots_fired])
	var live_pshots := 0
	var live_pbombs := 0
	for plv in planes:
		if not is_instance_valid(plv):
			continue
		var sp1: Vector3 = plv.get_meta("spawn_pos", plv.global_position)
		var mv2: float = plv.global_position.distance_to(sp1)
		_wf_stats["plane_moved_max"] = maxf(float(_wf_stats["plane_moved_max"]), mv2)
		live_pshots = maxi(live_pshots, plv.shots_fired)
		live_pbombs = maxi(live_pbombs, plv.bombs_dropped)
		print("[WARFARE] plane team=%s alive=%s pos=(%.0f,%.0f,%.0f) moved=%.1f state=%s target=%s shots=%d bombs=%d" % [str(plv.team), str(plv.alive), plv.global_position.x, plv.global_position.y, plv.global_position.z, mv2, plv.ai_state, ("yes" if plv._target != null else "no"), plv.shots_fired, plv.bombs_dropped])
	var tank_fired_total := int(_wf_stats["tank_shells"]) + int(_wf_stats["tank_shots"]) + live_shells + live_shots
	var plane_fired_total := int(_wf_stats["plane_shots"]) + int(_wf_stats["plane_bombs"]) + live_pshots + live_pbombs
	# 新地图更大、出生点到据点更远：短时自动测试（<26s）只校验生成/移动，开火/投弹作信息项；长时测试才强制要求开火
	var strict_fire := _wf_test_secs >= 26.0
	if _requires_warfare_vehicles():
		if int(_wf_stats["tank_spawned"]) <= 0 or float(_wf_stats["tank_moved_max"]) < 0.8:
			wf_ok = false
		if int(_wf_stats["plane_spawned"]) <= 0 or float(_wf_stats["plane_moved_max"]) < 5.0:
			wf_ok = false
		if strict_fire and (tank_fired_total <= 0 or plane_fired_total <= 0):
			wf_ok = false
	for bm in behemoths:
		if not is_instance_valid(bm) or bm.remote_mode:
			continue
		print("[WARFARE] behemoth team=%s alive=%s hp=%.0f/%.0f dmg_taken=%.0f shots=%d bombs=%d state=%s pos=(%.1f,%.1f,%.1f) intro_done=%s" % [str(bm.team), str(bm.alive), bm.health, bm.max_health, bm.damage_taken, bm.shots_fired, bm.bombs_dropped, bm.flight_state, bm.global_position.x, bm.global_position.y, bm.global_position.z, str(_behemoth_intro_done)])
		if _behemoth_fast and str(bm.team) == "blue":
			if not (bm.alive and bm.damage_taken > 0.0 and (bm.shots_fired > 0 or bm.bombs_dropped > 0)):
				wf_ok = false
	if _behemoth_fast:
		if behemoths.is_empty() or not _behemoth_intro_done or state != "playing":
			wf_ok = false
	print("[WARFARE] stats tank_spawned=%d destroyed=%d tank_moved_max=%.1f tank_fired=%d plane_spawned=%d destroyed=%d plane_moved_max=%.1f plane_fired=%d" % [int(_wf_stats["tank_spawned"]), int(_wf_stats["tank_destroyed"]), float(_wf_stats["tank_moved_max"]), tank_fired_total, int(_wf_stats["plane_spawned"]), int(_wf_stats["plane_destroyed"]), float(_wf_stats["plane_moved_max"]), plane_fired_total])
	print("[WARFARE] summary ok=%s behemoth_fast=%s intro_done=%s tanks=%d planes=%d behemoths=%d" % [str(wf_ok), str(_behemoth_fast), str(_behemoth_intro_done), tanks.size(), planes.size(), behemoths.size()])
	return ok and wf_ok


func _requires_warfare_vehicles() -> bool:
	return _in_match and not is_online


# ===================================================================== 联机 RPC（巨兽；定义在 GameMain 上，路径 /root/GameMain 两端一致）
@rpc("authority", "call_remote", "reliable")
func cli_behemoth_event(team: String, start_pos: Vector3, immediate: bool) -> void:
	if not is_online or is_host:
		return
	_trigger_behemoth(team, true, start_pos, immediate)


@rpc("authority", "call_remote", "unreliable_ordered")
func cli_behemoth_state(team: String, pos: Vector3, yaw_v: float, hp: float, alive_v: bool) -> void:
	if not is_online or is_host:
		return
	for bm in behemoths:
		if is_instance_valid(bm) and bm.remote_mode and str(bm.team) == team:
			bm.apply_remote_state(pos, yaw_v, hp, alive_v)
			break
