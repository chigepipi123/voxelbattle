extends Node
## VOXEL BATTLEFIELD 程序化音效系统（autoload: Sfx）
## 启动时用纯 GDScript 合成全部 51 个音效（AudioStreamWAV，16-bit PCM 单声道 22.05kHz），不依赖任何外部音频素材。
##
## 运行时 API：
##   play(name, pitch = 1.0, vol_db = 0.0)   一次性音效，16 路音量池，满池时抢占最早的一路
##   has(name) -> bool
##   start_loop(name, vol_db = 0.0) / stop_loop(name)   循环声（引擎/环境），每个循环独立 AudioStreamPlayer
##   stop_all()   停止全部一次性播放与循环声
##   set_muted(muted) / build() / get_stream(name) / get_names()
##
## Godot 4.8 音频竞态规避：绝不在播放器处于 playing 状态时修改 volume_db / stream / pitch_scale；
## 一律「先 stop() → 写属性 → play()」。截图/预览/静音模式（--shot= / --preview= / --mute）照常构建，但跳过播放。

const SR := 22050
const SR_F := 22050.0
const INV_SR := 1.0 / 22050.0
const STEP := TAU / 22050.0
const VOICES := 16
const RNG_SEED := 20261221

## 循环类音效（构建时写入 LOOP_FORWARD 循环点）
const LOOP_NAMES := ["tank_engine", "amb_wind", "amb_rain", "amb_battle", "amb_fire"]

# 运行状态
var _streams: Dictionary = {}     # 名称 -> AudioStreamWAV
var _players: Array[AudioStreamPlayer] = []   # 16 路一次性音效音量池
var _loops: Dictionary = {}       # 名称 -> AudioStreamPlayer（按需创建，循环声独立）
var _next: int = 0                # 下一路待用播放器
var _silent: bool = false         # true 时跳过一切播放（构建仍进行）
var _built: bool = false
var _build_ms: float = 0.0
var _warned: Dictionary = {}      # 未知名字只警告一次
var _gain_db: Dictionary = {}     # 外部素材混音增益（来自 assets/audio/manifest.json）
var _external: Dictionary = {}    # 已替换为外部素材的音效名 -> 文件名


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_silent = _detect_silent()
	build()


## 检测截图/预览/静音参数：这些模式下照常构建音效（has() 可用），但不启动任何播放。
func _detect_silent() -> bool:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	args.append_array(OS.get_cmdline_args())
	for a in args:
		if a == "--mute" or a.begins_with("--shot=") or a.begins_with("--preview=") or a.begins_with("--game-shot="):
			return true
	return false


## 构建全部音效流与播放器（幂等，通常由 _ready 自动调用；_build_ms 记录构建耗时）。
func build() -> void:
	if _built:
		return
	var t0 := Time.get_ticks_usec()
	_build_streams()
	_load_external_audio()
	_build_players()
	_build_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	_built = true
	print("[Sfx] 已加载 %d 个音效（外部素材 %d 个，合成兜底 %d 个），耗时 %.1f ms" % [_streams.size(), _external.size(), _streams.size() - _external.size(), _build_ms])


