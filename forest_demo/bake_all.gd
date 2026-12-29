extends SceneTree
# godot --path . -s res://forest_demo/bake_all.gd -- mix [mix ...]   : takes the far-away pictures of every tree of a mix again
# with "pack" as well: only puts the pictures that are already there together again (not with --headless, which saves empty ones)
func _initialize():
	go.call_deferred()
func go():
	var mixes: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://forest_demo/mixes.json"))
	DirAccess.make_dir_recursive_absolute("res://forest_demo/far")
	var one := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="): one = a.substr(5)
	var pack := "pack" in OS.get_cmdline_user_args()
	for mix in OS.get_cmdline_user_args():
		if mix.begins_with("only=") or mix == "pack": continue
		var t0 := Time.get_ticks_msec()
		var col: Array[Image] = []
		var nor: Array[Image] = []
		var info := []
		for path in LtwForestData.tree_list(mixes[mix]):
			if one != "" and not path.contains(one): continue
			var name: String = path.get_file().get_basename()
			var d: Dictionary
			if pack:
				d = JSON.parse_string(FileAccess.get_file_as_string("res://forest_demo/far/%s.json" % mix)).filter(func(t): return t.tree == name)[0]
				for k in ["Color", "Normal"]:
					var im := Image.load_from_file("res://forest_demo/far/%s_%s.png" % [name, k])
					LtwFarBaker.clear_feet(im)
					d[k.to_lower()] = im
			else:
				var s: Node = load(path).instantiate()
				d = await LtwFarBaker.bake(self, LtwFarBaker.levels(s)[0].mesh)
				s.free()
			d.color.save_png("res://forest_demo/far/%s_Color.png" % name)
			d.normal.save_png("res://forest_demo/far/%s_Normal.png" % name)
			info.append({tree = name, height = d.height, radius = d.radius, through = d.through})
			for k in [d.color, d.normal]:
				k.generate_mipmaps()
				k.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_GENERIC)
			col.append(d.color)
			nor.append(d.normal)
			print(name, " ", d.height, " ", d.radius)
		if one != "": continue # a try: only the .png files
		for p in [["color", col], ["normal", nor]]:
			var t := Texture2DArray.new()
			t.create_from_images(p[1])
			ResourceSaver.save(t, "res://forest_demo/far/%s_%s.res" % [mix, p[0]], ResourceSaver.FLAG_COMPRESS)
		FileAccess.open("res://forest_demo/far/%s.json" % mix, FileAccess.WRITE).store_string(JSON.stringify(info, " "))
		print("MIX ", mix, " ", (Time.get_ticks_msec() - t0) / 1000.0, " s")
	quit()
