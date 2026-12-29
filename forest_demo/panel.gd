extends CanvasLayer
# Sliders and numbers. Tab frees the mouse for the sliders, H hides everything.
@onready var demo = get_parent()
var numbers := Label.new()
var box := PanelContainer.new()
var rows := VBoxContainer.new()
var big := Label.new()
var trees: HSlider
var testing := false
var time := 0.5

func say(t: String) -> void:
	if big.get_parent() == null:
		add_child(big)
		big.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		big.grow_horizontal = Control.GROW_DIRECTION_BOTH
		big.position.y -= 60
	big.text = t

func build() -> void:
	box.position = Vector2(16, 16)
	box.custom_minimum_size.x = 400
	add_child(box)
	box.add_child(rows)
	rows.add_child(numbers)
	var f: LtwForest = demo.forest
	# the slider goes in steps that feel even: 0.5 is a quarter of all trees
	trees = slider("Trees", sqrt(f.density), 0.0, 1.0, func(v): f.density = v * v)
	slider("Detail near by", f.detail, 0.3, 3.0, func(v): f.detail = v)
	slider("Grass and small plants", f.plants, 0.0, 2.0, func(v): f.plants = v)
	slider("All trees up to (m)", f.full_distance, 50, 1500, func(v): f.full_distance = v)
	slider("Time of day", 0.5, 0.0, 1.0, sun)
	slider("Mist", 0.1, 0.0, 1.0, func(v): demo.environment.fog_density = 0.0001 + v * v * 0.012)
	var pick := OptionButton.new()
	for m in demo.mixes:
		pick.add_item(m)
	pick.select(demo.mixes.keys().find(demo.mix))
	pick.item_selected.connect(func(i):
		demo.plant(demo.mixes.keys()[i])
		sun(time))
	rows.add_child(pick)
	var help := Label.new()
	help.text = "W A S D walk, Shift fast, Space jump, F fly\nTab: use the sliders, click: look around, H: hide this\n1 to 5: best views, M: smoother edges, B: speed test (about a minute)"
	rows.add_child(help)

# 0.5 is the light of the sky picture; to both sides the sun sinks, gets warmer, and the sky gets darker
func sun(v: float) -> void:
	time = v
	var l: Dictionary = demo.mixes[demo.mix].light
	demo.light(l)
	if absf(v - 0.5) < 0.01:
		demo.environment.background_energy_multiplier = 1.0
		return
	var high: float = sin(clampf(v, 0.03, 0.97) * PI)
	demo.turn_sun(maxf(0.05, deg_to_rad(l.sun_height) * high), deg_to_rad(l.sun_turn + (v - 0.5) * 150.0))
	var s: DirectionalLight3D = demo.get_node("Sun")
	var day := smoothstep(0.0, 0.8, high)
	s.light_color = Color(1.0, 0.5, 0.24).lerp(s.light_color, day)
	s.light_energy *= lerpf(0.35, 1.0, day)
	demo.environment.background_energy_multiplier = lerpf(0.3, 1.0, day)

func slider(name_: String, value: float, low: float, high: float, act: Callable) -> HSlider:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = name_
	l.custom_minimum_size.x = 160
	var s := HSlider.new()
	s.min_value = low
	s.max_value = high
	s.step = (high - low) / 200.0
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_NONE
	s.value_changed.connect(act)
	row.add_child(l)
	row.add_child(s)
	rows.add_child(row)
	return s

# keys 1 to 5: x, z, height, turn, tilt, share of the trees
const VIEWS := [[1021, -1710, 1.6, 198, -1, 0.09], [1040, -1532, 24, 160, -12, 0.09], [10.1, -180, 1.7, 180, 5, 0.014], [12, -196, 1.7, 0, 2, 0.08], [1285, -900, 45, 95, -14, 1.0]]
func view(i: int) -> void:
	var v: Array = VIEWS[i]
	demo.place(Vector2(v[0], v[1]), deg_to_rad(v[3]), v[2])
	demo.player.head.rotation.x = deg_to_rad(v[4])
	trees.value = sqrt(v[5])
	demo.player.flying = v[2] > 3.0 # high views start in flying mode, F lands

func smoother() -> void:
	var w := get_viewport()
	w.msaa_3d = {Viewport.MSAA_2X: Viewport.MSAA_4X, Viewport.MSAA_4X: Viewport.MSAA_8X}.get(w.msaa_3d, Viewport.MSAA_2X)
	say("Edge smoothing %dx" % (1 << w.msaa_3d))
	await get_tree().create_timer(2.0).timeout
	say("")

