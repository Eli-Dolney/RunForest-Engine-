class_name LtwForest
extends Node3D
# Draws a forest of any size. Give it a LtwForestData (which tree stands where), the pictures from LtwFarBaker,
# and a height and density texture. The graphics card picks the trees; Godot draws them with its own lights and materials.

## 0 = no trees, 1 = every tree in the data. Trees per hectare in full forest = density * 8125.
@export_range(0.0, 1.0, 0.001) var density := 0.2
## Larger = more detail near by, smaller = faster.
@export_range(0.3, 3.0, 0.05) var detail := 1.0
## Up to this distance (metres) every tree is drawn, beyond it fewer and fewer, the biggest ones last.
@export_range(50, 1500, 10) var full_distance := 260.0
@export var model_shadows := 220.0
## Up to here (metres) the shadows come from the third detail level, then from a much lighter model.
@export var fine_shadows := 60.0
@export var picture_shadows := 350.0
@export var hide_behind_hills := true
## 0 = no small plants
@export_range(0.0, 2.0, 0.05) var plants := 1.0
@export var plant_distance := 58.0
## Lowers the detail by itself when more than this many million triangles of tree models are drawn.
@export var most_million_triangles := 12.0
@export var sun: DirectionalLight3D
## Share of the light of the sky that the crowns keep from the trunks below them.
@export_range(0.0, 1.0, 0.01) var trunk_shade := 0.62

const ROOM := [256, 2048, 12288, 2048, 8192] # trees of one kind: level 0, 1, 2, shadow near by, shadow further away
const ROOM_FAR := 393216
const ROOM_FAR_SHADOW := 49152
const ROOM_PLANT := [512, 2048, 16384]
const PLANT_CELL := 0.8

var data: LtwForestData
var counts := PackedInt32Array()
var drawn := {models = 0, pictures = 0, plants = 0, model_triangles = 0, checked = 0}
var auto := 1.0
var far_mat := ShaderMaterial.new()
var bark: Array[ShaderMaterial] = []

var rd: RenderingDevice
var shader := {}
var pipe := {}
var buf := {}
var set0 := {}
var bins := []       # {mm, mesh, surfaces, tris, room, flat, set1}
var owned: Array[RID] = []
var instances: Array[RID] = []
var n_trees := 0
var n_plants := 0
var ready_to_draw := false
var waiting := false
var _keep := []

func clear() -> void:
	ready_to_draw = false
	for i in instances:
		RenderingServer.free_rid(i)
	instances.clear()
	for b in bins:
		if b.set1.is_valid() and rd.uniform_set_is_valid(b.set1):
			rd.free_rid(b.set1)
	for k in set0:
		if rd.uniform_set_is_valid(set0[k]):
			rd.free_rid(set0[k])
	set0.clear()
	for b in bins:
		RenderingServer.free_rid(b.mm)
	bins.clear()
	for r in owned:
		rd.free_rid(r)
	owned.clear()
	buf.clear()
	_keep.clear()

func _exit_tree() -> void:
	clear()
	if rd:
		for k in pipe:
			rd.free_rid(pipe[k])
		for k in shader:
			rd.free_rid(shader[k])
	pipe.clear()
	shader.clear()

# one plain mesh out of a detail level: place of the node applied, Godot's own simplified versions left out
static func plain(o: MeshInstance3D) -> ArrayMesh:
	var m := ArrayMesh.new()
	for s in o.mesh.get_surface_count():
		var a := o.mesh.surface_get_arrays(s)
		if o.transform != Transform3D.IDENTITY:
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			a[Mesh.ARRAY_VERTEX] = o.transform * v
			var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			a[Mesh.ARRAY_NORMAL] = Transform3D(o.transform.basis.orthonormalized()) * n
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		m.surface_set_material(s, o.get_active_material(s))
	return m

# a much lighter model for shadows further away: one leaf card in so many stays and grows, so the crown lets through as much light as before
static func light(m: ArrayMesh, one_in := 5) -> ArrayMesh:
	var o := ArrayMesh.new()
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		var mat := m.surface_get_material(s)
		var leaves: bool = mat is ShaderMaterial and mat.shader.resource_path.ends_with("foliage.gdshader")
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		if leaves and a[Mesh.ARRAY_INDEX].size() > 900:
			a[Mesh.ARRAY_INDEX] = _fewer(v, a[Mesh.ARRAY_INDEX], one_in)
			a[Mesh.ARRAY_VERTEX] = v
		o.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		o.surface_set_material(s, mat)
	return o

