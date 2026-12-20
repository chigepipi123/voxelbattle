class_name VoxelMesher
extends RefCounted
## 体素区块网格化：16×16 区块，面剔除（不透明方块 + 水面两种材质），
## 经典 Minecraft 式顶点环境光遮蔽（每面 4 角按邻接遮挡 0-3 级压暗顶点色，并按 AO 翻转三角对角线），
## 同时为每个不透明区块生成 StaticBody3D + ConcavePolygonShape3D 碰撞体；
## 支持运行时重建单个区块（爆炸破坏后调用）。

const WY := VoxelWorld.WY
const CHUNK := VoxelWorld.CHUNK
const WX := VoxelWorld.WX
const WZ := VoxelWorld.WZ
const SX := VoxelWorld.WZ * VoxelWorld.WY
const SZ := VoxelWorld.WY
const PAD_SX := VoxelWorld.PAD_SX
const PAD_SZ := VoxelWorld.PAD_SZ

const C_TOP := Color(1.0, 1.0, 1.0)
const C_BOT := Color(0.55, 0.55, 0.62)
const C_PX := Color(0.86, 0.86, 0.87)
const C_NX := Color(0.80, 0.80, 0.82)
const C_PZ := Color(0.90, 0.90, 0.90)
const C_NZ := Color(0.74, 0.74, 0.77)
const C_WATER := Color(0.78, 0.86, 0.84, 0.82)
## AO 级别亮度：索引 0=无遮挡，1/2/3=1/2/3 个邻接遮挡
const AO_LEVELS := [1.0, 0.80, 0.63, 0.47]