## 若 assets/audio/manifest.json 存在，则用外部录制/素材包音效替换同名合成音（缺失的保留合成兜底）。
func _load_external_audio() -> void:
	var mf := "res://assets/audio/manifest.json"
	if not FileAccess.file_exists(mf):
		return
	var f := FileAccess.open(mf, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	if not (parsed is Dictionary):
		return
	for sname in parsed.keys():
		var e: Dictionary = parsed[sname]
		var file := str(e.get("file", ""))
		if file == "":
			continue
		var path := "res://assets/audio/" + file
		if not ResourceLoader.exists(path):
			continue
		var res = load(path)
		if res == null or not (res is AudioStream):
			continue
		var st: AudioStream = (res as AudioStream).duplicate()
		var is_loop := bool(e.get("loop", false))
		if st is AudioStreamOggVorbis:
			(st as AudioStreamOggVorbis).loop = is_loop
		elif st is AudioStreamWAV:
			var w := st as AudioStreamWAV
			if is_loop:
				w.loop_mode = AudioStreamWAV.LOOP_FORWARD
				w.loop_begin = 0
				w.loop_end = maxi(0, int(w.get_length() * float(w.mix_rate)) - 1)
			else:
				w.loop_mode = AudioStreamWAV.LOOP_DISABLED
		_streams[sname] = st
		_gain_db[sname] = float(e.get("gain_db", 0.0))
		_external[sname] = file


func _build_players() -> void:
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.name = "Voice%d" % i
		add_child(p)
		_players.append(p)


# =====================================================================
# 公开 API
# =====================================================================

## 播放一次性音效。name 不存在时静默忽略并只 push_warning 一次。
@warning_ignore("shadowed_variable_base_class")
func play(name: String, pitch: float = 1.0, vol_db: float = 0.0) -> void:
	if _silent or not _built:
		return
	var s: AudioStream = _streams.get(name)
	if s == null:
		_warn_missing(name)
		return
	# 优先找空闲播放器；全忙则抢占下一路（先 stop，再写属性，规避 4.8 音频线程竞态）
	var p: AudioStreamPlayer = null
	for i in VOICES:
		var idx := (_next + i) % VOICES
		if not _players[idx].playing:
			p = _players[idx]
			_next = (idx + 1) % VOICES
			break
	if p == null:
		p = _players[_next]
		_next = (_next + 1) % VOICES
		p.stop()
	p.stream = s
	p.pitch_scale = clampf(pitch, 0.25, 4.0)
	p.volume_db = clampf(vol_db + float(_gain_db.get(name, 0.0)), -80.0, 12.0)
	p.play()


## 是否存在该名字的音效。
@warning_ignore("shadowed_variable_base_class")
func has(name: String) -> bool:
	return _streams.has(name)


## 启动循环声（引擎/环境）。每个循环声独立 AudioStreamPlayer。
## 已在播放且音量相同则直接返回（可安全地重复调用）；音量有变化则先 stop 再改属性重播（规避 4.8 音频竞态）。
@warning_ignore("shadowed_variable_base_class")
func start_loop(name: String, vol_db: float = 0.0) -> void:
	if not _streams.has(name):
		_warn_missing(name)
		return
	if _silent or not _built:
		return
	var p: AudioStreamPlayer = _loops.get(name)
	if p == null:
		p = AudioStreamPlayer.new()
		p.name = "Loop_" + name
		add_child(p)
		_loops[name] = p
	var target_db := clampf(vol_db + float(_gain_db.get(name, 0.0)), -80.0, 12.0)
	if p.playing:
		if p.stream == _streams[name] and absf(p.volume_db - target_db) < 0.05:
			return
		p.stop()
	p.stream = _streams[name]
	p.pitch_scale = 1.0
	p.volume_db = target_db
	p.play()


## 停止指定循环声。
@warning_ignore("shadowed_variable_base_class")
func stop_loop(name: String) -> void:
	var p: AudioStreamPlayer = _loops.get(name)
	if p != null and p.playing:
		p.stop()


## 停止全部一次性音效与全部循环声。
func stop_all() -> void:
	for p in _players:
		if p.playing:
			p.stop()
	for k in _loops.keys():
		var lp: AudioStreamPlayer = _loops[k]
		if lp.playing:
			lp.stop()


## 设置静音：静音时停止全部播放，后续 play/start_loop 不启动播放（音效流仍可查询）。
func set_muted(muted: bool) -> void:
	_silent = muted
	if _silent:
		stop_all()


## 取音效流（调试/测试用）。
@warning_ignore("shadowed_variable_base_class")
func get_stream(name: String) -> AudioStream:
	return _streams.get(name)


## 全部已注册音效名（升序）。
func get_names() -> Array:
	var out: Array = _streams.keys()
	out.sort()
	return out


func _warn_missing(sfx_name: String) -> void:
	if _warned.has(sfx_name):
		return
	_warned[sfx_name] = true
	push_warning("[Sfx] 未知音效名: %s" % sfx_name)


# =====================================================================
# 公共合成工具
# =====================================================================

## 软饱和 + 归一化 + 编码为 16-bit 单声道 WAV。peak 为最终峰值（0..1），drive 越大谐波/压缩感越强。
## 非循环音效在末尾自动加 6ms 淡出，保证收尾归零、不产生截断爆音。
func _to_wav(buf: PackedFloat32Array, peak: float = 0.9, drive: float = 1.0, loop: bool = false) -> AudioStreamWAV:
	var n := buf.size()
	var m := 0.0001
	for i in n:
		var a := absf(buf[i])
		if a > m:
			m = a
	var g := drive / m
	var out_k := peak / tanh(drive)
	var fade_n := 0 if loop else mini(n, int(0.006 * SR_F))
	var fade_start := n - fade_n
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var v := tanh(buf[i] * g) * out_k
		if i >= fade_start:
			v *= float(n - 1 - i) / float(fade_n)
		data.encode_s16(i * 2, int(round(clampf(v, -0.999, 0.999) * 32767.0)))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SR
	wav.stereo = false
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		# 注意：loop_end 是「包含式」上限，合法范围 0..frames-1；写 frames 会让音频线程越界读并闪退（Godot PR #126578）
		wav.loop_end = maxi(0, n - 1)
	return wav


## 循环无缝化：raw 长度为 n + fade；返回 n 帧循环缓冲，把尾部 fade 帧等功率交叉淡入开头。
func _seamless(raw: PackedFloat32Array, n: int, fade: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = raw[i]
	if fade <= 0:
		return out
	var inv_f := (PI * 0.5) / float(fade)
	for i in fade:
		var a := float(i) * inv_f
		out[i] = raw[i] * sin(a) + raw[n + i] * cos(a)
	return out


## 在 buf 的 at_s 处叠加一次撞击：噪声瞬态（noise_lp<1 时做一阶低通）+ 若干衰减正弦泛音。
## partials: [[频率Hz, 相对振幅, 衰减率], ...]；gain 为总增益，noise_amt 为噪声瞬态相对强度。
func _overlay_hit(buf: PackedFloat32Array, rng: RandomNumberGenerator, at_s: float, gain: float, noise_decay: float, partials: Array, noise_lp: float = 1.0, noise_amt: float = 1.0) -> void:
	var n := buf.size()
	var start := int(at_s * SR_F)
	if start >= n:
		return
	# 1) 噪声瞬态
	if noise_amt > 0.0 and noise_decay > 0.0:
		var len_n := mini(n - start, int(5.0 / noise_decay * SR_F) + 1)
		var e := gain * noise_amt
		var k := exp(-noise_decay / SR_F)
		var lp := 0.0
		if noise_lp >= 0.999:
			for i in len_n:
				buf[start + i] += (rng.randf() * 2.0 - 1.0) * e
				e *= k
		else:
			for i in len_n:
				lp += (rng.randf() * 2.0 - 1.0 - lp) * noise_lp
				buf[start + i] += lp * e
				e *= k
	# 2) 衰减正弦泛音
	for p in partials:
		var hz: float = p[0]
		var rate: float = p[2]
		if rate <= 0.0:
			continue
		var amp: float = gain * float(p[1])
		var k2 := exp(-rate / SR_F)
		var len_p := mini(n - start, int(5.0 / rate * SR_F) + 1)
		var ph := 0.0
		var a := amp
		var dph := hz * STEP
		for i in len_p:
			buf[start + i] += sin(ph) * a
			ph += dph
			a *= k2


## 在 buf 的 at_s 处叠加一段带通噪声刮擦：attack_s 线性起音，随后以 decay 指数衰减，持续 dur_s。
## grit 控制混入的原始白噪声（高频颗粒）比例：金属刮擦用 1.0，布料/泥土用 0.2 左右。
func _overlay_scrape(buf: PackedFloat32Array, rng: RandomNumberGenerator, at_s: float, dur_s: float, gain: float, lp: float, decay: float, attack_s: float = 0.01, grit: float = 1.0) -> void:
	var n := buf.size()
	var start := int(at_s * SR_F)
	if start >= n:
		return
	var len_s := mini(n - start, int(dur_s * SR_F))
	var atk_n := maxi(1, int(attack_s * SR_F))
	var k := exp(-decay / SR_F)
	var e := 1.0
	var lp1 := 0.0
	var lp2 := 0.0
	var c2 := lp * 0.3
	for i in len_s:
		var w := rng.randf() * 2.0 - 1.0
		lp1 += (w - lp1) * lp
		lp2 += (lp1 - lp2) * c2
		var bp := lp1 - lp2 + w * 0.18 * grit
		var a := float(i + 1) / float(atk_n)
		if a > 1.0:
			a = 1.0
		buf[start + i] += bp * e * a * gain * 1.8
		e *= k


## 在 buf 的 at_s 处叠加一段衰减正弦；hz_to > 0 时音高在 5 个衰减时间常数内线性滑向 hz_to；attack_s 为线性起音。
func _overlay_tone(buf: PackedFloat32Array, at_s: float, hz: float, amp: float, decay: float, hz_to: float = -1.0, attack_s: float = 0.0) -> void:
	var n := buf.size()
	var start := int(at_s * SR_F)
	if start >= n:
		return
	var len_t := mini(n - start, int(6.0 / decay * SR_F) + 1)
	var k := exp(-decay / SR_F)
	var atk_n := maxi(1, int(attack_s * SR_F))
	var e := amp
	var ph := 0.0
	if hz_to > 0.0 and absf(hz_to - hz) > 0.01:
		var glide_n := maxi(1, int(5.0 / decay * SR_F))
		var df := (hz_to - hz) * STEP / float(glide_n)
		var dph := hz * STEP
		for i in len_t:
			var a := e
			if i < atk_n:
				a *= float(i + 1) / float(atk_n)
			buf[start + i] += sin(ph) * a
			ph += dph
			if i < glide_n:
				dph += df
			e *= k
	else:
		var dph2 := hz * STEP
		for i in len_t:
			var a2 := e
			if i < atk_n:
				a2 *= float(i + 1) / float(atk_n)
			buf[start + i] += sin(ph) * a2
			ph += dph2
			e *= k


## 叠加一个铜管/号角质感的音符：基频 + 1/n^1.15 谐波列（高次谐波衰减更快），带线性起音与指数衰减。
func _overlay_brass(buf: PackedFloat32Array, at_s: float, hz: float, amp: float, decay: float, attack_s: float = 0.02, harmonics: int = 6) -> void:
	var norm := 0.0
	for h in range(1, harmonics + 1):
		norm += 1.0 / pow(float(h), 1.15)
	var base := amp / norm
	for h in range(1, harmonics + 1):
		var hz_h := hz * float(h)
		if hz_h > 0.45 * SR_F:
			break
		var a := base / pow(float(h), 1.15)
		_overlay_tone(buf, at_s, hz_h, a, decay * (1.0 + 0.25 * float(h - 1)), -1.0, attack_s)


# =====================================================================
# 音效注册
# =====================================================================

func _build_streams() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = RNG_SEED
	var s := _streams

	# ---------------- 射击类（10）----------------
	# AK（7.62）：低频冲击沉、中频厚、带旷野回声
	s["shot_ak"] = _gen_gun(rng, {
		"dur": 0.42, "body_hi": 165.0, "body_lo": 52.0, "body_sweep": 38.0, "body_decay": 17.0, "body_amt": 0.95,
		"crack_amt": 1.0, "crack_decay": 65.0, "crack_lp": 0.36,
		"mid_amt": 0.85, "mid_decay": 34.0, "mid_cut": 0.22,
		"blast_amt": 0.9, "blast_decay": 30.0, "blast_cut": 0.09,
		"tail_amt": 2.0, "tail_decay": 9.5, "tail_cut": 0.30,
		"echo_amt": 1.5, "echo_decay": 7.0, "echoes": [[0.07, 0.45], [0.15, 0.25]],
		"drive": 2.0, "peak": 0.93,
	})
	# M4（5.56）：清脆、短促、高频爆裂更亮，低频更薄
	s["shot_m4"] = _gen_gun(rng, {
		"dur": 0.28, "body_hi": 215.0, "body_lo": 85.0, "body_sweep": 75.0, "body_decay": 34.0, "body_amt": 0.7,
		"crack_amt": 1.2, "crack_decay": 105.0, "crack_lp": 0.30,
		"mid_amt": 0.75, "mid_decay": 55.0, "mid_cut": 0.42,
		"blast_amt": 0.35, "blast_decay": 60.0, "blast_cut": 0.16,
		"tail_amt": 1.0, "tail_decay": 22.0, "tail_cut": 0.35,
		"echo_amt": 0.8, "echo_decay": 16.0, "echoes": [[0.06, 0.35]],
		"drive": 1.9, "peak": 0.92,
	})
	# 冲锋枪：更快更轻，几乎没有低频
	s["shot_smg"] = _gen_gun(rng, {
		"dur": 0.19, "body_hi": 250.0, "body_lo": 110.0, "body_sweep": 90.0, "body_decay": 55.0, "body_amt": 0.45,
		"crack_amt": 1.0, "crack_decay": 140.0, "crack_lp": 0.38,
		"mid_amt": 0.8, "mid_decay": 85.0, "mid_cut": 0.5,
		"blast_amt": 0.2, "blast_decay": 90.0, "blast_cut": 0.25,
		"tail_amt": 0.7, "tail_decay": 38.0, "tail_cut": 0.4,
		"echo_amt": 0.0, "drive": 1.7, "peak": 0.88,
	})
	# 轻机枪：厚重、带机械节奏感（额外叠加枪机组件的金属敲击）
	s["shot_lmg"] = _gen_gun(rng, {
		"dur": 0.44, "body_hi": 135.0, "body_lo": 42.0, "body_sweep": 32.0, "body_decay": 14.0, "body_amt": 1.15,
		"crack_amt": 0.95, "crack_decay": 60.0, "crack_lp": 0.38,
		"mid_amt": 0.9, "mid_decay": 30.0, "mid_cut": 0.2,
		"blast_amt": 1.1, "blast_decay": 22.0, "blast_cut": 0.075,
		"tail_amt": 2.2, "tail_decay": 8.0, "tail_cut": 0.26,
		"echo_amt": 1.6, "echo_decay": 6.5, "echoes": [[0.08, 0.5], [0.17, 0.3]],
		"clanks": [[0.046, 0.16, 880.0]],
		"drive": 2.3, "peak": 0.95,
	})
	# 栓动狙击：大威力、深沉、带多重滚动长尾音
	s["shot_sniper"] = _gen_gun(rng, {
		"dur": 1.0, "body_hi": 150.0, "body_lo": 34.0, "body_sweep": 26.0, "body_decay": 10.0, "body_amt": 1.25,
		"crack_amt": 1.3, "crack_decay": 55.0, "crack_lp": 0.28,
		"mid_amt": 0.95, "mid_decay": 24.0, "mid_cut": 0.18,
		"blast_amt": 1.4, "blast_decay": 14.0, "blast_cut": 0.06,
		"tail_amt": 2.8, "tail_decay": 4.8, "tail_cut": 0.24,
		"echo_amt": 2.4, "echo_decay": 3.6, "echoes": [[0.11, 0.7], [0.24, 0.55], [0.40, 0.4], [0.60, 0.28]],
		"drive": 2.5, "peak": 0.96,
	})
	# 霰弹枪：宽厚轰响（大量低中频冲击噪声 + 过载饱和），无清脆高频
	s["shot_shotgun"] = _gen_gun(rng, {
		"dur": 0.58, "body_hi": 124.0, "body_lo": 46.0, "body_sweep": 34.0, "body_decay": 15.0, "body_amt": 1.05,
		"crack_amt": 0.85, "crack_decay": 75.0, "crack_lp": 0.42,
		"mid_amt": 0.85, "mid_decay": 26.0, "mid_cut": 0.16,
		"blast_amt": 2.0, "blast_decay": 16.0, "blast_cut": 0.12,
		"tail_amt": 1.8, "tail_decay": 10.0, "tail_cut": 0.25,
		"echo_amt": 1.2, "echo_decay": 7.5, "echoes": [[0.09, 0.4]],
		"drive": 2.6, "peak": 0.95,
	})
	# 手枪：干脆利落的中高频 + 中等低频
	s["shot_pistol"] = _gen_gun(rng, {
		"dur": 0.22, "body_hi": 230.0, "body_lo": 100.0, "body_sweep": 85.0, "body_decay": 48.0, "body_amt": 0.6,
		"crack_amt": 1.05, "crack_decay": 130.0, "crack_lp": 0.35,
		"mid_amt": 0.85, "mid_decay": 70.0, "mid_cut": 0.32,
		"blast_amt": 0.35, "blast_decay": 70.0, "blast_cut": 0.16,
		"tail_amt": 0.8, "tail_decay": 30.0, "tail_cut": 0.36,
		"echo_amt": 0.7, "echo_decay": 24.0, "echoes": [[0.055, 0.35]],
		"drive": 1.9, "peak": 0.9,
	})
	# 坦克炮：超大次低频 + 巨大爆破 + 很长尾滚与多重回声
	s["cannon_tank"] = _gen_gun(rng, {
		"dur": 1.6, "body_hi": 110.0, "body_lo": 22.0, "body_sweep": 16.0, "body_decay": 5.5, "body_amt": 1.4,
		"crack_amt": 1.25, "crack_decay": 45.0, "crack_lp": 0.3,
		"mid_amt": 1.0, "mid_decay": 14.0, "mid_cut": 0.13,
		"blast_amt": 2.2, "blast_decay": 7.5, "blast_cut": 0.055,
		"tail_amt": 3.2, "tail_decay": 2.7, "tail_cut": 0.2,
		"echo_amt": 3.0, "echo_decay": 2.1, "echoes": [[0.16, 0.8], [0.38, 0.6], [0.66, 0.45], [0.95, 0.3]],
		"drive": 3.0, "peak": 0.97,
	})
	# 坦克机枪：厚重短促的连发单发，带一点金属机件声
	s["mg_tank"] = _gen_gun(rng, {
		"dur": 0.24, "body_hi": 160.0, "body_lo": 70.0, "body_sweep": 55.0, "body_decay": 34.0, "body_amt": 0.82,
		"crack_amt": 0.85, "crack_decay": 80.0, "crack_lp": 0.42,
		"mid_amt": 1.0, "mid_decay": 45.0, "mid_cut": 0.24,
		"blast_amt": 0.75, "blast_decay": 34.0, "blast_cut": 0.11,
		"tail_amt": 1.0, "tail_decay": 20.0, "tail_cut": 0.3,
		"echo_amt": 0.8, "echo_decay": 16.0, "echoes": [[0.06, 0.35]],
		"clanks": [[0.012, 0.3, 820.0]],
		"drive": 2.2, "peak": 0.93,
	})
	# 火箭筒发射：燃气弹射 + 逐渐变暗的尾焰喷流 + 低频余震（独立合成）
	s["shot_rpg"] = _gen_rpg(rng)

	# ---------------- 换弹 / 武器操作（7）----------------
	s["mag_out"] = _gen_mag_out(rng)
	s["mag_in"] = _gen_mag_in(rng)
	s["bolt"] = _gen_bolt(rng)
	s["bolt_close"] = _gen_bolt_close(rng)
	s["pump"] = _gen_pump(rng)
	s["dry_fire"] = _gen_dry_fire(rng)
	s["rpg_load"] = _gen_rpg_load(rng)

	# ---------------- 命中 / 反馈（6）----------------
	s["hitmarker"] = _gen_hitmarker(rng)
	s["hit_metal"] = _gen_hit_metal(rng)
	s["hit_wood"] = _gen_hit_wood(rng)
	s["hit_dirt"] = _gen_hit_dirt(rng)
	s["hit_stone"] = _gen_hit_stone(rng)
	s["hit_flesh"] = _gen_hit_flesh(rng)

	# ---------------- 爆炸（3）----------------
	s["explosion_small"] = _gen_explosion(rng, {
		"dur": 0.95, "boom_hi": 100.0, "boom_lo": 34.0, "boom_amt": 1.25, "boom_decay": 9.0, "boom_sweep": 24.0,
		"crack_amt": 1.0, "crack_decay": 150.0,
		"blast_amt": 2.8, "blast_cut": 0.12, "blast_decay": 9.0,
		"crunch_amt": 1.0, "crunch_cut": 0.3, "crunch_decay": 26.0,
		"tail_amt": 5.5, "tail_cut": 0.11, "tail_decay": 4.2,
		"echo_amt": 4.0, "echo_decay": 3.4, "echoes": [[0.13, 0.7], [0.30, 0.35]],
		"debris_amt": 0.55, "debris_start": 0.12, "debris_rate": 18.0, "debris_decay": 1.6,
		"drive": 2.8, "peak": 0.96,
	})
	s["explosion_large"] = _gen_explosion(rng, {
		"dur": 1.8, "boom_hi": 85.0, "boom_lo": 21.0, "boom_amt": 1.45, "boom_decay": 4.6, "boom_sweep": 14.0,
		"crack_amt": 1.15, "crack_decay": 115.0,
		"blast_amt": 3.4, "blast_cut": 0.10, "blast_decay": 5.2,
		"crunch_amt": 1.15, "crunch_cut": 0.27, "crunch_decay": 17.0,
		"tail_amt": 7.0, "tail_cut": 0.09, "tail_decay": 2.3,
		"echo_amt": 5.0, "echo_decay": 1.9, "echoes": [[0.20, 0.85], [0.52, 0.6], [0.92, 0.4]],
		"debris_amt": 0.75, "debris_start": 0.16, "debris_rate": 20.0, "debris_decay": 1.4,
		"drive": 3.4, "peak": 0.98,
	})
	s["grenade_bounce"] = _gen_grenade_bounce(rng)

	# ---------------- 移动（4）----------------
	s["step_dirt"] = _gen_step_dirt(rng)
	s["step_stone"] = _gen_step_stone(rng)
	s["jump"] = _gen_jump(rng)
	s["land"] = _gen_land(rng)

	# ---------------- 受伤 / 死亡（2）----------------
	s["hurt"] = _gen_hurt(rng)
	s["death"] = _gen_death(rng)

	# ---------------- 载具（2）----------------
	s["tank_engine"] = _gen_tank_engine(rng)
	s["tank_engine_start"] = _gen_tank_engine_start(rng)

	# ---------------- 玩法 / UI（13）----------------
	s["ui_click"] = _gen_ui_click(rng)
	s["ui_hover"] = _gen_ui_hover(rng)
	s["ui_confirm"] = _gen_ui_confirm(rng)
	s["ui_back"] = _gen_ui_back(rng)
	s["capture_tick"] = _gen_capture_tick(rng)
	s["capture_done"] = _gen_capture_done(rng)
	s["enemy_capture"] = _gen_enemy_capture(rng)
	s["round_start"] = _gen_round_start(rng)
	s["victory"] = _gen_victory(rng)
	s["defeat"] = _gen_defeat(rng)
	s["respawn"] = _gen_respawn(rng)
	s["heal"] = _gen_heal(rng)
	s["ammo_pickup"] = _gen_ammo_pickup(rng)

	# ---------------- 环境循环（4）----------------
	s["amb_wind"] = _gen_amb_wind(rng)
	s["amb_rain"] = _gen_amb_rain(rng)
	s["amb_battle"] = _gen_amb_battle(rng)
	s["amb_fire"] = _gen_amb_fire(rng)


# =====================================================================
# 射击类合成
# =====================================================================

## 通用枪声：crack（高频爆裂）+ mid（中频枪口砰）+ blast（低频冲击噪声）+ body（下扫低频冲击）+ tail/echo（尾音与延迟回声）。
## 每层都用乘法递推的指数包络，主循环内不做 exp/pow，保证构建速度。
## 可选 clanks: [[时刻s, 增益, 金属泛音Hz], ...] 叠加机械敲击。
func _gen_gun(rng: RandomNumberGenerator, cfg: Dictionary) -> AudioStreamWAV:
	var dur: float = cfg["dur"]
	var n := int(dur * SR_F)
	var buf := PackedFloat32Array()
	buf.resize(n)

	var body_amt: float = cfg.get("body_amt", 1.0)
	var body_hi: float = cfg.get("body_hi", 170.0)
	var body_lo: float = cfg.get("body_lo", 55.0)
	var k_sweep := exp(-float(cfg.get("body_sweep", 40.0)) / SR_F)
	var k_body := exp(-float(cfg.get("body_decay", 20.0)) / SR_F)
	var crack_amt: float = cfg.get("crack_amt", 0.9)
	var crack_lp: float = cfg.get("crack_lp", 0.35)
	var k_crack := exp(-float(cfg.get("crack_decay", 95.0)) / SR_F)
	var mid_amt: float = cfg.get("mid_amt", 0.8)
	var mid_cut: float = cfg.get("mid_cut", 0.25)
	var k_mid := exp(-float(cfg.get("mid_decay", 35.0)) / SR_F)
	var blast_amt: float = cfg.get("blast_amt", 0.0)
	var blast_cut: float = cfg.get("blast_cut", 0.1)
	var k_blast := exp(-float(cfg.get("blast_decay", 25.0)) / SR_F)
	var tail_amt: float = cfg.get("tail_amt", 1.5)
	var tail_cut: float = cfg.get("tail_cut", 0.28)
	var k_tail := exp(-float(cfg.get("tail_decay", 10.0)) / SR_F)
	var echo_amt: float = cfg.get("echo_amt", 0.0)
	var k_echo := exp(-float(cfg.get("echo_decay", 8.0)) / SR_F)
	var echoes: Array = cfg.get("echoes", [])
	var echo_at: Array[int] = []
	var echo_gain: Array[float] = []
	for e in echoes:
		echo_at.append(int(float(e[0]) * SR_F))
		echo_gain.append(float(e[1]))
	var echo_n := echo_at.size()
	var echo_idx := 0

	var e_body := 1.0
	var e_sweep := 1.0
	var e_crack := 1.0
	var e_mid := 1.0
	var e_blast := 1.0
	var e_tail := 1.0
	var e_echo := 0.0
	var phase := 0.0
	var lp_crack := 0.0
	var lp_mid := 0.0
	var lp_blast := 0.0
	var lp_tail := 0.0
	var lp_tail2 := 0.0
	var body_span := body_hi - body_lo
	var has_blast := blast_amt > 0.0

	for i in n:
		while echo_idx < echo_n and i >= echo_at[echo_idx]:
			e_echo += echo_gain[echo_idx]
			echo_idx += 1
		var w := rng.randf() * 2.0 - 1.0
		# 1) 低频冲击：从 body_hi 下扫到 body_lo 的正弦
		phase += (body_lo + body_span * e_sweep) * STEP
		var v := sin(phase) * e_body * body_amt
		e_body *= k_body
		e_sweep *= k_sweep
		# 2) 高频爆裂：白噪声减去一阶低通得到高通
		lp_crack += (w - lp_crack) * crack_lp
		v += (w - lp_crack) * e_crack * crack_amt
		e_crack *= k_crack
		# 3) 中频枪口
		lp_mid += (w - lp_mid) * mid_cut
		v += lp_mid * e_mid * mid_amt
		e_mid *= k_mid
		# 4) 低频冲击噪声（blast）
		if has_blast:
			lp_blast += (w - lp_blast) * blast_cut
			v += lp_blast * e_blast * blast_amt
			e_blast *= k_blast
		# 5) 尾音 + 延迟回声（两级低通噪声）
		lp_tail += (w - lp_tail) * tail_cut
		lp_tail2 += (lp_tail - lp_tail2) * tail_cut
		v += lp_tail2 * (e_tail * tail_amt + e_echo * echo_amt)
		e_tail *= k_tail
		e_echo *= k_echo
		buf[i] = v
	# 机械敲击层（轻机枪/坦克机枪）
	for c in cfg.get("clanks", []):
		var c_at: float = c[0]
		var c_gain: float = c[1]
		var c_hz: float = c[2]
		_overlay_hit(buf, rng, c_at, c_gain, 75.0, [[c_hz, 0.4, 36.0], [c_hz * 1.62, 0.22, 46.0]], 1.0, 0.9)
	return _to_wav(buf, float(cfg.get("peak", 0.92)), float(cfg.get("drive", 1.8)))


## 火箭筒发射：先「咚」的燃气弹射，再是逐渐变暗的尾焰喷流（带通噪声下扫）+ 高频嘶声 + 低频余震。
func _gen_rpg(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var dur := 1.05
	var n := int(dur * SR_F)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var e_body := 1.0
	var e_crack := 1.0
	var e_blast := 1.0
	var e_jet := 1.0
	var e_cut := 1.0
	var e_hiss := 1.0
	var e_tail := 1.0
	var k_body := exp(-17.0 / SR_F)
	var k_crack := exp(-75.0 / SR_F)
	var k_blast := exp(-22.0 / SR_F)
	var k_jet := exp(-3.0 / SR_F)     # 尾焰总包络：约 0.7s 长尾
	var k_cut := exp(-4.2 / SR_F)     # 带通上沿下扫：喷流越来越暗
	var k_hiss := exp(-5.0 / SR_F)
	var k_tail := exp(-3.4 / SR_F)
	var phase := 0.0
	var lp_crack := 0.0
	var lp_blast := 0.0
	var lp_fast := 0.0
	var lp_slow := 0.0
	var lp_tail := 0.0
	var lp_tail2 := 0.0
	for i in n:
		var t := float(i) * INV_SR
		var w := rng.randf() * 2.0 - 1.0
		# 弹射冲击（低频 + 爆裂 + 低通噪声）
		phase += (46.0 + 70.0 * e_body) * STEP
		var v := sin(phase) * e_body * 1.05
		e_body *= k_body
		lp_crack += (w - lp_crack) * 0.35
		v += (w - lp_crack) * e_crack * 0.75
		e_crack *= k_crack
		lp_blast += (w - lp_blast) * 0.11
		v += lp_blast * e_blast * 1.6
		e_blast *= k_blast
		# 尾焰喷流：带通噪声中心随时间下移（lp_fast - lp_slow），起音 30ms
		var c_fast := 0.04 + 0.40 * e_cut
		lp_fast += (w - lp_fast) * c_fast
		lp_slow += (lp_fast - lp_slow) * (c_fast * 0.22)
		var atk := smoothstep(0.0, 0.03, t)
		v += (lp_fast - lp_slow) * e_jet * atk * 2.4
		e_cut *= k_cut
		e_jet *= k_jet
		# 高频嘶嘶声
		v += (w - lp_fast) * e_hiss * atk * 0.18
		e_hiss *= k_hiss
		# 低频余震（两级低通）
		lp_tail += (w - lp_tail) * 0.06
		lp_tail2 += (lp_tail - lp_tail2) * 0.06
		v += lp_tail2 * e_tail * 9.5
		e_tail *= k_tail
		buf[i] = v
	return _to_wav(buf, 0.94, 2.0)


# =====================================================================
# 换弹 / 武器操作
# =====================================================================

## 退弹匣：按卡榫的脆响 → 抽离摩擦 → 弹匣离手闷响
func _gen_mag_out(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.30 * SR_F))
	_overlay_hit(buf, rng, 0.0, 0.75, 170.0, [[1900.0, 0.2, 120.0], [2900.0, 0.11, 160.0]], 1.0, 0.7)
	_overlay_scrape(buf, rng, 0.015, 0.13, 0.5, 0.35, 30.0, 0.012)
	_overlay_hit(buf, rng, 0.155, 0.8, 120.0, [[140.0, 0.72, 42.0], [310.0, 0.3, 60.0]], 1.0, 0.8)
	return _to_wav(buf, 0.8, 1.5)


## 上弹匣：滑轨推入 → 插到底的闷「咔」→ 卡榫锁定的金属脆响
func _gen_mag_in(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.36 * SR_F))
	_overlay_scrape(buf, rng, 0.0, 0.10, 0.45, 0.4, 38.0, 0.01)
	_overlay_hit(buf, rng, 0.10, 0.9, 135.0, [[96.0, 0.9, 34.0], [420.0, 0.22, 70.0]], 1.0, 0.85)
	_overlay_hit(buf, rng, 0.225, 0.6, 190.0, [[2350.0, 0.32, 75.0], [3480.0, 0.16, 95.0], [1180.0, 0.14, 60.0]], 1.0, 0.7)
	return _to_wav(buf, 0.85, 1.6)


## 拉栓：上抬摩擦 → 到位撞击与金属余鸣 → 抽壳钩回弹的小响
func _gen_bolt(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.32 * SR_F))
	_overlay_scrape(buf, rng, 0.0, 0.10, 0.45, 0.5, 46.0, 0.008)
	_overlay_hit(buf, rng, 0.105, 0.78, 150.0, [[1880.0, 0.3, 38.0], [2740.0, 0.18, 52.0], [960.0, 0.14, 30.0]], 1.0, 0.75)
	_overlay_hit(buf, rng, 0.175, 0.38, 200.0, [[1320.0, 0.18, 55.0]], 1.0, 0.8)
	return _to_wav(buf, 0.82, 1.5)


