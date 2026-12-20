class_name VoxelAtmosphere
extends RefCounted
## 战场氛围：残骸/废墟火焰（CPUParticles3D 火焰 + 火星 + 黑烟，外加橙红 OmniLight3D 闪烁，由 VoxelWorld._process 驱动）。
## 仅使用 CPUParticles3D + 无阴影 OmniLight3D，quality=fast / mobile 下同样可用。

static var _blob_tex: ImageTexture = null
static var _flame_mat: StandardMaterial3D = null
static var _smoke_mat: StandardMaterial3D = null


static func _blob_texture() -> ImageTexture:
	if _blob_tex != null:
		return _blob_tex
	var size := 32
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var dx := (float(x) + 0.5) / float(size) * 2.0 - 1.0
			var dy := (float(y) + 0.5) / float(size) * 2.0 - 1.0
			var d := sqrt(dx * dx + dy * dy)
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	img.generate_mipmaps()
	_blob_tex = ImageTexture.create_from_image(img)
	return _blob_tex


static func _mat_flame() -> StandardMaterial3D:
	if _flame_mat != null:
		return _flame_mat
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _blob_texture()
	m.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_receive_shadows = true
	_flame_mat = m
	return m


static func _mat_smoke(tex: Texture2D) -> StandardMaterial3D:
	if _smoke_mat != null:
		return _smoke_mat
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = tex if tex != null else _blob_texture()
	m.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_receive_shadows = true
	_smoke_mat = m
	return m


static func build_fires(world: VoxelWorld) -> void:
	world.fires.clear()
	var smoke_tex: Texture2D = null
	if ResourceLoader.exists("res://assets/textures/fx_smoke.png"):
		smoke_tex = load("res://assets/textures/fx_smoke.png")
	var idx := 0
	for spot in world.fire_spots:
		var pos: Vector3 = spot["pos"]
		var sf: float = float(spot.get("scale", 1.0))
		var root := Node3D.new()
		root.name = "Fire_%d" % idx
		root.position = pos
		world.add_child(root)
		# ---- 火焰 ----
		var fl := CPUParticles3D.new()
		fl.amount = 16 + int(sf * 6.0)
		fl.lifetime = 0.62
		fl.preprocess = 0.7
		fl.randomness = 0.5
		fl.local_coords = true
		fl.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		fl.emission_sphere_radius = 0.30 * sf
		fl.direction = Vector3(0.05, 1.0, 0.03)
		fl.spread = 14.0
		fl.gravity = Vector3(0.35, 1.9, 0.15)
		fl.initial_velocity_min = 1.0 * sf
		fl.initial_velocity_max = 2.1 * sf
		fl.scale_amount_min = 0.65 * sf
		fl.scale_amount_max = 1.35 * sf
		var fg := Gradient.new()
		fg.offsets = PackedFloat32Array([0.0, 0.22, 0.55, 0.82, 1.0])
		fg.colors = PackedColorArray([
			Color(1.0, 0.92, 0.55, 0.0), Color(1.0, 0.85, 0.42, 0.95), Color(1.0, 0.52, 0.16, 0.85),
			Color(0.72, 0.18, 0.05, 0.42), Color(0.16, 0.05, 0.04, 0.0),
		])
		fl.color_ramp = fg
		var fq := QuadMesh.new()
		fq.size = Vector2(1.15, 1.15)
		fq.material = _mat_flame()
		fl.mesh = fq
		fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fl.visibility_aabb = AABB(Vector3(-4.0, -2.0, -4.0), Vector3(8.0, 10.0, 8.0))
		root.add_child(fl)
		# ---- 火星 ----
		var em := CPUParticles3D.new()
		em.amount = 10
		em.lifetime = 1.5
		em.preprocess = 0.8
		em.randomness = 0.7
		em.local_coords = true
		em.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		em.emission_sphere_radius = 0.45 * sf
		em.direction = Vector3(0.35, 1.0, 0.18)
		em.spread = 26.0
		em.gravity = Vector3(0.8, 0.9, 0.35)
		em.initial_velocity_min = 1.6
		em.initial_velocity_max = 3.2
		em.scale_amount_min = 0.10
		em.scale_amount_max = 0.22
		var eg := Gradient.new()
		eg.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
		eg.colors = PackedColorArray([Color(1.0, 0.75, 0.35, 0.95), Color(1.0, 0.42, 0.12, 0.8), Color(0.4, 0.08, 0.02, 0.0)])
		em.color_ramp = eg
		var eq := QuadMesh.new()
		eq.size = Vector2(0.5, 0.5)
		eq.material = _mat_flame()
		em.mesh = eq
		em.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		em.visibility_aabb = AABB(Vector3(-5.0, -2.0, -5.0), Vector3(10.0, 12.0, 10.0))
		root.add_child(em)
		# ---- 黑烟 ----
		var sm := CPUParticles3D.new()
		sm.amount = 12
		sm.lifetime = 4.2
		sm.preprocess = 3.0
		sm.randomness = 0.6
		sm.local_coords = true
		sm.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		sm.emission_sphere_radius = 0.4 * sf
		sm.direction = Vector3(0.34, 1.0, 0.16)
		sm.spread = 10.0
		sm.gravity = Vector3(0.55, 0.75, 0.25)
		sm.initial_velocity_min = 1.6
		sm.initial_velocity_max = 2.6
		sm.scale_amount_min = 1.0 * sf
		sm.scale_amount_max = 2.2 * sf
		var sg := Gradient.new()
		sg.offsets = PackedFloat32Array([0.0, 0.12, 0.55, 1.0])
		sg.colors = PackedColorArray([Color(0.16, 0.14, 0.13, 0.0), Color(0.13, 0.12, 0.11, 0.62), Color(0.24, 0.23, 0.22, 0.40), Color(0.40, 0.39, 0.38, 0.0)])
		sm.color_ramp = sg
		var sq := QuadMesh.new()
		sq.size = Vector2(2.1, 2.1)
		sq.material = _mat_smoke(smoke_tex)
		sm.mesh = sq
		sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sm.visibility_aabb = AABB(Vector3(-8.0, -2.0, -8.0), Vector3(16.0, 24.0, 16.0))
		root.add_child(sm)
		# ---- 橙红闪烁点光 ----
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.46, 0.17)
		light.light_energy = 2.2 * sf
		light.omni_range = 9.0 + 2.5 * sf
		light.omni_attenuation = 1.4
		light.light_specular = 0.25
		light.shadow_enabled = false
		light.position = Vector3(0.0, 1.0, 0.0)
		root.add_child(light)
		world.fires.append({"light": light, "energy": light.light_energy, "phase": float(idx) * 1.73 + 0.4, "base_pos": light.position})
		idx += 1