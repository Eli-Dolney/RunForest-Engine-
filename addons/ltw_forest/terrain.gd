class_name LtwTerrain
extends Node3D
# The ground around the camera: rings of squares, 1 m near by and twice as large in every next ring.
const HALF := 64
const RINGS := 7
var mat := ShaderMaterial.new()
var rings: Array[MeshInstance3D] = []

func setup(heights: PackedFloat32Array, n: int, density: Texture2D, size: float, mix: Dictionary, collide := true) -> ImageTexture:
	var im := Image.create_from_data(n, n, false, Image.FORMAT_RF, heights.to_byte_array())
	var tex := ImageTexture.create_from_image(im)
	mat.shader = load("res://addons/ltw_forest/terrain.gdshader")
	mat.set_shader_parameter("heights", tex)
	mat.set_shader_parameter("density", density)
	mat.set_shader_parameter("world_size", size)
	mat.set_shader_parameter("px", float(n))
	mat.set_shader_parameter("canopy", Color(mix.canopy))
	mat.set_shader_parameter("meadow", Color(mix.meadow))
	mat.set_shader_parameter("lush", 1.0 if mix.has("grass") else 0.0)
	for i in 5:
		var m: ShaderMaterial = load(mix.ground[i])
		mat.set_shader_parameter("c%d" % i, m.get_shader_parameter("base_color"))
		mat.set_shader_parameter("n%d" % i, m.get_shader_parameter("normal_map"))
		var t = m.get_shader_parameter("tint")
		mat.set_shader_parameter("t%d" % i, t if t != null else Color.WHITE)
	var whole := grid(0)
	var ring := grid(HALF / 2 - 1)
	for r in RINGS:
		var o := MeshInstance3D.new()
		o.mesh = whole if r == 0 else ring
		o.scale = Vector3.ONE * (1 << r)
		o.material_override = mat
		o.custom_aabb = AABB(Vector3(-HALF, -2000, -HALF), Vector3(HALF * 2, 4000, HALF * 2))
		o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if r > 4 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(o)
		rings.append(o)
	if collide:
		var s := HeightMapShape3D.new()
		s.map_width = n
		s.map_depth = n
		var step := size / n
		var h := heights.duplicate()
		for i in h.size():
			h[i] /= step
		s.map_data = h
		var c := CollisionShape3D.new()
		c.shape = s
		var b := StaticBody3D.new()
		b.scale = Vector3.ONE
		c.scale = Vector3.ONE * step
		b.add_child(c)
		add_child(b)
	return tex

func grid(hole: int) -> ArrayMesh:
	var v := PackedVector3Array()
	var ix := PackedInt32Array()
	var w := HALF * 2 + 1
	for z in range(-HALF, HALF + 1):
		for x in range(-HALF, HALF + 1):
			v.append(Vector3(x, 0, z))
	for z in range(-HALF, HALF):
		for x in range(-HALF, HALF):
			if x >= -hole and x < hole and z >= -hole and z < hole:
				continue
			var k := (z + HALF) * w + x + HALF
			ix.append_array([k, k + 1, k + w, k + 1, k + w + 1, k + w])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m

func follow(cam: Vector3) -> void:
	for r in RINGS:
		var s := 2.0 * (1 << r)
		rings[r].position = Vector3(snappedf(cam.x, s), 0, snappedf(cam.z, s))