## 推栓闭锁：短促滑动 + 扎实的金属「咔嗒」+ 轻微余振
func _gen_bolt_close(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.24 * SR_F))
	_overlay_scrape(buf, rng, 0.0, 0.05, 0.38, 0.55, 65.0, 0.004)
	_overlay_hit(buf, rng, 0.0, 0.98, 125.0, [[108.0, 0.55, 34.0], [2520.0, 0.36, 40.0], [1480.0, 0.26, 34.0], [3420.0, 0.13, 55.0]], 1.0, 1.05)
	_overlay_hit(buf, rng, 0.075, 0.32, 190.0, [[3120.0, 0.18, 70.0], [1560.0, 0.1, 55.0]], 1.0, 0.8)
	return _to_wav(buf, 0.88, 1.6)


## 霰弹泵动：后拉「咔」→ 前推「嚓」两段式机械声
func _gen_pump(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.48 * SR_F))
	_overlay_scrape(buf, rng, 0.0, 0.11, 0.55, 0.45, 40.0, 0.008)
	_overlay_hit(buf, rng, 0.085, 0.75, 140.0, [[1240.0, 0.22, 42.0], [2150.0, 0.18, 55.0], [150.0, 0.55, 38.0]], 1.0, 0.85)
	_overlay_scrape(buf, rng, 0.20, 0.12, 0.5, 0.5, 36.0, 0.01)
	_overlay_hit(buf, rng, 0.30, 0.9, 120.0, [[105.0, 0.75, 32.0], [2250.0, 0.26, 44.0], [3350.0, 0.14, 60.0]], 1.0, 0.85)
	return _to_wav(buf, 0.86, 1.6)


