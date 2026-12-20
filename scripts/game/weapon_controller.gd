class_name WeaponController
extends Node
## 武器逻辑层（玩家/Bot 共用）：开火、弹道/霰弹、RPG/手雷、换弹、切枪、ADS、后坐、近战、兵种装备。

signal hit_confirmed(killed: bool, headshot: bool)
signal weapon_changed(id: String, slot: int)
signal fired(weapon_id: String)
signal reload_started(duration: float)
signal reload_finished
signal gadget_used(kind: String)

const SWITCH_TIME := 0.36
const GRENADE_COOLDOWN := 1.0
const MELEE_COOLDOWN := 0.85
const MELEE_RANGE := 2.4
const MELEE_DAMAGE := 60.0
const GADGET_COOLDOWN := 10.0

var player: BattlePlayer = null
var view = null
var world: VoxelWorld = null
var fx: BattleFx = null
var slots: Array = []
var current_slot := 0
var reloading := false
var reload_timer := 0.0
var reload_duration := 0.0
var switching := false
var switch_timer := 0.0
var ads_t := 0.0
var fire_cd := 0.0
var bloom := 0.0
var grenades := 2
var grenade_cd := 0.0
var melee_cd := 0.0
var gadget_cd := 0.0
var gadget_kind := ""
var hit_confirm_time := 0.0
var hit_confirm_head := false
var hit_confirm_kill := false
var _trigger_was_down := false
var _empty_clicked := false
var _auto_reload_delay := -1.0
var _look_acc := Vector2.ZERO
var _view_ready := false


func setup(p_player: BattlePlayer, p_view, p_world: VoxelWorld, p_fx: BattleFx) -> void:
	player = p_player
	view = p_view
	world = p_world
	fx = p_fx
	_view_ready = false


func set_loadout(primary_id: String, special_id: String = "", p_gadget: String = "") -> void:
	slots.clear()
	var w := WeaponDB.get_weapon(primary_id)
	slots.append({"id": primary_id, "mag": int(w["mag"]), "reserve": int(w["reserve"])})
	var p := WeaponDB.get_weapon("pistol_m1911")
	slots.append({"id": "pistol_m1911", "mag": int(p["mag"]), "reserve": int(p["reserve"])})
	if special_id != "" and WeaponDB.has_weapon(special_id):
		var sw := WeaponDB.get_weapon(special_id)
		slots.append({"id": special_id, "mag": int(sw["mag"]), "reserve": int(sw["reserve"])})
	gadget_kind = p_gadget
	current_slot = 0
	_reset_state()
	_setup_view(primary_id)
	weapon_changed.emit(primary_id, 0)


func _setup_view(id: String) -> void:
	if view == null:
		return
	if not view.has_method("setup"):
		return
	if not _view_ready:
		view.call("setup", id, Settings.quality)
		_view_ready = true
	else:
		view.call("set_weapon", id)
	if "visible" in view:
		view.visible = true


func _reset_state() -> void:
	reloading = false
	reload_timer = 0.0
	switching = false
	switch_timer = 0.0
	ads_t = 0.0
	fire_cd = 0.0
	bloom = 0.0
	_trigger_was_down = false
	_empty_clicked = false
	_auto_reload_delay = -1.0
	_look_acc = Vector2.ZERO
	hit_confirm_time = 0.0


func current_weapon() -> Dictionary:
	if current_slot < 0 or current_slot >= slots.size():
		return {}
	return WeaponDB.get_weapon(str(slots[current_slot]["id"]))


func current_id() -> String:
	if current_slot < 0 or current_slot >= slots.size():
		return ""
	return str(slots[current_slot]["id"])


func get_mag() -> int:
	if current_slot < 0 or current_slot >= slots.size():
		return 0
	return int(slots[current_slot]["mag"])


func get_reserve() -> int:
	if current_slot < 0 or current_slot >= slots.size():
		return 0
	return int(slots[current_slot]["reserve"])


func get_mag_size() -> int:
	return int(current_weapon().get("mag", 0))


func is_ads() -> bool:
	return ads_t > 0.5


func get_ads_fov() -> float:
	var w := current_weapon()
	return float(w.get("ads_fov", 50.0))


func get_move_mult() -> float:
	var w := current_weapon()
	var m := float(w.get("move_mult", 1.0))
	if ads_t > 0.5:
		m *= 0.86
	if reloading:
		m *= 0.92
	return m


