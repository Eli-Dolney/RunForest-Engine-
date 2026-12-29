class_name LtwForestData
extends RefCounted
# The forest as plain data: which tree stands where. Made from a recipe (mix), a height map and a density map, and saved as
#   forest.json  what the numbers mean, the trees, the tiles
#   trees.bin    12 bytes for every tree, little endian:
#     u16 x, u16 z   place in the tile, 0..65535 = 0..tile size
#     u16 y          height, y_min + y * y_step
#     u8  kind       number in the list "trees" of forest.json
#     u8  turn       0..255 = 0..360 degrees around the up axis (counter-clockwise from above, Godot axes: x east, y up, z south)
#     u8  size       size_min + size * size_step
#     u8  random     free for colour
#     u16 order      0..65535: the tree is there when the density slider (0..1) * 65535 is at least this number
#   The trees of a tile are sorted by "order", so a thinner forest is always the first part of every tile.
const PATTERN := 3328          # spots in a tile of the pattern
const Y_STEPS := 65535.0
const SIZE_MIN := 0.2
const SIZE_STEP := 0.005
const BIG := 0.055             # the first spots carry the big trees ...
const MIDDLE := 0.20           # ... then the middle ones, the rest are saplings

var tile := 64.0
var side := 0                  # tiles along one edge
var size := 0.0
var y_min := 0.0
var y_step := 0.0
var trees: Array[String] = []
var first := PackedInt32Array()
var count := PackedInt32Array()
var low := PackedFloat32Array()
var high := PackedFloat32Array()
var cdf := PackedInt32Array()   # 16 for every tile: how many trees have order <= ((i + 1) / 16) ^ 2
var bytes := PackedByteArray()
var total := 0

var hmap: PackedFloat32Array
var hn := 0
var dmap: PackedByteArray
var dn := 0
var _pat: PackedByteArray
var _cum := []
var _noise: Array[FastNoiseLite] = []
var _bands := []
var _parts := []
var _seed := 1

static func tree_list(mix: Dictionary) -> Array[String]:
	var o: Array[String] = []
	for band in ["big", "middle", "small"]:
		for t in mix[band]:
			if not o.has(t):
				o.append(t)
	return o

func set_world(heights: PackedFloat32Array, heights_px: int, density: Image, world_size: float) -> void:
	hmap = heights
	hn = heights_px
	density = density.duplicate()
	density.convert(Image.FORMAT_L8)
	dmap = density.get_data()
	dn = density.get_width()
	size = world_size
	side = int(round(size / tile))

func height(x: float, z: float) -> float:
	var u := clampf((x / size + 0.5) * hn - 0.5, 0.0, hn - 1.001)
	var v := clampf((z / size + 0.5) * hn - 0.5, 0.0, hn - 1.001)
	var i := int(u)
	var j := int(v)
	u -= i
	v -= j
	var k := j * hn + i
	return lerpf(lerpf(hmap[k], hmap[k + 1], u), lerpf(hmap[k + hn], hmap[k + hn + 1], u), v)

func grow(mix: Dictionary, seed_no := 1) -> void:
	trees = tree_list(mix)
	_seed = seed_no
	_pat = FileAccess.get_file_as_bytes("res://addons/ltw_forest/pattern.bin")
	_bands.clear()
	_noise.clear()
	for t in trees.size():
		var n := FastNoiseLite.new()
		n.seed = seed_no * 100 + t
		n.frequency = 1.0 / 260.0
		n.fractal_octaves = 3
		_noise.append(n)
	for band in ["big", "middle", "small"]:
		var b := []
		for t in mix[band]:
			var d = mix[band][t] # weight, smallest size, largest size
			b.append([trees.find(t), float(d[0]), float(d[1]), float(d[2])])
		_bands.append(b)
	y_min = 1e9
	var y_max := -1e9
	for h in hmap:
		y_min = minf(y_min, h)
		y_max = maxf(y_max, h)
	y_min -= 2.0
	y_step = (y_max + 2.0 - y_min) / Y_STEPS
	var n := side * side
	_parts.clear()
	_parts.resize(n)
	first.resize(n)
	count.resize(n)
	low.resize(n)
	high.resize(n)
	cdf.resize(n * 16)
	var id := WorkerThreadPool.add_group_task(_tile, n)
	WorkerThreadPool.wait_for_group_task_completion(id)
	total = 0
	bytes = PackedByteArray()
	for t in n:
		first[t] = total
		count[t] = _parts[t].b.size() / 12
		low[t] = _parts[t].lo
		high[t] = _parts[t].hi
		for i in 16:
			cdf[t * 16 + i] = _parts[t].c[i]
		total += count[t]
		bytes.append_array(_parts[t].b)
	_parts.clear()

