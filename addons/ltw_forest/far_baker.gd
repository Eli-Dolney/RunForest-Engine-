class_name LtwFarBaker
extends RefCounted
# Takes the far-away pictures of trees: every tree from 8 sides and 4 heights, in one sheet of 1024 x 1024.
# Run it again whenever a tree changes. Works for any model whose detail levels are meshes called ..._LOD0, _LOD1, ...
# The colours are stored multiplied by the cut-out (premultiplied), so that small versions stay clean at the edges.
const AZ := 8
const EL := [0.0, 22.0, 45.0, 75.0]
const SIZE := 1024
const OVER := 3

static func levels(scene: Node) -> Array[MeshInstance3D]:
	var o: Array[MeshInstance3D] = []
	for n in scene.find_children("*", "MeshInstance3D", true, false):
		if String(n.name).contains("_LOD"):
			o.append(n)
	o.sort_custom(func(a, b): return String(a.name).naturalnocasecmp_to(b.name) < 0)
	return o

static func reach(mesh: Mesh) -> Vector2: # height, and how far it reaches sideways
	var top := 0.0
	var r := 0.0
	for s in mesh.get_surface_count():
		for v: Vector3 in mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
			top = maxf(top, v.y)
			r = maxf(r, v.x * v.x + v.z * v.z)
	return Vector2(top * 1.01, sqrt(r) * 1.02)

static func flat(m: Material, normals: bool, deep := false) -> ShaderMaterial:
	var o := ShaderMaterial.new()
	o.shader = load("res://addons/ltw_forest/bake.gdshader")
	o.set_shader_parameter("normals", normals)
	o.set_shader_parameter("deep", deep)
	if m is ShaderMaterial:
		o.set_shader_parameter("base_color", m.get_shader_parameter("base_color"))
		var t = m.get_shader_parameter("tint")
		if t != null:
			o.set_shader_parameter("tint", Vector3(t.r, t.g, t.b) if t is Color else t)
		var code: String = m.shader.code
		if code.contains("ALPHA_SCISSOR"):
			var c = m.get_shader_parameter("cut")
			o.set_shader_parameter("cut", c if c != null else 0.4)
			o.set_shader_parameter("mask_map", m.get_shader_parameter("mask_map"))
			o.set_shader_parameter("mask_part", 0.35)
		else:
			o.set_shader_parameter("darkest", 0.55) # bark
	elif m is BaseMaterial3D:
		o.set_shader_parameter("base_color", m.albedo_texture)
		var c: Color = m.albedo_color.srgb_to_linear()
		o.set_shader_parameter("tint", Vector3(c.r, c.g, c.b))
		o.set_shader_parameter("shade_in_alpha", false)
		if m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			o.set_shader_parameter("cut", 0.4)
	return o

# how much sun shines through the leaves of this tree
static func through(mesh: Mesh) -> float:
	var o := 0.0
	for s in mesh.get_surface_count():
		var m := mesh.surface_get_material(s)
		if m is ShaderMaterial and m.get_shader_parameter("light_through") != null:
			o = maxf(o, m.get_shader_parameter("light_through"))
	return o

# darkens the leaves that lie deeper than their neighbours
static func shade(tree: SceneTree, picture: Image, deep: Image) -> Image:
	var view := SubViewport.new()
	view.size = picture.get_size()
	view.transparent_bg = true
	view.use_hdr_2d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var r := ColorRect.new()
	r.size = view.size
	var m := ShaderMaterial.new()
	m.shader = load("res://addons/ltw_forest/bake_shade.gdshader")
	m.set_shader_parameter("picture", ImageTexture.create_from_image(picture))
	m.set_shader_parameter("deep", ImageTexture.create_from_image(deep))
	r.material = m
	view.add_child(r)
	tree.root.add_child(view)
	for i in 3:
		await RenderingServer.frame_post_draw
	var im := view.get_texture().get_image()
	view.queue_free()
	return im

# Gives {color: Image, normal: Image, height, radius, through}
static func bake(tree: SceneTree, mesh: Mesh) -> Dictionary:
	var hr := reach(mesh)
	var view := SubViewport.new()
	view.size = Vector2i(SIZE, SIZE) * OVER
	view.own_world_3d = true
	view.transparent_bg = true
	view.use_hdr_2d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = float(EL.size())
	cam.near = 0.05
	cam.far = 1000.0
	cam.position = Vector3(0, 0, 500)
	view.add_child(cam)
	var cell := Vector2(EL.size() / float(AZ), 1.0) # the picture is as wide as it is high: 8 narrow cells, 4 rows
	var things: Array[MeshInstance3D] = []
	for e in EL.size():
		for a in AZ:
			var el := deg_to_rad(EL[e])
			var az := a * TAU / AZ
			var z := Vector3(cos(az) * cos(el), sin(el), sin(az) * cos(el))
			var x := Vector3.UP.cross(z).normalized()
			var y := z.cross(x)
			var hh: float = hr.x * 0.5 * cos(el) + hr.y * sin(el)
			var sx := cell.x * 0.5 / hr.y
			var sy := cell.y * 0.5 / hh
			var o := MeshInstance3D.new()
			o.mesh = mesh
			var b := Basis(Vector3(x.x * sx, y.x * sy, z.x), Vector3(x.y * sx, y.y * sy, z.y), Vector3(x.z * sx, y.z * sy, z.z))
			o.transform = Transform3D(b, Vector3((a + 0.5) * cell.x - 2.0, 2.0 - (e + 0.5) * cell.y, 0) - b * Vector3(0, hr.x * 0.5, 0))
			o.set_instance_shader_parameter("rx", x)
			o.set_instance_shader_parameter("ry", y)
			o.set_instance_shader_parameter("rz", z)
			o.set_instance_shader_parameter("place", Vector3(hr.x * 0.5, 1.0 / hr.y, 0))
			view.add_child(o)
			things.append(o)
	tree.root.add_child(view)
	cam.current = true
	var out := {height = hr.x, radius = hr.y, through = through(mesh)}
	var raw: Image
	for pass_no in 3:
		for s in mesh.get_surface_count():
			var m := flat(mesh.surface_get_material(s), pass_no == 1, pass_no == 2)
			for o in things:
				o.set_surface_override_material(s, m)
		for i in 3:
			await RenderingServer.frame_post_draw
		var im := view.get_texture().get_image()
		if pass_no == 0:
			raw = im
			continue
		if pass_no == 2:
			im = await shade(tree, raw, im)
		im.convert(Image.FORMAT_RGBAF)
		im.generate_mipmaps()
		im.resize(SIZE, SIZE, Image.INTERPOLATE_TRILINEAR) # averages 3 x 3 pixels
		if pass_no == 2:
			im.convert(Image.FORMAT_RGBAH)
			im.clear_mipmaps()
			im.linear_to_srgb()
		im.clear_mipmaps()
		im.convert(Image.FORMAT_RGBA8)
		clear_feet(im)
		out["normal" if pass_no == 1 else "color"] = im
	view.queue_free()
	return out

# The roots of a tree reach a few pixels into the row of pictures below: seen from above they were little dashes over the crowns.
static func clear_feet(im: Image) -> void:
	var high := im.get_height() / EL.size()
	for e in range(1, EL.size()):
		im.fill_rect(Rect2i(0, e * high, im.get_width(), high / 32), Color(0, 0, 0, 0))
