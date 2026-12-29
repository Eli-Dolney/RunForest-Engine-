extends SceneTree
# godot --path . -s res://forest_demo/shots.gd -- OUT_FOLDER mix=Northwoods shot shot ...   shot = name:x,z,up,turn,tilt,density[,sun[,mist[,detail[,hide behind hills 0/1[,sun height,sun turn]]]]]
func _initialize():
	go.call_deferred()
func go():
	var a := OS.get_cmdline_user_args()
	var demo: Node3D = load("res://forest_demo/demo.tscn").instantiate()
	root.add_child(demo)
	while not demo.ready_to_play:
		await process_frame
	demo.get_node("Panel").visible = false
	demo.player.set_physics_process(false)
	Engine.time_scale = 0.0 # no wind: pictures can be compared
	for s in a.slice(1):
		if not s.contains(":"):
			continue
		var n := s.get_slice(":", 0)
		var v := s.get_slice(":", 1).split_floats(",")
		demo.place(Vector2(v[0], v[1]), deg_to_rad(v[3]), v[2])
		demo.player.head.rotation.x = deg_to_rad(v[4])
		demo.forest.density = v[5]
		if v.size() > 6: demo.get_node("Panel").sun(v[6])
		if v.size() > 7: demo.environment.fog_density = v[7]
		if v.size() > 8: demo.forest.detail = v[8]
		if v.size() > 11: demo.turn_sun(deg_to_rad(v[10]), deg_to_rad(v[11]))
		demo.forest.hide_behind_hills = v.size() < 10 or v[9] > 0.5
		var t := Time.get_ticks_msec()
		for i in 4:
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(a[0] + "/" + n + ".png")
		print(n, " ", (Time.get_ticks_msec() - t) / 4, " ms/frame ", demo.forest.drawn, " auto ", demo.forest.auto, " grass squares ", demo.grass.used.size(), " grass triangles ", demo.grass.triangles(), " calls ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	quit()
