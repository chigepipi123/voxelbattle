extends Node
## UI 实拍辅助（只渲染 2D UI + 武器视图，不加载 3D 世界，Xvfb 下几秒出图）：
## godot --path . res://tests/test_ui_shot.tscn -- --mode=hud|hud_touch|deploy|intro --out=<abs.png> [--t=2.5]

class FakeConquest:
	var flags: Array = []
	var tickets := {"blue": 233.0, "red": 178.0}
	func team_flag_counts() -> Dictionary:
		var c := {"blue": 0, "red": 0, "neutral": 0}
		for f in flags:
			c[f.owner_team] = int(c.get(f.owner_team, 0)) + 1
		return c

class FakeGame:
	extends Node
	var state := "playing"
	var touch_mode := false
	var player = null
	var conquest = FakeConquest.new()
	var killfeed: Array = []
	var announcement: Dictionary = {}
	var CLASS_NAMES := {"assault": "突击兵", "medic": "医疗兵", "support": "支援兵", "scout": "侦察兵"}

var _mode := "hud"
var _out := ""
var _t := 2.6
var _frames := 0
var _target_frames := 4
var _game = null
var _hud = null
var _wv = null
var _tu = null
var _deploy = null
var _intro = null
var _wc = null
var _layer: CanvasLayer = null


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mode="):
			_mode = a.trim_prefix("--mode=")
		elif a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
		elif a.begins_with("--t="):
			_t = float(a.trim_prefix("--t="))
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	_layer = layer
	var bg := ColorRect.new()
	bg.color = Color(0.20, 0.27, 0.33)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	if _mode == "hud" or _mode == "hud_touch" or _mode == "scope":
		await _build_hud(layer)
	elif _mode == "deploy":
		_deploy = DeployUI.new()
		layer.add_child(_deploy)
		await get_tree().process_frame
		_build_deploy()
	elif _mode == "pause" or _mode == "result":
		var ov := PauseResultUI.new()
		layer.add_child(ov)
		await get_tree().process_frame
		if _mode == "pause":
			ov.show_pause()
		else:
			ov.show_result("blue", "blue", {"kills": 7, "deaths": 3, "captures": 2}, {"blue": 186.0, "red": 0.0}, 412.0, 4, 1)
	elif _mode == "intro":
		var top := CanvasLayer.new()
		top.layer = 5
		add_child(top)
		_intro = IntroCinematic.new()
		top.add_child(_intro)
		_intro.start()
		_intro.set_process(false)