static func _fewer(v: PackedVector3Array, ix: PackedInt32Array, one_in: int) -> PackedInt32Array:
	# which corners belong to one card
	var up := PackedInt32Array(range(v.size()))
	for i in range(0, ix.size(), 3):
		var r := _top(up, ix[i])
		for j in [1, 2]:
			up[_top(up, ix[i + j])] = r
	var cards := {}
	for i in range(0, ix.size(), 3):
		var r := _top(up, ix[i])
		if not cards.has(r):
			cards[r] = PackedInt32Array()
		cards[r].append_array([ix[i], ix[i + 1], ix[i + 2]])
	var out := PackedInt32Array()
	var n := 0
	for r in cards:
		n += 1
		if n % one_in != 0:
			continue
		var used := {}
		var mid := Vector3.ZERO
		for i in cards[r]:
			used[i] = true
		for i in used:
			mid += v[i] / used.size()
		for i in used:
			v[i] = mid + (v[i] - mid) * sqrt(one_in)
		out.append_array(cards[r])
	print("cards ", cards.size(), " triangles ", ix.size() / 3, " to ", out.size() / 3)
	return out

static func _top(up: PackedInt32Array, i: int) -> int:
	while up[i] != i:
		i = up[i]
	return i

static func models(path: String) -> Array[ArrayMesh]:
	var s: Node = load(path).instantiate()
	var o: Array[ArrayMesh] = []
	for l in LtwFarBaker.levels(s):
		o.append(plain(l))
	s.free()
	return o

func setup(forest: LtwForestData, far_colors: Texture2DArray, far_normals: Texture2DArray, far_info: Array, heights: Texture2D, density_map: Texture2D, plant_list := {}) -> void:
	rd = RenderingServer.get_rendering_device()
	if rd == null:
		push_error("The forest needs the Forward+ or Mobile renderer.")
		return
	clear()
	data = forest
	bark.clear()
	n_trees = data.trees.size()
	n_plants = plant_list.size()
	if shader.is_empty():
		var file: RDShaderFile = load("res://addons/ltw_forest/forest.glsl")
		for v in ["tiles", "cap", "trees", "plants", "args", "write"]:
			shader[v] = rd.shader_create_from_spirv(file.get_spirv(v))
			pipe[v] = rd.compute_pipeline_create(shader[v])
	var kinds := PackedFloat32Array()
	var far_kinds := PackedVector2Array()
	far_kinds.resize(32)
	var far_through := PackedFloat32Array()
	far_through.resize(32)
	for t in n_trees:
		kinds.append_array([far_info[t].height, far_info[t].radius, 0.0, 0.0])
		far_kinds[t] = Vector2(far_info[t].height, far_info[t].radius)
		far_through[t] = far_info[t].get("through", 0.35)
	var big := AABB(Vector3.ONE * -data.size, Vector3.ONE * data.size * 2.0)
	# trees: three detail levels and two shadows of every kind
	for t in n_trees:
		var l := models(data.trees[t])
		for i in 4:
			_bin(l[mini([0, 1, 2, 2][i], l.size() - 1)], ROOM[i], false, i == 3, big)
		for s in l[0].get_surface_count():
			var mat := l[0].surface_get_material(s) as ShaderMaterial
			if mat and mat.shader.resource_path.ends_with("surface.gdshader") and not bark.has(mat):
				bark.append(mat)
				mat.set_shader_parameter("forest_map", density_map)
				mat.set_shader_parameter("forest_size", data.size)
		_bin(light(l[mini(2, l.size() - 1)]), ROOM[4], false, true, big)
	# far away
	far_mat.shader = load("res://addons/ltw_forest/far_tree.gdshader")
	far_mat.set_shader_parameter("colors", far_colors)
	far_mat.set_shader_parameter("normals", far_normals)
	far_mat.set_shader_parameter("kinds", far_kinds)
	far_mat.set_shader_parameter("through", far_through)
	var card := QuadMesh.new()
	card.size = Vector2(1, 1)
	card.material = far_mat
	var flat := ArrayMesh.new()
	flat.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, card.get_mesh_arrays())
	flat.surface_set_material(0, far_mat)
	_bin(flat, ROOM_FAR, true, false, big)
	_bin(flat, ROOM_FAR_SHADOW, true, true, big)
	# small plants
	for p in plant_list:
		var l := models(p)
		var d: Array = plant_list[p]
		var hr := LtwFarBaker.reach(l[0])
		kinds.append_array([hr.x, hr.y, d[0], d[1], d[2], d[3], 0.0, 0.0])
		for i in 3:
			_bin(l[mini(i, l.size() - 1)], ROOM_PLANT[i], false, false, big)
	var tiles := PackedByteArray()
	var n := data.first.size()
	tiles.resize(n * 80)
	for t in n:
		tiles.encode_u32(t * 80, data.first[t])
		tiles.encode_u32(t * 80 + 4, data.count[t])
		tiles.encode_float(t * 80 + 8, data.low[t])
		tiles.encode_float(t * 80 + 12, data.high[t])
		for i in 16:
			tiles.encode_u32(t * 80 + 16 + i * 4, data.cdf[t * 16 + i])
	var place := PackedInt32Array()
	var start := 0
	for b in bins:
		place.append_array([start, b.room])
		start += b.room
	_buffer("params", 256)
	_buffer("tiles", tiles.size(), tiles)
	_buffer("trees", maxi(16, data.bytes.size()), data.bytes)
	_buffer("chunks", 131072 * 8)
	_buffer("work", 16)
	_buffer("kinds", kinds.size() * 4, kinds.to_byte_array())
	_buffer("counts", bins.size() * 4)
	_buffer("seen", start * 32)
	_buffer("bins", place.size() * 4, place.to_byte_array())
	_buffer("args", bins.size() * 12)
	# The shaders write how much work comes next into "work" and "args". Those numbers are copied into buffers of their own:
	# Godot notices only one use of a buffer in one compute list, so a buffer that is bound and also says how much work there is
	# would be read too early on a real graphics card, which then hangs.
	_buffer("work_go", 16, PackedByteArray(), RenderingDevice.STORAGE_BUFFER_USAGE_DISPATCH_INDIRECT)
	_buffer("args_go", bins.size() * 12, PackedByteArray(), RenderingDevice.STORAGE_BUFFER_USAGE_DISPATCH_INDIRECT)
	var sam := RDSamplerState.new()
	sam.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	sam.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	var sampler := rd.sampler_create(sam)
	owned.append(sampler)
	_keep = [heights, density_map, far_colors, far_normals, flat]
	var names := ["params", "tiles", "trees", "chunks", "work", "kinds", "counts", "seen", "bins", "args"]
	for v in shader:
		var u: Array[RDUniform] = []
		for i in names.size():
			u.append(_uni(i, buf[names[i]]))
		for i in 2:
			var t := RDUniform.new()
			t.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
			t.binding = 10 + i
			t.add_id(sampler)
			t.add_id(RenderingServer.texture_get_rd_texture(_keep[i].get_rid()))
			u.append(t)
		set0[v] = rd.uniform_set_create(u, shader[v], 0)
	for b in bins:
		b.set1 = rd.uniform_set_create([_uni(0, RenderingServer.multimesh_get_buffer_rd_rid(b.mm)), _uni(1, RenderingServer.multimesh_get_command_buffer_rd_rid(b.mm))], shader.write, 1)
	process_priority = 1000 # after everything that moves the camera
	ready_to_draw = true

