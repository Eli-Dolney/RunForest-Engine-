extends Node3D
# The test forest: loads the world, grows the forest (or opens the saved one), and connects the sliders.
const HERE := "res://forest_demo/"
@export var mix := "GreenValley"
@export var start_density := 0.08
@onready var forest: LtwForest = $Forest
@onready var player: CharacterBody3D = $Player
@onready var environment: Environment = $WorldEnvironment.environment
var data := LtwForestData.new()
var terrain: LtwTerrain
var grass := LtwGrass.new()
var mixes: Dictionary
var world: Dictionary
var heights: PackedFloat32Array
var density_image: Image
var trunks: Array[StaticBody3D] = []
var ready_to_play := false
var _last := Vector3.INF
var _exposure := 1.0
var _ambient := 1.0
var _map := 4096
var fine_shadows := false # always the fine shadow map, for filming

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("mix="):
			mix = a.substr(4)
	mixes = JSON.parse_string(FileAccess.get_file_as_string(HERE + "mixes.json"))
	world = JSON.parse_string(FileAccess.get_file_as_string(HERE + "world/world.json"))
	heights = FileAccess.get_file_as_bytes(HERE + "world/height.r32").to_float32_array()
	density_image = Image.load_from_file(HERE + "world/density.png")
	for i in 40:
		var b := StaticBody3D.new()
		var c := CollisionShape3D.new()
		c.shape = CylinderShape3D.new()
		c.shape.height = 8.0
		c.shape.radius = 0.25
		b.add_child(c)
		b.position = Vector3(0, -500, 0)
		add_child(b)
		trunks.append(b)
	forest.density = start_density
	add_child(grass)
	player.set_physics_process(false)
	$Panel.say("Growing about 10 million trees. The first time takes a little while, after that they are saved.")
	await get_tree().process_frame
	await get_tree().process_frame
	plant(mix)
	place(Vector2(-60, 250), 0.6)
	player.set_physics_process(true)
	$Panel.build()
	$Panel.say("")
	ready_to_play = true
	if OS.get_cmdline_user_args().has("bench"):
		$Panel.speed_test()

func plant(which: String) -> void:
	mix = which
	var t0 := Time.get_ticks_msec()
	data.set_world(heights, int(world.height_px), density_image, world.size)
	var saved := "user://forests/" + mix
	var recipe := (JSON.stringify([mixes[mix].big, mixes[mix].middle, mixes[mix].small]) + FileAccess.get_md5(HERE + "world/height.r32") + FileAccess.get_md5(HERE + "world/density.png")).md5_text()
	var mark := FileAccess.get_file_as_string(saved + "/recipe.txt") if FileAccess.file_exists(saved + "/recipe.txt") else ""
	if mark != recipe or not data.open(saved):
		data.grow(mixes[mix])
		data.save(saved, {mix = mix})
		FileAccess.open(saved + "/recipe.txt", FileAccess.WRITE).store_string(recipe)
	var t1 := Time.get_ticks_msec()
	if terrain:
		terrain.free()
	terrain = LtwTerrain.new()
	add_child(terrain)
	var dens := ImageTexture.create_from_image(density_image)
	var h := terrain.setup(heights, int(world.height_px), dens, world.size, mixes[mix])
	grass.setup(heights, int(world.height_px), h, dens, world.size, mixes[mix].get("grass", {}))
	var ice := StandardMaterial3D.new() # the lakes freeze in winter
	ice.albedo_color = Color(0.72, 0.80, 0.86)
	ice.roughness = 0.35
	$Lake.set_surface_override_material(0, ice if mixes[mix].has("ice") else load("res://godot/materials/M_Water.tres"))
	var far := HERE + "far/" + mix
	forest.setup(data, load(far + "_color.res"), load(far + "_normal.res"), JSON.parse_string(FileAccess.get_file_as_string(far + ".json")), h, dens, mixes[mix].plants)
	print("Forest of %d trees ready: %.1f s for the trees, %.1f s for the rest" % [data.total, (t1 - t0) / 1000.0, (Time.get_ticks_msec() - t1) / 1000.0])
	light(mixes[mix].light)
	_last = Vector3.INF

