class_name Conquest
extends Node
## 征服模式规则：据点占领（由 FlagPoint 处理）、兵力票数、流血、击杀扣票、胜负判定。

signal tickets_changed(blue: float, red: float)
signal flag_changed(flag: FlagPoint, old_owner: String, new_owner: String)
signal round_ended(winner: String)
signal tick_event(flag: FlagPoint, capturing_team: String)

const START_TICKETS := 300.0
const MAX_TICKETS := 400.0
const KILL_TICKET_LOSS := 1.0
const BLEED_PER_FLAG := 0.70      # 旗差每 1 面，每秒扣票
const MAX_BLEED_MULT := 4.0
const TICK_HZ := 10.0

var world: VoxelWorld
var flags: Array[FlagPoint] = []
var tickets := {"blue": START_TICKETS, "red": START_TICKETS}
var running := false
var winner := ""
var duration := 0.0
var _acc := 0.0
var _last_int := {"blue": -1, "red": -1}
var _cap_state: Dictionary = {}  # flag_id -> 上次的 cap_team/owner，用于事件音效


func setup(p_world: VoxelWorld) -> void:
	world = p_world
	for c in get_children():
		c.queue_free()
	flags.clear()
	_cap_state.clear()
	for def in world.capture_points:
		var f := FlagPoint.new()
		add_child(f)
		f.setup(def)
		f.owner_changed.connect(_on_flag_owner_changed)
		flags.append(f)
		_cap_state[str(def["id"])] = {"owner": f.owner_team, "cap_team": ""}
	reset_match()


func reset_match() -> void:
	tickets = {"blue": START_TICKETS, "red": START_TICKETS}
	_last_int = {"blue": -1, "red": -1}
	winner = ""
	duration = 0.0
	_acc = 0.0
	running = true
	for f in flags:
		f.reset(f.initial_team)
		_cap_state[f.flag_id] = {"owner": f.owner_team, "cap_team": ""}
	_tickets_changed()


func get_flag(id: String) -> FlagPoint:
	for f in flags:
		if f.flag_id == id:
			return f
	return null


func team_flag_counts() -> Dictionary:
	var c := {"blue": 0, "red": 0, "neutral": 0}
	for f in flags:
		c[f.owner_team] = int(c.get(f.owner_team, 0)) + 1
	return c


func tick(delta: float, soldiers: Array) -> void:
	if not running:
		return
	duration += delta
	_acc += delta
	var step := 1.0 / TICK_HZ
	while _acc >= step:
		_acc -= step
		_sim_step(step, soldiers)


func _sim_step(step: float, soldiers: Array) -> void:
	# 统计每个据点内双方活人
	for f in flags:
		var b := 0
		var r := 0
		for s in soldiers:
			if s == null or not is_instance_valid(s):
				continue
			if not s.alive or not s.spawned:
				continue
			if f.is_inside(s.global_position):
				if s.team == "blue":
					b += 1
				elif s.team == "red":
					r += 1
		f.tick(step, b, r)
		# 音效/事件（占点完成/开始）
		var st: Dictionary = _cap_state.get(f.flag_id, {"owner": f.owner_team, "cap_team": ""})
		if st["cap_team"] != f.cap_team and f.cap_team != "":
			tick_event.emit(f, f.cap_team)
		st["owner"] = f.owner_team
		st["cap_team"] = f.cap_team
		_cap_state[f.flag_id] = st
	# 流血：旗多的一方让旗少的一方掉票
	var counts := team_flag_counts()
	var bf := int(counts["blue"])
	var rf := int(counts["red"])
	var diff := bf - rf
	if diff > 0:
		tickets["red"] = maxf(0.0, float(tickets["red"]) - BLEED_PER_FLAG * minf(float(diff), MAX_BLEED_MULT) * step)
	elif diff < 0:
		tickets["blue"] = maxf(0.0, float(tickets["blue"]) - BLEED_PER_FLAG * minf(float(-diff), MAX_BLEED_MULT) * step)
	_tickets_changed()
	_check_end()


func register_kill(killer_team: String, victim_team: String) -> void:
	if not running:
		return
	if tickets.has(victim_team):
		tickets[victim_team] = maxf(0.0, float(tickets[victim_team]) - KILL_TICKET_LOSS)
		_tickets_changed()
		_check_end()


func add_tickets(team: String, amount: float) -> void:
	if tickets.has(team):
		tickets[team] = clampf(float(tickets[team]) + amount, 0.0, MAX_TICKETS)
		_tickets_changed()


func _tickets_changed() -> void:
	var bi := int(ceil(float(tickets["blue"])))
	var ri := int(ceil(float(tickets["red"])))
	if bi != int(_last_int["blue"]) or ri != int(_last_int["red"]):
		_last_int["blue"] = bi
		_last_int["red"] = ri
		tickets_changed.emit(float(tickets["blue"]), float(tickets["red"]))


func _check_end() -> void:
	if not running:
		return
	var b := float(tickets["blue"])
	var r := float(tickets["red"])
	if b <= 0.0 or r <= 0.0:
		running = false
		if b <= 0.0 and r <= 0.0:
			winner = "blue" if b >= r else "red"
		elif b <= 0.0:
			winner = "red"
		else:
			winner = "blue"
		round_ended.emit(winner)


func _on_flag_owner_changed(flag: FlagPoint, old_owner: String, new_owner: String) -> void:
	flag_changed.emit(flag, old_owner, new_owner)