func _uni(at: int, r: RID) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	u.binding = at
	u.add_id(r)
	return u

func _buffer(name_: String, size: int, bytes := PackedByteArray(), usage := 0) -> void:
	buf[name_] = rd.storage_buffer_create(size, bytes, usage)
	if bytes.is_empty():
		rd.buffer_clear(buf[name_], 0, size)
	owned.append(buf[name_])

func _bin(mesh: ArrayMesh, room: int, flat: bool, shadow: bool, big: AABB) -> void:
	var mm := RenderingServer.multimesh_create()
	RenderingServer.multimesh_set_mesh(mm, mesh.get_rid())
	RenderingServer.multimesh_allocate_data(mm, room, RenderingServer.MULTIMESH_TRANSFORM_3D, false, true, true)
	RenderingServer.multimesh_set_custom_aabb(mm, big)
	var o := RenderingServer.instance_create2(mm, get_world_3d().scenario)
	RenderingServer.instance_geometry_set_cast_shadows_setting(o, RenderingServer.SHADOW_CASTING_SETTING_SHADOWS_ONLY if shadow else RenderingServer.SHADOW_CASTING_SETTING_OFF)
	RenderingServer.instance_set_custom_aabb(o, big)
	instances.append(o)
	var tris := 0
	for s in mesh.get_surface_count():
		tris += mesh.surface_get_array_index_len(s) / 3
	bins.append({mm = mm, mesh = mesh, surfaces = mesh.get_surface_count(), tris = tris, room = room, flat = flat, set1 = RID()})