class MeshBuf:
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uv := PackedVector2Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	var count := 0

	func quad(face: int, x: float, y: float, z: float, u0: float, v0: float, u1: float, v1: float, c: Color, a0: float = 1.0, a1: float = 1.0, a2: float = 1.0, a3: float = 1.0) -> void:
		var x1 := x + 1.0
		var y1 := y + 1.0
		var z1 := z + 1.0
		var i := count
		match face:
			0:
				pos.append(Vector3(x, y1, z)); pos.append(Vector3(x, y1, z1)); pos.append(Vector3(x1, y1, z1)); pos.append(Vector3(x1, y1, z))
				nrm.append(Vector3(0, 1, 0)); nrm.append(Vector3(0, 1, 0)); nrm.append(Vector3(0, 1, 0)); nrm.append(Vector3(0, 1, 0))
				uv.append(Vector2(u0, v0)); uv.append(Vector2(u0, v1)); uv.append(Vector2(u1, v1)); uv.append(Vector2(u1, v0))
			1:
				pos.append(Vector3(x, y, z)); pos.append(Vector3(x1, y, z)); pos.append(Vector3(x1, y, z1)); pos.append(Vector3(x, y, z1))
				nrm.append(Vector3(0, -1, 0)); nrm.append(Vector3(0, -1, 0)); nrm.append(Vector3(0, -1, 0)); nrm.append(Vector3(0, -1, 0))
				uv.append(Vector2(u0, v0)); uv.append(Vector2(u1, v0)); uv.append(Vector2(u1, v1)); uv.append(Vector2(u0, v1))
			2:
				pos.append(Vector3(x1, y, z)); pos.append(Vector3(x1, y1, z)); pos.append(Vector3(x1, y1, z1)); pos.append(Vector3(x1, y, z1))
				nrm.append(Vector3(1, 0, 0)); nrm.append(Vector3(1, 0, 0)); nrm.append(Vector3(1, 0, 0)); nrm.append(Vector3(1, 0, 0))
				uv.append(Vector2(u0, v1)); uv.append(Vector2(u0, v0)); uv.append(Vector2(u1, v0)); uv.append(Vector2(u1, v1))
			3:
				pos.append(Vector3(x, y, z)); pos.append(Vector3(x, y, z1)); pos.append(Vector3(x, y1, z1)); pos.append(Vector3(x, y1, z))
				nrm.append(Vector3(-1, 0, 0)); nrm.append(Vector3(-1, 0, 0)); nrm.append(Vector3(-1, 0, 0)); nrm.append(Vector3(-1, 0, 0))
				uv.append(Vector2(u0, v1)); uv.append(Vector2(u1, v1)); uv.append(Vector2(u1, v0)); uv.append(Vector2(u0, v0))
			4:
				pos.append(Vector3(x1, y, z1)); pos.append(Vector3(x1, y1, z1)); pos.append(Vector3(x, y1, z1)); pos.append(Vector3(x, y, z1))
				nrm.append(Vector3(0, 0, 1)); nrm.append(Vector3(0, 0, 1)); nrm.append(Vector3(0, 0, 1)); nrm.append(Vector3(0, 0, 1))
				uv.append(Vector2(u0, v1)); uv.append(Vector2(u0, v0)); uv.append(Vector2(u1, v0)); uv.append(Vector2(u1, v1))
			5:
				pos.append(Vector3(x, y, z)); pos.append(Vector3(x, y1, z)); pos.append(Vector3(x1, y1, z)); pos.append(Vector3(x1, y, z))
				nrm.append(Vector3(0, 0, -1)); nrm.append(Vector3(0, 0, -1)); nrm.append(Vector3(0, 0, -1)); nrm.append(Vector3(0, 0, -1))
				uv.append(Vector2(u0, v1)); uv.append(Vector2(u0, v0)); uv.append(Vector2(u1, v0)); uv.append(Vector2(u1, v1))
		col.append(Color(c.r * a0, c.g * a0, c.b * a0, c.a))
		col.append(Color(c.r * a1, c.g * a1, c.b * a1, c.a))
		col.append(Color(c.r * a2, c.g * a2, c.b * a2, c.a))
		col.append(Color(c.r * a3, c.g * a3, c.b * a3, c.a))
		if a0 + a2 > a1 + a3:
			# 翻转对角线，避免各向异性暗带
			idx.append(i); idx.append(i + 3); idx.append(i + 1)
			idx.append(i + 1); idx.append(i + 3); idx.append(i + 2)
		else:
			idx.append(i); idx.append(i + 2); idx.append(i + 1)
			idx.append(i); idx.append(i + 3); idx.append(i + 2)
		count += 4

	func to_mesh(mat: Material) -> ArrayMesh:
		var mesh := ArrayMesh.new()
		if count == 0:
			return mesh
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = pos
		arr[Mesh.ARRAY_NORMAL] = nrm
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_COLOR] = col
		arr[Mesh.ARRAY_INDEX] = idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(0, mat)
		return mesh


static func _uv(tile: int) -> Vector4:
	var u0 := (float(tile % 16) * 16.0 + 1.5) / 256.0
	var v0 := (float(tile / 16) * 16.0 + 1.5) / 256.0
	var u1 := (float(tile % 16 + 1) * 16.0 - 1.5) / 256.0
	var v1 := (float(tile / 16 + 1) * 16.0 - 1.5) / 256.0
	return Vector4(u0, v0, u1, v1)


static func _ao_at(sol: PackedByteArray, f: int, s1: int, s2: int) -> float:
	## 面外侧平面上的角点 AO：两侧邻居与对角邻居遮挡数决定 0-3 级
	var a := sol[f + s1]
	var b := sol[f + s2]
	if a != 0 and b != 0:
		return AO_LEVELS[3]
	var c := sol[f + s1 + s2]
	return AO_LEVELS[3 - (a + b + c)]


