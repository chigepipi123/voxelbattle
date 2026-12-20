class_name SoldierGhost
extends CharacterBody3D
## 联机幽灵士兵：远端玩家 / Bot 的同步替身。
## 主机端（is_local_authority=true）保存权威血量并响应伤害；客户端把命中转发给主机，不本地扣血。
## 字段与 BattlePlayer 对齐，供 Bot 索敌、HUD、小地图、记分板、占点统计复用。

signal ghost_died(attacker, ghost)

var net_id := ""
var team := "blue"
var display_name := "士兵"
var class_id := "assault"
var is_bot := true
var alive := false
var spawned := false
var health := 100.0
var max_health := 100.0
var kills := 0
var deaths := 0
var captures := 0
var yaw := 0.0
var pitch := 0.0
var crouching := false
var in_vehicle = null
var last_hit_weapon := ""
var last_hit_by = null
var killed_by_headshot := false
var weapon_ctrl = null
var touch_mode := false
var is_local_authority := false
var visual: SoldierVisual = null


func setup_ghost(p_id: String, p_team: String, p_name: String, p_class: String, p_is_bot: bool, p_authority: bool) -> void:
	net_id = p_id
	team = p_team
	display_name = p_name
	class_id = p_class
	is_bot = p_is_bot
	is_local_authority = p_authority
	collision_layer = Layers.SOLDIER
	collision_mask = 0
	floor_max_angle = deg_to_rad(48.0)
	up_direction = Vector3.UP
	var shape := CapsuleShape3D.new()
	shape.radius = 0.38
	shape.height = 1.8
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = Vector3(0.0, 0.9, 0.0)
	add_child(cs)
	visual = SoldierVisual.new()
	visual.name = "SoldierVisual"
	add_child(visual)
	visual.setup(team, class_id, display_name)


func apply_state(p_pos: Vector3, p_yaw: float, p_pitch: float, p_alive: bool, p_spawned: bool, p_health: float, p_kills: int, p_deaths: int, p_captures: int) -> void:
	global_position = p_pos
	yaw = p_yaw
	pitch = p_pitch
	alive = p_alive
	spawned = p_spawned
	health = p_health
	kills = p_kills
	deaths = p_deaths
	captures = p_captures
	rotation.y = 0.0
	if visual != null:
		visual.rotation.y = yaw
	if not alive and alive != p_alive:
		pass


func is_headshot(hit_pos: Vector3) -> bool:
	return hit_pos.y - global_position.y > 1.28


func take_damage(amount: float, attacker = null, weapon_id: String = "", hit_pos: Vector3 = Vector3.ZERO, is_head: bool = false) -> void:
	if not is_local_authority:
		# 客户端：把伤害请求发给主机（主机结算血量/击杀/票数）
		var cs := get_tree().current_scene
		if cs != null and cs.has_method("net_request_hit"):
			cs.net_request_hit(net_id, amount, weapon_id, hit_pos, is_head)
		return
	if not alive:
		return
	health -= amount
	last_hit_weapon = weapon_id
	last_hit_by = attacker
	killed_by_headshot = is_head
	if health <= 0.0:
		health = 0.0
		alive = false
		ghost_died.emit(attacker, self)


func heal(amount: float) -> void:
	if is_local_authority and alive:
		health = minf(max_health, health + amount)


func refill_ammo() -> void:
	pass


func add_shake(_amount: float, _origin: Vector3) -> void:
	pass
