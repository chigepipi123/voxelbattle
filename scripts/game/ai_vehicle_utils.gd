class_name AIVehicleUtils
extends RefCounted
## AI 载具 / 巨兽共用工具：视线检测、目标存活判定、体素方块模型、范围爆炸伤害、下落航空炸弹。

const BOMB_GRAVITY := 14.0


static func add_box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, rough: float = 0.85, metallic: float = 0.1) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metallic
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi


static func entity_alive(e) -> bool:
	if e == null or not is_instance_valid(e):
		return false
	if "alive" in e and not bool(e.alive):
		return false
	if "spawned" in e and not bool(e.spawned):
		return false
	return true


static func entity_team(e) -> String:
	if e == null or not is_instance_valid(e):
		return ""
	if "team" in e:
		return str(e.team)
	return ""


static func aim_point(e) -> Vector3:
	if e == null or not is_instance_valid(e):
		return Vector3.ZERO
	if e.has_method("get_aim_point"):
		return e.get_aim_point()
	if e.has_method("is_headshot"):
		return e.global_position + Vector3(0.0, 1.05, 0.0)
	return e.global_position + Vector3(0.0, 1.2, 0.0)


static func has_los(space, from: Vector3, to: Vector3, exclude: Array = [], mask: int = Layers.WORLD) -> bool:
	if space == null:
		return false
	var q := PhysicsRayQueryParameters3D.create(from, to, mask, exclude)
	return space.intersect_ray(q).is_empty()


static func ground_y(space, x: float, z: float, from_y: float = 46.0) -> float:
	## 从 from_y 向下打一条射线取地形/建筑顶面高度（无命中回落到 -1）。
	if space == null:
		return -1.0
	var from := Vector3(x, from_y, z)
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, -70.0, 0.0), Layers.WORLD)
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return -1.0
	return float(hit["position"].y)


static func parse_space(host) -> PhysicsDirectSpaceState3D:
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		return null
	var w3d: World3D = host.get_world_3d()
	if w3d == null:
		return null
	return w3d.direct_space_state


static func current_game(host):
	## 取当前场景（GameMain），供 net_explosion 广播等使用；测试场景没有该方法时静默跳过。
	if host == null or not is_instance_valid(host) or not host.is_inside_tree():
		return null
	var cs = host.get_tree().current_scene
	if cs != null and cs.has_method("net_explosion"):
		return cs
	return null


static func explode_ground(game, pos: Vector3, radius: float, max_damage: float, team: String, attacker, weapon_id: String, fx, world, carve: bool = true, vehicle_mult: float = 1.5, hurt_same_team: bool = false) -> int:
	## 地面范围爆炸：特效 + 体素破坏 + 联机广播 + 对敌方士兵/载具的范围伤害。返回命中目标数。
	if fx != null and is_instance_valid(fx):
		fx.spawn_explosion(pos, radius, world, carve, true)
	if game != null and is_instance_valid(game) and game.has_method("net_explosion"):
		game.net_explosion(pos, radius)
	var tree: SceneTree = attacker.get_tree() if (attacker != null and is_instance_valid(attacker) and attacker is Node) else null
	if tree == null:
		return 0
	var hits := 0
	for gname in ["soldiers", "vehicles"]:
		for e in tree.get_nodes_in_group(str(gname)):
			if e == null or not is_instance_valid(e) or e == attacker:
				continue
			if not entity_alive(e):
				continue
			if not hurt_same_team and entity_team(e) == team:
				continue
			var ep := aim_point(e)
			var d := ep.distance_to(pos)
			if d > radius:
				continue
			var mult := clampf(1.0 - (d - 0.5) / maxf(radius - 0.5, 0.1), 0.12, 1.0)
			var is_veh: bool = e.is_in_group("vehicles") or e.is_in_group("behemoths")
			var dmg := max_damage * mult * (vehicle_mult if is_veh else 1.0)
			if e.has_method("take_damage"):
				e.take_damage(dmg, attacker, weapon_id, ep, false)
				hits += 1
	return hits