static func _face(buf: MeshBuf, sol: PackedByteArray, pbase: int, face: int, x: float, y: float, z: float, tile: int, c: Color) -> void:
	var r := _uv(tile)
	var f := pbase
	match face:
		0:
			f += 1
			buf.quad(face, x, y, z, r.x, r.y, r.z, r.w, c, _ao_at(sol, f, -PAD_SX, -PAD_SZ), _ao_at(sol, f, -PAD_SX, PAD_SZ), _ao_at(sol, f, PAD_SX, PAD_SZ), _ao_at(sol, f, PAD_SX, -PAD_SZ))
		1:
			# 底面罕见可见，不做 AO（省算力）
			buf.quad(face, x, y, z, r.x, r.y, r.z, r.w, c)
		2:
			f += PAD_SX
			buf.quad(face, x, y, z, r.x, r.y, r.z, r.w, c, _ao_at(sol, f, -1, -PAD_SZ), _ao_at(sol, f, 1, -PAD_SZ), _ao_at(sol, f, 1, PAD_SZ), _ao_at(sol, f, -1, PAD_SZ))
		3:
			f -= PAD_SX
			buf.quad(face, x, y, z, r.x, r.y, r.z, r.w, c, _ao_at(sol, f, -1, -PAD_SZ), _ao_at(sol, f, -1, PAD_SZ), _ao_at(sol, f, 1, PAD_SZ), _ao_at(sol, f, 1, -PAD_SZ))
		4:
			f += PAD_SZ
			buf.quad(face, x, y, z, r.x, r.y, r.z, r.w, c, _ao_at(sol, f, -1, PAD_SX), _ao_at(sol, f, 1, PAD_SX), _ao_at(sol, f, 1, -PAD_SX), _ao_at(sol, f, -1, -PAD_SX))
		5:
			f -= PAD_SZ
			buf.quad(face, x, y, z, r.x, r.y, r.z, r.w, c, _ao_at(sol, f, -1, -PAD_SX), _ao_at(sol, f, 1, -PAD_SX), _ao_at(sol, f, 1, PAD_SX), _ao_at(sol, f, -1, PAD_SX))


static func build_solid_pad(world: VoxelWorld) -> void:
	## 一次性构建带 1 格空气边框的实心表（索引 = (x+1)*PAD_SX + (z+1)*PAD_SZ + (y+1)），供 AO 无边界检查快速查询。
	var psx := VoxelWorld.PAD_SX
	var psz := VoxelWorld.PAD_SZ
	var pad := PackedByteArray()
	pad.resize((WX + 2) * psx)
	var blocks := world.blocks
	for x in WX:
		var px_off := (x + 1) * psx + psz
		for z in WZ:
			var src := (x * WZ + z) * WY
			var dst := px_off + z * psz + 1
			for y in WY:
				var id := blocks[src + y]
				if id != 0 and id != Blocks.WATER:
					pad[dst + y] = 1
	world.solid_pad = pad


static func build_all(world: VoxelWorld) -> Dictionary:
	build_solid_pad(world)
	var qo := 0
	var qw := 0
	world.chunk_nodes.clear()
	for cz in VoxelWorld.CZ:
		for cx in VoxelWorld.CX:
			var res := _build_chunk(world, cx, cz)
			qo += int(res[0])
			qw += int(res[1])
	return {"opaque_quads": qo, "water_quads": qw}


static func rebuild_chunk(world: VoxelWorld, cx: int, cz: int) -> Array:
	if world.solid_pad.size() == 0:
		build_solid_pad(world)
	return _build_chunk(world, cx, cz)


static func _free_chunk_nodes(world: VoxelWorld, key: int) -> void:
	if not world.chunk_nodes.has(key):
		return
	var old: Dictionary = world.chunk_nodes[key]
	for k in ["opaque", "water", "body"]:
		var n: Node = old.get(k, null)
		if n != null and is_instance_valid(n):
			var p := n.get_parent()
			if p != null:
				p.remove_child(n)
			n.queue_free()
	world.chunk_nodes.erase(key)


