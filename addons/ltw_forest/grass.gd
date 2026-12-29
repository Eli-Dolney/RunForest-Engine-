class_name LtwGrass
extends Node3D
# Grass made of real blades. Squares of 4, 8, 16 and 32 m around the camera hold the same blades, fewer and wider ones further away.
# The shader puts every blade on the ground, so the squares follow any slope, and nothing jumps when one square replaces another.
const TILE := 4.0
const SIZE := [4.0, 8.0, 16.0, 32.0]
const BLADES := [400, 128, 32, 6]   # for each square metre
const FLOWERS := [12.0, 12.0, 4.0, 0.75]
const PARTS := [3, 2, 1, 1]         # pieces along a blade
var mat := ShaderMaterial.new()
var meshes: Array[ArrayMesh] = []
var used := {}                      # square: RID of its instance
var free_ones: Array[Array] = [[], [], [], []]
var reach := 400.0
var near := 11.0
var _h: PackedFloat32Array
var _n := 0
var _world := 0.0
var _last := Vector3.INF
var on := false
var _wood: Image # where the forest is dense, few blades are enough
var wooded := false

func setup(heights: PackedFloat32Array, n: int, height_map: Texture2D, density_map: Texture2D, size: float, look: Dictionary) -> void:
	clear()
	_h = heights
	_n = n
	_world = size
	_wood = density_map.get_image()
	on = not look.is_empty()
	if not on:
		return
	mat.shader = load("res://addons/ltw_forest/grass.gdshader")
	mat.set_shader_parameter("heights", height_map)
	mat.set_shader_parameter("density", density_map)
	mat.set_shader_parameter("world_size", size)
	mat.set_shader_parameter("px", float(n))
	mat.set_shader_parameter("reach", reach)
	mat.set_shader_parameter("near", near)
	for k in look:
		mat.set_shader_parameter(k, Color(look[k]) if look[k] is String else look[k])
	if meshes.is_empty():
		for l in 4:
			meshes.append(square(l))

func triangles() -> int: # all squares, also those behind the camera; about a quarter is in view
	var t := 0
	for k: Vector3i in used:
		t += meshes[k.x].surface_get_array_index_len(0) / 3
	return t

func amount(v: float) -> void:
	mat.set_shader_parameter("amount", v)

func square(l: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var blades := []
	for i in int(BLADES[0] * TILE * TILE):
		blades.append([rng.randf() * TILE, rng.randf() * TILE, rng.randf(), rng.randf()])
	var flowers := []
	for i in int(FLOWERS[0] * TILE * TILE):
		flowers.append([rng.randf() * TILE, rng.randf() * TILE, rng.randf(), rng.randf()])
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var root := PackedVector2Array()
	var c := PackedFloat32Array()
	var ix := PackedInt32Array()
	var times := int(SIZE[l] / TILE)
	for tz in times:
		for tx in times:
			var off := Vector2(tx, tz) * TILE
			for pass_no in 2:
				var list := flowers if pass_no else blades
				var n := int((FLOWERS[l] if pass_no else float(BLADES[l])) * TILE * TILE)
				var parts: int = PARTS[l]
				for i in n:
					var b: Array = list[i]
					var at := Vector2(b[0], b[1]) + off
					var start := v.size()
					for p in parts + 1:
						for side in ([0.0] if p == parts else [-1.0, 1.0]):
							v.append(Vector3.ZERO)
							uv.append(Vector2(side, float(p) / parts))
							root.append(at)
							c.append_array([float(i) / list.size(), b[2], b[3], float(pass_no)])
					for p in parts:
						var o := start + p * 2
						if p == parts - 1:
							ix.append_array([o, o + 1, o + 2])
						else:
							ix.append_array([o, o + 1, o + 2, o + 1, o + 3, o + 2])
					if pass_no: # the flower itself: a small double cone, or one flat card further away
						start = v.size()
						var points := [Vector3(0, 1.6, 0), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, 0, -1), Vector3(0, -1, 0)]
						for q: Vector3 in points:
							v.append(q)
							uv.append(Vector2(0, 1))
							root.append(at)
							c.append_array([float(i) / list.size(), b[2], b[3], 2.0])
						if l < 2:
							for q in 4:
								var w := (q + 1) % 4
								ix.append_array([start, start + 1 + w, start + 1 + q, start + 5, start + 1 + q, start + 1 + w])
						else:
							ix.append_array([start, start + 1, start + 3, start, start + 2, start + 4])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = root
	a[Mesh.ARRAY_CUSTOM0] = c
	a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	m.surface_set_material(0, mat)
	return m