## 空仓击发：清脆干瘪的一声「咔」，无低频无尾音
func _gen_dry_fire(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.14 * SR_F))
	_overlay_hit(buf, rng, 0.0, 0.95, 235.0, [[3100.0, 0.3, 95.0], [4300.0, 0.14, 120.0], [240.0, 0.36, 60.0]], 1.0, 0.9)
	_overlay_hit(buf, rng, 0.024, 0.32, 260.0, [[1750.0, 0.2, 110.0]], 1.0, 0.8)
	return _to_wav(buf, 0.76, 1.35)


## 装填火箭弹：低沉滑入发射筒 → 顶到底闷响 → 卡扣 → 保险销
func _gen_rpg_load(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.70 * SR_F))
	_overlay_scrape(buf, rng, 0.0, 0.30, 0.5, 0.22, 13.0, 0.03)
	_overlay_hit(buf, rng, 0.33, 0.9, 110.0, [[102.0, 0.95, 26.0], [640.0, 0.25, 45.0]], 1.0, 0.85)
	_overlay_hit(buf, rng, 0.40, 0.45, 170.0, [[1850.0, 0.22, 55.0]], 1.0, 0.75)
	_overlay_hit(buf, rng, 0.52, 0.5, 190.0, [[2650.0, 0.24, 70.0], [1750.0, 0.12, 60.0]], 1.0, 0.75)
	return _to_wav(buf, 0.84, 1.55)


# =====================================================================
# 命中 / 反馈
# =====================================================================

## 命中提示：清脆短促的「叮」（两个高频正弦 + 极小噪声瞬态，在枪声里也听得清）
func _gen_hitmarker(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.085 * SR_F))
	_overlay_tone(buf, 0.0, 1760.0, 0.66, 82.0, 1560.0, 0.001)
	_overlay_tone(buf, 0.0, 2637.0, 0.34, 110.0, -1.0, 0.001)
	_overlay_hit(buf, rng, 0.0, 0.32, 260.0, [])
	return _to_wav(buf, 0.82, 1.15)