func _tile(t: int) -> void:
	var tx := t % side
	var tz := t / side
	var ox := tx * tile - size * 0.5
	var oz := tz * tile - size * 0.5
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_seed, t])
	var pat := (rng.randi() % 4) * PATTERN * 4
	var turn := rng.randi() % 8
	# how likely every kind is here, on a grid of 8 x 8
	const C := 8
	var pick := []
	for b in 3:
		var band: Array = _bands[b]
		var m := PackedFloat32Array()
		m.resize(C * C * band.size())
		for cz in C:
			for cx in C:
				var s := 0.0
				for k in band.size():
					var w: float = band[k][1] * exp(4.5 * _noise[band[k][0]].get_noise_2d(ox + (cx + 0.5) * tile / C, oz + (cz + 0.5) * tile / C))
					s += w
					m[(cz * C + cx) * band.size() + k] = s
				for k in band.size():
					m[(cz * C + cx) * band.size() + k] /= s
		pick.append(m)
	var keys := PackedInt64Array()
	var dk := float(dn) / size
	for i in PATTERN:
		var u := _pat.decode_u16(pat + i * 4) / 65536.0
		var v := _pat.decode_u16(pat + i * 4 + 2) / 65536.0
		if turn & 1: u = 1.0 - u
		if turn & 2: v = 1.0 - v
		if turn & 4:
			var w := u
			u = v
			v = w
		var px := clampi(int((ox + u * tile + size * 0.5) * dk), 0, dn - 1)
		var pz := clampi(int((oz + v * tile + size * 0.5) * dk), 0, dn - 1)
		var d := dmap[pz * dn + px] / 255.0
		var key := (i + 1.0) / (PATTERN * maxf(d, 1e-4))
		if key <= 1.0:
			keys.append((int(key * 65535.0) << 44) | (i << 32) | (int(u * 65535.0) << 16) | int(v * 65535.0))
	keys.sort()
	var out := PackedByteArray()
	out.resize(keys.size() * 12)
	var c := PackedInt32Array()
	c.resize(16)
	var lo := 1e9
	var hi := -1e9
	for j in keys.size():
		var q := keys[j]
		var order := (q >> 44) & 65535
		var i := (q >> 32) & 4095
		var ux := (q >> 16) & 65535
		var uz := q & 65535
		var x := ux / 65535.0
		var z := uz / 65535.0
		var r := rng.randf()
		var share := i / float(PATTERN)
		var b := 0 if share < BIG else (1 if share < MIDDLE else 2)
		var band: Array = _bands[b]
		var cell := (mini(int(z * C), C - 1) * C + mini(int(x * C), C - 1)) * band.size()
		var k := 0
		var m: PackedFloat32Array = pick[b]
		while k < band.size() - 1 and m[cell + k] < r:
			k += 1
		var y := height(ox + x * tile, oz + z * tile) - 0.05
		lo = minf(lo, y)
		hi = maxf(hi, y)
		var e := 1.0 - (share if b == 0 else share) * 0.0
		var sz := lerpf(band[k][2], band[k][3], rng.randf()) * e
		var p := j * 12
		out.encode_u16(p, ux)
		out.encode_u16(p + 2, uz)
		out.encode_u16(p + 4, clampi(int((y - y_min) / y_step), 0, 65535))
		out[p + 6] = band[k][0]
		out[p + 7] = rng.randi() & 255
		out[p + 8] = clampi(int((sz - SIZE_MIN) / SIZE_STEP), 0, 255)
		out[p + 9] = rng.randi() & 255
		out.encode_u16(p + 10, order)
		var at := maxi(0, ceili(sqrt(order / 65535.0) * 16.0) - 1)
		c[at] += 1
	for i in range(1, 16):
		c[i] += c[i - 1]
	_parts[t] = {b = out, c = c, lo = lo if keys.size() else 0.0, hi = hi if keys.size() else 0.0}

func save(folder: String, extra := {}) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	FileAccess.open(folder + "/trees.bin", FileAccess.WRITE).store_buffer(bytes)
	var d := {format = "ltw-forest", version = 1, total = total, world_size = size, tile_size = tile, tiles_per_side = side, y_min = y_min, y_step = y_step,
		size_min = SIZE_MIN, size_step = SIZE_STEP, most_trees_per_hectare = PATTERN / (tile * tile) * 10000.0, trees = trees, first = first, count = count, low = low, high = high, steps = cdf}
	d.merge(extra)
	FileAccess.open(folder + "/forest.json", FileAccess.WRITE).store_string(JSON.stringify(d, "", true, true))

func open(folder: String) -> bool:
	if not FileAccess.file_exists(folder + "/forest.json"):
		return false
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder + "/forest.json"))
	bytes = FileAccess.get_file_as_bytes(folder + "/trees.bin")
	total = int(d.total)
	if d.version != 1 or bytes.size() != total * 12:
		return false
	size = d.world_size; tile = d.tile_size; side = int(d.tiles_per_side); y_min = d.y_min; y_step = d.y_step
	trees.assign(d.trees)
	first = PackedInt32Array(d.first); count = PackedInt32Array(d.count); low = PackedFloat32Array(d.low); high = PackedFloat32Array(d.high); cdf = PackedInt32Array(d.steps)
	return true
