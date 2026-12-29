extends SceneTree
# godot --path . -s res://forest_demo/check.gd -- mix=Northwoods OUT.json : asks the graphics card how many trees it sees, for check_forest.py to count again from the files
func _initialize():
	go.call_deferred()
func go():
	var demo: Node3D = load("res://forest_demo/demo.tscn").instantiate()
	root.add_child(demo)
	while not demo.ready_to_play:
		await process_frame
	demo.player.set_physics_process(false)
	var f: LtwForest = demo.forest
	f.hide_behind_hills = false
	f.full_distance = 1e6
	f.detail = 0.0001
	var out := []
	for v in [[-60, 250, 1.7, 35, 3, 0.02], [0, 300, 150, 0, -12, 0.05], [1432, -808, 8, 90, -6, 0.01], [-900, 900, 400, 200, -80, 0.2]]:
		demo.place(Vector2(v[0], v[1]), deg_to_rad(v[3]), v[2])
		demo.player.head.rotation.x = deg_to_rad(v[4])
		f.density = v[5]
		for i in 6:
			await RenderingServer.frame_post_draw
		var cam: Camera3D = root.get_camera_3d()
		var planes := []
		for p in cam.get_frustum():
			planes.append([p.normal.x, p.normal.y, p.normal.z, p.d])
		out.append({density = v[5], planes = planes, pictures = f.drawn.pictures, standing = demo.get_node("Panel").standing(f)})
	FileAccess.open(OS.get_cmdline_user_args()[1], FileAccess.WRITE).store_string(JSON.stringify(out, "", true, true))
	print(ProjectSettings.globalize_path("user://forests/" + demo.mix))
	quit()