func get_reload_progress() -> float:
	if not reloading or reload_duration <= 0.0:
		return 0.0
	return clampf(1.0 - reload_timer / reload_duration, 0.0, 1.0)


func get_gadget_ready() -> bool:
	return gadget_cd <= 0.0


func get_gadget_cooldown() -> float:
	return maxf(gadget_cd, 0.0)


func on_spawn() -> void:
	# 重新补满弹药
	for sd in slots:
		var w := WeaponDB.get_weapon(str(sd["id"]))
		sd["mag"] = int(w["mag"])
		sd["reserve"] = int(w["reserve"])
	grenades = 2
	grenade_cd = 0.0
	melee_cd = 0.0
	gadget_cd = 0.0
	current_slot = 0
	_reset_state()
	_setup_view(current_id())
	weapon_changed.emit(current_id(), 0)


func refill_ammo() -> void:
	for sd in slots:
		var w := WeaponDB.get_weapon(str(sd["id"]))
		sd["mag"] = int(w["mag"])
		sd["reserve"] = int(w["reserve"])
	grenades = 2


func on_death() -> void:
	reloading = false
	switching = false
	ads_t = 0.0
	if view != null and "visible" in view:
		view.visible = false


func on_look(delta_px: Vector2) -> void:
	_look_acc += delta_px


func notify_jump() -> void:
	bloom = minf(bloom + 0.6, 2.4)


func get_spread_deg() -> float:
	var w := current_weapon()
	if w.is_empty():
		return 0.0
	var base := lerpf(float(w["spread_hip"]), float(w["spread_ads"]), ads_t)
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	var move_pen := clampf(speed / 5.0, 0.0, 1.5) * 1.15 * (1.0 - ads_t * 0.45)
	var air_pen := 2.2 if not player.is_on_floor() else 0.0
	var crouch_mult := 0.78 if player.crouching else 1.0
	return (base + move_pen + air_pen + bloom) * crouch_mult


func tick(delta: float) -> void:
	fire_cd = maxf(0.0, fire_cd - delta)
	grenade_cd = maxf(0.0, grenade_cd - delta)
	melee_cd = maxf(0.0, melee_cd - delta)
	gadget_cd = maxf(0.0, gadget_cd - delta)
	hit_confirm_time = maxf(0.0, hit_confirm_time - delta)
	bloom = maxf(0.0, bloom - delta * 3.6)
	var w := current_weapon()
	var can_ads: bool = player.input_ads and player.control_enabled and not reloading and not switching and not player.sprinting
	var ads_time := maxf(float(w.get("ads_time", 0.22)), 0.05)
	ads_t = move_toward(ads_t, 1.0 if can_ads else 0.0, delta / ads_time)
	if switching:
		switch_timer -= delta
		if switch_timer <= 0.0:
			switching = false
	if reloading:
		reload_timer -= delta
		if reload_timer <= 0.0:
			_finish_reload()
	if _auto_reload_delay >= 0.0:
		_auto_reload_delay -= delta
		if _auto_reload_delay < 0.0:
			start_reload()
	var down: bool = player.input_fire and player.control_enabled
	var edge: bool = (down and not _trigger_was_down) or player.input_fire_edge
	_trigger_was_down = down
	var busy := switching or reloading
	if player.control_enabled:
		if player.input_weapon_slot >= 0 and player.input_weapon_slot < slots.size():
			switch_to(player.input_weapon_slot)
		if player.input_weapon_cycle:
			switch_to((current_slot + 1) % slots.size())
		if player.input_gadget_edge:
			if slots.size() >= 3:
				switch_to(2)
			elif gadget_kind != "":
				_use_gadget()
		if player.input_reload_edge and not busy:
			start_reload()
		if player.input_inspect_edge and not busy and view != null and view.has_method("play_inspect"):
			view.call("play_inspect")
		if player.input_grenade_edge and not busy:
			throw_grenade()
		if player.input_melee_edge and not busy:
			melee_attack()
	if not busy and not w.is_empty():
		var want_fire := false
		match str(w.get("fire_mode", "auto")):
			"auto":
				want_fire = down
			_:
				want_fire = edge
		if want_fire and fire_cd <= 0.0:
			if get_mag() <= 0:
				if not _empty_clicked:
					_empty_clicked = true
					var sfx := get_node_or_null("/root/Sfx")
					if sfx != null:
						sfx.play("dry_fire", 1.0, -8.0)
				if _auto_reload_delay < 0.0 and get_reserve() > 0:
					start_reload()
			else:
				_empty_clicked = false
				_fire_once(w)
		elif not want_fire:
			_empty_clicked = false
	elif _auto_reload_delay < 0.0 and not busy and not w.is_empty() and get_mag() <= 0 and get_reserve() > 0:
		# 弹匣打空后自动换弹（对玩家与 Bot 都友好）
		_auto_reload_delay = 0.35
	if view != null:
		if view.has_method("set_ads"):
			view.set_ads(ads_t)
		if view.has_method("set_sprint"):
			view.set_sprint(player.sprinting)
		if view.has_method("tick"):
			view.call("tick", delta, player.velocity, player.is_on_floor(), _look_acc)
	_look_acc = Vector2.ZERO


