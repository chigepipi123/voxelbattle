extends SceneTree
## Sfx 模块回归测试（无头运行）：
##   cd voxelbattle && godot --headless --path . --script res://tests/test_sfx.gd
## 覆盖：51 个必需音效是否齐全、WAV 格式/采样率/声道/循环点、构建耗时与内存体量、
##       16 路播放池真实播放与抢占、未知名字静默忽略只警告一次、start_loop/stop_loop/stop_all、静音开关。

const REQUIRED := [
	# 射击类（10）
	"shot_ak", "shot_m4", "shot_smg", "shot_lmg", "shot_sniper", "shot_shotgun", "shot_pistol", "shot_rpg", "cannon_tank", "mg_tank",
	# 换弹 / 操作（7）
	"mag_out", "mag_in", "bolt", "bolt_close", "pump", "dry_fire", "rpg_load",
	# 命中 / 反馈（6）
	"hitmarker", "hit_metal", "hit_wood", "hit_dirt", "hit_stone", "hit_flesh",
	# 爆炸（3）
	"explosion_small", "explosion_large", "grenade_bounce",
	# 移动（4）
	"step_dirt", "step_stone", "jump", "land",
	# 受伤 / 死亡（2）
	"hurt", "death",
	# 载具（2）
	"tank_engine", "tank_engine_start",
	# 玩法 / UI（13）
	"ui_click", "ui_hover", "ui_confirm", "ui_back", "capture_tick", "capture_done", "enemy_capture",
	"round_start", "victory", "defeat", "respawn", "heal", "ammo_pickup",
	# 环境循环（4）
	"amb_wind", "amb_rain", "amb_battle", "amb_fire",
]

const LOOP_NAMES := ["tank_engine", "amb_wind", "amb_rain", "amb_battle", "amb_fire"]
const MAX_BUILD_MS := 3000.0
const MAX_TOTAL_BYTES := 25 * 1024 * 1024

var _fails: int = 0


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fails += 1
		print("  FAIL ", msg)