# the sky picture of a mix, and a sun that stands where the sun is in that picture
func light(l: Dictionary) -> void:
	environment.sky.sky_material.panorama = load(l.sky)
	_exposure = l.exposure
	_ambient = l.ambient
	environment.fog_light_color = Color(l.mist[0], l.mist[1], l.mist[2])
	$Sun.light_color = Color(l.sun[0], l.sun[1], l.sun[2])
	$Sun.light_energy = l.sun_energy
	turn_sun(deg_to_rad(l.sun_height), deg_to_rad(l.sun_turn))

func turn_sun(up: float, turn: float) -> void:
	$Sun.rotation = Vector3(-up, turn, 0)
	environment.sky_rotation = Vector3(0, turn, 0)

func place(xz: Vector2, turn: float, up := 1.0) -> void:
	player.global_position = Vector3(xz.x, data.height(xz.x, xz.y) + up, xz.y)
	player.rotation.y = turn
	player.start = player.global_position
	player.velocity = Vector3.ZERO

# In a dense forest hardly any sun reaches the ground: a smaller shadow map looks the same there and saves a fifth of the time
# on the graphics card. In the open the fine one stays.
func shadow_map(size: int) -> void:
	if size != _map:
		_map = size
		RenderingServer.directional_shadow_atlas_set_size(size, true)

func _process(_d: float) -> void:
	shadow_map(2048 if not fine_shadows and forest.density > (0.10 if _map == 2048 else 0.12) else 4096)
	var cam := get_viewport().get_camera_3d()
	if cam and terrain:
		terrain.follow(cam.global_position)
		terrain.mat.set_shader_parameter("slider", forest.density)
		if grass.wooded != (forest.density > 0.03):
			grass.wooded = not grass.wooded
			grass._last = Vector3.INF
		grass.follow(cam.global_position)
		grass.mat.set_shader_parameter("slider", forest.density)
		grass.amount(minf(forest.plants, 1.0))
		# under the treetops only part of the sky is seen, so less of its light arrives; the eye makes up for some of it
		var c := cam.global_position
		var roof := 0.0
		for o in [Vector2(0, 0), Vector2(9, 0), Vector2(-9, 0), Vector2(0, 9), Vector2(0, -9)]:
			var q := Vector2i(((Vector2(c.x, c.z) + o) / data.size + Vector2(0.5, 0.5)) * density_image.get_width()).clamp(Vector2i.ZERO, density_image.get_size() - Vector2i.ONE)
			roof += density_image.get_pixelv(q).r * 0.2
		roof *= smoothstep(0.004, 0.05, forest.density) * (1.0 - smoothstep(6.0, 18.0, c.y - data.height(c.x, c.z)))
		environment.ambient_light_energy = _ambient * lerpf(1.0, 0.32, roof)
		forest.trunk_shade = 0.62 * (1.0 - roof) # under the treetops all the light of the sky is already lower
		environment.tonemap_exposure = _exposure * lerpf(1.0, 1.3, roof)

# only the trunks next to the player can be bumped into
func _physics_process(_d: float) -> void:
	var p := player.global_position
	if data.total == 0 or p.distance_to(_last) < 1.0:
		return
	_last = p
	var near := []
	var limit := int(forest.density * 65535.0)
	var half := data.size * 0.5
	for oz in [-8.0, 8.0]:
		for ox in [-8.0, 8.0]:
			var tx := int((p.x + ox + half) / data.tile)
			var tz := int((p.z + oz + half) / data.tile)
			if tx < 0 or tz < 0 or tx >= data.side or tz >= data.side or near.has(Vector2i(tx, tz)):
				continue
			near.append(Vector2i(tx, tz))
	var n := 0
	for t: Vector2i in near:
		var k := t.y * data.side + t.x
		for i in data.count[k]:
			var a := (data.first[k] + i) * 12
			if data.bytes.decode_u16(a + 10) > limit:
				break
			var x := t.x * data.tile - half + data.bytes.decode_u16(a) / 65535.0 * data.tile
			var z := t.y * data.tile - half + data.bytes.decode_u16(a + 2) / 65535.0 * data.tile
			var size: float = LtwForestData.SIZE_MIN + data.bytes[a + 8] * LtwForestData.SIZE_STEP
			if absf(x - p.x) < 8.0 and absf(z - p.z) < 8.0 and size > 0.6 and n < trunks.size():
				trunks[n].position = Vector3(x, data.y_min + data.bytes.decode_u16(a + 4) * data.y_step + 3.0, z)
				n += 1
	while n < trunks.size():
		trunks[n].position = Vector3(0, -500, 0)
		n += 1