## 金属命中：非谐泛音列 + 轻微下滑的跳弹「叮——」
func _gen_hit_metal(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.66 * SR_F))
	_overlay_hit(buf, rng, 0.0, 0.7, 200.0, [], 1.0, 1.0)
	_overlay_tone(buf, 0.0, 1260.0, 0.58, 6.0, 1040.0, 0.001)
	_overlay_tone(buf, 0.0, 1890.0, 0.4, 8.0, 1620.0, 0.001)
	_overlay_tone(buf, 0.0, 2720.0, 0.28, 11.5, 2380.0, 0.001)
	_overlay_tone(buf, 0.0, 3650.0, 0.2, 15.0, -1.0, 0.001)
	_overlay_tone(buf, 0.0, 4870.0, 0.12, 22.0, -1.0, 0.001)
	_overlay_tone(buf, 0.0, 155.0, 0.3, 44.0, 120.0, 0.001)
	return _to_wav(buf, 0.84, 1.25)


## 木板命中：短促中频噪声 + 约 230Hz 木质共鸣 + 一点高频裂口
func _gen_hit_wood(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.22 * SR_F))
	_overlay_hit(buf, rng, 0.0, 0.8, 75.0, [[235.0, 0.5, 50.0], [565.0, 0.26, 82.0], [910.0, 0.13, 120.0]], 0.42, 0.9)
	_overlay_tone(buf, 0.0, 112.0, 0.36, 40.0, 92.0, 0.001)
	return _to_wav(buf, 0.8, 1.45)


## 泥土命中：闷闷的低频「噗」+ 少量沙粒碎响
func _gen_hit_dirt(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.22 * SR_F))
	_overlay_tone(buf, 0.0, 92.0, 0.48, 34.0, 68.0, 0.002)
	_overlay_hit(buf, rng, 0.0, 0.95, 32.0, [], 0.14, 1.15)
	_overlay_scrape(buf, rng, 0.008, 0.09, 0.28, 0.62, 52.0, 0.006)
	return _to_wav(buf, 0.76, 1.4)


## 石头命中：干脆的「啪」（亮噪声）+ 石质中频 + 低闷底
func _gen_hit_stone(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.24 * SR_F))
	_overlay_hit(buf, rng, 0.0, 0.9, 150.0, [[960.0, 0.3, 70.0], [1900.0, 0.2, 105.0], [430.0, 0.24, 60.0], [180.0, 0.26, 48.0]], 0.82, 1.0)
	_overlay_hit(buf, rng, 0.0, 0.4, 48.0, [], 0.42, 1.0)
	return _to_wav(buf, 0.86, 1.5)


## 血肉命中：湿闷的「噗」（低通噪声 + 下扫低音）+ 湿润中频摩擦
func _gen_hit_flesh(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.21 * SR_F))
	_overlay_tone(buf, 0.0, 112.0, 0.55, 34.0, 70.0, 0.001)
	_overlay_hit(buf, rng, 0.0, 0.95, 36.0, [], 0.12, 1.25)
	_overlay_scrape(buf, rng, 0.006, 0.11, 0.36, 0.26, 30.0, 0.008, 0.2)
	_overlay_hit(buf, rng, 0.0, 0.45, 110.0, [], 0.55, 0.9)
	return _to_wav(buf, 0.82, 1.55)


# =====================================================================
# 爆炸
# =====================================================================

## 通用爆炸：次低频下扫 boom + 爆破噪声 + 中频碎裂 + 低频尾滚 + 延迟闷响回声 + 溅射碎屑噼啪。
func _gen_explosion(rng: RandomNumberGenerator, cfg: Dictionary) -> AudioStreamWAV:
	var dur: float = cfg["dur"]
	var n := int(dur * SR_F)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var boom_hi: float = cfg.get("boom_hi", 95.0)
	var boom_lo: float = cfg.get("boom_lo", 32.0)
	var boom_amt: float = cfg.get("boom_amt", 1.3)
	var k_boom := exp(-float(cfg.get("boom_decay", 8.0)) / SR_F)
	var k_sweep := exp(-float(cfg.get("boom_sweep", 20.0)) / SR_F)
	var crack_amt: float = cfg.get("crack_amt", 1.0)
	var k_crack := exp(-float(cfg.get("crack_decay", 140.0)) / SR_F)
	var blast_amt: float = cfg.get("blast_amt", 3.0)
	var blast_cut: float = cfg.get("blast_cut", 0.11)
	var k_blast := exp(-float(cfg.get("blast_decay", 8.0)) / SR_F)
	var crunch_amt: float = cfg.get("crunch_amt", 1.0)
	var crunch_cut: float = cfg.get("crunch_cut", 0.3)
	var k_crunch := exp(-float(cfg.get("crunch_decay", 22.0)) / SR_F)
	var tail_amt: float = cfg.get("tail_amt", 5.0)
	var tail_cut: float = cfg.get("tail_cut", 0.1)
	var k_tail := exp(-float(cfg.get("tail_decay", 4.0)) / SR_F)
	var echo_amt: float = cfg.get("echo_amt", 0.0)
	var k_echo := exp(-float(cfg.get("echo_decay", 3.0)) / SR_F)
	var echoes: Array = cfg.get("echoes", [])
	var echo_at: Array[int] = []
	var echo_gain: Array[float] = []
	for e in echoes:
		echo_at.append(int(float(e[0]) * SR_F))
		echo_gain.append(float(e[1]))
	var echo_n := echo_at.size()
	var echo_idx := 0
	# 碎屑噼啪：从 debris_start 秒开始，密度 debris_rate 次/秒并随时间指数衰减
	var debris_amt: float = cfg.get("debris_amt", 0.0)
	var debris_start := int(float(cfg.get("debris_start", 0.12)) * SR_F)
	var debris_p := float(cfg.get("debris_rate", 16.0)) * INV_SR
	var k_debris := exp(-float(cfg.get("debris_decay", 1.6)) / SR_F)
	var has_debris := debris_amt > 0.0

	var e_boom := 1.0
	var e_sweep := 1.0
	var e_crack := 1.0
	var e_blast := 1.0
	var e_crunch := 1.0
	var e_tail := 1.0
	var e_echo := 0.0
	var d_env := 1.0
	var cr_e := 0.0
	var cr_k := 0.99
	var cr_lp := 0.7
	var cr_a := 0.0
	var phase := 0.0
	var lp_hp := 0.0
	var lp_blast := 0.0
	var lp_crunch := 0.0
	var lp_tail := 0.0
	var lp_tail2 := 0.0
	var lp_cr := 0.0
	var boom_span := boom_hi - boom_lo

	for i in n:
		while echo_idx < echo_n and i >= echo_at[echo_idx]:
			e_echo += echo_gain[echo_idx]
			echo_idx += 1
		var w := rng.randf() * 2.0 - 1.0
		# 1) 次低频下扫 boom
		phase += (boom_lo + boom_span * e_sweep) * STEP
		var v := sin(phase) * e_boom * boom_amt
		e_boom *= k_boom
		e_sweep *= k_sweep
		# 2) 初始爆裂（高通噪声）
		lp_hp += (w - lp_hp) * 0.35
		v += (w - lp_hp) * e_crack * crack_amt
		e_crack *= k_crack
		# 3) 主爆破噪声（一阶低通）
		lp_blast += (w - lp_blast) * blast_cut
		v += lp_blast * e_blast * blast_amt
		e_blast *= k_blast
		# 4) 中频碎裂
		lp_crunch += (w - lp_crunch) * crunch_cut
		v += lp_crunch * e_crunch * crunch_amt
		e_crunch *= k_crunch
		# 5) 低频尾滚 + 延迟回声（两级低通）
		lp_tail += (w - lp_tail) * tail_cut
		lp_tail2 += (lp_tail - lp_tail2) * tail_cut
		v += lp_tail2 * (e_tail * tail_amt + e_echo * echo_amt)
		e_tail *= k_tail
		e_echo *= k_echo
		# 6) 溅射碎屑
		if has_debris and i >= debris_start:
			if rng.randf() < debris_p * d_env:
				cr_a = 0.25 + rng.randf() * 0.75
				cr_k = exp(-(160.0 + rng.randf() * 240.0) / SR_F)
				cr_lp = 0.5 + rng.randf() * 0.45
			cr_e *= cr_k
			lp_cr += (w - lp_cr) * cr_lp
			v += (w - lp_cr) * cr_e * cr_a * debris_amt
			d_env *= k_debris
		buf[i] = v
	return _to_wav(buf, float(cfg.get("peak", 0.96)), float(cfg.get("drive", 2.8)))


## 手雷弹跳：偏高的金属「叮」（短促、无长尾，可与 hit_metal 区分）
func _gen_grenade_bounce(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.24 * SR_F))
	_overlay_hit(buf, rng, 0.0, 0.8, 220.0, [[1480.0, 0.42, 44.0], [2360.0, 0.3, 56.0], [3290.0, 0.19, 72.0], [4120.0, 0.11, 95.0], [190.0, 0.34, 52.0]], 1.0, 0.85)
	return _to_wav(buf, 0.8, 1.25)


# =====================================================================
# 移动 / 受伤 / 死亡
# =====================================================================

## 泥土脚步：软底闷响 + 细碎沙土
func _gen_step_dirt(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.17 * SR_F))
	_overlay_tone(buf, 0.0, 84.0, 0.52, 42.0, 62.0, 0.002)
	_overlay_hit(buf, rng, 0.0, 0.85, 42.0, [], 0.13, 1.0)
	_overlay_scrape(buf, rng, 0.005, 0.085, 0.28, 0.4, 42.0, 0.008, 0.2)
	return _to_wav(buf, 0.7, 1.35)


## 石板脚步：比泥土更亮、更短促的鞋底「嗒」
func _gen_step_stone(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.15 * SR_F))
	_overlay_tone(buf, 0.0, 150.0, 0.4, 60.0, 110.0, 0.002)
	_overlay_hit(buf, rng, 0.0, 0.9, 150.0, [[760.0, 0.24, 90.0], [1680.0, 0.13, 115.0]], 0.68, 1.0)
	_overlay_scrape(buf, rng, 0.0, 0.05, 0.3, 0.75, 90.0, 0.003, 0.8)
	return _to_wav(buf, 0.74, 1.4)


## 起跳：蹬地闷响 + 衣物/气流「嗖」
func _gen_jump(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.26 * SR_F))
	_overlay_tone(buf, 0.0, 105.0, 0.4, 36.0, 74.0, 0.004)
	_overlay_hit(buf, rng, 0.0, 0.55, 70.0, [], 0.2, 1.0)
	_overlay_scrape(buf, rng, 0.018, 0.19, 0.45, 0.24, 13.0, 0.045, 0.15)
	return _to_wav(buf, 0.64, 1.25)