func _fire_once(w: Dictionary) -> void:
	var sd: Dictionary = slots[current_slot]
	sd["mag"] = int(sd["mag"]) - 1
	fire_cd = 60.0 / maxf(float(w.get("rpm", 600.0)), 1.0)
	var origin := player.get_aim_origin()
	var dir := player.get_aim_dir()
	var spread := get_spread_deg()
	var pellets := maxi(int(w.get("pellets", 1)), 1)
	if w.get("projectile", "hitscan") == "rocket":
		_launch_rocket(w, origin, dir)
		_auto_reload_delay = 0.55
	else:
		if player.touch_mode and Settings.aim_assist > 0.0:
			dir = _apply_aim_assist(origin, dir, 0.55 * Settings.aim_assist)
		for i in pellets:
			var d := _spread_dir(dir, spread if pellets == 1 else spread * 1.35)
			_fire_hitscan(w, origin, d, i == 0)
	# 后坐力 / 枪口表现 / 音效
	var kick := lerpf(1.0, 0.72, ads_t)
	if player.crouching:
		kick *= 0.85
	player.add_recoil(float(w.get("recoil_pitch", 1.0)) * kick * randf_range(0.85, 1.15), float(w.get("recoil_yaw", 0.5)) * kick * randf_range(-1.0, 1.0) * 0.85)
	bloom = minf(bloom + (0.22 if pellets == 1 else 0.5), 2.6)
	if view != null and view.has_method("on_fire"):
		view.call("on_fire")
	elif fx != null:
		fx.spawn_muzzle_smoke(origin + dir * 1.1, dir, 0.55)
	var sfx := get_node_or_null("/root/Sfx")
	if sfx != null:
		sfx.play(str(w.get("sfx_shot", "shot_ak")), randf_range(0.97, 1.03), 0.0)
	fired.emit(str(w["id"]))


func _spread_dir(dir: Vector3, spread_deg: float) -> Vector3:
	var d := dir.normalized()
	if spread_deg <= 0.001:
		return d
	var a := deg_to_rad(spread_deg)
	var r := sqrt(randf()) * tan(a)
	var ang := randf() * TAU
	var up_ref := Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT
	var right := d.cross(up_ref).normalized()
	var up := right.cross(d).normalized()
	return (d + (right * cos(ang) + up * sin(ang)) * r).normalized()


func _apply_aim_assist(origin: Vector3, dir: Vector3, strength: float) -> Vector3:
	## 触屏辅助瞄准：在准星 7° 锥内找最近的可视敌人，轻微吸附（只对触屏且 Settings.aim_assist>0 生效）
	var space := player.get_world_3d().direct_space_state
	if space == null:
		return dir
	var best_ang := deg_to_rad(7.0)
	var best_target := Vector3.ZERO
	var found := false
	for e in get_tree().get_nodes_in_group("soldiers"):
		if e == player or e == null or not is_instance_valid(e):
			continue
		if str(e.team) == player.team or not e.alive:
			continue
		var tp: Vector3 = e.global_position + Vector3(0.0, 1.05, 0.0)
		var to := tp - origin
		var dist := to.length()
		if dist > 70.0 or dist < 1.0:
			continue
		var ang := dir.angle_to(to / dist)
		if ang >= best_ang:
			continue
		var q := PhysicsRayQueryParameters3D.create(origin, tp, Layers.WORLD)
		if not space.intersect_ray(q).is_empty():
			continue
		best_ang = ang
		best_target = tp
		found = true
	if not found:
		return dir
	var want := (best_target - origin).normalized()
	return dir.slerp(want, clampf(strength, 0.0, 0.85)).normalized()