static func _build_chunk(world: VoxelWorld, cx: int, cz: int) -> Array:
	var key := cz * VoxelWorld.CX + cx
	_free_chunk_nodes(world, key)
	var ob := MeshBuf.new()
	var wb := MeshBuf.new()
	var x0 := cx * CHUNK
	var z0 := cz * CHUNK
	var blocks := world.blocks
	var sol := world.solid_pad
	var wuv := _uv(6)
	for lx in CHUNK:
		var x := x0 + lx
		var xp := x < WX - 1
		var xm := x > 0
		for lz in CHUNK:
			var z := z0 + lz
			var zp := z < WZ - 1
			var zm := z > 0
			var base := (x * WZ + z) * WY
			for y in WY:
				var id := blocks[base + y]
				if id == 0:
					continue
				var fx := float(lx)
				var fy := float(y)
				var fz := float(lz)
				if id == Blocks.WATER:
					if y + 1 >= WY or blocks[base + y + 1] == 0:
						wb.quad(0, fx, fy, fz, wuv.x, wuv.y, wuv.z, wuv.w, C_WATER)
					if xp and blocks[base + SX + y] == 0:
						wb.quad(2, fx, fy, fz, wuv.x, wuv.y, wuv.z, wuv.w, C_WATER)
					if xm and blocks[base - SX + y] == 0:
						wb.quad(3, fx, fy, fz, wuv.x, wuv.y, wuv.z, wuv.w, C_WATER)
					if zp and blocks[base + SZ + y] == 0:
						wb.quad(4, fx, fy, fz, wuv.x, wuv.y, wuv.z, wuv.w, C_WATER)
					if zm and blocks[base - SZ + y] == 0:
						wb.quad(5, fx, fy, fz, wuv.x, wuv.y, wuv.z, wuv.w, C_WATER)
					continue
				var ntop := blocks[base + y + 1] if y + 1 < WY else 0
				var nbot := blocks[base + y - 1] if y > 0 else 0
				var npx := blocks[base + SX + y] if xp else 0
				var nnx := blocks[base - SX + y] if xm else 0
				var npz := blocks[base + SZ + y] if zp else 0
				var nnz := blocks[base - SZ + y] if zm else 0
				var pbase := (x + 1) * PAD_SX + (z + 1) * PAD_SZ + (y + 1)
				if ntop == 0 or ntop == Blocks.WATER:
					_face(ob, sol, pbase, 0, fx, fy, fz, Blocks.T_TOP[id], C_TOP)
				if nbot == 0 or nbot == Blocks.WATER:
					_face(ob, sol, pbase, 1, fx, fy, fz, Blocks.T_BOTTOM[id], C_BOT)
				if npx == 0 or npx == Blocks.WATER:
					_face(ob, sol, pbase, 2, fx, fy, fz, Blocks.T_SIDE[id], C_PX)
				if nnx == 0 or nnx == Blocks.WATER:
					_face(ob, sol, pbase, 3, fx, fy, fz, Blocks.T_SIDE[id], C_NX)
				if npz == 0 or npz == Blocks.WATER:
					_face(ob, sol, pbase, 4, fx, fy, fz, Blocks.T_SIDE[id], C_PZ)
				if nnz == 0 or nnz == Blocks.WATER:
					_face(ob, sol, pbase, 5, fx, fy, fz, Blocks.T_SIDE[id], C_NZ)
	var qo := ob.count / 4
	var qw := wb.count / 4
	var entry := {}
	var origin := Vector3(float(x0), 0.0, float(z0))
	if qo > 0:
		var mi := MeshInstance3D.new()
		mi.name = "Chunk_%d_%d" % [cx, cz]
		mi.mesh = ob.to_mesh(world.opaque_mat)
		mi.position = origin
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		world.add_child(mi)
		entry["opaque"] = mi
		# 碰撞体：凹多边形三角网格（静态，层 = WORLD）
		if world.build_collision:
			var body := StaticBody3D.new()
			body.name = "ChunkBody_%d_%d" % [cx, cz]
			body.collision_layer = Layers.WORLD
			body.collision_mask = 0
			body.position = origin
			var cs := CollisionShape3D.new()
			cs.shape = mi.mesh.create_trimesh_shape()
			body.add_child(cs)
			world.add_child(body)
			entry["body"] = body
	if qw > 0:
		var wi := MeshInstance3D.new()
		wi.name = "Water_%d_%d" % [cx, cz]
		wi.mesh = wb.to_mesh(world.water_mat)
		wi.position = origin
		wi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(wi)
		entry["water"] = wi
	world.chunk_nodes[key] = entry
	return [qo, qw]