func _init() -> void:
	# 先等一帧让 autoload 就位：project.godot 注册了 Sfx 就直接测真实 autoload；
	# 未注册（纯 --script 场景）则自己 load().new() 加入场景树来构建。
	await process_frame
	var owns_instance := false
	var s: Node = root.get_node_or_null("Sfx")
	if s == null:
		var script: Script = load("res://scripts/core/sfx.gd")
		if script == null:
			print("[test_sfx] 无法加载 res://scripts/core/sfx.gd")
			quit(1)
			return
		s = script.new()
		root.add_child(s)
		owns_instance = true
		await process_frame    # 等 _ready 跑完（构建音效 + 建好 16 路播放器）
	s.build()                  # 幂等；若 _ready 未触发则在此构建
	s.set_muted(false)         # 即便命令行带 --mute，测试也要真实驱动播放池

	# ================= 1. 名字覆盖与数量 =================
	for n in REQUIRED:
		_check(s.has(n), "缺少必需音效: " + n)
	_check(not s.has("definitely_not_a_sound"), "has() 对未知名字应返回 false")
	_check(not s.has(""), "has(\"\") 应返回 false")
	var names: Array = s.get_names()
	_check(names.size() == REQUIRED.size(), "音效总数应为 %d，实际 %d" % [REQUIRED.size(), names.size()])
	var loops_found := 0
	for n in LOOP_NAMES:
		if s.has(n):
			loops_found += 1
	_check(loops_found == LOOP_NAMES.size(), "循环音效应有 %d 个，实际 %d" % [LOOP_NAMES.size(), loops_found])

	# ================= 2. 流格式 / 循环点 / 内存 =================
	var total_bytes := 0
	var longest_name := ""
	var longest_s := 0.0
	var loop_bytes := 0
	var wav_count := 0
	var ext_count := 0
	for n in names:
		var st: AudioStream = s.get_stream(n)
		_check(st != null, "音效流为空: " + n)
		if st == null:
			continue
		var dur_s := st.get_length()
		if dur_s > longest_s:
			longest_s = dur_s
			longest_name = n
		if st is AudioStreamWAV:
			wav_count += 1
			var w := st as AudioStreamWAV
			var bytes := w.data.size()
			var frames := bytes / 2
			total_bytes += bytes
			_check(w.format == AudioStreamWAV.FORMAT_16_BITS, "非 16-bit PCM: " + n)
			_check(w.mix_rate == 22050, "采样率应为 22050: %s (%d)" % [n, w.mix_rate])
			_check(w.stereo == false, "应为单声道: " + n)
			_check(bytes > 1000 and bytes % 2 == 0, "PCM 数据异常: %s (%d bytes)" % [n, bytes])
			_check(frames >= 800, "音效过短: %s (%d 帧)" % [n, frames])
			if n in LOOP_NAMES:
				loop_bytes += bytes
				_check(w.loop_mode == AudioStreamWAV.LOOP_FORWARD, "循环模式应为 LOOP_FORWARD: " + n)
				_check(w.loop_begin == 0, "loop_begin 应为 0: " + n)
				# loop_end 是包含式上限，必须 <= frames - 1（写 frames 会越界读并闪退）
				_check(w.loop_end == frames - 1, "loop_end 应为 frames-1: %s (loop_end=%d, frames=%d)" % [n, w.loop_end, frames])
				_check(w.loop_end <= frames - 1 and w.loop_begin <= w.loop_end, "循环点越界: " + n)
			else:
				_check(w.loop_mode == AudioStreamWAV.LOOP_DISABLED, "非循环音效应为 LOOP_DISABLED: " + n)
				# 合成音效末尾应淡出归零（循环声靠首尾交叉淡化衔接，不查末样本）
				if w.data.size() >= 400:
					var fl := w.data.decode_s16(w.data.size() - 2)
					_check(absf(float(fl)) < 64.0, "尾样本未归零（收尾爆音）: %s (%d)" % [n, fl])
		else:
			ext_count += 1
			_check(dur_s > 0.05, "外部音效过短: %s (%.2fs)" % [n, dur_s])
			if st is AudioStreamOggVorbis:
				var ogg := st as AudioStreamOggVorbis
				if n in LOOP_NAMES:
					_check(ogg.loop, "外部循环音效未启用 loop: " + n)
				else:
					_check(not ogg.loop, "外部非循环音效不应 loop: " + n)
	_check(ext_count > 0 or wav_count == names.size(), "应使用外部素材或合成音效")
	print("[test_sfx] 外部素材=%d 个，合成/WAV=%d 个" % [ext_count, wav_count])

	var build_ms: float = float(s._build_ms)
	var total_mb := float(total_bytes) / (1024.0 * 1024.0)
	print("[test_sfx] 被测实例=%s" % ("手动实例化" if owns_instance else "autoload Sfx"))
	print("[test_sfx] 音效总数=%d（必需 %d，循环 %d）" % [names.size(), REQUIRED.size(), loops_found])
	print("[test_sfx] 构建耗时=%.1f ms（上限 %.0f ms）" % [build_ms, MAX_BUILD_MS])
	print("[test_sfx] 音频数据=%.1f KB / %.2f MB（上限 25 MB，其中循环占 %.1f KB）" % [float(total_bytes) / 1024.0, total_mb, float(loop_bytes) / 1024.0])
	print("[test_sfx] 最长音效=%s（%.2f s）" % [longest_name, longest_s])
	_check(build_ms > 0.0 and build_ms < MAX_BUILD_MS, "构建耗时超标: %.1f ms" % build_ms)
	_check(total_bytes < MAX_TOTAL_BYTES, "音频数据超过 25MB: %d bytes" % total_bytes)

	# ================= 3. 播放池 =================
	_check(s._players.size() == 16, "播放池应为 16 路，实际 %d" % s._players.size())
	for n in REQUIRED:
		s.play(n, 1.0, -3.0)
	var playing := 0
	for p in s._players:
		if p.playing:
			playing += 1
	_check(playing > 0, "play() 后没有任何播放器在播放")
	# 连续大量播放：验证池满时的抢占不报错，且仍有声音在播
	for i in 40:
		s.play("explosion_large" if i % 2 == 0 else "shot_ak", 0.9 + 0.02 * float(i), -6.0 + float(i))
	playing = 0
	for p in s._players:
		if p.playing:
			playing += 1
	_check(playing >= 1, "连续 play 后播放池全空")
	# 参数被正确写入
	s.stop_all()
	s.play("shot_ak", 0.5, -12.0)
	var found_param := false
	for p in s._players:
		if p.playing and p.stream == s.get_stream("shot_ak") and is_equal_approx(p.pitch_scale, 0.5) and absf(p.volume_db - (-12.0 + float(s._gain_db.get("shot_ak", 0.0)))) < 0.01:
			found_param = true
	_check(found_param, "play() 未正确写入 stream/pitch_scale/volume_db")
	# 未知名字：静默忽略，只记录一次警告
	s.play("__unknown_sfx__")
	s.play("__unknown_sfx__", 1.2, -3.0)
	_check(s._warned.has("__unknown_sfx__"), "未知音效名应记录警告")
	var warn_count := 0
	for k in s._warned.keys():
		if k == "__unknown_sfx__":
			warn_count += 1
	_check(warn_count == 1, "未知音效名警告应只记录一次")
	s.stop_all()

	# ================= 4. 循环声 =================
	for n in LOOP_NAMES:
		s.start_loop(n, -9.0)
		await process_frame
		var lp: AudioStreamPlayer = s._loops.get(n)
		_check(lp != null, "循环播放器未创建: " + n)
		if lp == null:
			continue
		_check(lp.playing, "循环未启动: " + n)
		_check(lp.stream == s.get_stream(n), "循环流不匹配: " + n)
		_check(absf(lp.volume_db - (-9.0 + float(s._gain_db.get(n, 0.0)))) < 0.01, "循环音量未按参数设置: " + n)
		_check(is_equal_approx(lp.pitch_scale, 1.0), "循环 pitch_scale 应为 1.0: " + n)
		if lp.stream is AudioStreamWAV:
			_check((lp.stream as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_FORWARD, "循环流 loop_mode 不正确: " + n)
		elif lp.stream is AudioStreamOggVorbis:
			_check((lp.stream as AudioStreamOggVorbis).loop, "循环流 OGG loop 未开启: " + n)
		else:
			_check(false, "循环流类型未知: " + n)
	# 播放中再次 start_loop（改音量）：先停后改属性再播，不应报错且生效
	s.start_loop("tank_engine", -4.0)
	await process_frame
	_check(s._loops["tank_engine"].playing, "重复 start_loop 后应仍在播放")
	_check(absf(s._loops["tank_engine"].volume_db - (-4.0 + float(s._gain_db.get("tank_engine", 0.0)))) < 0.01, "重复 start_loop 后音量未更新")
	# 已在播放且音量相同：重复 start_loop 幂等（保持播放，不重启）
	s.start_loop("tank_engine", -4.0)
	await process_frame
	_check(s._loops["tank_engine"].playing, "相同音量重复 start_loop 后应仍在播放")
	_check(absf(s._loops["tank_engine"].volume_db - (-4.0 + float(s._gain_db.get("tank_engine", 0.0)))) < 0.01, "相同音量重复 start_loop 后音量应保持")
	# stop_loop 单独停止
	s.stop_loop("tank_engine")
	await process_frame
	_check(not s._loops["tank_engine"].playing, "stop_loop 后仍在播放")
	s.stop_loop("never_started_loop")        # 未启动过的名字应静默忽略
	s.start_loop("__unknown_loop__")         # 未知循环名应记录警告且不崩溃
	_check(s._warned.has("__unknown_loop__"), "未知循环名应记录警告")

	# ================= 5. stop_all / 静音 =================
	s.play("shot_ak")
	s.stop_all()
	await process_frame
	var still := 0
	for p in s._players:
		if p.playing:
			still += 1
	for k in s._loops.keys():
		var lp2: AudioStreamPlayer = s._loops[k]
		if lp2.playing:
			still += 1
	_check(still == 0, "stop_all 后仍有 %d 路在播放" % still)
	# 静音开关：不启动播放
	s.set_muted(true)
	s.play("shot_sniper")
	s.start_loop("amb_wind", -6.0)
	await process_frame
	var still2 := 0
	for p in s._players:
		if p.playing:
			still2 += 1
	if s._loops.has("amb_wind") and s._loops["amb_wind"].playing:
		still2 += 1
	_check(still2 == 0, "静音状态下不应启动播放")
	_check(s.has("shot_sniper"), "静音状态下 has() 仍应可用")
	s.set_muted(false)
	await process_frame

	# ================= 汇总 =================
	s.stop_all()
	if owns_instance:
		# 给音频线程一点真实时间释放已停止的 Playback（否则退出时可能报 ObjectDB 泄漏）
		await create_timer(0.15).timeout
		s.queue_free()
	else:
		s.set_muted(true)
		await create_timer(0.15).timeout
	await process_frame
	await process_frame
	if _fails == 0:
		print("[test_sfx] TEST_SFX PASS")
	else:
		print("[test_sfx] TEST_SFX FAIL (%d 项失败)" % _fails)
	quit(0 if _fails == 0 else 1)