## 落地：低频重闷响 + 缓冲噪声 + 装备/扣具的两次磕碰
func _gen_land(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.32 * SR_F))
	_overlay_tone(buf, 0.0, 82.0, 0.8, 29.0, 46.0, 0.002)
	_overlay_hit(buf, rng, 0.0, 1.0, 44.0, [[130.0, 0.42, 42.0]], 0.2, 1.05)
	_overlay_scrape(buf, rng, 0.0, 0.11, 0.35, 0.35, 34.0, 0.005, 0.4)
	_overlay_hit(buf, rng, 0.075, 0.42, 190.0, [[1650.0, 0.16, 70.0], [2480.0, 0.1, 85.0]], 1.0, 0.8)
	_overlay_hit(buf, rng, 0.135, 0.28, 210.0, [[2450.0, 0.12, 85.0]], 1.0, 0.8)
	return _to_wav(buf, 0.84, 1.65)


## 受伤：一记闷击 + 短促痛哼（下滑基频谐波列经简单共振峰滤波）+ 气息噪声
func _gen_hurt(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var dur := 0.36
	var n := int(dur * SR_F)
	var buf := PackedFloat32Array()
	buf.resize(n)
	# 1) 闷击
	_overlay_tone(buf, 0.0, 150.0, 0.8, 26.0, 68.0, 0.002)
	_overlay_hit(buf, rng, 0.0, 0.7, 55.0, [], 0.14, 1.0)
	# 2) 痛哼
	var start := int(0.012 * SR_F)
	var phase := 0.0
	var e_f := 1.0
	var e_v := 1.0
	var k_f := exp(-2.6 / SR_F)
	var k_v := exp(-8.5 / SR_F)
	var atk_n := int(0.014 * SR_F)
	var res1 := 0.0
	var res2 := 0.0
	var br := 0.0
	for i in range(start, n):
		var fi := i - start
		phase += (84.0 + 72.0 * e_f) * STEP
		e_f *= k_f
		var saw := sin(phase) + 0.5 * sin(phase * 2.0) + 0.34 * sin(phase * 3.0) + 0.24 * sin(phase * 4.0) + 0.18 * sin(phase * 5.0) + 0.14 * sin(phase * 6.0)
		res1 += (saw - res1) * 0.24
		res2 += (saw - res2) * 0.055
		br += (rng.randf() * 2.0 - 1.0 - br) * 0.2
		var a := float(fi + 1) / float(atk_n) if fi < atk_n else 1.0
		buf[i] += ((res1 - res2) * 1.55 + br * 0.5) * e_v * a
		e_v *= k_v
	return _to_wav(buf, 0.86, 1.8)


## 死亡：长下滑的痛哼（0.72s）→ 0.56s 倒地闷响 + 装备磕碰
func _gen_death(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var dur := 0.95
	var n := int(dur * SR_F)
	var buf := PackedFloat32Array()
	buf.resize(n)
	# 1) 垂死的痛哼
	var phase := 0.0
	var e_f := 1.0
	var e_v := 1.0
	var e_br := 1.0
	var k_f := exp(-1.9 / SR_F)
	var k_v := exp(-3.4 / SR_F)
	var k_br := exp(-5.5 / SR_F)
	var res1 := 0.0
	var res2 := 0.0
	var br := 0.0
	var atk_n := int(0.02 * SR_F)
	var voice_len := int(0.72 * SR_F)
	for i in voice_len:
		phase += (62.0 + 105.0 * e_f) * STEP
		e_f *= k_f
		var saw := sin(phase) + 0.55 * sin(phase * 2.0 + 0.3) + 0.4 * sin(phase * 3.0 + 0.7) + 0.28 * sin(phase * 4.0 + 0.2) + 0.2 * sin(phase * 5.0) + 0.14 * sin(phase * 6.0)
		res1 += (saw - res1) * 0.22
		res2 += (saw - res2) * 0.05
		br += (rng.randf() * 2.0 - 1.0 - br) * 0.2
		var a := float(i + 1) / float(atk_n) if i < atk_n else 1.0
		var fall := 1.0 - smoothstep(0.50, 0.72, float(i) * INV_SR)
		buf[i] += ((res1 - res2) * 1.45 + br * 0.6) * e_v * a * fall
		e_v *= k_v
		e_br *= k_br
	# 2) 倒地闷响 + 装备磕碰
	_overlay_tone(buf, 0.56, 72.0, 1.25, 19.0, 38.0, 0.003)
	_overlay_hit(buf, rng, 0.56, 0.95, 30.0, [], 0.11, 1.0)
	_overlay_scrape(buf, rng, 0.565, 0.14, 0.4, 0.3, 26.0, 0.006)
	_overlay_hit(buf, rng, 0.66, 0.4, 190.0, [[1650.0, 0.2, 70.0], [2650.0, 0.12, 85.0]], 1.0, 0.8)
	_overlay_hit(buf, rng, 0.715, 0.3, 210.0, [[2250.0, 0.14, 80.0]], 1.0, 0.8)
	return _to_wav(buf, 0.9, 1.9)


# =====================================================================
# 载具
# =====================================================================

## 坦克柴油机怠速循环（2.0s 无缝）：发火基频 27Hz 及谐波（整数周期）+ 13.5Hz 突突调幅 + 低通噪声喘息。
## 正弦部分在 2s 内为整数周期可完美衔接；噪声部分靠首尾 0.25s 等功率交叉淡化衔接。
func _gen_tank_engine(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var loop_s := 2.0
	var fade_s := 0.25
	var n := int(loop_s * SR_F)
	var fd := int(fade_s * SR_F)
	var raw := PackedFloat32Array()
	raw.resize(n + fd)
	var lp1 := 0.0
	var lp2 := 0.0
	var lp3 := 0.0
	for i in raw.size():
		var t := float(i) * INV_SR
		var ph := TAU * 27.0 * t
		# 基频 27Hz 偏「体感」，能量更多放在 54~300Hz 的谐波上，手机扬声器也听得到
		var tone := 0.42 * sin(ph) + 0.8 * sin(ph * 2.0 + 0.4) + 0.7 * sin(ph * 3.0 + 1.1)
		tone += 0.56 * sin(ph * 4.0 + 0.2) + 0.42 * sin(ph * 5.0 + 2.0) + 0.3 * sin(ph * 7.0 + 0.8)
		tone += 0.2 * sin(ph * 9.0 + 2.6) + 0.12 * sin(ph * 11.0 + 1.4)
		var chug := 0.66 + 0.34 * sin(TAU * 13.5 * t + 0.6)
		chug *= 0.88 + 0.12 * sin(TAU * 7.0 * t + 1.9)
		var w := rng.randf() * 2.0 - 1.0
		lp1 += (w - lp1) * 0.025
		lp2 += (w - lp2) * 0.10
		lp3 += (w - lp3) * 0.55
		var rumble := lp1 * 2.8 + lp2 * 1.4
		var clatter := (w - lp3) * (0.5 + 0.5 * sin(ph * 2.0)) * 0.2
		raw[i] = tone * chug * 0.5 + rumble * 0.55 + clatter
	var buf := _seamless(raw, n, fd)
	return _to_wav(buf, 0.86, 1.35, true)


## 坦克引擎启动：0~0.55s 起动机拖转（间歇发火脉冲 + 齿轮啸叫），0.55s 点火成功、转速冲高再回落到怠速附近。
func _gen_tank_engine_start(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var dur := 1.7
	var n := int(dur * SR_F)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp1 := 0.0
	var lp2 := 0.0
	var lp3 := 0.0
	var phase := 0.0
	var phase_w := 0.0
	for i in n:
		var t := float(i) * INV_SR
		var w := rng.randf() * 2.0 - 1.0
		var f := 0.0
		var fire_env := 0.0
		var whine_env := 0.0
		if t < 0.55:
			# 拖转阶段：起动机带不动，发火断断续续
			f = 16.0 + 2.0 * sin(TAU * 4.0 * t)
			fire_env = 0.22 + 0.42 * pow(0.5 + 0.5 * sin(TAU * 16.0 * t - PI * 0.5), 2.0)
			whine_env = 1.0 - smoothstep(0.45, 0.62, t)
		else:
			# 点火成功：0.55→0.97s 转速冲高，之后回落
			var u := t - 0.55
			if u < 0.42:
				f = 22.0 + 30.0 * smoothstep(0.0, 0.42, u)
			else:
				f = 52.0 - 19.0 * smoothstep(0.0, 0.73, u - 0.42)
			fire_env = 1.0 + 0.16 * sin(TAU * 9.0 * t)
		phase += f * STEP
		var h := 0.55 * sin(phase) + 0.72 * sin(phase * 2.0 + 0.4) + 0.6 * sin(phase * 3.0 + 1.0) + 0.46 * sin(phase * 4.0 + 0.3) + 0.34 * sin(phase * 5.0 + 1.8) + 0.2 * sin(phase * 7.0 + 0.6)
		var chug := 0.62 + 0.38 * sin(phase * 0.5 + 0.4)
		lp1 += (w - lp1) * 0.025
		lp2 += (w - lp2) * 0.11
		lp3 += (w - lp3) * 0.55
		var v := h * chug * fire_env * 0.5
		v += (lp1 * 4.0 + lp2 * 1.0) * (0.25 + 0.75 * fire_env) * 0.55
		v += (w - lp3) * chug * fire_env * 0.14
		if whine_env > 0.0:
			phase_w += (360.0 + 60.0 * sin(TAU * 5.0 * t)) * STEP
			v += (sin(phase_w) * 0.16 + sin(phase_w * 2.03) * 0.07) * whine_env
			v += (w - lp3) * whine_env * 0.12
		v *= (1.0 - smoothstep(1.42, 1.7, t)) * smoothstep(0.0, 0.01, t)
		buf[i] = v
	return _to_wav(buf, 0.88, 1.5)


# =====================================================================
# 玩法 / UI 提示音
# =====================================================================

## UI 点击：干净利落的高频「嗒」
func _gen_ui_click(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.085 * SR_F))
	_overlay_tone(buf, 0.0, 1250.0, 0.7, 95.0, -1.0, 0.0012)
	_overlay_tone(buf, 0.0, 2520.0, 0.22, 170.0, -1.0, 0.001)
	_overlay_hit(buf, rng, 0.0, 0.3, 260.0, [])
	return _to_wav(buf, 0.72, 1.1)


## UI 悬停：更轻更柔的高频短音
func _gen_ui_hover(_rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.06 * SR_F))
	_overlay_tone(buf, 0.0, 1860.0, 0.55, 135.0, -1.0, 0.002)
	_overlay_tone(buf, 0.0, 3720.0, 0.1, 200.0, -1.0, 0.002)
	return _to_wav(buf, 0.5, 1.0)


## UI 确认：上行五度双音 E5 → B5，带铃音泛音
func _gen_ui_confirm(_rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.30 * SR_F))
	_overlay_tone(buf, 0.0, 659.25, 0.55, 22.0, -1.0, 0.003)
	_overlay_tone(buf, 0.0, 1318.51, 0.18, 30.0, -1.0, 0.003)
	_overlay_tone(buf, 0.0, 1977.76, 0.07, 36.0, -1.0, 0.003)
	_overlay_tone(buf, 0.075, 987.77, 0.62, 15.0, -1.0, 0.003)
	_overlay_tone(buf, 0.075, 1975.53, 0.2, 23.0, -1.0, 0.003)
	_overlay_tone(buf, 0.075, 2963.3, 0.08, 30.0, -1.0, 0.003)
	return _to_wav(buf, 0.78, 1.15)


## UI 返回：下行双音 G5 → D5，柔和收尾
func _gen_ui_back(_rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.27 * SR_F))
	_overlay_tone(buf, 0.0, 783.99, 0.5, 28.0, -1.0, 0.004)
	_overlay_tone(buf, 0.0, 392.0, 0.16, 30.0, -1.0, 0.004)
	_overlay_tone(buf, 0.065, 587.33, 0.55, 19.0, -1.0, 0.004)
	_overlay_tone(buf, 0.065, 293.66, 0.15, 21.0, -1.0, 0.004)
	_overlay_tone(buf, 0.065, 1174.66, 0.1, 28.0, -1.0, 0.004)
	return _to_wav(buf, 0.7, 1.08)