func _process(_delta: float) -> void:
	if not ready_to_draw:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := PackedFloat32Array()
	for f: Plane in cam.get_frustum():
		p.append_array([f.normal.x, f.normal.y, f.normal.z, f.d])
	var c := cam.global_position
	# a longer lens (smaller angle) shows more detail
	var zoom := tan(deg_to_rad(35.0)) / tan(deg_to_rad(cam.fov * 0.5))
	p.append_array([c.x, c.y, c.z, zoom * detail * auto])
	p.append_array([data.size, data.tile, data.side, data.first.size()])
	p.append_array([density, full_distance, 1.5, 0.012])
	p.append_array([0.75, 0.24, 0.17, 1.25])
	p.append_array([model_shadows, picture_shadows, data.y_min, data.y_step])
	p.append_array([PLANT_CELL, plant_distance, plants, n_plants])
	var hn: int = _keep[0].get_width()
	p.append_array([n_trees, 1.0 if hide_behind_hills else 0.0, hn, _keep[1].get_width()])
	var s := sun.global_basis.z if sun else Vector3.UP
	p.append_array([s.x, s.y, s.z, fine_shadows])
	# the fine shadows are only needed around the camera: with this box Godot leaves them out of the outer steps of the sun's shadow
	var around := AABB(c - Vector3.ONE * (fine_shadows + 20.0), Vector3.ONE * (fine_shadows + 20.0) * 2.0).expand(c + Vector3.UP * (fine_shadows + 70.0))
	for t in n_trees:
		RenderingServer.instance_set_custom_aabb(instances[t * 5 + 3], around)
	far_mat.set_shader_parameter("to_sun", s)
	for m in bark:
		m.set_shader_parameter("forest_shade", trunk_shade * smoothstep(0.005, 0.07, density))
	far_mat.set_shader_parameter("gloom", lerpf(0.15, 0.62, smoothstep(0.005, 0.07, density))) # a lone tree gets light down to its foot
	var bytes := p.to_byte_array()
	bytes.resize(256)
	RenderingServer.call_on_render_thread(_dispatch.bind(bytes))

func _dispatch(params: PackedByteArray) -> void:
	if not ready_to_draw:
		return
	rd.buffer_update(buf.params, 0, 256, params)
	rd.buffer_clear(buf.counts, 0, bins.size() * 4)
	rd.buffer_update(buf.work, 0, 16, PackedInt32Array([0, 1, 1, 0]).to_byte_array())
	var l := rd.compute_list_begin()
	_use(l, "tiles")
	rd.compute_list_dispatch(l, (data.first.size() + 63) / 64, 1, 1)
	rd.compute_list_end()
	l = rd.compute_list_begin()
	_use(l, "cap")
	rd.compute_list_dispatch(l, 1, 1, 1)
	rd.compute_list_end()
	rd.buffer_copy(buf.work, buf.work_go, 0, 0, 16)
	l = rd.compute_list_begin()
	_use(l, "trees")
	rd.compute_list_dispatch_indirect(l, buf.work_go, 0)
	if n_plants > 0 and plants > 0.0:
		_use(l, "plants")
		var g := ceili(plant_distance / PLANT_CELL / 4.0)
		rd.compute_list_dispatch(l, g, g, 1)
	rd.compute_list_end()
	l = rd.compute_list_begin()
	_use(l, "args")
	rd.compute_list_dispatch(l, 1, 1, 1)
	rd.compute_list_end()
	rd.buffer_copy(buf.args, buf.args_go, 0, 0, bins.size() * 12)
	l = rd.compute_list_begin()
	_use(l, "write")
	for i in bins.size():
		var b: Dictionary = bins[i]
		rd.compute_list_bind_uniform_set(l, b.set1, 1)
		rd.compute_list_set_push_constant(l, PackedInt32Array([i, b.surfaces, 1 if b.flat else 0, 0]).to_byte_array(), 16)
		rd.compute_list_dispatch_indirect(l, buf.args_go, i * 12)
	rd.compute_list_end()
	if not waiting:
		waiting = true
		rd.buffer_get_data_async(buf.counts, _counted)

func _use(l: int, v: String) -> void:
	rd.compute_list_bind_compute_pipeline(l, pipe[v])
	rd.compute_list_bind_uniform_set(l, set0[v], 0)

func _counted(d: PackedByteArray) -> void:
	waiting = false
	if d.size() != bins.size() * 4:
		return
	counts = d.to_int32_array()
	var m := 0
	var tri := 0
	var pl := 0
	var full := 0
	for i in counts.size():
		var c := mini(counts[i], bins[i].room)
		if counts[i] > bins[i].room:
			full += 1
		if i < n_trees * 5:
			if i % 5 < 3:
				m += c
			tri += c * bins[i].tris
		elif i >= n_trees * 5 + 2:
			pl += c
			tri += c * bins[i].tris
	drawn = {models = m, pictures = counts[n_trees * 5], picture_shadows = counts[n_trees * 5 + 1], plants = pl, model_triangles = tri, lists_full = full}
	# hold the number of triangles: less detail when there are too many, back up slowly
	var most := most_million_triangles * 1e6
	if tri > most:
		auto = maxf(0.25, auto * 0.97)
	elif tri < most * 0.8:
		auto = minf(1.0, auto * 1.01)