func clear() -> void:
	for k in used:
		RenderingServer.free_rid(used[k])
	for l in free_ones:
		for r in l:
			RenderingServer.free_rid(r)
		l.clear()
	used.clear()
	_last = Vector3.INF

func _exit_tree() -> void:
	clear()

func _high(x: float, z: float) -> float:
	var ix := clampi(int((x / _world + 0.5) * _n), 0, _n - 1)
	var iz := clampi(int((z / _world + 0.5) * _n), 0, _n - 1)
	return _h[iz * _n + ix]

# distance at which so many blades are enough
func _from(l: int) -> float:
	return near * pow(float(BLADES[0]) / BLADES[l], 1.0 / 1.5)

func follow(cam: Vector3) -> void:
	if not on or cam.distance_to(_last) < 1.0:
		return
	_last = cam
	var want := {}
	var s: float = SIZE[3]
	var r := ceili(reach / s)
	var cx := floori(cam.x / s)
	var cz := floori(cam.z / s)
	for z in range(cz - r, cz + r + 1):
		for x in range(cx - r, cx + r + 1):
			_split(3, x, z, cam, want)
	for k in used.keys():
		if not want.has(k):
			RenderingServer.instance_set_visible(used[k], false)
			free_ones[k.x].append(used[k])
			used.erase(k)
	for k: Vector3i in want:
		if used.has(k):
			continue
		var o: RID
		if free_ones[k.x].is_empty():
			o = RenderingServer.instance_create2(meshes[k.x].get_rid(), get_world_3d().scenario)
			RenderingServer.instance_geometry_set_cast_shadows_setting(o, RenderingServer.SHADOW_CASTING_SETTING_OFF)
		else:
			o = free_ones[k.x].pop_back()
			RenderingServer.instance_set_visible(o, true)
		var w: float = SIZE[k.x]
		RenderingServer.instance_set_transform(o, Transform3D(Basis.IDENTITY, Vector3(k.y * w, 0, k.z * w)))
		RenderingServer.instance_set_custom_aabb(o, AABB(Vector3(-0.5, want[k].x, -0.5), Vector3(w + 1.0, want[k].y - want[k].x, w + 1.0)))
		used[k] = o

func _split(l: int, x: int, z: int, cam: Vector3, want: Dictionary) -> void:
	var s: float = SIZE[l]
	var low := INF
	var high := -INF
	var m := maxf(4.0, s / 4.0)
	var dark := wooded and l == 2
	for i in range(0, int(s / m) + 1):
		for j in range(0, int(s / m) + 1):
			var h := _high(x * s + i * m, z * s + j * m)
			low = minf(low, h)
			high = maxf(high, h)
			if dark:
				var u := Vector2i(((Vector2(x * s + i * m, z * s + j * m) / _world) + Vector2(0.5, 0.5)) * _wood.get_width()).clamp(Vector2i.ZERO, _wood.get_size() - Vector2i.ONE)
				dark = _wood.get_pixelv(u).r > 0.62
	if high < 0.2:
		return
	low -= 1.5
	high += 2.5
	var q := cam.clamp(Vector3(x * s, low, z * s), Vector3((x + 1) * s, high, (z + 1) * s))
	var d := q.distance_to(cam)
	if d > reach:
		return
	if l > 0 and not dark and d < _from(l) * 1.02 + 1.0:
		for i in 4:
			_split(l - 1, x * 2 + (i & 1), z * 2 + (i >> 1), cam, want)
	else:
		want[Vector3i(l, x, z)] = Vector2(low, high)