func _launch_rocket(w: Dictionary, origin: Vector3, dir: Vector3) -> void:
	var p := VoxelProjectile.new()
	var parent := player.get_parent()
	parent.add_child(p)
	p.launch("rocket", origin + dir * 0.9 + Vector3(0.0, -0.08, 0.0), dir * VoxelProjectile.ROCKET_SPEED, player, player.team, world, fx)


func _fire_hitscan(w: Dictionary, origin: Vector3, dir: Vector3, is_main: bool) -> void:
	var space := player.get_world_3d().direct_space_state
	if space == null:
		return
	var end := origin + dir * 200.0
	var q := PhysicsRayQueryParameters3D.create(origin, end, Layers.SHOOT_MASK, [player.get_rid()])
	var hit := space.intersect_ray(q)
	var tracer_col := Color(1.0, 0.82, 0.42)
	if hit.is_empty():
		if fx != null and is_main:
			fx.spawn_tracer(origin + dir * 1.6, origin + dir * 95.0, tracer_col)
		return
	var hit_pos: Vector3 = hit["position"]
	var col = hit.get("collider", null)
	if fx != null and is_main:
		fx.spawn_tracer(origin + dir * 1.5, hit_pos, tracer_col)
	if col != null and col.has_method("take_damage") and col != player:
		var is_veh: bool = col.is_in_group("vehicles")
		var head: bool = (not is_veh) and col.has_method("is_headshot") and bool(col.is_headshot(hit_pos))
		var dist := origin.distance_to(hit_pos)
		var fs := float(w.get("falloff_start", 30.0))
		var fe := float(w.get("falloff_end", 80.0))
		var fall := 1.0
		if dist > fs:
			fall = lerpf(1.0, float(w.get("falloff_min", 0.5)), clampf((dist - fs) / maxf(fe - fs, 0.01), 0.0, 1.0))
		var dmg := float(w["damage"]) * fall * (float(w["head_mult"]) if head else 1.0)
		var hp_before := 100.0
		if "health" in col:
			hp_before = float(col.health)
		col.take_damage(dmg, player, str(w["id"]), hit_pos, head)
		var hp_after := 0.0
		if "health" in col:
			hp_after = float(col.health)
		if not is_veh:
			var killed := hp_before > 0.0 and hp_after <= 0.0
			if "alive" in col and not col.alive:
				killed = true
			hit_confirm_time = 0.3
			hit_confirm_head = head
			hit_confirm_kill = killed
			var sfx := get_node_or_null("/root/Sfx")
			if sfx != null:
				sfx.play("hitmarker", 1.18 if head else 1.0, -9.0)
			hit_confirmed.emit(killed, head)
			if fx != null:
				fx.spawn_impact(hit_pos, hit.get("normal", Vector3.UP), "flesh", false)
				fx.spawn_impact_blood(hit_pos, -dir)
		elif fx != null:
			fx.spawn_impact(hit_pos, hit.get("normal", Vector3.UP), "metal", true)
	else:
		var normal: Vector3 = hit.get("normal", Vector3.UP)
		if fx != null:
			var kind := surface_kind(world, hit_pos, normal)
			fx.spawn_impact(hit_pos, normal, kind, true)
			fx.spawn_bullet_hole(hit_pos, normal)


static func surface_kind(p_world: VoxelWorld, pos: Vector3, normal: Vector3) -> String:
	if p_world == null:
		return "stone"
	var p := pos - normal * 0.25
	var id := p_world.get_block(int(floor(p.x)), int(floor(p.y)), int(floor(p.z)))
	match id:
		Blocks.PLANKS, Blocks.LOG, Blocks.DARK_PLANKS, Blocks.ROOF, Blocks.HAY:
			return "wood"
		Blocks.METAL:
			return "metal"
		Blocks.SAND, Blocks.GRAVEL:
			return "sand"
		Blocks.GRASS, Blocks.DIRT, Blocks.MUD, Blocks.LEAVES, Blocks.SCORCHED, Blocks.BASALT:
			return "dirt"
		_:
			return "stone"