static func drop_bomb(host: Node3D, pos: Vector3, vel: Vector3, team: String, attacker, weapon_id: String, radius: float, dmg: float, fx, world, game, vehicle_mult: float = 1.5) -> Node3D:
	## 生成一枚下落航空炸弹（自由落体，触地/触物爆炸）。
	if host == null or not is_instance_valid(host):
		return null
	var parent: Node = host.get_parent()
	if parent == null and host.is_inside_tree():
		parent = host.get_tree().current_scene
	if parent == null:
		return null
	var b := FallingBomb.new()
	b.name = "FallingBomb"
	b.vel = vel
	b.team = team
	b.attacker = attacker
	b.weapon_id = weapon_id
	b.radius = radius
	b.max_damage = dmg
	b.fx = fx
	b.world = world
	b.game = game
	b.vehicle_mult = vehicle_mult
	parent.add_child(b)
	b.global_position = pos
	return b


class FallingBomb extends Node3D:
	## 航空炸弹：抛物线/自由落体，命中地形或载具立刻爆炸。
	var vel := Vector3.ZERO
	var team := "blue"
	var attacker = null
	var weapon_id := "bomb"
	var radius := 4.5
	var max_damage := 80.0
	var fx = null
	var world = null
	var game = null
	var vehicle_mult := 1.5
	var _age := 0.0
	var _spin := 0.0

	func _ready() -> void:
		var body := AIVehicleUtils.add_box(self, Vector3(0.52, 0.95, 0.52), Vector3.ZERO, Color(0.16, 0.18, 0.17), 0.55, 0.6)
		AIVehicleUtils.add_box(self, Vector3(0.36, 0.30, 0.36), Vector3(0.0, -0.55, 0.0), Color(0.36, 0.33, 0.24), 0.6, 0.3)
		AIVehicleUtils.add_box(self, Vector3(0.95, 0.10, 0.16), Vector3(0.0, 0.45, 0.0), Color(0.24, 0.25, 0.24), 0.5, 0.6)
		AIVehicleUtils.add_box(self, Vector3(0.16, 0.10, 0.95), Vector3(0.0, 0.45, 0.0), Color(0.24, 0.25, 0.24), 0.5, 0.6)
		if body != null:
			body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_spin = randf_range(-1.0, 1.0)

	func _physics_process(delta: float) -> void:
		_age += delta
		vel.y -= AIVehicleUtils.BOMB_GRAVITY * delta
		var from := global_position
		var to := from + vel * delta
		var space := AIVehicleUtils.parse_space(self)
		var hit: Dictionary = {}
		if space != null:
			var q := PhysicsRayQueryParameters3D.create(from, to + vel.normalized() * 0.6, Layers.SHOOT_MASK, [])
			hit = space.intersect_ray(q)
		if not hit.is_empty():
			var hp: Vector3 = hit["position"]
			var col = hit.get("collider", null)
			if col != null and col != attacker and col.has_method("take_damage") and AIVehicleUtils.entity_team(col) != team and AIVehicleUtils.entity_alive(col):
				var is_veh: bool = col.is_in_group("vehicles") or col.is_in_group("behemoths")
				col.take_damage(max_damage * (vehicle_mult if is_veh else 1.0), attacker, weapon_id, hp, false)
			AIVehicleUtils.explode_ground(game, hp, radius, max_damage, team, attacker, weapon_id, fx, world, true, vehicle_mult)
			queue_free()
			return
		if _age > 12.0 or to.y < 0.0:
			AIVehicleUtils.explode_ground(game, to, radius, max_damage, team, attacker, weapon_id, fx, world, true, vehicle_mult)
			queue_free()
			return
		global_position = to
		_spin += delta * 2.2
		rotation = Vector3(sin(_spin * 0.7) * 0.25, 0.0, _spin * 0.4)