func _build_hud(layer: CanvasLayer) -> void:
	var touch := _mode == "hud_touch"
	Settings.force_touch_ui = touch
	_wv = WeaponView.new()
	layer.add_child(_wv)
	await get_tree().process_frame
	_wv.setup("ar_ak", "low")
	_game = FakeGame.new()
	_game.touch_mode = touch
	add_child(_game)
	var cq = _game.conquest
	var defs := [
		{"id": "A", "label": "冒险农场", "owner": "red", "cap": ""},
		{"id": "B", "label": "修道院", "owner": "blue", "cap": ""},
		{"id": "C", "label": "凹陷路", "owner": "neutral", "cap": "blue"},
		{"id": "D", "label": "市政厅", "owner": "blue", "cap": ""},
		{"id": "E", "label": "贝克草甸", "owner": "red", "cap": "red"},
		{"id": "F", "label": "朗克内农场", "owner": "neutral", "cap": ""},
	]
	var i := 0
	for d in defs:
		var fp := FlagPoint.new()
		add_child(fp)
		fp.setup({"id": d["id"], "label": d["label"], "center": Vector3(i * 30.0, 0.0, 0.0), "radius": 8.0, "flag_pos": Vector3(0, 0, 0), "initial_team": d["owner"]})
		fp.owner_team = d["owner"]
		if d["cap"] != "":
			fp.cap_team = d["cap"]
			fp.cap_progress = 0.42
		if i == 5:
			fp.contested = true
		cq.flags.append(fp)
		i += 1
	# 玩家（真实 BattlePlayer + WeaponController 逻辑，但相机不接管）
	var p := BattlePlayer.new()
	p.setup("blue", "测试士兵", "assault", false)
	p.world = null
	p.fx = null
	add_child(p)
	p.cam.current = false
	p.set_process(false)
	p.set_physics_process(false)
	p.spawned = true
	p.alive = true
	p.health = 67.0
	p.kills = 3
	p.deaths = 1
	p.captures = 1
	_wc = WeaponController.new()
	_wc.setup(p, _wv, null, null)
	p.attach_weapons(_wv, _wc)
	_wc.set_loadout("ar_ak", "launcher_rpg", "")
	_wc.slots[0]["mag"] = 23
	_wv.on_fire()
	if _mode == "scope":
		_wc.set_loadout("sniper_kar98", "pistol_m1911", "")
		_wc.slots[0]["mag"] = 5
		_wv._equip_now("sniper_kar98")
		_wc.ads_t = 1.0
		_wv._ads_lin = 1.0
		_wv.ads_t = 1.0
		_wv.set_ads(1.0)
	p.cam.current = false
	if touch:
		p.touch_mode = true
		p.touch_ui = null
	_game.player = p
	_game.killfeed = [
		{"text": "测试士兵  [AK-47]  德·突击兵-01 · 爆头", "color": Color(0.5, 0.72, 1.0), "t": 1.0},
		{"text": "英军 占领据点 B · 修道院", "color": Color(0.5, 0.72, 1.0), "t": 2.0},
		{"text": "德·侦察兵-02  [Kar98k]  英·医疗兵-01", "color": Color(0.95, 0.5, 0.42), "t": 3.0},
	]
	_game.announcement = {"text": "英军 占领了据点 B · 修道院", "color": Color(0.5, 0.72, 1.0), "t": 1.0}
	_hud = GameHud.new()
	_hud.game = _game
	layer.add_child(_hud)
	if touch:
		_tu = TouchUI.new()
		layer.add_child(_tu)
		_tu.set_active(true)
		p.touch_ui = _tu
	# 让武器视图展示开火后状态


func _build_deploy() -> void:
	var opts := [
		{"name": "英军基地 · 西南农田", "pos": Vector3(14, 15, 146)},
		{"name": "据点 B · 修道院", "pos": Vector3(115, 15, 115)},
		{"name": "据点 D · 市政厅", "pos": Vector3(81, 15, 135)},
	]
	var info := [
		{"id": "A", "label": "冒险农场", "owner": "red", "contested": false},
		{"id": "B", "label": "修道院", "owner": "blue", "contested": false},
		{"id": "C", "label": "凹陷路", "owner": "neutral", "contested": true},
		{"id": "D", "label": "市政厅", "owner": "blue", "contested": false},
		{"id": "E", "label": "贝克草甸", "owner": "red", "contested": false},
		{"id": "F", "label": "朗克内农场", "owner": "neutral", "contested": false},
	]
	_deploy.open(opts, "assault", "ar_ak", "阵亡", {"kills": 3, "deaths": 1, "captures": 1}, info, {"blue": 233.0, "red": 178.0}, "blue")


func _process(delta: float) -> void:
	if _frames == 2 and _wv != null:
		print("WV_STATE shrink=", _wv.stretch_shrink, " ads_t=", _wv.ads_t, " state=", _wv.state, " wid=", _wv.weapon_id, " wep_root=", _wv.weapon_root.position, " rig=", _wv.rig.position, " model_scale=", _wv.model.scale if _wv.model != null else "?", " cam_fov=", _wv.cam.fov)
	if _wv != null:
		_wv.tick(delta, Vector3.ZERO, true, Vector2.ZERO)
	if _intro != null:
		_intro.t = _t
		_intro.queue_redraw()
	_frames += 1
	if _frames >= _target_frames and _out != "" and _out_saved == "":
		_out_saved = _out
		_do_shot()


func _do_shot() -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(_out_saved)
	print("[UI_SHOT] ", _out_saved, " err=", err, " size=", img.get_size())
	get_tree().quit()


var _out_saved := ""


func _input(event: InputEvent) -> void:
	pass


func _notification(_what: int) -> void:
	pass


func _ready_late() -> void:
	pass