func _unhandled_key_input(e: InputEvent) -> void:
	if e.pressed and not e.echo:
		if e.physical_keycode == KEY_H:
			box.visible = not box.visible
		elif e.physical_keycode >= KEY_1 and e.physical_keycode <= KEY_5 and not testing:
			view(e.physical_keycode - KEY_1)
		elif e.physical_keycode == KEY_M and not testing:
			smoother()
		elif e.physical_keycode == KEY_B and not testing:
			speed_test()
		elif e.physical_keycode == KEY_TAB:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED

func _process(_d: float) -> void:
	if not box.visible or not demo.forest.ready_to_draw:
		return
	var f: LtwForest = demo.forest
	numbers.text = "%d frames a second\n%s trees in the world, up to %d per hectare\ndrawn now: %s models (%.1f million triangles), %s pictures" % [Engine.get_frames_per_second(), nice(standing(f)), int(f.density * 8125.0), nice(f.drawn.models), f.drawn.model_triangles / 1e6, nice(f.drawn.pictures)]

static func standing(f: LtwForest) -> int: # trees that exist at this density, from the steps of every tile
	var at := sqrt(f.density) * 16.0
	var i := clampi(int(at), 0, 15)
	var n := 0.0
	for t in f.data.count.size():
		var hi: int = f.data.cdf[t * 16 + i]
		var lo: int = f.data.cdf[t * 16 + i - 1] if i > 0 else 0
		n += lerpf(lo, hi, clampf(at - i, 0.0, 1.0))
	return int(n)

static func nice(n: int) -> String:
	return "%.2f million" % (n / 1e6) if n >= 1000000 else ("%d,%03d" % [n / 1000, n % 1000] if n >= 1000 else str(n))


# Looks at five places with thinner and denser forests and writes how fast it was to forest_speed.txt next to the project
func speed_test() -> void:
	testing = true
	var quick := OS.get_cmdline_user_args().has("quick") # only to try the test itself, on a computer without a graphics card
	var f: LtwForest = demo.forest
	var before := f.density
	var vsync := DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	box.visible = false
	demo.player.set_physics_process(false)
	demo.player.set_process_unhandled_input(false) # the mouse must not turn the view
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var out: Array[String] = ["%s, %s, %d x %d, Godot %s, mix %s" % [RenderingServer.get_video_adapter_name(), OS.get_processor_name(), DisplayServer.window_get_size().x, DisplayServer.window_get_size().y, Engine.get_version_info().string, demo.mix],
		"%d trees in the file" % f.data.total, "",
		"place      trees/ha   trees standing   frames/s   slowest 1%   graphics ms   models   pictures   M triangles"]
	var places := {hill = [1022, -1708, 1.5, 200, -2], wood = [-60, 250, 1.7, 35, 3], lake = [12, -196, 1.7, 0, 2], meadow = [1450, -860, 2, -20, 3], sky = [0, 300, 150, 0, -12], ridge = [1432, -808, 60, 90, -8]}
	for n in places:
		var v: Array = places[n]
		for d in ([0.08] if quick else [0.01, 0.08, 0.25, 1.0]):
			demo.place(Vector2(v[0], v[1]), deg_to_rad(v[3]), v[2])
			demo.player.head.rotation.x = deg_to_rad(v[4])
			f.density = d
			say("Speed test: %s, %d trees per hectare" % [n, int(d * 8125)])
			for i in (2 if quick else 90):
				await get_tree().process_frame
			var ms: Array[float] = []
			var gpu := 0.0
			var t := Time.get_ticks_usec()
			var stop := t + (1 if quick else 1500000)
			while Time.get_ticks_usec() < stop or ms.is_empty():
				await get_tree().process_frame
				var now := Time.get_ticks_usec()
				ms.append((now - t) / 1000.0)
				gpu += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
				t = now
			var sum := 0.0
			for q in ms:
				sum += q
			var many := ms.size()
			ms.sort()
			out.append("%-8s %10d %16s %10.0f %12.0f %13.2f %8d %10d %13.1f" % [n, int(d * 8125), nice(standing(f)), 1000.0 * many / sum, 1000.0 / ms[int(many * 0.99)], gpu / many, f.drawn.models, f.drawn.pictures, f.drawn.model_triangles / 1e6])
			print(out[-1])
	var where := ProjectSettings.globalize_path("res://forest_speed.txt")
	FileAccess.open(where, FileAccess.WRITE).store_string("\n".join(out) + "\n")
	DisplayServer.window_set_vsync_mode(vsync)
	f.density = before
	demo.place(Vector2(-60, 250), 0.6)
	demo.player.set_physics_process(true)
	demo.player.set_process_unhandled_input(true)
	box.visible = true
	testing = false
	say("Speed test saved as forest_speed.txt")
	print("\n".join(out))
	if OS.get_cmdline_user_args().has("bench"):
		get_tree().quit()
	await get_tree().create_timer(6.0).timeout
	say("")
