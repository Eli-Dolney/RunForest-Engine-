@tool
extends EditorScenePostImport
# Runs by itself when Godot imports a model of NorthwoodsBayKit:
#   * gives every surface its material from godot/materials
#   * shows only the detail level (_LOD0.._LOD3) that fits the distance
#   * turns the UCX_ hulls into a StaticBody3D, so that you can't walk through trunks and rocks

func _post_import(scene: Node) -> Object:
	var kit: String = get_script().resource_path.get_base_dir().get_base_dir()
	var levels: Array[MeshInstance3D] = []
	var hulls: Array[MeshInstance3D] = []
	for n in scene.find_children("*", "MeshInstance3D", true, false):
		if n.name.begins_with("UCX_"):
			hulls.append(n)
		elif String(n.name).contains("_LOD"):
			levels.append(n)
	levels.sort_custom(func(a, b): return String(a.name).naturalnocasecmp_to(b.name) < 0)
	for n in levels:
		for i in n.mesh.get_surface_count():
			var m: Material = n.mesh.surface_get_material(i)
			var path := "%s/materials/%s.tres" % [kit, m.resource_name if m else ""]
			if ResourceLoader.exists(path):
				n.mesh.surface_set_material(i, load(path))
	if levels.is_empty():
		return scene
	var box := levels[0].transform * levels[0].get_aabb()
	var ends := distances(scene.name, box.size)
	for i in levels.size():
		var n := levels[i]
		var last := i == levels.size() - 1
		# Godot measures to the middle of the model, which is high up in a tall tree
		var up := box.size.y * 0.5
		n.visibility_range_begin = 0.0 if i == 0 else sqrt(ends[i - 1] ** 2 + up * up)
		n.visibility_range_end = sqrt(ends[3] ** 2 + up * up) if last else sqrt(ends[i] ** 2 + up * up)
		if last and ends[3] >= 3000.0:
			n.visibility_range_end = 0.0 # never disappears
		n.visibility_range_begin_margin = 0.0 if i == 0 else 0.5
		n.visibility_range_end_margin = 0.5
		n.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC if box.size.y > 1.0 else GeometryInstance3D.GI_MODE_DISABLED
		if i > 0 and box.size.y < 1.5:
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if hulls.size() > 0:
		var body := StaticBody3D.new()
		body.name = "Collision"
		scene.add_child(body)
		body.owner = scene
		for h in hulls:
			var pts := PackedVector3Array()
			var t := Transform3D.IDENTITY
			var q: Node = h
			while q != scene and q is Node3D:
				t = q.transform * t
				q = q.get_parent()
			for i in h.mesh.get_surface_count():
				for v in h.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
					var w: Vector3 = t * v
					if not pts.has(w):
						pts.append(w)
			var s := CollisionShape3D.new()
			s.shape = ConvexPolygonShape3D.new()
			s.shape.points = pts
			s.name = String(h.name).replace("UCX_", "Hull_")
			body.add_child(s)
			s.owner = scene
			h.get_parent().remove_child(h)
			h.free()
	return scene

# How far away (metres) LOD0, LOD1 and LOD2 end, and where the model disappears. Change this to trade looks for speed.
static func distances(piece: String, size: Vector3) -> Array[float]:
	var big := maxf(size.y, maxf(size.x, size.z) * 0.8)
	if piece.contains("_Tree_"):
		return [16.0 + big * 1.3, 36.0 + big * 2.6, 75.0 + big * 4.2, 3000.0]
	if piece.contains("Rock_") or piece.contains("Cliff_"):
		return [5.0 + big * 2.0, 12.0 + big * 7.0, 60.0 + big * 60.0, 3000.0 if big > 3.0 else 60.0 + big * 60.0]
	if piece.contains("Ground_") or piece.contains("Water_Surface"):
		return [25.0, 60.0, 3000.0, 3000.0]
	return [3.0 + big * 2.5, 8.0 + big * 7.0, 20.0 + big * 35.0, 20.0 + big * 35.0]
