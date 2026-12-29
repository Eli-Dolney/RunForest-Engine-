extends SceneTree
# Films the forest frame by frame, not live. The settings are those of the game, only the picture is worked out with four times
# as many pixels and then made smaller, so thin leaves and grass stay sharp.
# godot --path . --windowed --resolution 1920x1080 --fixed-fps 60 -s res://forest_demo/movie.gd -- mix=GreenValley parts=5,6,7,1,2 stills=hill,valley out=FOLDER
# To try it: every=60 films only one frame a second.
var demo: Node3D
var part := 1
var label := Label.new()
const FPS := 60
const LONG := [0.0, 9.0, 8.0, 6.0, 6.0, 6.0, 8.0, 7.0] # seconds
const STILLS := { # x, z, height, turn, tilt, share of the trees
	hill = [1021, -1710, 1.6, 198, -1, 0.09], valley = [1040, -1532, 24, 160, -12, 0.09], wood = [10.1, -180, 1.7, 180, 5, 0.014],
	lake = [12, -196, 1.7, 0, 2, 0.08], all = [1285, -900, 45, 95, -14, 1.0], walk = [10.0, -181, 1.7, 180, 5, 0.014], redwood = [-42, 239, 1.7, 62, 9, 0.03]}

func _initialize():
	go.call_deferred()

func arg(n: String, other := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(n + "="): return a.substr(n.length() + 1)
	return other

func go():
	var out := arg("out", ".")
	var step := int(arg("every", "1"))
	root.scaling_3d_scale = float(arg("scale", "2"))
	demo = load("res://forest_demo/demo.tscn").instantiate()
	root.add_child(demo)
	while not demo.ready_to_play:
		await process_frame
	demo.get_node("Panel").visible = false
	demo.fine_shadows = true
	demo.player.set_physics_process(false)
	demo.player.set_process_unhandled_input(false)
	var layer := CanvasLayer.new()
	root.add_child(layer)
	layer.add_child(label)
	label.position = Vector2(50, 800) # the project counts in 1600 x 900
	label.add_theme_font_size_override("font_size", 37)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	label.add_theme_constant_override("shadow_outline_size", 7)
	for n in arg("stills").split(",", false):
		var v: Array = STILLS[n]
		demo.place(Vector2(v[0], v[1]), deg_to_rad(v[3]), v[2])
		demo.player.head.rotation.x = deg_to_rad(v[4])
		demo.forest.density = v[5]
		for i in 8:
			await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/still_%s_%s.png" % [out, demo.mix, n])
		print("still ", n)
	demo.environment.fog_density = 0.0003
	for q in arg("parts").split(",", false):
		part = int(q)
		var many := int(LONG[part] * FPS)
		for i in range(-8, many): # the first ones only let everything settle
			if i > 0 and i % step != 0:
				continue
			pose(maxf(i, 0) / float(many - 1))
			label.text = demo.get_node("Panel").nice(demo.get_node("Panel").standing(demo.forest)) + " trees" if part == 1 else ""
			await RenderingServer.frame_post_draw
			if i >= 0:
				root.get_texture().get_image().save_jpg("%s/p%d_%04d.jpg" % [out, part, i], 0.98)
		print("part ", part, " done ", demo.forest.drawn, " auto ", demo.forest.auto)
		demo.light(demo.mixes[demo.mix].light) # part 3 and 7 turn the sun
	quit()

func soft(k: float) -> float: return k * k * (3.0 - 2.0 * k)
func pose(k: float) -> void:
	var p: CharacterBody3D = demo.player
	var f: LtwForest = demo.forest
	match part:
		1: # one slider, from a few trees to all of them
			look(Vector3(1300 - 30 * k, 0, -900), 45, 95, -14, true)
			f.density = pow(lerpf(0.045, 1.0, soft(clampf(k * 1.15 - 0.05, 0, 1))), 2.0)
		2: # low over the treetops towards the lake
			var s := soft(k)
			look(Vector3(lerpf(-260, 5, s), 0, lerpf(420, -190, s)), lerpf(34, 26, s), lerpf(-28, -8, s), lerpf(-10, -6, s), true)
			f.density = 0.07
		3: # walking through an open wood, with the sun a little higher and in front, behind the trees
			demo.turn_sun(deg_to_rad(35), deg_to_rad(20))
			look(Vector3(10.4 - 0.6 * k, 0, -184 + 8 * k), 1.7, lerpf(184, 172, soft(k)), lerpf(4, 6, soft(k)), true)
			f.density = 0.014
		4: # between the redwoods (mix=Redwood)
			look(Vector3(-40 - 4.5 * k, 0, 240 - 2.5 * k), 1.7, lerpf(66, 58, soft(k)), lerpf(4, 16, soft(k)), true)
			f.density = 0.03
		5: # low through the grass of the hillside (mix=GreenValley)
			look(Vector3(1018 + 4.9 * k, 0, -1715 + 9.0 * k), lerpf(1.15, 1.5, soft(k)), lerpf(204, 192, soft(k)), lerpf(1, -3, soft(k)), true)
			f.density = 0.09
		6: # up from the hillside and out over the valley
			var s := soft(k)
			look(Vector3(1078 - 62 * s, 0, -1606 + 120 * s), 1.6, lerpf(186, 152, s), lerpf(-4, -13, s), true)
			p.global_position.y = lerpf(demo.data.height(1078, -1606) + 0.4, demo.data.height(1016, -1486) + 42.0, soft(s))
			f.density = 0.09
		7: # an open summer wood with sun on the grass
			demo.turn_sun(deg_to_rad(42), deg_to_rad(12))
			look(Vector3(9.6 - 0.6 * k, 0, -186 + 7 * k), 1.6, lerpf(182, 170, soft(k)), lerpf(2, 5, soft(k)), true)
			f.density = 0.014
func look(at: Vector3, up: float, turn: float, tilt: float, _x: bool) -> void:
	var h := 0.0
	var n := 0
	if up > 10.0: # follow the hills, not every bump
		for dx in range(-3, 4):
			for dz in range(-3, 4):
				h += demo.data.height(at.x + dx * 30.0, at.z + dz * 30.0)
				n += 1
		h = maxf(h / n, demo.data.height(at.x, at.z))
	else:
		h = demo.data.height(at.x, at.z)
	demo.player.global_position = Vector3(at.x, h + up - 1.68, at.z)
	demo.player.rotation.y = deg_to_rad(turn)
	demo.player.head.rotation.x = deg_to_rad(tilt)