## 占点滴答：类似声呐的短促「嘀」
func _gen_capture_tick(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.11 * SR_F))
	_overlay_tone(buf, 0.0, 1040.0, 0.62, 58.0, -1.0, 0.0015)
	_overlay_tone(buf, 0.0, 1560.0, 0.26, 80.0, -1.0, 0.0015)
	_overlay_tone(buf, 0.0, 3120.0, 0.08, 110.0, -1.0, 0.001)
	_overlay_hit(buf, rng, 0.0, 0.25, 280.0, [])
	return _to_wav(buf, 0.74, 1.1)


## 占点完成：C 大调上行琶音 C5-E5-G5-C6 + 低音支撑 + 高音闪光
func _gen_capture_done(_rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.85 * SR_F))
	var notes := [[523.25, 0.0], [659.25, 0.085], [783.99, 0.17], [1046.5, 0.255]]
	for nt in notes:
		var hz: float = nt[0]
		var at: float = nt[1]
		_overlay_tone(buf, at, hz, 0.58, 5.5, -1.0, 0.004)
		_overlay_tone(buf, at, hz * 2.0, 0.24, 8.0, -1.0, 0.004)
		_overlay_tone(buf, at, hz * 3.0, 0.1, 11.0, -1.0, 0.004)
	_overlay_tone(buf, 0.255, 261.63, 0.32, 3.8, -1.0, 0.01)
	_overlay_tone(buf, 0.255, 1567.98, 0.12, 6.0, -1.0, 0.004)
	_overlay_tone(buf, 0.30, 2093.0, 0.08, 7.0, -1.0, 0.004)
	return _to_wav(buf, 0.86, 1.2)


## 敌方占领：A 小调下行 A4-F4-D4-A3，音色更暗更沉 + 低音压迫
func _gen_enemy_capture(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.98 * SR_F))
	_overlay_hit(buf, rng, 0.0, 0.55, 18.0, [[55.0, 0.8, 10.0]], 0.12, 1.0)
	var notes := [[440.0, 0.0], [349.23, 0.13], [293.66, 0.26], [220.0, 0.39]]
	for nt in notes:
		var hz: float = nt[0]
		var at: float = nt[1]
		_overlay_tone(buf, at, hz, 0.58, 5.5, -1.0, 0.006)
		_overlay_tone(buf, at, hz * 1.006, 0.2, 5.5, -1.0, 0.006)
		_overlay_tone(buf, at, hz * 2.0, 0.34, 8.0, -1.0, 0.005)
		_overlay_tone(buf, at, hz * 3.0, 0.22, 11.0, -1.0, 0.005)
	_overlay_tone(buf, 0.39, 110.0, 0.5, 2.2, -1.0, 0.02)
	_overlay_tone(buf, 0.39, 110.88, 0.25, 2.2, -1.0, 0.02)
	_overlay_tone(buf, 0.39, 220.0, 0.22, 3.0, -1.0, 0.02)
	return _to_wav(buf, 0.86, 1.35)


## 回合开始：两声战鼓 + 上行号角 G4 → C5
func _gen_round_start(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(1.35 * SR_F))
	_overlay_hit(buf, rng, 0.0, 0.85, 26.0, [[92.0, 0.85, 13.0], [55.0, 0.5, 10.0]], 0.12, 1.0)
	_overlay_brass(buf, 0.0, 391.99, 0.58, 2.4, 0.03, 6)
	_overlay_hit(buf, rng, 0.34, 0.8, 26.0, [[86.0, 0.85, 13.0], [52.0, 0.5, 10.0]], 0.12, 1.0)
	_overlay_brass(buf, 0.34, 523.25, 0.62, 1.7, 0.025, 7)
	_overlay_brass(buf, 0.34, 261.63, 0.3, 1.7, 0.025, 4)
	return _to_wav(buf, 0.88, 1.3)


## 胜利：号角上行琶音 G4-B4-D5-G5，随后和弦定格 + 鼓点 + 镲片
func _gen_victory(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(1.65 * SR_F))
	_overlay_hit(buf, rng, 0.0, 0.55, 24.0, [[88.0, 0.8, 13.0]], 0.12, 1.0)
	_overlay_brass(buf, 0.0, 391.99, 0.56, 2.9, 0.02, 6)
	_overlay_brass(buf, 0.13, 493.88, 0.56, 2.7, 0.02, 6)
	_overlay_brass(buf, 0.26, 587.33, 0.58, 2.5, 0.02, 6)
	# 0.39s 终和弦
	_overlay_hit(buf, rng, 0.39, 0.85, 22.0, [[96.0, 0.9, 11.0], [48.0, 0.55, 8.0]], 0.11, 1.0)
	_overlay_brass(buf, 0.39, 391.99, 0.36, 1.6, 0.018, 6)
	_overlay_brass(buf, 0.39, 493.88, 0.34, 1.6, 0.018, 6)
	_overlay_brass(buf, 0.39, 587.33, 0.36, 1.6, 0.018, 6)
	_overlay_brass(buf, 0.39, 783.99, 0.56, 1.55, 0.015, 7)
	_overlay_brass(buf, 0.39, 1567.98, 0.16, 2.2, 0.015, 4)
	# 镲片：缓衰减亮噪声
	_overlay_hit(buf, rng, 0.39, 0.28, 5.5, [], 0.75, 1.0)
	_overlay_hit(buf, rng, 0.39, 0.2, 5.5, [], 1.0, 0.25)
	return _to_wav(buf, 0.92, 1.7)


## 失败：低沉的下行小调 E4-D4-C4-A3 + 末尾低音拖尾与闷鼓
func _gen_defeat(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(1.75 * SR_F))
	_overlay_brass(buf, 0.0, 329.63, 0.58, 3.4, 0.03, 6)
	_overlay_brass(buf, 0.19, 293.66, 0.58, 3.2, 0.03, 6)
	_overlay_brass(buf, 0.38, 261.63, 0.6, 2.8, 0.03, 6)
	_overlay_brass(buf, 0.57, 220.0, 0.52, 1.35, 0.035, 6)
	_overlay_brass(buf, 0.57, 110.0, 0.42, 1.05, 0.04, 4)
	_overlay_hit(buf, rng, 0.57, 0.62, 24.0, [[78.0, 0.85, 13.0], [44.0, 0.5, 9.0]], 0.1, 1.0)
	return _to_wav(buf, 0.84, 1.25)


## 重生：低频到高频的上升光束 + 三连闪光铃音
func _gen_respawn(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.6 * SR_F))
	_overlay_tone(buf, 0.0, 262.0, 0.42, 5.5, 1046.5, 0.04)
	_overlay_tone(buf, 0.0, 131.0, 0.26, 4.0, -1.0, 0.03)
	_overlay_hit(buf, rng, 0.02, 0.22, 6.5, [], 0.3, 0.8)
	_overlay_tone(buf, 0.30, 1174.66, 0.5, 9.0, -1.0, 0.006)
	_overlay_tone(buf, 0.36, 1760.0, 0.22, 12.0, -1.0, 0.006)
	_overlay_tone(buf, 0.42, 2349.3, 0.1, 14.0, -1.0, 0.006)
	return _to_wav(buf, 0.8, 1.15)


## 治疗：柔和的 E5-B5-E6 上行三连音 + 高频微光，起音较慢避免刺耳
func _gen_heal(_rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.56 * SR_F))
	_overlay_tone(buf, 0.0, 659.25, 0.42, 10.0, -1.0, 0.014)
	_overlay_tone(buf, 0.075, 987.77, 0.42, 9.5, -1.0, 0.014)
	_overlay_tone(buf, 0.15, 1318.51, 0.42, 9.0, -1.0, 0.014)
	_overlay_tone(buf, 0.225, 1975.53, 0.22, 7.5, -1.0, 0.02)
	_overlay_tone(buf, 0.24, 2637.02, 0.09, 9.0, -1.0, 0.02)
	_overlay_tone(buf, 0.0, 329.63, 0.3, 4.0, -1.0, 0.03)
	_overlay_tone(buf, 0.15, 329.63, 0.22, 3.5, -1.0, 0.03)
	return _to_wav(buf, 0.68, 1.05)