func start_reload() -> void:
	if reloading or switching:
		return
	if current_slot < 0 or current_slot >= slots.size():
		return
	var w := current_weapon()
	var sd: Dictionary = slots[current_slot]
	if int(sd["mag"]) >= int(w["mag"]) or int(sd["reserve"]) <= 0:
		return
	reloading = true
	_auto_reload_delay = -1.0
	reload_duration = float(w.get("reload_time", 2.0))
	reload_timer = reload_duration
	ads_t = 0.0
	if view != null and view.has_method("start_reload"):
		view.call("start_reload", reload_duration)
	reload_started.emit(reload_duration)


func _finish_reload() -> void:
	reloading = false
	if current_slot < 0 or current_slot >= slots.size():
		return
	var w := current_weapon()
	var sd: Dictionary = slots[current_slot]
	var need := int(w["mag"]) - int(sd["mag"])
	var take := mini(need, int(sd["reserve"]))
	sd["mag"] = int(sd["mag"]) + take
	sd["reserve"] = int(sd["reserve"]) - take
	reload_finished.emit()


func switch_to(i: int) -> void:
	if switching or i == current_slot or i < 0 or i >= slots.size():
		return
	reloading = false
	_auto_reload_delay = -1.0
	current_slot = i
	switching = true
	switch_timer = SWITCH_TIME
	ads_t = 0.0
	if view != null and view.has_method("set_weapon"):
		view.call("set_weapon", current_id())
	weapon_changed.emit(current_id(), i)


func throw_grenade() -> void:
	if grenades <= 0 or grenade_cd > 0.0:
		return
	grenades -= 1
	grenade_cd = GRENADE_COOLDOWN
	var origin := player.get_aim_origin() + player.get_aim_dir() * 0.55 + Vector3(0.0, -0.12, 0.0)
	var vel := player.get_aim_dir() * 15.5 + Vector3(0.0, 4.4, 0.0) + player.velocity * 0.5
	var p := VoxelProjectile.new()
	player.get_parent().add_child(p)
	p.launch("grenade", origin, vel, player, player.team, world, fx)


func melee_attack() -> void:
	if melee_cd > 0.0:
		return
	melee_cd = MELEE_COOLDOWN
	if view != null and view.has_method("play_melee"):
		view.call("play_melee")
	var space := player.get_world_3d().direct_space_state
	if space == null:
		return
	var origin := player.get_aim_origin()
	var dir := player.get_aim_dir()
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * MELEE_RANGE, Layers.SHOOT_MASK, [player.get_rid()])
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return
	var col = hit.get("collider", null)
	var hp: Vector3 = hit["position"]
	var hn: Vector3 = hit.get("normal", Vector3.UP)
	if col != null and col != player and col.has_method("take_damage"):
		var head: bool = col.has_method("is_headshot") and bool(col.is_headshot(hp))
		col.take_damage(MELEE_DAMAGE * (1.5 if head else 1.0), player, "melee", hp, head)
		if fx != null:
			fx.spawn_impact(hp, hn, "flesh", false)
	elif fx != null:
		fx.spawn_impact(hp, hn, surface_kind(world, hp, hn), true)


func _use_gadget() -> void:
	if gadget_kind == "" or gadget_cd > 0.0:
		return
	gadget_cd = GADGET_COOLDOWN
	var sfx := get_node_or_null("/root/Sfx")
	if gadget_kind == "medkit":
		player.heal(45.0)
		for s in get_tree().get_nodes_in_group("soldiers"):
			if s != player and s != null and is_instance_valid(s) and s.alive and str(s.team) == player.team:
				if s.global_position.distance_to(player.global_position) <= 6.0:
					s.heal(45.0)
		if sfx != null:
			sfx.play("heal", 1.0, -2.0)
	elif gadget_kind == "ammo_box":
		for s in get_tree().get_nodes_in_group("soldiers"):
			if s != null and is_instance_valid(s) and s.alive and str(s.team) == player.team:
				if s.global_position.distance_to(player.global_position) <= 6.0 and s.has_method("refill_ammo"):
					s.refill_ammo()
		if sfx != null:
			sfx.play("ammo_pickup", 1.0, -2.0)
	gadget_used.emit(gadget_kind)
