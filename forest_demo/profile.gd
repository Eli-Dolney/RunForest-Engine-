extends SceneTree
# godot --path . -s res://forest_demo/profile.gd -- OUT.txt [quick] : what costs how much time on the graphics card.
# Every line switches one thing off or changes it, in the thick wood and on the grassy hill. Right before each change the
# normal picture is measured again, everything runs three times, and the middle difference counts.
var demo: Node3D
var out: Array[String] = []
var quick := false
var skip := 0
func _initialize():
	go.call_deferred()
func go():
	var a := OS.get_cmdline_user_args()
	quick = a.has("quick") # only to try the script itself, on a computer without a graphics card; skip=9 leaves out the first 9 tests
	for q in a:
		if q.begins_with("skip="): skip = int(q.substr(5))
	DisplayServer.window_set_title("Forest measurement by Claude - closes by itself in about a minute")
	demo = load("res://forest_demo/demo.tscn").instantiate()
	root.add_child(demo)
	while not demo.ready_to_play:
		await process_frame
	demo.get_node("Panel").visible = false
	demo.player.set_physics_process(false)
	demo.player.set_process_unhandled_input(false) # the mouse must not turn the view
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	out.append("%s, %d x %d" % [RenderingServer.get_video_adapter_name(), root.size.x, root.size.y])
	var f: LtwForest = demo.forest
	var sun: DirectionalLight3D = demo.get_node("Sun")
	var env: Environment = demo.environment
	T = f.n_trees
	angle = sun.light_angular_distance
	var tests := {
		"nothing (test of the test)": func(_on): pass,
		"no grass": func(on): grass(on),
		"no small plants": func(on): f.plants = 1.0 if on else 0.0,
		"no trees near by": func(on): bins(on, func(i): return i < T * 4 and i % 4 < 3),
		"no far trees": func(on): bins(on, func(i): return i == T * 4),
		"no shadows at all": func(on): sun.shadow_enabled = on,
		"no shadows of near trees": func(on): bins(on, func(i): return i < T * 4 and i % 4 == 3),
		"no shadows of far trees": func(on): bins(on, func(i): return i == T * 4 + 1),
		"the other shadow map": func(on): RenderingServer.directional_shadow_atlas_set_size(demo._map if on else 6144 - demo._map, true),
		"better ambient shade": func(on): RenderingServer.environment_set_ssao_quality(0 if on else 2, true, 0.5, 2, 50, 300),
		"settings before 29 December": func(on):
			RenderingServer.directional_shadow_atlas_set_size(demo._map if on else 4096, true)
			RenderingServer.environment_set_ssao_quality(0 if on else 2, true, 0.5, 2, 50, 300)
			root.msaa_3d = Viewport.MSAA_4X if on else Viewport.MSAA_2X,
		"hard shadow edges": func(on): RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW if on else RenderingServer.SHADOW_QUALITY_HARD),
		"sun without a size": func(on): sun.light_angular_distance = angle if on else 0.0,
		"no blending of shadow steps": func(on): sun.directional_shadow_blend_splits = on,
		"two shadow steps": func(on): sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if on else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS,
		"no ambient shade": func(on): env.ssao_enabled = on,
		"no glow": func(on): env.glow_enabled = on,
		"detail 0.6": func(on): f.detail = 1.0 if on else 0.6,
		"smoothing off": func(on): root.msaa_3d = Viewport.MSAA_4X if on else Viewport.MSAA_DISABLED,
		"smoothing 2x": func(on): root.msaa_3d = Viewport.MSAA_4X if on else Viewport.MSAA_2X,
		"smoothing 8x": func(on): root.msaa_3d = Viewport.MSAA_4X if on else Viewport.MSAA_8X,
		"half size picture": func(on): root.scaling_3d_scale = 1.0 if on else 0.5}
	var places := {wood = [-60, 250, 1.7, 35, 3, 0.25], hill = [1021, -1710, 1.6, 198, -1, 0.09]}
	for p in places:
		var v: Array = places[p]
		demo.place(Vector2(v[0], v[1]), deg_to_rad(v[3]), v[2])
		demo.player.head.rotation.x = deg_to_rad(v[4])
		f.density = v[5]
		await wait(1 if quick else 150)
		var normal: Array[float] = []
		var less := {}
		for t in tests:
			less[t] = [] as Array[float]
		for round_no in (1 if quick else 3):
			for t in tests:
				if quick and tests.keys().find(t) < skip:
					continue
				var x := await measure()
				tests[t].call(false)
				await wait(1 if quick else 12)
				var y := await measure()
				tests[t].call(true)
				await wait(1 if quick else 12)
				normal.append(x)
				less[t].append(x - y)
				if quick:
					print(p, ": ", t, " ", x - y)
		if quick:
			break
		normal.sort()
		out.append("%s, normal picture: %.2f ms (from %.2f to %.2f), %.1f M triangles, detail x%.2f" % [p, normal[normal.size() / 2], normal[0], normal[-1], f.drawn.model_triangles / 1e6, f.auto])
		for t in tests:
			less[t].sort()
			var l: Array[float] = less[t]
			out.append("   %-28s saves %6.2f ms (from %.2f to %.2f)" % [t, l[l.size() / 2], l[0], l[-1]])
	print("\n".join(out))
	FileAccess.open(a[0], FileAccess.WRITE).store_string("\n".join(out) + "\n")
	quit()
var T := 0
var angle := 0.0
func grass(on: bool) -> void:
	for k in demo.grass.used:
		RenderingServer.instance_set_visible(demo.grass.used[k], on)
func bins(on: bool, which: Callable) -> void:
	for i in demo.forest.instances.size():
		if which.call(i):
			RenderingServer.instance_set_visible(demo.forest.instances[i], on)
func wait(n: int) -> void:
	for i in n:
		await process_frame
func measure() -> float: # middle value of the frames, in milliseconds of the graphics card
	var ms: Array[float] = []
	for i in (1 if quick else 25):
		await process_frame
		ms.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
	ms.sort()
	return ms[ms.size() / 2]