## 拾取弹药：两下金属弹匣磕碰 + 上行确认双音
func _gen_ammo_pickup(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(int(0.4 * SR_F))
	_overlay_hit(buf, rng, 0.0, 0.58, 190.0, [[2350.0, 0.3, 70.0], [3520.0, 0.16, 90.0], [1180.0, 0.14, 55.0]], 1.0, 0.85)
	_overlay_hit(buf, rng, 0.065, 0.48, 200.0, [[2820.0, 0.26, 80.0], [1890.0, 0.14, 60.0]], 1.0, 0.85)
	_overlay_tone(buf, 0.12, 587.33, 0.42, 22.0, -1.0, 0.003)
	_overlay_tone(buf, 0.12, 1174.66, 0.12, 28.0, -1.0, 0.003)
	_overlay_tone(buf, 0.19, 880.0, 0.46, 15.0, -1.0, 0.003)
	_overlay_tone(buf, 0.19, 1760.0, 0.14, 22.0, -1.0, 0.003)
	return _to_wav(buf, 0.82, 1.2)


# =====================================================================
# 环境循环
# =====================================================================

## 环境风声（4.0s 循环）：低频气流 + 中频风体 + 阵风呼啸（带通噪声随阵风起伏）
func _gen_amb_wind(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var loop_s := 4.0
	var fade_s := 0.5
	var n := int(loop_s * SR_F)
	var fd := int(fade_s * SR_F)
	var raw := PackedFloat32Array()
	raw.resize(n + fd)
	var lp_lo := 0.0
	var lp_mid := 0.0
	var lp_fast := 0.0
	var lp_slow := 0.0
	for i in raw.size():
		var t := float(i) * INV_SR
		var w := rng.randf() * 2.0 - 1.0
		var gust := 0.52 + 0.32 * sin(TAU * 0.5 * t) + 0.16 * sin(TAU * 0.75 * t + 1.3)
		var gust_hi := 0.2 + 0.8 * pow(0.5 + 0.5 * sin(TAU * 0.5 * t + 0.9), 2.0)
		lp_lo += (w - lp_lo) * 0.018
		lp_mid += (w - lp_mid) * 0.075
		lp_fast += (w - lp_fast) * 0.22
		lp_slow += (lp_fast - lp_slow) * 0.05
		var v := lp_lo * 3.6 * (0.7 + 0.3 * gust)
		v += lp_mid * 2.0 * gust
		v += (lp_fast - lp_slow) * 0.9 * gust_hi * gust
		raw[i] = v
	var buf := _seamless(raw, n, fd)
	return _to_wav(buf, 0.72, 1.1, true)


## 雨声（3.5s 循环）：雨幕嘶声 + 中频雨点 + 低频雨幕 + 随机高频雨滴颗粒
func _gen_amb_rain(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var loop_s := 3.5
	var fade_s := 0.35
	var n := int(loop_s * SR_F)
	var fd := int(fade_s * SR_F)
	var raw := PackedFloat32Array()
	raw.resize(n + fd)
	var lp_hi := 0.0
	var lp_mid := 0.0
	var lp_lo := 0.0
	var lp_pat := 0.0
	var d_ph := 0.0
	var d_hz := 2000.0
	var d_env := 0.0
	var d_k := 0.99
	var p_tick := 60.0 * INV_SR
	for i in raw.size():
		var t := float(i) * INV_SR
		var w := rng.randf() * 2.0 - 1.0
		# 雨幕嘶声（一阶低通做高通）
		lp_hi += (w - lp_hi) * 0.35
		var hiss := (w - lp_hi) * 0.24
		lp_mid += (w - lp_mid) * 0.55
		var mid := lp_mid * 0.36
		lp_lo += (w - lp_lo) * 0.035
		var wash := lp_lo * 3.2 * (0.8 + 0.2 * sin(TAU * (2.0 / loop_s) * t))
		# 雨滴颗粒：随机触发短促衰减正弦
		if rng.randf() < p_tick:
			d_ph = 0.0
			d_hz = 1500.0 + rng.randf() * 2900.0
			d_env = 0.12 + rng.randf() * 0.32
			d_k = exp(-(90.0 + rng.randf() * 130.0) / SR_F)
		d_ph += d_hz * STEP
		d_env *= d_k
		var drop := sin(d_ph) * d_env
		lp_pat += (w - lp_pat) * 0.12
		raw[i] = hiss * 0.85 + mid * (0.75 + 0.25 * sin(TAU * 0.57 * t)) + wash * 0.85 + drop * 0.65
	var buf := _seamless(raw, n, fd)
	return _to_wav(buf, 0.6, 1.15, true)


## 在环境中叠加一声远处闷炮：两级低通「轰」声 + 被距离削掉高频的闷爆破 + 次低频下扫。
func _overlay_far_boom(raw: PackedFloat32Array, rng: RandomNumberGenerator, at_s: float, gain: float, tone_hz: float) -> void:
	var n := raw.size()
	var start := int(at_s * SR_F)
	if start >= n:
		return
	var len_b := mini(n - start, int(1.35 * SR_F))
	var lp1 := 0.0
	var lp2 := 0.0
	var lp3 := 0.0
	var e_noise := 1.0
	var e_crack := 1.0
	var e_sub := 1.0
	var k_noise := exp(-3.2 / SR_F)
	var k_crack := exp(-16.0 / SR_F)
	var k_sub := exp(-4.0 / SR_F)
	var phase := 0.0
	for i in len_b:
		var t := float(i) * INV_SR
		var w := rng.randf() * 2.0 - 1.0
		lp1 += (w - lp1) * 0.05
		lp2 += (lp1 - lp2) * 0.05
		var v := lp2 * e_noise * 9.0
		e_noise *= k_noise
		lp3 += (w - lp3) * 0.22
		v += lp3 * e_crack * 0.9
		e_crack *= k_crack
		phase += (tone_hz + 26.0 * e_sub) * STEP
		v += sin(phase) * e_sub * 0.7
		e_sub *= k_sub
		raw[start + i] += v * gain * smoothstep(0.0, 0.02, t)


## 远处零星交火（闷掉高频的短促噪声爆点）
func _overlay_far_pop(raw: PackedFloat32Array, rng: RandomNumberGenerator, at_s: float, gain: float) -> void:
	_overlay_hit(raw, rng, at_s, gain, 55.0, [[110.0, 0.5, 45.0]], 0.3, 1.0)


## 战场氛围（6.0s 循环）：风声底噪 + 4 声远近不一的闷炮（带压低的爆破与次低频）+ 零星远处交火
func _gen_amb_battle(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var loop_s := 6.0
	var fade_s := 0.6
	var n := int(loop_s * SR_F)
	var fd := int(fade_s * SR_F)
	var raw := PackedFloat32Array()
	raw.resize(n + fd)
	var lp_lo := 0.0
	var lp_mid := 0.0
	for i in raw.size():
		var t := float(i) * INV_SR
		var w := rng.randf() * 2.0 - 1.0
		var gust := 0.62 + 0.24 * sin(TAU * (1.0 / loop_s) * t) + 0.14 * sin(TAU * (2.0 / loop_s) * t + 1.7)
		lp_lo += (w - lp_lo) * 0.022
		lp_mid += (w - lp_mid) * 0.08
		raw[i] = (lp_lo * 3.4 + lp_mid * 1.4) * gust
	# 远处闷炮（避开首尾 0.6s 交叉淡化区）
	var booms := [[0.85, 1.0, 44.0], [2.20, 0.75, 39.0], [3.20, 0.9, 47.0], [4.55, 0.65, 36.0]]
	for b in booms:
		_overlay_far_boom(raw, rng, float(b[0]), float(b[1]), float(b[2]))
	# 零星远处步枪点射
	var pops := [1.10, 1.32, 1.50, 1.72, 2.72, 2.86, 3.66, 3.80, 3.98, 5.06, 5.24, 5.42]
	for p in pops:
		_overlay_far_pop(raw, rng, p, 0.16 + rng.randf() * 0.08)
	var buf := _seamless(raw, n, fd)
	return _to_wav(buf, 0.74, 1.2, true)


## 火焰（3.5s 循环）：低频火焰轰鸣 + 呼吸起伏 + 随机噼啪爆点 + 低频呼的爆燃
func _gen_amb_fire(rng: RandomNumberGenerator) -> AudioStreamWAV:
	var loop_s := 3.5
	var fade_s := 0.3
	var n := int(loop_s * SR_F)
	var fd := int(fade_s * SR_F)
	var raw := PackedFloat32Array()
	raw.resize(n + fd)
	var lp_roar := 0.0
	var lp_mid := 0.0
	var lp_cr := 0.0
	var lp_puff := 0.0
	var cr_e := 0.0
	var cr_k := 0.99
	var cr_lp := 0.8
	var puff_e := 0.0
	var puff_k := 0.99
	var p_cr := 30.0 * INV_SR
	var p_puff := 4.5 * INV_SR
	for i in raw.size():
		var t := float(i) * INV_SR
		var w := rng.randf() * 2.0 - 1.0
		lp_roar += (w - lp_roar) * 0.03
		lp_mid += (w - lp_mid) * 0.11
		var breath := 0.72 + 0.28 * sin(TAU * 0.86 * t + 0.4) * sin(TAU * 0.33 * t + 1.7)
		# 噼啪：随机短促高频噪声脉冲（约 22% 概率为更响的爆点）
		if rng.randf() < p_cr:
			cr_e = 0.35 + rng.randf() * 0.9
			if rng.randf() < 0.22:
				cr_e *= 1.9
			cr_k = exp(-(160.0 + rng.randf() * 280.0) / SR_F)
			cr_lp = 0.55 + rng.randf() * 0.45
		cr_e *= cr_k
		lp_cr += (w - lp_cr) * cr_lp
		var crackle := (w - lp_cr) * cr_e
		# 低频「呼」的爆燃
		if rng.randf() < p_puff:
			puff_e = 0.5 + rng.randf() * 0.6
			puff_k = exp(-(22.0 + rng.randf() * 18.0) / SR_F)
		puff_e *= puff_k
		lp_puff += (w - lp_puff) * 0.06
		var v := lp_roar * 3.4 * breath + lp_mid * 1.2 * (0.8 + 0.2 * sin(TAU * 1.3 * t))
		v += crackle * 0.9 + lp_puff * puff_e * 4.2
		raw[i] = v
	var buf := _seamless(raw, n, fd)
	return _to_wav(buf, 0.74, 1.35, true)
