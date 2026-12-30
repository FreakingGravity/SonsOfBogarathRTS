extends SceneTree
## godot --headless --path . -s res://tests/run_tests.gd -- <group>
## Groups: basics, worlds, homes, extremes, large, view3d, look, car, water, edits, deck, scenes, waiting, bogarite, creatures, creature_screen, giants, dragon, visitor_screen, towns, town_screen, raids, battles, sea_battles, armies, guild, wars, battle_screen, campaign, nodes, voyage, war_map, cities, grown_towns, city_screen, spies, spy_screen, guild_screen, lobby, menu, handbook, nation, people, runs_itself, makes, makes_screen, goals, leaderboard, trade, market_screen, research, supply, research_screen, warships, crossings, card_photos, land, defenses, large_battles, behind, crops, fog. No group runs all of them.

var _checks := 0
var _failed := 0
var _wet: Array[float] = []


func _init() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	for group in ["basics", "worlds", "homes", "extremes", "large", "view3d", "look", "car", "water", "edits", "deck", "scenes", "waiting", "bogarite", "creatures", "creature_screen", "giants", "dragon", "visitor_screen", "towns", "town_screen", "raids", "battles", "sea_battles", "armies", "guild", "wars", "battle_screen", "campaign", "nodes", "voyage", "war_map", "cities", "grown_towns", "city_screen", "spies", "spy_screen", "guild_screen", "lobby", "menu", "handbook", "nation", "people", "nature", "runs_itself", "makes", "makes_screen", "goals", "leaderboard", "trade", "market_screen", "research", "supply", "research_screen", "warships", "crossings", "card_photos", "machines", "machines_screen", "land", "defenses", "large_battles", "behind", "crops", "fog", "learning"]:
		if args.is_empty() or group in args:
			print("== ", group)
			await call(group)
	if not _wet.is_empty():
		_wet.sort()
		print("flooded share: least %.2f, middle %.2f, most %.2f" % [_wet[0], _wet[_wet.size() / 2], _wet[-1]])
	print("%d checks, %d failed" % [_checks, _failed])
	quit(1 if _failed else 0)


func ok(passed: bool, what: String) -> void:
	_checks += 1
	if not passed:
		_failed += 1
		print("FAIL ", what)


func config(changes := {}) -> WGConfig:
	return WGConfig.from_dict({"size": 512}.merged(changes, true))


func build(changes := {}, tables: WGTables = null) -> WGWorld:
	return WGGenerator.new(tables).generate(config(changes))


func digest(w: WGWorld) -> int:
	return [w.height, w.water, w.water_level, w.cliff, w.passable, w.sea_passable, w.biome, w.underground, w.starts,
		w.entrances, w.shafts, w.resources, w.crystals, w.shrines, w.fairness, w.final_seed].hash()


func basics() -> void:
	var a := build({"world_seed": 5})
	ok(digest(a) == digest(build({"world_seed": 5})), "same seed gives the same world")
	ok(digest(a) != digest(build({"world_seed": 6})), "another seed gives another world")
	# Grid size changes detail only.
	var b := build({"world_seed": 5, "size": 1024})
	var same := 0
	for i in 20000:
		var c := Vector2i(WGHash.unit(1, i) * 512, WGHash.unit(2, i) * 512)
		same += int((a.height[a.index(c)] < 0.0) == (b.height[b.index(c * 2)] < 0.0))
	ok(same > 19000, "size keeps the layout (%d of 20000 match)" % same)
	# Files.
	var path := "user://test_world.bgw"
	ok(a.save(path) == OK, "world saves")
	var back := WGWorld.load_file(path)
	ok(back != null and digest(back) == digest(a) and back.biomes == a.biomes
			and back.config.to_dict() == a.config.to_dict(), "world loads unchanged")
	DirAccess.remove_absolute(path)
	# A world as version 0.1 wrote it: no seafloor grid and no homes.
	a.save(path)
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	var legacy: Dictionary = f.get_var()
	f.close()
	legacy.format = 1
	legacy.erase("sea_passable")
	legacy.config.erase("sea_player_count")
	for cave in legacy.underground:
		cave.erase("flooded")
		cave.erase("water_level")
	for place in legacy.starts + legacy.entrances:
		place.erase("home")
	f = FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	f.store_var(legacy)
	f.close()
	back = WGWorld.load_file(path)
	ok(back != null and back.starts.all(func(s): return s.home == "land") and back.height == a.height
			and back.sea_passable.size() == back.height.size() and back.underground[0].flooded.count(1) == 0 and WGRender.image(back, WGRender.View.ROUTES) != null, "0.1 worlds still open")
	DirAccess.remove_absolute(path)
	ok(WGWorld.load_file("user://missing.bgw") == null, "missing file is refused")
	# Tables.
	var plain := WGTables.load_from([WGTables.BUILT_IN])
	ok(plain.errors.is_empty(), "built-in tables are valid: %s" % plain.errors)
	var more := WGTables.load_from([WGTables.BUILT_IN])
	more.add_data({"biomes": [{"id": "test_moor", "name": "Test Moor", "zone": "land", "weight": 6,
			"color": "#123456", "resources": {"stone": 1}}, {"id": "swamp", "weight": 0}]})
	more.validate()
	ok(more.errors.is_empty(), "added biome is valid: %s" % more.errors)
	var kept := 0
	var gained := 0
	var wrong := 0
	for i in 4000:
		var t := WGHash.unit(3, i)
		var m := WGHash.unit(4, i)
		var old: String = plain.biomes[plain.roll_biome("land", t, m, 0, i)].id
		var now: String = more.biomes[more.roll_biome("land", t, m, 0, i)].id
		if now == "test_moor": gained += 1
		elif now == old: kept += 1
		elif old != "swamp": wrong += 1
		if now == "swamp": wrong += 1
	ok(gained > 300 and wrong == 0, "a new entry only changes the regions it wins (%d won, %d wrong)" % [gained, wrong])
	var w := build({"world_seed": 5}, more)
	ok(w.biome.has(w.biomes.size() - 1) and w.biomes[-1].id == "test_moor", "new biome appears in a world")
	var bad := WGTables.load_from(["res://tests/broken_tables"])
	ok(bad.errors.size() >= 4, "broken tables are reported")
	ok(WGGenerator.new(bad).generate(config()) == null, "broken tables stop generation")


func worlds() -> void:
	var fair: Array[float] = []
	var rerolls := 0
	for s in range(100, 120):
		var w := build({"world_seed": s})
		check_world(w, "seed %d" % s)
		fair.append(w.fairness.total)
		rerolls += w.attempts - 1
	fair.sort()
	print("fairness: worst %.2f, middle %.2f, best %.2f, rerolls %d" % [fair[0], fair[10], fair[-1], rerolls])
	ok(fair[0] >= 0.75, "all 20 seeds meet the fairness target")


## Land and sea nations must do equally well over many worlds, not just inside one.
func homes() -> void:
	var sums := {"land": {}, "sea": {}}
	var count := {"land": 0, "sea": 0}
	for s in range(200, 214):
		var w := build({"world_seed": s, "sea_player_count": 3})
		check_world(w, "homes seed %d" % s)
		for start in w.starts:
			count[start.home] += 1
			for key in ["land", "resource_value", "rival_distance", "entrance_distance"]:
				sums[start.home][key] = sums[start.home].get(key, 0.0) + start[key]
	for key in sums.land:
		var ratio: float = (sums.sea[key] / count.sea) / (sums.land[key] / count.land)
		print("sea to land, %s: %.2f" % [key, ratio])
		ok(absf(ratio - 1.0) < 0.1, "%s is even between land and sea (%.2f)" % [key, ratio])


func extremes() -> void:
	for changes: Dictionary in [{"player_count": 12}, {"player_count": 12, "sea_player_count": 6}, {"sea_player_count": 6},
			{"sea_player_count": 0}, {"player_count": 2, "size": 256}, {"land_amount": 0.2},
			{"land_amount": 0.85, "mountain_amount": 1.0, "cliff_amount": 1.0, "river_amount": 1.0},
			{"underground_layers": 0}, {"underground_layers": 3, "underground_amount": 0.75},
			{"underground_amount": 0.15}, {"entrance_count": 0}, {"flooded_amount": 0.0}, {"flooded_amount": 0.4}, {"river_amount": 0.0, "cliff_amount": 0.0},
			{"temperature_shift": 0.5, "moisture_shift": -0.5}, {"temperature_shift": -0.5}]:
		var w := build(changes)
		print("%s fairness %.2f, attempts %d, starts %d" % [changes, w.fairness.total, w.attempts, w.starts.size()])
		check_world(w, str(changes), false)


func large() -> void:
	for size in [1024, 2048]:
		var t := Time.get_ticks_msec()
		var w := build({"size": size, "world_seed": 9})
		print("%d cells: %.1f s, attempts %d" % [size, (Time.get_ticks_msec() - t) / 1000.0, w.attempts])
		check_world(w, "size %d" % size)


func view3d() -> void:
	var w := build({"world_seed": 5})
	var view := WGView3D.new()
	view.size = Vector2(1280, 720)
	root.add_child(view)
	await process_frame
	for layer in range(-1, w.underground.size()):
		var t := Time.get_ticks_msec()
		var r := WGRelief.build(w, layer)
		print("layer %d prepared in %d ms" % [layer, Time.get_ticks_msec() - t])
		var wet: PackedByteArray = w.water if layer < 0 else w.underground[layer].flooded
		var level: PackedFloat32Array = w.water_level if layer < 0 else w.underground[layer].water_level
		var ground: PackedFloat32Array = w.height if layer < 0 else w.underground[layer].floor
		var bad := 0
		for i in range(0, w.size * w.size, 7):
			var middle := Vector2(i % w.size + 0.5, i / w.size + 0.5)
			if layer >= 0 and not w.underground[layer].open[i]:
				continue
			var top := maxf(level[i], ground[i] + 0.3) if wet[i] else ground[i]
			if absf(r.top_at(middle.x, middle.y) - top) > 0.1 or (absf(r.ground_at(middle.x, middle.y) - ground[i]) > 0.1 and not (layer < 0 and wet[i] >= WGWorld.Water.RIVER)):
				bad += 1
		ok(bad == 0, "layer %d has the right heights in 3D (%d wrong)" % [layer, bad])
		view.show_relief(r)
		check_patches(view, "layer %d" % layer)
	var terrain := view.terrain
	view.show_relief(WGRelief.build(w, -1))
	for i in 200:
		var cell := Vector2(WGHash.unit(7, i), WGHash.unit(8, i)) * w.size
		var p := terrain.to_world(cell)
		if terrain.to_cell(p).distance_to(cell) > 0.01 or terrain.pick(p + Vector3(0, 5000, 0), Vector3.DOWN).distance_to(p) > 2.0:
			ok(false, "picking finds the ground at %s" % cell)
			break
	ok(terrain.pick(Vector3(0, 9000, 0), Vector3.UP) == Vector3.INF, "picking the sky finds nothing")
	# Hands on the controls.
	view.show_all(true)
	var far := view.distance()
	for i in 60:
		var turn := InputEventMouseButton.new()
		turn.button_index = MOUSE_BUTTON_WHEEL_UP
		turn.pressed = true
		turn.position = Vector2(700, 380)
		view.overlay.gui_input.emit(turn)
	for i in 400:
		view._process(0.05)
	ok(far > w.config.world_meters and is_equal_approx(view.distance(), WGView3D.NEAREST), "zooming goes from the whole map to the ground (%.0f m to %.0f m)" % [far, view.distance()])
	ok(view.camera.position.y > terrain.surface_height(Vector2(view.camera.position.x, view.camera.position.z)), "the camera stays above ground")
	ok(not view.is_processing(), "the view rests when nothing moves")
	var before := view.looking_at()
	var key := InputEventKey.new()
	key.keycode = KEY_D
	key.pressed = true
	view.overlay.gui_input.emit(key)
	for i in 20:
		view._process(0.05)
	key = key.duplicate()
	key.pressed = false
	view.overlay.gui_input.emit(key)
	ok(view.looking_at().x > before.x and view._keys.is_empty(), "D flies right and stops on release")
	view.queue_free()
	await process_frame


## Water as a space: a bed, a flat surface above it, and a camera that can go between them.
func water() -> void:
	var w := build({"world_seed": 5})
	var view := WGView3D.new()
	view.size = Vector2(1480, 800)
	root.add_child(view)
	await process_frame
	view.sketch = true
	for layer in range(-1, w.underground.size()):
		var r := WGRelief.build(w, layer)
		var kind: PackedByteArray = w.water if layer < 0 else w.underground[layer].flooded
		var level: PackedFloat32Array = w.water_level if layer < 0 else w.underground[layer].water_level
		var ground: PackedFloat32Array = w.height if layer < 0 else w.underground[layer].floor
		var n := w.size
		# By kind: cells looked at, cells that show water, cells whose surface is off, depth shown and real.
		var seen := {}
		var spilled := 0
		var missed := 0
		var rims := 0
		var rims_dry := 0
		for i in range(n * 3 + 3, n * n - n * 3, 5):
			var x := i % n + 0.5
			var y := i / n + 0.5
			if x < 3 or x > n - 3:
				continue
			# Pools are shallow at the rim, and the smoothed bank or wall beside it may cover that cell.
			var rim: bool = layer >= 0 and kind[i] and [-n - 1, -n, -n + 1, -1, 1, n - 1, n, n + 1].any(func(d): return kind[i + d] == 0)
			var bed := r.smooth_top_at(x, y, false)
			var top := r.smooth_top_at(x, y, true)
			if kind[i]:
				if rim:
					rims += 1
					rims_dry += int(top - bed <= 0.05)
					continue
				var s: Array = seen.get_or_add(kind[i], [0, 0, 0, 0.0, 0.0])
				s[0] += 1
				s[1] += int(top - bed > 0.05)
				s[2] += int(top - bed > 0.05 and absf(top - level[i]) > 1.5)
				s[3] += top - bed
				s[4] += level[i] - ground[i]
				if r.wet[0][(i / n) / (n / WGRelief.TILES) * WGRelief.TILES + (i % n) / (n / WGRelief.TILES)] == 0:
					missed += 1
			elif top - bed > 1.0 and not (kind[i - 1] or kind[i + 1] or kind[i - n] or kind[i + n]
					or kind[i - n - 1] or kind[i - n + 1] or kind[i + n - 1] or kind[i + n + 1]):
				spilled += 1
		ok(spilled == 0 and missed == 0, "layer %d: water stays where it belongs (%d spilled, %d missed)" % [layer, spilled, missed])
		if rims > 0:
			print("layer %d: %d of %d pool rim cells are covered by their bank" % [layer, rims_dry, rims])
		for k in seen:
			var s: Array = seen[k]
			var title: String = ["", "sea", "lakes", "rivers", "fords"][k] if layer < 0 else "pools"
			print("layer %d %s: %d%% show water, surface off in %.1f%%, depth %.1f m drawn, %.1f m real" % [layer, title, s[1] * 100 / s[0], s[2] * 100.0 / s[0], s[3] / s[0], s[4] / s[0]])
			ok(s[1] >= s[0] * (0.7 if title == "fords" else (0.93 if layer < 0 else 0.995)), "layer %d: %s are filled with water (%d of %d)" % [layer, title, s[1], s[0]])
			ok(s[2] <= s[0] * 0.05 or title in ["rivers", "fords"], "layer %d: the surface of %s is level (%d of %d off)" % [layer, title, s[2], s[0]])
			ok(s[3] >= s[4] * 0.6, "layer %d: %s have their real depth" % [layer, title])
	view.show_relief(WGRelief.build(w, -1))
	var home: Dictionary = w.starts.filter(func(s): return s.home == "sea")[0]
	var spot := Vector2(home.pos) + Vector2(0.5, 0.5)
	for step in [[6000.0, false], [60.0, true], [6000.0, false]]:
		view.look_at_cell(spot, step[0])
		for i in 300:
			view._process(0.05)
		ok(view.terrain.submerged == step[1], "%.0f m from an underwater start the camera is %s" % [step[0], "below the surface" if step[1] else "above it"])
		ok(view.camera.position.y > view.terrain.surface_height(Vector2(view.camera.position.x, view.camera.position.z), true), "the camera stays above the bed")
		ok(not view.is_processing(), "the view rests again")
	view.look_at_cell(spot, 60.0, true)
	view._process(0.05)
	ok(view.to_screen(spot) != Vector2.INF, "an underwater start is marked on the seafloor")
	view.terrain.show_water = false
	view._process(0.05)
	ok(not view.terrain.submerged, "without water there is nothing to dive into")
	view.terrain.show_water = true
	view.terrain.set_overlay(ImageTexture.create_from_image(WGRender.image(w, WGRender.View.ROUTES)))
	view._process(0.05)
	ok(not view.terrain._water.visible and not view.terrain.submerged, "map overlays lie on the dry bed")
	view.queue_free()
	await process_frame


## The Sons of Bogarath look, its scenery and the car.
## Crystals have few sides, all of them closed, and the shader looks through the same ones.
func _check_crystals() -> void:
	var points: PackedVector3Array = WGCrystalMeshes.spire().surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var edges := {}
	var outside := 0
	for i in points.size():
		var a := points[i].snappedf(0.001)
		var b := points[i + 1 if i % 3 < 2 else i - 2].snappedf(0.001)
		edges[[a, b]] = edges.get([a, b], 0) + 1
		for s in WGCrystalMeshes.sides():
			outside += int(Vector3(s.x, s.y, s.z).dot(points[i]) > s.w + 0.001)
	var open := edges.keys().filter(func(e): return not edges.has([e[1], e[0]]) and (e[0].y > 0.01 or e[1].y > 0.01))
	print("a spire has %d triangles, its light %d" % [points.size() / 3, WGCrystalMeshes.light().surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() / 3])
	ok(points.size() / 3 < 60 and outside == 0 and open.is_empty(), "a crystal is closed and has few triangles (%d outside, %d open)" % [outside, open.size()])
	for i in WGCrystalMeshes.CLUSTER.size():
		var top := WGCrystalMeshes.placed(i, 9.0, 0.0, true) * WGCrystalMeshes.TIP
		ok(top.y < 23.0, "spire %d fits under a tower (%.1f m)" % [i, top.y])


func look() -> void:
	_check_crystals()
	var w := build({"world_seed": 5})
	var before := digest(w)
	var view := WGView3D.new()
	view.size = Vector2(1480, 800)
	root.add_child(view)
	await process_frame
	view.sketch = true
	ok(view._holder.stretch_shrink == 4, "370 art pixels on a 1480 pixel wide view are 4 pixels each")
	for b in w.biomes:
		for id in b.get("props", {}):
			ok(id in WGScenery.KINDS, "%s has a known prop (%s)" % [b.id, id])
	for layer in range(-1, w.underground.size()):
		view.scenery.world = w
		view.show_relief(WGRelief.build(w, layer))
		var wrong := 0
		var seen := 0
		for shot in 10:
			view.look_at_cell(Vector2(WGHash.unit(19, shot), WGHash.unit(20, shot)) * w.size, pow(10.0, 1.8 + shot * 0.25), true)
			view._place_camera()
			view.terrain.refresh()
			while view.scenery.refresh():
				pass
			seen += view.scenery.count
		for key in view.scenery._patches:
			var patch: Dictionary = view.scenery._patches[key]
			for k in patch:
				for i in range(0, patch[k].size(), 20):
					var c := Vector2i(view.terrain.to_cell(Vector3(patch[k][i + 3], 0, patch[k][i + 11])))
					var j := w.index(c.clampi(0, w.size - 1))
					if (w.water[j] > 1 or w.cliff[j]) if layer < 0 else (w.underground[layer].open[j] == 0 or w.underground[layer].flooded[j] == 1):
						wrong += 1
		print("layer %d: %d plants over ten views" % [layer, seen])
		ok(seen > 200 and wrong == 0, "layer %d: plants stand on open ground (%d wrong)" % [layer, wrong])
		# Where a patch gives way to the next size, one plant in four must carry on in the same place.
		var lost := 0
		for i in 60:
			var big := Vector4i(2, WGHash.combine(30, i) & 15, WGHash.combine(31, i) & 15, 0)
			var places := {}
			for q in 4:
				var part := view.scenery._fill(Vector4i(1, big.y * 2 + (q & 1), big.z * 2 + (q >> 1), 0))
				for k in part:
					for n in range(0, part[k].size(), 20):
						if part[k][n + 17] > 0.5:
							places[Vector3(k, part[k][n + 3], part[k][n + 11])] = true
			var whole := view.scenery._fill(big)
			for k in whole:
				for n in range(0, whole[k].size(), 20):
					if not places.erase(Vector3(k, whole[k][n + 3], whole[k][n + 11])):
						lost += 1
			lost += places.size()
		ok(lost == 0, "layer %d: plants stay in place when patches change size (%d moved)" % [layer, lost])
		# Drive about at random, always at full throttle.
		view.start_driving(w)
		ok(view.driving and view.car.visible, "layer %d: the car starts" % layer)
		var from := view.car.position
		var sunk := 0
		var broken := 0
		var fastest := 0.0
		var flown := 0
		for i in 6000:
			view.car.drive(0.0166, 1.0 if i % 700 < 560 else -1.0, sin(i * 0.013) * float(i % 900 > 500), i % 1500 > 700, i % 1100 > 1080)
			var p := view.car.position
			if p.y < view.terrain.smooth_height(Vector2(p.x, p.z)) - 0.01:
				sunk += 1
			if not p.is_finite() or not view.car.basis.is_finite() or absf(p.x) > 8192 or absf(p.z) > 8192 or view.car.basis.y.y < 0.1:
				broken += 1
			fastest = maxf(fastest, absf(view.car.speed))
			flown += int(view.car.airborne)
		print("layer %d: drove %.1f km away, top speed %.0f, airborne %d%%" % [layer, from.distance_to(view.car.position) / 1000.0, fastest, flown / 60])
		ok(sunk == 0 and broken == 0, "layer %d: the car stays on its wheels (%d sunk, %d broken)" % [layer, sunk, broken])
		ok(fastest > 60.0 and fastest < 320.0, "layer %d: the car gets going (%.0f)" % [layer, fastest])
		view.car.speed = 0.0
		for i in 400:
			view._process(0.05)
		ok(not view.is_processing(), "layer %d: the view rests when the car stands still" % layer)
		view.stop_driving()
		ok(not view.car.visible and view.looking_at().distance_to(view.terrain.to_cell(view.car.position)) < 1.0, "layer %d: leaving the car stays where it stopped" % layer)
	# How long the processor needs per frame while racing across the map.
	view.show_relief(WGRelief.build(w, -1))
	view.start_driving(w)
	view._keys[KEY_W] = true
	view._keys[KEY_SHIFT] = true
	var times := PackedInt32Array()
	for i in 600:
		var t := Time.get_ticks_usec()
		view._process(0.0166)
		times.append(Time.get_ticks_usec() - t)
	times.sort()
	print("frame work while driving: middle %.1f ms, slowest in twenty %.1f ms" % [times[300] / 1000.0, times[570] / 1000.0])
	view.stop_driving()
	view.sketch = false
	ok(view._holder.stretch_shrink == 1 and not view.scenery.visible and not view._ink.visible, "the plain look is back as it was")
	ok(digest(w) == before, "the view never changes the world")
	view.queue_free()
	await process_frame


## The patches must cover the map exactly once and meet without cracks.
func edits() -> void:
	var made := build({"world_seed": 3})
	var before := digest(made)
	var e := WGEditor.new(made)
	var n := made.size
	var all := Rect2i(0, 0, n, n)
	for l in range(-1, made.underground.size()):
		ok(digest(e.rebuild(e.edits, l, all).world) == before, "layer %d stays the same without edits" % l)
	ok(digest(e.survey(e.world).world) == before, "scores stay the same without edits")
	var reliefs := {}
	for l in range(-1, made.underground.size()):
		reliefs[l] = WGRelief.build(made, l)
	var spots := {-1: [], 0: [], 1: []}
	for i in 20000:
		var c := Vector2i(WGHash.unit(1, i) * n, WGHash.unit(2, i) * n).clampi(30, n - 31)
		for l: int in spots:
			if spots[l].size() < 8 and (l < 0 or made.underground[l].open[made.index(c)]):
				spots[l].append(Vector2(c))
	for l: int in spots:
		for tool: int in WGEditor.Tool.values():
			if l < 0 and tool in [WGEditor.Tool.DIG, WGEditor.Tool.FILL]:
				continue
			e.begin(l, tool, spots[l][tool])
			for i in 8:
				e.stamp(spots[l][tool] + Vector2(i, i * 2), 18.0, 30.0 if tool < 2 else 0.5, "grassland" if l < 0 else "crystal_cavern")
			var area := e.finish()
			if not area.has_area():
				continue
			var result := e.rebuild(e.edits, l, area)
			e.accept(result)
			for k: int in result.areas:
				reliefs[k] = reliefs[k].updated(e.world, result.areas[k])
				var fresh := WGRelief.build(e.world, k)
				ok(reliefs[k].shape.get_data() == fresh.shape.get_data() and reliefs[k].light.get_data() == fresh.light.get_data()
						and reliefs[k].color.get_data() == fresh.color.get_data() and reliefs[k].bounds == fresh.bounds,
						"3D view of layer %d after tool %d matches a full build" % [k, tool])
	ok(digest(made) == before, "the generated world is never touched")
	e.accept(e.survey(e.world))
	check_world(e.world, "edited world", false, true)
	var steps := digest(e.world)
	ok(steps != before, "edits change the world")
	# The same edits put on a fresh copy, and a save.
	var again := WGEditor.new(build({"world_seed": 3}), e.edits)
	again.apply_all()
	ok(digest(again.world) == steps, "edits survive generating the world again")
	e.world.base = e.base
	e.world.edits = e.edits
	ok(e.world.save("user://test_edited.bgw") == OK, "edited world saves")
	var loaded := WGWorld.load_file("user://test_edited.bgw")
	ok(digest(loaded) == steps and digest(loaded.base) == before, "edited world loads with its original")
	again = WGEditor.new(loaded.base, loaded.edits)
	again.apply_all()
	ok(digest(again.world) == steps, "loaded edits can be changed further")
	DirAccess.remove_absolute("user://test_edited.bgw")
	# Other detail.
	again = WGEditor.new(build({"world_seed": 3, "size": 1024}), e.edits)
	again.apply_all()
	check_world(again.world, "edits at more detail", false, true)
	# Undo and redo.
	var count := 0
	while e.can_undo():
		var step := e.undo()
		e.accept(e.rebuild(e.edits, step.layer, step.area))
		count += 1
	e.accept(e.survey(e.world))
	ok(count > 10 and digest(e.world) == before, "undo goes back to the generated world")
	while e.can_redo():
		var step := e.redo()
		e.accept(e.rebuild(e.edits, step.layer, step.area))
	e.accept(e.survey(e.world))
	ok(digest(e.world) == steps, "redo brings every edit back")
	# Water.
	e = WGEditor.new(made)
	var basins := e._basins_of(-1)
	var lake: Dictionary = basins.lakes.reduce(func(a, b): return a if a.cells.size() > b.cells.size() else b)
	var inside: int = lake.cells[lake.cells.size() / 2]
	var at := Vector2(inside % n, inside / n)
	_stroke(e, -1, WGEditor.Tool.RAISE, at, 12.0, 400.0)
	ok(e.world.water[inside] == WGWorld.Water.NONE and e.world.height[inside] > lake.level, "an island in a lake is dry")
	_stroke(e, -1, WGEditor.Tool.LOWER, at, 12.0, 400.0)
	ok(e.world.water[inside] != WGWorld.Water.NONE, "digging the island away floods it again")
	# A trench from the lake to the sea drains it.
	e = WGEditor.new(made)
	var sea := Vector2.INF
	for i in n * n:
		var p := Vector2(i % n, i / n)
		if made.water[i] == WGWorld.Water.OCEAN and made.height[i] < -20.0 and (sea == Vector2.INF or p.distance_squared_to(at) < sea.distance_squared_to(at)):
			sea = p
	e.begin(-1, WGEditor.Tool.LOWER, at)
	for i in 200:
		e.stamp(at.lerp(sea, i / 199.0), 6.0, 500.0)
	e.accept(e.rebuild(e.edits, -1, e.finish()))
	ok(e.world.water[inside] == WGWorld.Water.OCEAN, "a trench below sea level joins the lake to the sea")
	ok(e._basins_of(-1).lakes[basins.label[inside]].owned.size() < lake.cells.size(), "and drains the lake")
	# Blocked places are reported.
	e = WGEditor.new(made)
	for s in made.starts:
		if s.home == "land":
			_stroke(e, -1, WGEditor.Tool.LOWER, Vector2(s.pos), 20.0, 900.0)
			break
	ok(e.survey(e.world).warnings.size() > 0, "a drowned start is reported")
	await _edit_by_mouse()


func deck() -> void:
	var tables := WGTables.load_default()
	ok(tables.errors.is_empty() and tables.cards.size() >= 20, "the deck loads")
	var broken := WGTables.load_default()
	broken.add_data({"cards": [{"id": "a", "name": "A", "effects": [{"do": "sing"}]}, {"id": "b", "effects": []},
			{"id": "c", "name": "C", "effects": [{"do": "biome", "biome": "nowhere"}]}]})
	broken.validate()
	ok(broken.errors.size() == 4, "mistakes in cards are reported (%d)" % broken.errors.size())
	var made := build({"world_seed": 3})
	var before := digest(made)
	ok(not _has_fantasy(made), "fantasy biomes never generate by themselves")
	# Every card changes the world by the rules, and leaves without a trace.
	for id: String in WGDeck.new(tables, 1).cards:
		var one := WGDeck.new(tables, 11)
		var e := WGEditor.new(made)
		var result := one.play_card(id, made)
		if result.play.is_empty():
			ok(false, id + " finds room")
			continue
		result.play.age = result.play.grow
		var full := {result.play.layer: WGEffects.area_of(result.play, made.config.world_meters, made.size)}
		var changed := e.rebuild_all(e.edits, full, one.plays)
		var relief := WGRelief.build(made, result.play.layer)
		e.accept(changed)
		e.plays = one.plays
		for l: int in changed.areas:
			if l == result.play.layer:
				var fresh := WGRelief.build(e.world, l)
				var quick := relief.updated(e.world, changed.areas[l])
				ok(quick.shape.get_data() == fresh.shape.get_data() and quick.light.get_data() == fresh.light.get_data()
						and quick.color.get_data() == fresh.color.get_data(), id + ": the 3D view shows all of it")
		e.accept(e.survey(e.world))
		ok(digest(e.world) != before or not e.world.ice.is_empty(), id + " changes the world")
		check_world(e.world, id, true, true)
		e.accept(e.rebuild_all(e.edits, one.end(result.play, e.world), one.plays))
		e.accept(e.survey(e.world))
		ok(digest(e.world) == before and e.world.ice.is_empty(), id + " leaves the generated world behind")
	# Many draws in a row, with hand edits underneath.
	var e := WGEditor.new(made)
	_stroke(e, -1, WGEditor.Tool.RAISE, Vector2(200, 200), 20.0, 60.0)
	var a := WGDeck.new(tables, 7)
	var b := WGDeck.new(tables, 7)
	for i in 8:
		var drawn := a.trigger(e.world)
		ok(drawn.drawn.size() == 3, "draw %d has three cards (%d)" % [i + 1, drawn.drawn.size()])
		var other := b.trigger(e.world)
		ok(str(drawn.plays) == str(other.plays), "every player sees the same draw")
		var ids: Array = drawn.drawn.map(func(c): return c.id)
		ok(ids.size() == 3 and ids[0] != ids[1] and ids[1] != ids[2] and ids[0] != ids[2], "no card twice in one draw")
		for p in drawn.plays:
			if p.layer < 0:
				ok(made.starts.all(func(s): return Vector2(s.pos).distance_to(p.at * made.size) * made.cell_meters() > p.radius * 0.5), "%s keeps away from starts" % p.card)
		e.plays = a.plays
		if not drawn.areas.is_empty():
			e.accept(e.rebuild_all(e.edits, drawn.areas, a.plays))
	e.accept(e.survey(e.world))
	check_world(e.world, "after eight draws", true, true)
	# Saving, and putting everything on a fresh world at once.
	e.world.base = e.base
	e.world.edits = e.edits
	e.world.deck = a.to_dict()
	ok(e.world.save("user://test_deck.bgw") == OK, "a world with cards saves")
	var loaded := WGWorld.load_file("user://test_deck.bgw")
	DirAccess.remove_absolute("user://test_deck.bgw")
	ok(digest(loaded) == digest(e.world) and loaded.ice == e.world.ice, "it loads the same")
	var c := WGDeck.from_dict(loaded.deck, tables)
	ok(str(c.trigger(loaded).plays) == str(a.trigger(e.world).plays), "a loaded deck draws the same cards")
	var again := WGEditor.new(loaded.base, loaded.edits)
	again.plays.assign(loaded.deck.plays)
	again.apply_all()
	ok(digest(again.world) == digest(e.world), "cards come back when the world is made again")
	# Cards change size with the detail.
	again = WGEditor.new(build({"world_seed": 3, "size": 1024}))
	again.plays.assign(loaded.deck.plays)
	again.apply_all()
	check_world(again.world, "cards at more detail", true, true)
	# Picking places by hand.
	var hand := WGDeck.new(tables, 21)
	for id: String in hand.cards:
		var play := hand.place(hand.cards[id], made)
		if play.is_empty():
			continue
		ok(hand.refusal(play, made, play.at * made.size) == "", id + " may go where the world puts it")
		var map := hand.allowed_map(play, made, 64)
		var agree := 0
		var free := 0
		for i in 64 * 64:
			var cell := Vector2(i % 64 + 0.5, i / 64 + 0.5) * made.size / 64.0
			var may := hand.refusal(play, made, cell) == ""
			free += int(may)
			agree += int(may == (map.get_pixel(i % 64, i / 64).r > 0.5))
		ok(agree == 64 * 64 and free < 64 * 64, "%s: the map shows where it may go (%d)" % [id, free])
		if play.layer < 0:
			var home := Vector2(made.starts[0].pos) + Vector2(0.5, 0.5)
			var was: Vector2 = play.at
			ok(not hand.move(play, made, home) and play.at == was, id + " can't be put on a home base")
		ok(hand.refusal(play, made, Vector2(-3, 5)) != "", id + " can't leave the map")
	var star := hand.place(hand.cards.ricochet, made)
	var base: Dictionary = made.starts.filter(func(s): return s.home != "sea")[0]
	hand.spare_starts = false
	var hits := 0
	for y in range(-20, 21):
		for x in range(-20, 21):
			hits += int(hand.refusal(star, made, Vector2(base.pos) + Vector2(x, y)) == "")
	ok(hits > 0 and not WGDeck.from_dict(hand.to_dict(), tables).spare_starts, "unless that rule is off, which is saved")
	# The HUD pauses the game and hands it back.
	root.size = Vector2i(1280, 720)
	var hud := WGDeckHud.new()
	root.add_child(hud)
	hud.reading_seconds = 0.05
	hud.present([tables.cards[0], tables.cards[1], tables.cards[8]])
	ok(paused and hud.visible, "the world pauses for a draw")
	hud._time = hud._all_turned()
	await hud.finished
	ok(not paused and not hud.visible, "and goes on afterwards")
	for card in tables.cards:
		ok(WGDeckHud.picture(card.id) != null, card.id + " has a picture")
	hud.queue_free()
	await process_frame


func bogarite() -> void:
	var tables := WGTables.load_default()
	var rules := tables.bogarite
	var broken := WGTables.load_default()
	broken.add_data({"bogarite": {"wild": {"power": "much"}, "sphere_power": 0, "towers": [{"name": "Hut", "gather": 5}]}})
	broken.validate()
	ok(broken.errors.size() == 3 and broken.bogarite.wild.count == rules.wild.count, "mistakes in the numbers are reported (%d)" % broken.errors.size())
	var least := 1.0
	for s in [1, 3, 6]:
		for changes: Dictionary in [{}, {"sea_player_count": 0, "underground_layers": 0}, {"player_count": 9, "sea_player_count": 9}, {"size": 256, "player_count": 2, "sea_player_count": 1}]:
			var w := build({"world_seed": s}.merged(changes))
			var name := "seed %d %s" % [s, changes]
			ok(w.shrines.size() == w.starts.size(), name + ": every nation has a shrine")
			for st in w.starts:
				var at: Vector2i = w.shrines[st.player].pos
				var grid := w.sea_passable if st.home == "sea" else w.passable
				ok(grid[w.index(at)] == 1 and Vector2(at - st.pos).length() * w.cell_meters() < 260.0, name + ": it stands in the home base")
				for spot in WGBogarite.workshop_spots(w, w.shrines[st.player]):
					var cell := Vector2i(spot.floor())
					ok(Rect2i(0, 0, w.size, w.size).has_point(cell) and w.cliff[w.index(cell)] == 0
							and (w.water[w.index(cell)] == 0) == (st.home != "sea"), name + ": the workshop of nation %d has good ground" % st.player)
				var mine := w.crystals.filter(func(c): return c.near == st.player)
				ok(mine.filter(func(c): return c.kind == "home").size() == rules.home.count, name + ": home crystals")
				ok(mine.all(func(c): return grid[w.index(c.pos)] == 1), name + ": in its own environment")
			for c in w.crystals:
				ok(c.id == w.crystals.find(c) and (c.layer < 0 or w.underground[c.layer].open[w.index(c.pos)] == 1), name + ": crystal %d is well placed" % c.id)
			ok(w.crystals.any(func(c): return c.kind == "deep") == (w.underground.size() > 0), name + ": caves hold the rich ones")
			if not w.starts.is_empty():
				least = minf(least, w.fairness.bogarite)
	ok(least > 0.8, "bogarite is shared fairly (%.2f at worst)" % least)
	print("least even bogarite: %.2f" % least)
	# From crystal to draw.
	var w := build({"world_seed": 3})
	var b := WGBogarite.new(w, tables)
	var draws: Array[int] = []
	b.draw_due.connect(func(p: int): draws.append(p))
	ok(b.untouched() and not b.distill(0), "nothing to distil at first")
	var id := b.best_crystal(0)
	var full := b.power_of(id)
	ok(b.gather(0, id, 1e9) == full and b.power_of(id) == 0.0 and b.gather(0, id, 5.0) == 0.0, "a crystal gives what it has")
	b.pass_time(60.0)
	ok(is_equal_approx(b.power_of(id), w.crystals[id].regrow), "it grows back")
	b.pass_time(1e6)
	ok(b.power_of(id) == full, "but never past full")
	b.nations[0].power = rules.sphere_power * 3.0
	for i in 3:
		ok(b.distill(0) and not b.distill(0), "one sphere at a time")
		b.pass_time(rules.distill_seconds * 0.5)
		ok(b.nations[0].spheres == i, "distilling takes time")
		b.pass_time(rules.distill_seconds * 0.6)
	ok(b.nations[0].power == 0.0 and b.nations[0].spheres == 3, "power became spheres")
	b.offer(0, b.pick_up(0, 2))
	b.pass_time(1.0)
	ok(draws.is_empty() and b.nations[0].shrine == 2, "two spheres do not draw")
	ok(b.offer(0, b.pick_up(0, 5)) == 1 and b.offer(0) == 0, "the shrine takes three")
	b.offer(1, 3)
	b.pass_time(1.0)
	ok(draws == [0] and b.nations[0].shrine == 0 and b.nations[1].shrine == 3, "a full shrine draws")
	var again := WGBogarite.from_dict(b.to_dict(), w, tables)
	ok(str(again.to_dict()) == str(b.to_dict()) and again.waiting == [1], "the score saves")
	b.pass_time(rules.rest_seconds - 2.0)
	ok(draws == [0], "the deck rests")
	b.pass_time(5.0)
	ok(draws == [0, 1] and b.nations[1].shrine == 0, "then the next shrine draws")
	# Towers.
	var t := WGBogarite.new(w, tables)
	var site := t.next_site(2)
	ok(w.crystals[site].near == 2 and t.build_tower(2, site) and not t.build_tower(3, site) and not t.untouched(), "one tower on a crystal")
	t.pass_time(60.0)
	ok(is_equal_approx(t.nations[2].power, rules.towers[0].gather) and t.nations[3].power == 0.0, "a tower gathers for its nation")
	for i in rules.towers.size() - 1:
		ok(t.next_upgrade(2) == site and t.upgrade_tower(site), "it gets better")
	ok(not t.upgrade_tower(site) and t.next_upgrade(2) == -1 and t.tower_rules(site).name == rules.towers[-1].name, "up to the last tier")
	t.gather(2, site, 1e9)
	var before: float = t.nations[2].power
	t.pass_time(60.0)
	ok(is_equal_approx(t.nations[2].power - before, w.crystals[site].regrow * rules.towers[-1].regrow), "an empty crystal gives what grows back")
	while t.next_site(2) >= 0:
		t.build_tower(2, t.next_site(2))
	ok(w.crystals.all(func(c): return (c.near == 2) == t.towers.has(c.id)), "a tower for every crystal of the nation")
	ok(str(WGBogarite.from_dict(t.to_dict(), w, tables).to_dict()) == str(t.to_dict()), "towers save")
	var plain := b.to_dict()
	plain.erase("towers")
	for n in plain.nations:
		n.erase("made")
	ok(WGBogarite.from_dict(plain, w, tables).nations[0].made == 0, "a score from before the towers loads")
	t.remove_tower(site)
	ok(t.next_site(2) == site, "a lost tower frees its crystal")
	# Files, and worlds from before there was bogarite.
	var path := "user://test_bogarite.bgw"
	w.bogarite = b.to_dict()
	w.save(path)
	var back := WGWorld.load_file(path)
	ok(digest(back) == digest(w) and str(back.bogarite) == str(w.bogarite), "a world with bogarite loads the same")
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	var old: Dictionary = f.get_var()
	f.close()
	old.format = 5
	for key in ["crystals", "shrines", "bogarite"]:
		old.erase(key)
	old.fairness.erase("bogarite")
	f = FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	f.store_var(old)
	f.close()
	ok(digest(WGWorld.load_file(path)) == digest(w), "an older world gets the bogarite a new one would have")
	DirAccess.remove_absolute(path)
	# Digging one away.
	var e := WGEditor.new(w)
	var c: Dictionary = w.crystals.filter(func(one): return one.kind == "home" and w.passable[w.index(one.pos)])[0]
	_stroke(e, -1, WGEditor.Tool.LOWER, Vector2(c.pos), 10.0, 200.0)
	e.accept(e.survey(e.world))
	ok(e.world.crystals.all(func(one): return one.id != c.id) and e.world.fairness.bogarite < w.fairness.bogarite, "a flooded crystal is gone")
	b.use(e.world)
	ok(b.power_of(c.id) == 0.0 and b.gather(0, c.id, 9.0) == 0.0, "and gives nothing")


## Cutscenes in the World tab: three cards one after another end in the same world as all at once.
func scenes() -> void:
	var tables := WGTables.load_default()
	for card in tables.cards:
		ok(WGCutscene.SCENES.has(WGCutscene.scene_for(card)), card.id + " has a cutscene")
	tables.add_data({"cards": [{"id": "x", "name": "X", "scene": "opera", "effects": [{"do": "freeze"}]}]})
	tables.validate()
	ok(tables.errors.size() == 1, "an unknown scene is reported")
	root.size = Vector2i(1280, 720)
	var tab: Control = load("res://addons/world_generator/ui/world_preview.tscn").instantiate()
	tab._config.size = 512
	tab._config.world_seed = 3
	root.add_child(tab)
	var rest := func() -> void:
		while tab.world == null or tab._thread.is_started() or tab._relief_thread or tab._edit_tools.busy():
			await process_frame
	await rest.call()
	tab._show_deck.button_pressed = true
	tab._hud.reading_seconds = 0.01
	var tools: WGDeckTools = tab._deck_tools
	tools._choose.button_pressed = false
	var scene: WGCutscene = tools._cutscene
	var view: WGView3D = tab._space
	var all: Array = tools.deck.cards.keys()
	for id: String in all:
		tools.play(id)
		while not scene.is_processing() and tab._hud.visible:
			await process_frame
		ok(paused and view.directed, id + " plays while the world is paused")
		var step := scene._length / 3.0
		for i in 3:
			scene.clock = maxf(scene.clock, step * i)
			await process_frame
			ok(view.camera.position.is_finite() and view.camera.position.y > scene._height(scene._before, view.camera.position.clampf(-8192, 8192), false),
					"%s: the camera stays above the ground (%d)" % [id, i])
		var target: WGRelief = scene._after
		if id == all[0]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = true
			tab._hud._gui_input(click)
		else:
			scene.clock = 100.0
		while tab._hud.visible:
			await process_frame
		ok(not paused and not view.directed, id + " hands the view and the game back")
		ok(view.terrain.relief == target and view.terrain.relief == tab._reliefs[tab._layer()], id + " leaves the new land on show")
		ok(view.materials().all(func(m): return m.get_shader_parameter("scene_time") == Vector4.ZERO), id + " switches its shader part off")
		await rest.call()
		var layer: int = tab._layer()
		var fresh := WGRelief.build(tab.world, layer)
		if layer < 0:
			fresh = fresh.leveled(tab.world, view.terrain.relief.pads)
		ok(fresh.shape.get_data() == view.terrain.relief.shape.get_data() and fresh.color.get_data() == view.terrain.relief.color.get_data(), id + ": the 3D view matches the world")
	# Now draws, where cards grow and end as well. Esc skips to the end.
	for i in 3:
		tools.trigger()
		while not scene.is_processing() and tab._hud.visible:
			await process_frame
		var esc := InputEventKey.new()
		esc.keycode = KEY_ESCAPE
		esc.pressed = true
		tab._hud._gui_input(esc)
		while tab._hud.visible:
			await process_frame
		ok(not paused and not view.directed, "Esc skips draw %d" % (i + 1))
	await rest.call()
	var editor: WGEditor = tab._edit_tools.editor
	var once := WGEditor.new(editor.base, editor.edits)
	once.plays = tools.deck.plays
	once.apply_all()
	ok(digest(once.world) == digest(tab.world) and once.world.ice == tab.world.ice, "cards one by one and all at once make the same world")
	# A player picks the places: by click, not where it is refused, and Enter and Esc leave it to the world.
	tools._choose.button_pressed = true
	tools._scenes.button_pressed = false
	tools.trigger("", "Nation 1 picks")
	while tools._placing.is_empty():
		await process_frame
	var first := tools._placing
	ok(paused and view.aiming and tab._hud._aiming and not tab._hud._has_point(tab._hud._stage.get_center()), "the map waits for a click")
	ok(not tools._editor.plays.has(first), "a card is not on the map before it lands")
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	var good := Vector2.INF
	var bad := Vector2.INF
	for i in 900:
		var at := Vector2(i % 30 + 0.5, i / 30 + 0.5) / 30.0 * view.size
		var cell := view.cell_under(at)
		if cell == Vector2.INF or tools.deck.refusal(first, tab.world, cell) != "":
			bad = at
		elif good == Vector2.INF or i % 7 == 0:
			good = at
	press.position = bad
	view.overlay.gui_input.emit(press)
	ok(tools._placing == first, "a click on a wrong place does nothing")
	press.position = good
	var spot := view.cell_under(good)
	view.overlay.gui_input.emit(press)
	ok(first.at.is_equal_approx(spot / tab.world.size), "a click places the card")
	while tools._placing.is_empty():
		await process_frame
	var enter := InputEventKey.new()
	enter.keycode = KEY_ESCAPE
	enter.pressed = true
	view.overlay.gui_input.emit(enter)
	while tab._hud.visible:
		await process_frame
	ok(not paused and not view.aiming and tools._placing.is_empty(), "Esc leaves the rest to the world")
	ok(view.terrain.shared("aim_zone") == Vector4.ZERO, "the marks are gone")
	await rest.call()
	once.plays = tools.deck.plays
	once.apply_all()
	ok(digest(once.world) == digest(tab.world), "placed cards make the same world")
	tools._choose.button_pressed = false
	# Without cutscenes the old way still works.
	tools._scenes.button_pressed = false
	tools.trigger()
	while tab._hud.visible:
		await process_frame
	await rest.call()
	once.plays = tools.deck.plays
	once.apply_all()
	ok(digest(once.world) == digest(tab.world), "draws without cutscenes match too")
	# So do the cards that omens bring. The camera stays where it is.
	ok(not tools.cutscenes, "the check box is the same setting")
	var lands: Array = []
	tools.landed.connect(func(play: Dictionary): lands.append(play.card))
	for i in 2:
		var here := [view._focus_to, view._distance_to, view._yaw_to]
		var were: int = tools.deck.plays.size()
		var played := [false]
		var flew := [false]
		(func():
			await tools.play_for_world(all[i], "Omen %d" % (i + 1))
			played[0] = true).call()
		while not played[0]:
			flew[0] = flew[0] or scene.is_processing() or view.directed
			await process_frame
		ok(not flew[0] and not paused and [view._focus_to, view._distance_to, view._yaw_to] == here, all[i] + " lands without a cutscene")
		ok(tools.deck.plays.size() == were + 1 and lands.back() == all[i] and tools._editor.plays.has(tools.deck.plays[-1]), all[i] + " is at work on the map")
		await rest.call()
		once.plays = tools.deck.plays
		once.apply_all()
		ok(digest(once.world) == digest(tab.world), all[i] + " makes the same world")
	# What the thread works out beforehand is what the towns and creatures would find by themselves.
	var towns := WGTowns.new(tab.world, tables)
	towns._road(0, 1)
	for home: String in towns.maps().duplicate():
		if not home.begins_with("rough "):
			towns._wide_grid(home + "+climb")
	var ready := WGTowns.prepare(tab.world, towns.maps(), towns.stand())
	ok(ready.lays.size() == towns.towns.size() and towns.towns.all(func(t): return ready.lays[t.player] == towns.lay(t.player)), "the lay of the land around the hearths is the same")
	ok(ready.pieces == towns._pieces and ready.opens == towns._opens and ready.grids.size() == towns.maps().size(), "the maps of the towns are the same")
	ok(ready.grids.keys().all(func(key): return range(0, 512 * 512, 37).all(func(i): return ready.grids[key].is_in_bounds(i % 512, i / 512) == towns._grids[key].is_in_bounds(i % 512, i / 512) \
			and (not ready.grids[key].is_in_bounds(i % 512, i / 512) or ready.grids[key].is_point_solid(Vector2i(i % 512, i / 512)) == towns._grids[key].is_point_solid(Vector2i(i % 512, i / 512))))), "and so are the ways on them")
	towns.use(tab.world, ready)
	ok(towns._grids == ready.grids, "the towns take them over")
	var other := build({"world_seed": 4})
	var old: Array = ready.grids.values()
	towns.use(other, ready)
	# It may have looked for deposits already, but on maps of its own.
	ok(towns._world == other and towns.maps().all(func(key): return not towns._grids[key] in old), "but not for another world")
	var herds: Array = tab._creatures.herds.duplicate(true)
	tab._creatures.use(tab.world)
	ok(tab._creatures.herds == herds, "the herds are the same too")
	tab.queue_free()
	await process_frame


## The spy car: burnouts, wings, floaties and diving gear, on the surface and in the caves.
func car() -> void:
	var w := build({"world_seed": 3})
	var before := digest(w)
	var view := WGView3D.new()
	view.size = Vector2(640, 360)
	root.add_child(view)
	await process_frame
	var slid := 0
	for layer in [-1, 0]:
		var r := WGRelief.build(w, layer)
		view.show_relief(r)
		view.start_driving(w)
		var c := view.car
		var run := func(seconds: float, gas: float, turn: float, boost: bool, up: bool, down := false) -> void:
			for i in int(seconds * 60.0):
				c.drive(1.0 / 60.0, gas, turn, boost, up, down)
		# Spinning on the spot, then away.
		var from := c.position
		run.call(2.0, 1.0, 1.0, false, true)
		ok(c.burning and c.position.distance_to(from) < 30.0, "layer %d: a burnout stays in place (%.0f m)" % [layer, c.position.distance_to(from)])
		ok(c.trail.marks() > 40 and c.trail.busy(), "layer %d: it leaves rubber and smoke (%d marks)" % [layer, c.trail.marks()])
		run.call(0.05, 1.0, 0.0, false, false)
		ok(c.speed > 35.0 and not c.burning, "layer %d: letting go of the brake launches the car (%.0f)" % [layer, c.speed])
		# Drifting to both sides: the car points into the bend while it still goes on, and grips again after.
		for i in 12:
			var way := 1.0 if i % 2 else -1.0
			c.yaw = i * 0.52
			c.speed = 60.0
			c._steer = 0.0
			run.call(0.6, 1.0, way, false, true)
			var out := c.slide
			var fast := c.speed
			var rubber := c.trail.marks()
			if c.drifting:
				run.call(0.3, 1.0, way, false, true)
				ok(out * way < 0.0, "layer %d: the tail goes out the right way (%.2f at %.0f)" % [layer, out, fast])
				ok(c.trail.marks() >= rubber, "layer %d: a drift leaves rubber" % layer)
				run.call(1.6, 1.0, 0.0, false, false)
				ok(not c.drifting and absf(c.slide) < 0.01, "layer %d: the wheels grip again (%.3f)" % [layer, c.slide])
				# Rough ground can cut a slide short.
				slid += int(absf(out) > 0.4 and fast > 45.0)
			c.speed = 0.0
			c.park(Vector2(from.x, from.z), w)
		# Every mode at random, changed now and then, also in the middle of things.
		var sunk := 0
		var broken := 0
		var highest := 0.0
		var deepest := 0.0
		var seen := {}
		c.park(Vector2.ZERO, w)
		for i in 14000:
			if i % 700 == 0:
				c.switch_to([1, 3, 2, 3, 0, 1, 2][i / 700 % 7])
			c.drive(0.0166, 1.0 if i % 500 < 430 else -1.0, sin(i * 0.013) * float(i % 900 > 500), i % 1500 > 900, i % 700 > 180 and i % 700 < 330, i % 700 > 600)
			var p := c.position
			var at := Vector2(p.x, p.z)
			if p.y < (c._bed(at) if c.under else view.terrain.smooth_height(at)) - 0.01 or (c.under and p.y > view.terrain.smooth_height(at) + 0.01):
				sunk += 1
			if not p.is_finite() or not c.basis.is_finite() or absf(p.x) > 8192 or absf(p.z) > 8192 or p.y > WGCar.CEILING or c.basis.y.y < 0.1:
				broken += 1
			highest = maxf(highest, c.altitude())
			deepest = minf(deepest, c.altitude())
			seen[[c.mode, c.airborne, c.under]] = true
		print("layer %d: up to %.0f high and %.0f deep, %d states" % [layer, highest, -deepest, seen.size()])
		ok(sunk == 0 and broken == 0, "layer %d: every mode stays where it can (%d sunk, %d broken)" % [layer, sunk, broken])
		ok(highest > 80.0, "layer %d: the wings carry it" % layer)
		ok(c.trail._puffs.visible_instance_count <= WGCarTrail.PUFFS and c.trail.marks() <= WGCarTrail.MARKS, "layer %d: the trail stays short" % layer)
		# Landing again.
		c.park(Vector2.ZERO, w)
		c.switch_to(WGCar.Mode.WINGS)
		c.speed = 100.0
		run.call(3.0, 1.0, 0.0, false, true)
		ok(c.airborne and c.altitude() > 30.0, "layer %d: takes off (%.0f)" % [layer, c.altitude()])
		var landed := false
		for i in 60 * 60:
			c.drive(1.0 / 60.0, -1.0 if c.airborne else 0.0, 0.0, false, not c.airborne, c.airborne)
			landed = landed or not c.airborne
		ok(landed and not c.airborne and absf(c.speed) < 1.0, "layer %d: lands and stops" % layer)
		# Deep water.
		var spot := Vector2i.ZERO
		for y in range(20, r.size - 20, 3):
			for x in range(20, r.size - 20, 3):
				if r.top_at(x, y) - r.ground_at(x, y) > r.top_at(spot.x, spot.y) - r.ground_at(spot.x, spot.y) or spot == Vector2i.ZERO:
					spot = Vector2i(x, y)
		var p := ((Vector2(spot) + Vector2(0.5, 0.5)) / r.size - Vector2(0.5, 0.5)) * r.world_meters
		var water := (r.top_at(spot.x, spot.y) - r.ground_at(spot.x, spot.y)) * view.terrain.height_scale
		if water > 30.0:
			var swim := func(mode: int) -> float:
				c.park(Vector2.ZERO, w)
				c.position = Vector3(p.x, view.terrain.smooth_height(p), p.y)
				c.switch_to(mode)
				var top := 0.0
				for i in 240:
					c.drive(1.0 / 60.0, 1.0, 0.0, false, false)
					if c._depth_here() > 3.0 and not c.airborne:
						top = maxf(top, c.speed)
				return top
			var slow: float = swim.call(WGCar.Mode.WHEELS)
			var boat: float = swim.call(WGCar.Mode.FLOATIES)
			var sub: float = swim.call(WGCar.Mode.SUBMARINE)
			ok(boat > slow * 1.5 and sub < slow + 1.0, "layer %d: floaties are fast and diving is slow (%.0f, %.0f, %.0f)" % [layer, slow, boat, sub])
			c.park(Vector2.ZERO, w)
			c.position = Vector3(p.x, view.terrain.smooth_height(p), p.y)
			c.switch_to(WGCar.Mode.SUBMARINE)
			run.call(4.0, 0.0, 0.0, false, false, true)
			var deep := c.altitude()
			ok(c.under and deep < -minf(water * 0.6, 40.0), "layer %d: it dives (%.0f of %.0f)" % [layer, -deep, water])
			view._process(0.016)
			ok(view.terrain.submerged and view.camera.position.y > c._bed(Vector2(view.camera.position.x, view.camera.position.z)), "layer %d: the camera dives along" % layer)
			run.call(3.0, 0.0, 0.0, false, false)
			var held := c.altitude()
			run.call(3.0, 0.0, 0.0, false, false)
			ok(absf(c.altitude() - held) < 0.5, "layer %d: it holds its depth" % layer)
			c.switch_to(WGCar.Mode.SUBMARINE)
			run.call(8.0, 0.0, 0.0, false, false)
			ok(c.mode == WGCar.Mode.WHEELS and not c.under and absf(c.altitude()) < 0.1, "layer %d: the same key brings it back up" % layer)
		else:
			print("layer %d: no deep water" % layer)
		for i in 400:
			view._process(0.05)
		ok(not view.is_processing(), "layer %d: the view rests afterwards" % layer)
		# The keys.
		var key := InputEventKey.new()
		key.keycode = KEY_2
		key.pressed = true
		view._on_input(key)
		ok(c.mode == WGCar.Mode.WINGS and view.is_processing(), "layer %d: key 2 folds out the wings" % layer)
		view._on_input(key)
		ok(c.mode == WGCar.Mode.WHEELS, "layer %d: and in again" % layer)
		view.stop_driving()
	ok(slid >= 12, "it drifts on open ground (%d of 24 tries)" % slid)
	ok(digest(w) == before, "driving never changes the world")
	view.queue_free()
	await process_frame


## A world made while cards are being placed takes over only once they are done.
func waiting() -> void:
	root.size = Vector2i(1280, 720)
	var tab: Control = load("res://addons/world_generator/ui/world_preview.tscn").instantiate()
	tab._config.size = 512
	tab._config.world_seed = 3
	root.add_child(tab)
	while tab.world == null or tab._relief_thread or tab._edit_tools.busy():
		await process_frame
	tab._show_deck.button_pressed = true
	tab._hud.reading_seconds = 0.01
	var tools: WGDeckTools = tab._deck_tools
	var old := tools.deck
	tools._scenes.button_pressed = false
	tools.trigger()
	tab.generate()
	while tools._placing.is_empty() or tab._thread.is_alive():
		await process_frame
	for i in 5:
		await process_frame
	ok(tools.deck == old and tab._thread.is_started(), "a new world waits for the cards")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	tab._space.overlay.gui_input.emit(esc)
	while tab._thread.is_started() or tab._relief_thread or tab._edit_tools.busy():
		await process_frame
	ok(old.plays.size() == 3 and not paused, "the cards finish first")
	ok(tools.deck != old, "then the new world takes over")
	var once := WGEditor.new(tab._editor.base, tab._editor.edits)
	once.plays = tools.deck.plays
	once.apply_all()
	ok(digest(once.world) == digest(tab.world), "and it matches its cards")
	tab.queue_free()
	await process_frame


func _has_fantasy(w: WGWorld) -> bool:
	var fantasy := {}
	for i in w.biomes.size():
		if float(w.biomes[i].get("weight", 1.0)) <= 0.0:
			fantasy[i] = true
	for i in w.biome.size():
		if fantasy.has(w.biome[i]):
			return true
	return false


func _stroke(e: WGEditor, layer: int, tool: WGEditor.Tool, at: Vector2, radius: float, amount: float) -> void:
	e.begin(layer, tool, at)
	e.stamp(at, radius, amount)
	e.accept(e.rebuild(e.edits, layer, e.finish()))


## The World tab itself, with a stroke drawn by mouse.
func _edit_by_mouse() -> void:
	root.size = Vector2i(1280, 720)
	var tab: Control = load("res://addons/world_generator/ui/world_preview.tscn").instantiate()
	tab._config.size = 512
	tab._config.world_seed = 3
	root.add_child(tab)
	var rest := func() -> void:
		while tab.world == null or tab._thread.is_started() or tab._relief_thread or tab._edit_tools.busy():
			await process_frame
	await rest.call()
	var tools: WGEditTools = tab._edit_tools
	var view: Control = tab._space.overlay
	tab._edit.button_pressed = true
	var before := digest(tab.world)
	for layer in 2:
		tab._view.select(0 if layer == 0 else 3)
		tab._refresh_view()
		await rest.call()
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
		press.pressed = true
		press.position = view.size * 0.5
		view.gui_input.emit(press)
		for i in 10:
			var move := InputEventMouseMotion.new()
			move.position = view.size * 0.5 + Vector2(i * 8, 0)
			move.button_mask = MOUSE_BUTTON_MASK_LEFT
			view.gui_input.emit(move)
			await process_frame
		press = press.duplicate()
		press.pressed = false
		view.gui_input.emit(press)
		ok(tools.editor.can_undo(), "a mouse stroke edits layer %d" % (layer - 1))
		await rest.call()
	ok(digest(tab.world) != before, "strokes reach the world")
	var after := digest(tab.world)
	ok(tab.world.height[tab.world.index(Vector2i.ONE * 256)] == tools.editor.world.height[tab.world.index(Vector2i.ONE * 256)], "the tab shows the edited world")
	tab.generate()
	await rest.call()
	ok(digest(tab.world) == after, "generating the same seed keeps the edits")
	tools._changed(tools.editor.clear_layer(-1), -1)
	tools._changed(tools.editor.clear_layer(0), 0)
	await rest.call()
	ok(digest(tab.world) == before, "clearing the layers brings the generated world back")
	tab.queue_free()
	await process_frame


func check_patches(view: WGView3D, name: String) -> void:
	var t := view.terrain
	var world_m := t.relief.world_meters
	var area_bad := 0
	var cracks := 0
	for shot in 12:
		view.look_at_cell(Vector2(WGHash.unit(9, shot), WGHash.unit(10, shot)) * t.relief.size, pow(10.0, 1.8 + shot * 0.2), true)
		view.set_angles(shot, 0.2 + shot * 0.1)
		view._place_camera()
		t.refresh()
		# Again without hiding what is off screen.
		t._planes = []
		t._rows.clear()
		t.patch_count = 0
		t._visit(WGTerrain3D.LEVELS - 1, 0, 0)
		var smallest := world_m / (1 << (WGTerrain3D.LEVELS - 1))
		var across := roundi(world_m / smallest)
		var owner := {}
		var area := 0.0
		for i in t.patch_count:
			var s: float = t._rows[i * 16]
			var corner := Vector2(t._rows[i * 16 + 3], t._rows[i * 16 + 11])
			area += s * s
			var at := Vector2i(((corner + Vector2(0.5, 0.5) * world_m) / smallest).round())
			for y in roundi(s / smallest):
				for x in roundi(s / smallest):
					owner[at + Vector2i(x, y)] = s
		if absf(area - world_m * world_m) > 1.0 or owner.size() != across * across:
			area_bad += 1
		for tile: Vector2i in owner:
			for way: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
				var mine: float = owner[tile]
				var other: float = owner.get(tile + way, mine)
				if other <= mine:
					continue
				# Along this edge the small patch must have fully taken the large one's shape,
				# and the large one must not have started changing.
				for step in 5:
					var edge := (Vector2(tile) + Vector2(0.5, 0.5) + Vector2(way) * 0.5 + Vector2(way.y, way.x) * (step / 4.0 - 0.5)) * smallest - Vector2(0.5, 0.5) * world_m
					var d := Vector3(edge.x - t._eye.x, t._eye.y, edge.y - t._eye.z).length()
					if not is_equal_approx(other, mine * 2.0) or d < WGTerrain3D.SPLIT * mine * 1.979 or d > WGTerrain3D.SPLIT * other * 1.681:
						cracks += 1
	ok(area_bad == 0, name + ": patches cover the map once")
	ok(cracks == 0, name + ": patches meet without cracks (%d bad edges)" % cracks)


## Rules every finished world must keep.
func check_world(w: WGWorld, name: String, need_starts := true, by_hand := false) -> void:
	var n := w.size
	var cells := n * n
	ok(w.height.size() == cells and w.biome.size() == cells and w.passable.size() == cells, name + ": grids are complete")
	ok(w.starts.size() == w.config.player_count or (not need_starts and w.starts.is_empty()), name + ": every player has a start")
	var bad := 0
	for i in cells:
		if w.biome[i] >= w.biomes.size() or (w.passable[i] and (w.cliff[i] or (w.water[i] in [1, 2, 3] and (w.ice.is_empty() or w.ice[i] == 0)))) \
				or (w.sea_passable[i] and (w.cliff[i] or w.water[i] != 1)) or (w.water[i] == 1 and w.height[i] >= 0.0) or (w.water[i] == 0 and w.height[i] < 0.0):
			bad += 1
	ok(bad == 0, name + ": surface rules hold")
	if not w.starts.is_empty():
		for home in ["land", "sea"]:
			var here := w.starts.filter(func(s): return s.home == home)
			ok(here.size() == (w.config.sea_player_count if home == "sea" else w.config.player_count - w.config.sea_player_count),
					name + ": right number of %s nations" % home)
			if here.is_empty():
				continue
			var reached := flood(w.passable if home == "land" else w.sea_passable, n, w.index(here[0].pos))
			ok(here.all(func(s): return reached[w.index(s.pos)] == 1), name + ": %s nations can reach each other" % home)
			ok(by_hand or w.entrances.all(func(e): return e.home != home or reached[w.index(e.pos)] == 1), name + ": %s entrances can be reached" % home)
			ok(w.entrances.is_empty() or w.entrances.any(func(e): return e.home == home), name + ": the %s has an entrance" % home)
		ok(w.starts.all(func(s): return w.biomes[w.biome[w.index(s.pos)]].zone != "mountain"), name + ": nobody starts on a peak")
	for l in w.underground.size():
		var u := w.underground[l]
		var first: int = u.open.find(1)
		var open: int = u.open.count(1)
		ok(by_hand or flood(u.open, n, first).count(1) == open, name + ": layer %d is one connected space" % l)
		var share := float(open) / cells
		ok(absf(share - w.config.underground_amount) < 0.05, name + ": layer %d covers %.2f" % [l, share])
		var above: PackedFloat32Array = w.height if l == 0 else w.underground[l - 1].floor
		var clash := 0
		for i in cells:
			if u.open[i] and (u.ceiling[i] - u.floor[i] < 11.9 or above[i] - u.ceiling[i] < 14.9):
				clash += 1
		var dry: PackedByteArray = u.open.duplicate()
		var bad_water := 0
		for i in cells:
			if u.flooded[i]:
				dry[i] = 0
				if not u.open[i] or u.water_level[i] <= u.floor[i] or u.water_level[i] >= u.ceiling[i] or w.biomes[u.biome[i]].zone != "flooded_cave":
					bad_water += 1
				for j: int in [i - 1, i + 1, i - n, i + n]:
					if u.open[j] and not u.flooded[j] and u.floor[j] < u.water_level[i]:
						bad_water += 1
		ok(bad_water == 0, name + ": layer %d water stays in its basins (%d bad)" % [l, bad_water])
		ok(by_hand or flood(dry, n, dry.find(1)).count(1) == dry.count(1), name + ": layer %d dry caves are one connected space" % l)
		var wet_share := float(u.flooded.count(1)) / open
		_wet.append(wet_share)
		ok(wet_share <= w.config.flooded_amount + 0.05, name + ": layer %d is mostly dry (%.2f flooded)" % [l, wet_share])
		ok(clash == 0, name + ": layer %d has headroom and a solid roof" % l)
	ok(w.underground.is_empty() or w.entrances.all(func(e): return w.underground[0].open[w.index(e.pos)] == 1), name + ": entrances open into a cavern")
	ok(w.underground.is_empty() or w.entrances.all(func(e): return w.underground[0].flooded[w.index(e.pos)] == int(e.home == "sea")),
			name + ": seabed entrances lead into water and land entrances stay dry")
	ok(w.shafts.all(func(s): return not w.underground[s.from].flooded[w.index(s.pos)] and not w.underground[s.to].flooded[w.index(s.pos)]), name + ": shafts are dry")
	ok(by_hand or w.shafts.all(func(s): return w.underground[s.from].open[w.index(s.pos)] and w.underground[s.to].open[w.index(s.pos)]), name + ": shafts join two caverns")
	ok(w.underground.size() < 2 or w.shafts.size() >= w.underground.size() - 1, name + ": every layer can be reached")
	ok(w.resources.all(func(r): return (w.passable[w.index(r.pos)] or w.sea_passable[w.index(r.pos)]) if r.layer < 0 else w.underground[r.layer].open[w.index(r.pos)] == 1), name + ": resources can be reached")


func flood(mask: PackedByteArray, n: int, from: int) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(mask.size())
	seen[from] = 1
	var queue := PackedInt32Array([from])
	var at := 0
	while at < queue.size():
		var c := queue[at]
		at += 1
		for next: int in [c - 1 if c % n > 0 else c, c + 1 if c % n < n - 1 else c, c - n, c + n]:
			if next >= 0 and next < mask.size() and mask[next] and not seen[next]:
				seen[next] = 1
				queue.append(next)
	return seen


## Townspeople and units look like the creature of their nation, whatever it is.
## What creatures can do by nature: ways over ground where goblins don't get, and traits that count.
func nature() -> void:
	var tables := WGTables.load_default()
	var c := WGCreatures.new(null, tables)
	var by: Dictionary = tables.town.nature
	var kind := func(body: String, cards := [], home := "land") -> Dictionary:
		return WGNature.of(c.make(body, cards, home), home, by, c.bodies[body].get("skills", {}))
	ok(WGNature.of({}, "land", by).is_empty(), "goblins have no special nature")
	ok(kind.call("winged").ways == ["air"] and kind.call("gloomwing", [], "deep").ways == ["air"], "wings fly")
	ok(kind.call("serpent", [], "sea").ways == ["land"] and kind.call("swimmer", [], "sea").ways.is_empty(), "serpents leave the water")
	ok(kind.call("digger", [], "deep").ways == ["dig"] and kind.call("four_legged", ["miners_hands"]).ways == ["dig"], "claws dig")
	ok(kind.call("four_legged", ["tidal_feet"]).ways == ["sea"] and kind.call("many_legged").ways == ["sea", "climb"], "webbed feet swim and many legs climb")
	var brute: Dictionary = kind.call("claw_brute", [], "sea")
	ok(brute.ways == ["land"] and brute.pace < 1.0 and brute.fight.hit > 1.0 and brute.fight.health > 1.0, "claw brutes are slow, strong and tough, and leave the water")
	ok(kind.call("four_legged").carry > 1.4 and kind.call("two_legged").build > 1.2, "bodies without special ways are good at work")
	for body: String in c.bodies:
		for home in ["land", "sea", "deep"]:
			for card: String in c.cards:
				var n: Dictionary = kind.call(body, [card], home)
				var fair: bool = n.ways.all(func(w): return w in WGNature.WAYS + PackedStringArray(["land"]))
				for key in ["pace", "carry", "gather", "build", "stone", "swim", "heal", "grow", "hide"]:
					fair = fair and n[key] > 0.6 and n[key] < 2.4
				if not fair:
					ok(false, "%s with %s in %s is fair: %s" % [body, card, home, n])
	ok(WGNature.describe(kind.call("winged"), by).size() > 0, "it can be told in words")
	# What they learn later never makes anybody fly who has no wings.
	for body: String in c.bodies:
		for home in ["land", "sea", "deep"]:
			var born: Dictionary = kind.call(body, [], home)
			var later := WGNature.grown(born, home)
			ok(later.ways.has("air") == born.ways.has("air"), "%s in %s learns no flying" % [body, home])
			ok(later.ways.size() > born.ways.size() or later.pace > born.pace, "%s in %s gets something out of it" % [body, home])

	var w := build({"world_seed": 5}, tables)
	var t := WGTowns.new(w, tables)
	var a := WGArmies.new(t, tables, WGBogarite.new(w, tables))
	var m := w.cell_meters()
	var me := 0
	while t.towns[me].home != "land":
		me += 1
	var home: Vector2 = t.hearth(me).at
	var set_nature := func(n: Dictionary) -> void:
		var list: Array = []
		for i in t.towns.size():
			list.append(n if i == me else {})
		t.natures = list

	# Places on the land that are hard to get to on foot.
	var goals: Array[Vector2] = []
	for i in 4000:
		var spot := home + Vector2.from_angle(i * 2.4) * lerpf(150.0, 1400.0, i / 4000.0) / m
		if t._stands("land", spot) and i % 9 == 0:
			goals.append(spot)
	var plain: Array = goals.map(func(g): return t.trip(me, home, g))
	var checks := {"winged": "fly", "four_legged+tidal_feet": "swim", "many_legged": "climb", "four_legged+miners_hands": "dig"}
	for who: String in checks:
		var parts := Array(who.split("+"))
		set_nature.call(kind.call(parts[0], parts.slice(1)))
		var from := Time.get_ticks_msec()
		var shorter := 0
		var worse := 0
		var good := true
		var opened := 0
		for i in goals.size():
			var way := t.trip(me, home, goals[i])
			shorter += int(way.long < plain[i].long * 0.95)
			opened += int(plain[i].long == INF and way.long < INF)
			worse += int(way.long > plain[i].long + 0.01)
			for k in way.path.size():
				good = good and way.path[k].is_finite()
			if not way.path.is_empty():
				good = good and way.path[0] == home and way.path[-1] == goals[i]
			if checks[who] == "swim" and way.path != plain[i].path:
				for k in range(1, way.path.size() - 2):
					good = good and t._straight("land+sea", way.path[k], way.path[k + 1])
		print("%s: %d of %d ways shorter, %d new, %d ms" % [who, shorter, goals.size(), opened, Time.get_ticks_msec() - from])
		ok(good and worse == 0, "%s: ways are whole and never longer (%d are)" % [who, worse])
		ok(shorter > 0, "%s: some ways are shorter" % who)

	for key in ["land+sea", "land+sea+climb", "land+dig", "sea+land", "raft+climb", "deep+air", "deep+sea+dig"]:
		var parts := Array(key.split("+"))
		var where: String = parts.pop_front()
		var open := t._open_to(key)
		var same := true
		for i in range(0, open.size(), 13):
			same = same and (open[i] == 1) == t._crosses(where, parts, Vector2(i % w.size, i / w.size))
		ok(same, "the map for %s is right" % key)

	# Down in the caves: through the rock with claws, over the water with wings.
	var under := build({"world_seed": 5, "homes": PackedStringArray(["deep", "land", "land", "sea"]), "player_count": 4}, tables)
	var cave := WGTowns.new(under, tables)
	var den: Vector2 = cave.hearth(0).at
	for one in [["digger", "dig"], ["gloomwing", "fly"], ["many_legged", ""]]:
		cave.natures = []
		var spots: Array[Vector2] = []
		for i in 3000:
			var spot := den + Vector2.from_angle(i * 2.4) * lerpf(150.0, 1400.0, i / 3000.0) / m
			if cave._stands("deep", spot) and i % 5 == 0:
				spots.append(spot)
		var before: Array = spots.map(func(g): return cave.trip(0, den, g))
		cave.natures = [kind.call(one[0], [], "deep")]
		var quicker := 0
		var used := 0
		var through := true
		for i in spots.size():
			var way := cave.trip(0, den, spots[i])
			quicker += int(way.long < before[i].long * 0.95)
			used += int(way.how == one[1])
			if one[1] == "fly" and way.how == "fly":
				for k in range(1, way.path.size() - 2):
					through = through and cave._straight("deep+air", way.path[k], way.path[k + 1])
		print("%s in the caves: %d of %d ways shorter, %d by %s" % [one[0], quicker, spots.size(), used, one[1]])
		ok(used > 0 and through, "a %s gets around the caves in its own way" % one[0])

	# Flying: long trips only, up and down again, and faster.
	set_nature.call(kind.call("winged"))
	var near := goals[0]
	for g in goals:
		if g.distance_to(home) * m > 700.0:
			near = g
			break
	ok(t.trip(me, home, home + Vector2(20.0 / m, 0)).how == "", "nobody flies across the yard")
	var town := t.towns[me]
	var v: Dictionary = town.folk[0]
	v.at = home
	t._send(town, v, near)
	ok(v.goes == "fly" and v.path.size() == 1, "a long trip is flown straight")
	var top := 0.0
	var from_clock := t.clock
	while not v.path.is_empty() and t.clock < 300.0:
		t.pass_time(WGTowns.STEP)
		top = maxf(top, t.height_of(v))
	var took := t.clock - from_clock
	ok(top == 1.0, "it goes all the way up")
	ok(v.at.is_equal_approx(near) and t.height_of(v) < 0.35, "and comes down where it wanted to go (%.2f)" % t.height_of(v))
	ok(took < near.distance_to(home) * m / float(t.rules.walk) * 0.65, "it takes much less time than walking (%.0f s)" % took)
	t.pass_time(2.0)
	ok(not v.has("high"), "then it stands on the ground")

	# Work goes on across the water, and is saved.
	t.pass_time(40.0)
	var again := WGTowns.from_dict(t.to_dict(), w, tables)
	again.natures = t.natures
	WGArmies.new(again, tables, WGBogarite.new(w, tables))
	t.pass_time(20.0)
	again.pass_time(20.0)
	ok(t.to_dict().towns[me].folk.hash() == again.to_dict().towns[me].folk.hash(), "saved towns fly on the same way")

	# Carrying.
	set_nature.call(kind.call("four_legged"))
	var load := t._armful(town)
	ok(load == 15, "a four-legged creature carries half as much again (%d)" % load)

	# Battles.
	for one in [[["too_much_porridge"], 1], [["pocket_edition"], -1]]:
		set_nature.call(kind.call("four_legged", one[0]))
		var army: Dictionary = a.armies(me)[0] if not a.armies(me).is_empty() else {}
		if army.is_empty():
			continue
		army.chief = town.folk[1].who
		army.cards = [{"id": 991, "kind": "clubs", "done": 1.0, "left": 1.0}]
		var set_up := a.setup_of({"type": "kingdom", "seed": 1, "at": home, "sides": [{"player": me, "army": army.id}]})
		var boon: Dictionary = set_up.sides[0].gangs[0].boon
		ok(signf(boon.hit - 1.0) == one[1] and signf(boon.health - 1.0) == one[1], "%s counts in battle (%s)" % [one[0][0], boon])
		army.cards = []


func people() -> void:
	var tables := WGTables.load_default()
	var c := WGCreatures.new(null, tables)
	var list: Array[Dictionary] = [{}]
	for id: String in c.bodies:
		for home in ["land", "sea"]:
			list.append(c.make(id, [], home))
	# Every card on some body, and all of its slots filled.
	var bodies: Array = c.bodies.keys()
	for id: String in c.cards:
		list.append(c.make(bodies[list.size() % bodies.size()], [id]))
	for i in 16:
		var some: Array = []
		for k in WGCreatures.SLOTS.size():
			var book := c.book(WGCreatures.SLOTS[k])
			if not book.is_empty():
				some.append(book[int(WGHash.unit(3, i, k) * book.size())])
		list.append(c.make(bodies[i % bodies.size()], some, "land", {"head": 1.6, "legs": 0.6} if i % 2 else {"neck": 1.6, "tail": 1.6}))
	var worst := 0
	for spec in list:
		var p := WGPeople.new(spec)
		# The coarse body only, or this would take minutes.
		p._made.far = p._sculpted(WGPeople.COARSE) if spec else WGTownMeshes.goblin(WGPeople.COARSE)
		var what: String = spec.get("name", "Goblin")
		_check_model(p._made.far, what)
		var box := AABB(p._made.far[Mesh.ARRAY_VERTEX][0], Vector3.ZERO)
		for v in p._made.far[Mesh.ARRAY_VERTEX]:
			box = box.expand(v)
		ok(box.size[box.size.max_axis_index()] < 4.0 and box.size.y > 0.2 and p.tall > 0.3, "%s is about as large as a villager (%s)" % [what, box.size])
		worst = maxi(worst, p._made.far[Mesh.ARRAY_VERTEX].size() / 3)
		var gear := {"band": WGTownMeshes.headband(p), "sledge": WGTownMeshes.sledge(p)}
		for good in WGPeople.GOODS:
			gear[good] = WGTownMeshes.bundle(good, p)
		for kind in WGPeople.GEAR:
			gear[kind] = WGBattleMeshes.gear(kind, p)
		var close := box.grow(0.75)
		for key: String in gear:
			var points: PackedVector3Array = gear[key][Mesh.ARRAY_VERTEX]
			var fits := points.size() > 50
			for v in points:
				fits = fits and v.is_finite() and (key in ["sledge", "sledges"] or close.has_point(v))
			ok(fits, "%s fits %s" % [key, what])
	print("largest model for the distance: %d triangles" % worst)
	ok(worst < 12000, "crowds stay cheap")

	# In a town.
	var w := build({"world_seed": 5, "player_count": 4}, tables)
	var made := WGCreatures.new(w, tables)
	made.choose_for(0)
	made.choose_for(1)
	var show := WGTowns3D.new()
	root.add_child(show)
	show.world = w
	show.creatures = made
	show.towns = WGTowns.new(w, tables)
	ok(show.people(0).spec.key == made.creature(0).key and show.people(1).spec.key == made.creature(1).key, "every nation looks like its creature")
	ok(show.people(2).spec.is_empty() and show.people(2) == show.people(3), "whoever made none has goblins, and shares them")
	while not range(4).all(func(i): return show.people(i).ready):
		await process_frame
	ok(show.people(0).near != null and show.people(0).meshes.has("gear_drums"), "all models get made")
	var rebels := show.towns.add_rebels(1, show.towns.hearth(1).at + Vector2(9, 9), tables.commander.rebels)
	ok(show.people(rebels.player) == show.people(1), "rebels look like those they left")
	var before := show.people(0)
	made.reset(0)
	show.dress_up()
	ok(show.people(0) != before and show.people(0).spec.is_empty(), "a creature that is taken back is gone from the town")
	show.queue_free()
	await process_frame


## Bodies, creature cards, wild herds and the screen where a nation makes its creature.
func creatures() -> void:
	var tables := WGTables.load_default()
	ok(tables.errors.is_empty(), "creature tables are valid")
	var bad := "\n".join(WGTables.load_from(["res://tests/broken_tables"]).errors)
	for word in ["wheels", "nope", "cheese", "land, sea, cave", "herd", "slot", "\"do\"", "part must", "draw"]:
		ok(bad.contains(word), "a broken creature table is reported (%s)" % word)
	var w := build({"world_seed": 5, "sea_player_count": 2})
	var before := digest(w)
	var c := WGCreatures.new(w, tables)
	ok(digest(w) == before, "animals leave the world itself alone")
	# Every body and animal, and every card on every body, gives a proper shape.
	var slow := 0
	for base: String in c.bodies.keys() + c.animals.keys():
		for home in ["land", "sea"]:
			var t := Time.get_ticks_msec()
			_check_model(WGCreatureMesh.arrays(c.make(base, [], home), 24), "%s on %s" % [base, home])
			slow = maxi(slow, Time.get_ticks_msec() - t)
	for id: String in c.cards:
		var plain := {}
		for base: String in c.bodies:
			if c.is_free(id):
				continue
			var made := c.make(base, [id])
			plain = c.make(base, [])
			ok(made.name != plain.name and (made.shape != plain.shape or made.paint != plain.paint or made.parts != plain.parts
					or made.traits != plain.traits or made.herd != plain.herd), "%s changes a %s" % [id, base])
			_check_model(WGCreatureMesh.arrays(made, 15), "%s with %s" % [base, id])
	print("slowest animal model: %d ms" % slow)
	# The crab and lobster people of the sea.
	var brute := c.make("claw_brute", [], "sea")
	ok(c.spawn_of("claw_brute") == "sea" and brute.moves.has("sea") and WGCity.habit_of("claw_brute", [], tables.habits) == "canal", "claw brutes live in the sea")
	var reach := func(made: Dictionary) -> Vector2:
		var out := Vector2.ZERO
		for v: Vector3 in WGCreatureMesh.arrays(made, 24)[Mesh.ARRAY_VERTEX]:
			if v.x > 0.0:
				out.x = maxf(out.x, -v.z)
			else:
				out.y = maxf(out.y, -v.z)
		return out
	var plain_reach: Vector2 = reach.call(brute)
	var great_reach: Vector2 = reach.call(c.make("claw_brute", ["miners_hands"], "sea"))
	ok(absf(plain_reach.x - plain_reach.y) > 0.01, "their two claws are not the same %s" % plain_reach)
	ok(great_reach.x > plain_reach.x and great_reach.y > plain_reach.y, "great pincers make their claws larger %s" % great_reach)
	var sea_bodies := {}
	for i in 200:
		c._seed = i
		sea_bodies[c.body_for(1, ["sea"])] = true
	c._seed = w.final_seed
	ok(sea_bodies.has("claw_brute") and not sea_bodies.has("winged"), "nations that run themselves play them too")
	# Any mix a player can end up with.
	for i in 60:
		var played: Array = []
		for slot in WGCreatures.SLOTS:
			var fits := c.cards.keys().filter(func(id): return c.cards[id].slot == slot)
			if WGHash.unit(61, i, slot.hash()) < 0.6:
				played.append(fits[int(WGHash.unit(62, i, slot.hash()) * fits.size())])
		var ids: Array = c.bodies.keys() + c.animals.keys()
		_check_model(WGCreatureMesh.arrays(c.make(ids[i % ids.size()], played), 15), "mix %d" % i)
	# Drawing and playing.
	for id: String in c.bodies:
		ok(c.choose_body(0, id) and c.nations[0].hand.size() == c.draws_of(id), "%s draws %d cards" % [id, c.draws_of(id)])
		var hand: Array = c.nations[0].hand.duplicate()
		c.choose_body(0, id)
		ok(hand == c.nations[0].hand, "choosing %s again draws the same hand" % id)
		var copies := {}
		for card in hand:
			copies[card] = copies.get(card, 0) + 1
			ok(copies[card] <= int(c.cards[card].get("copies", 1)), "no card is drawn too often")
	ok(c.draws_of("four_legged") == 7 and c.plays_of("four_legged") == 3 and c.draws_of("winged") < 7 and c.draws_of("serpent") > 7, "bodies draw different hands, 7 is the standard")
	ok(not c.finish(0), "a creature needs its cards before it is let go")
	var refused := 0
	for id in c.nations[0].hand.duplicate():
		var reason := c.refusal(0, id)
		refused += int(reason != "")
		ok(c.play(0, id) == (reason == ""), "a card is played unless there is a reason against it")
	ok(c.nations[0].cards.size() >= 3 and c.filled(0) <= c.room(0) and (c.plays_left(0) == 0 or c.nations[0].hand.all(func(id): return c.refusal(0, id) != "")), "cards are played until nothing fits")
	var first: String = c.nations[0].cards[0]
	ok(c.take_back(0, first) and c.nations[0].hand.has(first) and c.play(0, first), "a card can be taken back and played again")
	ok(c.finish(0) and c.nations[0].hand.is_empty() and not c.choose_body(0, "winged") and not c.take_back(0, first), "a finished creature stays as it is")
	for i in c.nations.size():
		c.choose_for(i)
		ok(c.nations[i].done and c.filled(i) >= mini(c.plays_of(c.nations[i].body), 3) and c.filled(i) <= c.room(i), "nation %d chooses by itself" % (i + 1))
		if i > 0:
			ok(c.creature(i).moves.has(w.starts[i].home), "its creature can live at home")
	ok(c.choose_body(-1, "tar_toad") and c.practice.hand.size() == 7 and c.nations.size() == w.starts.size(), "practice starts from an animal")
	# Herds.
	var again := WGCreatures.new(w, tables)
	ok(c.herds == again.herds and c.herds.size() > w.resources.size() * 0.5, "herds are the same every time (%d for %d markers)" % [c.herds.size(), w.resources.size()])
	var lost := 0
	var homes_seen := {}
	for h in c.herds:
		var r: Dictionary = w.resources[h.near]
		var a: Dictionary = c.animals[h.animal]
		homes_seen[h.home] = true
		if WGCreatures.home_at(w, h.layer, Vector2i(h.cell)) != h.home or not a.home.has(h.home) or not a.near.has(r.id) or h.layer != r.layer \
				or Vector2(r.pos).distance_to(h.cell) * w.cell_meters() > 160.0 or h.count < a.herd[0] or h.count > a.herd[1]:
			lost += 1
	ok(lost == 0 and homes_seen.size() == 4, "every herd lives by its resource, on land, at sea and in caves (%d lost)" % lost)
	var alone := {}
	for r in w.resources:
		var home := WGCreatures.home_at(w, r.layer, r.pos)
		if home != "" and c._roll_animal(r.id, home, 1) == "":
			alone["%s in %s" % [r.id, home]] = true
	ok(alone.is_empty(), "every resource has an animal (none for %s)" % ", ".join(alone.keys()))
	var own := c.own_herds(w)
	ok(own.size() == w.starts.size() and own.all(func(h): return Vector2(w.starts[h.player].pos).distance_to(h.cell) * w.cell_meters() < 200.0), "each nation's creatures live beside its home")
	# Files.
	w.creatures = c.to_dict()
	var path := "user://test_creatures.bgw"
	ok(w.save(path) == OK, "a world with creatures saves")
	var back := WGWorld.load_file(path)
	DirAccess.remove_absolute(path)
	ok(WGCreatures.from_dict(back.creatures, back, tables).nations == c.nations, "creatures come back from a file")
	var odd: Dictionary = c.to_dict()
	odd.nations[0].cards = ["gone"]
	# Practice: any card from the book, one for each part, pulled into shape and set loose.
	var in_book := 0
	for slot in WGCreatures.SLOTS:
		in_book += c.book(slot).size()
		ok(c.book(slot).size() >= 4, "the book has a page for %s" % slot)
	ok(in_book == c.cards.keys().filter(func(id): return not c.is_free(id)).size(), "every card that changes something is in the book")
	c.reset(-1)
	c.take("stilts")
	ok(c.practice.cards.is_empty(), "no cards without a body")
	c.choose_body(-1, "four_legged")
	for slot in WGCreatures.SLOTS:
		for id in c.book(slot).slice(0, 2):
			c.take(id)
	ok(c.practice.cards.size() == 8, "a card takes the place of the one before it (%d)" % c.practice.cards.size())
	for base: String in c.bodies.keys() + c.animals.keys():
		var plain := c.make(base, [])
		for size in [0.6, 1.6]:
			var pulled := {}
			for what in WGCreatures.PULLS:
				pulled[what] = size
			var made := c.make(base, [], "land", pulled)
			_check_model(WGCreatureMesh.arrays(made, 15), "%s pulled to %.1f" % [base, size])
			ok(made.traits == plain.traits and made.key != plain.key, "pulling a %s only changes its looks" % base)
		var spots := WGCreatureMesh.spots(plain)
		var box := WGCreatureMesh.build(plain, 34).get_aabb().grow(0.12)
		for key in spots:
			ok(spots[key].is_finite() and (key == "wings" or box.has_point(spots[key])), "%s has its %s where it is" % [base, key])
	c.pull(-1, "neck", 9.0)
	ok(is_equal_approx(c.practice.pulled.neck, 1.6), "a neck only gets so long")
	c.pull(-1, "neck", 1.01)
	ok(c.practice.pulled.is_empty(), "and can be put right")
	c.pull(-1, "tail", 1.4)
	var start := Vector2(w.starts.filter(func(s): return s.home == "land")[0].pos) + Vector2(0.5, 0.5)
	var spawned := c.spawn(w, -1, start)
	ok(not spawned.is_empty() and spawned.count > 0 and c.spawn(w, -1, start, 1).count == 1 and c.spawned.size() == 2, "practice creatures are set loose")
	ok(c.spawned[0].id != c.spawned[1].id and c.kind_of(c.spawned_herds()[0]).key == c.creature(-1).key, "they look like the one on the table")
	ok(c.spawn(w, -1, Vector2(0, 0)).is_empty(), "but not off the map")
	for seed_now in 30:
		c.surprise(seed_now)
		_check_model(WGCreatureMesh.arrays(c.creature(-1), 15), "surprise %d" % seed_now)
	ok(c.give(1) and c.nations[1].done and c.creature(1).cards == c.practice.cards, "a nation can have the practice creature")
	w.creatures = c.to_dict()
	w.save(path)
	back = WGWorld.load_file(path)
	DirAccess.remove_absolute(path)
	var kept := WGCreatures.from_dict(back.creatures, back, tables)
	ok(str(kept.spawned) == str(c.spawned) and kept.nations == c.nations, "they come back from a file")
	ok(WGCreatures.from_dict({"nations": []}, w, tables).spawned.is_empty(), "a world from before the book opens")
	ok(WGCreatures.from_dict(odd, w, tables).nations[0].body == "", "a card that left the tables does no harm")


func _check_model(made: Array, what: String) -> void:
	var points: PackedVector3Array = made[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = made[Mesh.ARRAY_NORMAL]
	var sound: bool = points.size() > 900 and points.size() % 3 == 0 and normals.size() == points.size() \
			and made[Mesh.ARRAY_COLOR].size() == points.size() and made[Mesh.ARRAY_TEX_UV].size() == points.size()
	var box := AABB(points[0], Vector3.ZERO)
	for i in points.size():
		sound = sound and points[i].is_finite() and normals[i].is_finite()
		box = box.expand(points[i])
	ok(sound and box.size.length() < 12.0 and box.position.y > -0.5, "model of %s is sound" % what)


## Herds and the making of a creature in the World tab.
func creature_screen() -> void:
	# Without a window the screen would be too small to touch anything.
	root.size = Vector2i(1280, 720)
	var ui: Control = load("res://addons/world_generator/ui/world_preview.tscn").instantiate()
	ui._config.size = 512
	root.add_child(ui)
	ui._build.pressed.emit()
	while ui.world == null or ui._thread.is_started() or ui._space.terrain.relief == null:
		await process_frame
	var space: WGView3D = ui._space
	ui._show_creatures.button_pressed = true
	ok(ui._creature_tools.visible and not ui._creature_tools._make.disabled, "the creature row opens")
	var herd: Dictionary
	for h in ui._creatures.herds:
		if h.home == "land":
			herd = h
			break
	space.look_at_cell(herd.cell, 120.0, true)
	# The models are made on a thread, and frames without a window can be very short, so this counts time.
	var patience := Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < patience:
		await process_frame
		space.wake()
		if not space.herds._awake.is_empty() and space.herds._wanted == "":
			break
	ok(space.herds.moving and not space.herds._filled.is_empty(), "animals close by move")
	var drawn := func() -> int:
		var sum := 0
		for key in space.herds._kinds:
			for m in ["near", "far"]:
				sum += maxi(space.herds._kinds[key][m].multimesh.visible_instance_count, 0)
		return sum
	space.herds.refresh(true)
	var many: int = drawn.call()
	for i in 40:
		space.herds.clock += 0.02
		space.herds.refresh(true)
	ok(drawn.call() == many and many > 0, "the number of animals drawn stays the same (%d, then %d)" % [many, drawn.call()])
	ui._describe(Vector2i(herd.cell))
	ok(ui._hover.text.contains(ui._creatures.animals[herd.animal].name), "the line below names the animal")
	var a := space.herds.stroll(herd, 0, WGHerds.WAYS.graze, 1.0)
	var worst := 0.0
	for i in 2000:
		space.herds.clock += 0.05
		var b := space.herds.stroll(herd, 0, WGHerds.WAYS.graze, 1.0)
		worst = maxf(worst, a.at.distance_to(b.at))
		a = b
	ok(worst < 1.0, "animals walk without jumps (%.2f m at most)" % worst)
	# After leafing through the animals in practice, a nation still sees the bodies.
	ui._creature_tools._practice.pressed.emit()
	await process_frame
	ui._creature_hud.press("more")
	# Through the book, by hand, and out onto the map.
	var table: WGCreatureHud = ui._creature_hud
	table.press("body", "furrow_hen")
	table.press("page", "head")
	table.press("hand", "sunken_lamp")
	table.press("page", "tail")
	table.press("hand", "vain_fan")
	ok(ui._creatures.practice.cards == ["sunken_lamp", "vain_fan"], "cards come from the book")
	patience = Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < patience:
		await process_frame
		if table.settled():
			break
	var touch := func(from: Vector2, to: Vector2) -> void:
		for step in 3:
			var e: InputEventMouse = InputEventMouseMotion.new() if step == 1 else InputEventMouseButton.new()
			if step != 1:
				e.button_index = MOUSE_BUTTON_LEFT
				e.pressed = step == 0
			e.position = from if step == 0 else to
			table._gui_input(e)
	var pins := table._handles()
	touch.call(pins.legs, pins.legs + Vector2(0, 60))
	ok(ui._creatures.practice.pulled.get("legs", 1.0) > 1.1, "legs can be pulled")
	pins = table._handles()
	touch.call(pins.tail, pins.tail)
	ok(table._say_left > 0.0 and ui._creatures.lines.poke_tail.has(table._saying), "it complains when poked")
	table.press("go")
	for i in 3:
		await process_frame
	ok(not table.visible and ui._creature_tools._placing and space.aiming, "it waits to be set down")
	space.look_at_cell(herd.cell, 200.0, true)
	for i in 5:
		await process_frame
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = space.to_screen(herd.cell)
	ui._creature_tools._on_view_input(press)
	ui._creature_tools._on_view_input(press)
	ok(ui._creatures.spawned.size() == 2 and space.herds.herds.any(func(h): return h.has("base")), "a click sets a herd down, and another click one more")
	ui._creature_tools._set_placing(false)
	ok(not space.aiming, "and then the mouse is free again")
	ui._creature_tools._clear.pressed.emit()
	ok(ui._creatures.spawned.is_empty() and not space.herds.herds.any(func(h): return h.has("base")), "they can be taken off the map")
	# A whole choice through the screen.
	ui._creature_tools._make.pressed.emit()
	var hud: WGCreatureHud = ui._creature_hud
	await process_frame
	ok(hud.visible, "the creature screen opens")
	ok(hud._choices().slice(hud._bodies_from, hud._bodies_from + 6).size() == 6, "it shows all six bodies")
	hud.press("body", "many_legged")
	for id in ui._creatures.nations[0].hand.duplicate():
		if ui._creatures.refusal(0, id) == "":
			hud.press("hand", id)
	for i in 600:
		await process_frame
		if hud.settled():
			break
	ok(hud.settled() and hud._multi.mesh != null, "the creature is sculpted")
	hud.press("go")
	for i in 3:
		await process_frame
	ok(not hud.visible and ui._creatures.nations[0].done and space.herds.herds.any(func(h): return h.animal == ""), "it is let loose on the map")
	var kept: Array = ui._creatures.nations.duplicate(true)
	ui._build.pressed.emit()
	await process_frame
	while ui._thread.is_started():
		await process_frame
	ok(ui._creatures.nations == kept, "generating the same world again keeps the creatures")
	ui.queue_free()
	await process_frame


func giants() -> void:
	var tables := WGTables.load_default()
	ok(tables.errors.is_empty() and tables.giants.size() >= 9, "the giants' tables are valid")
	ok(is_equal_approx(WGVisitors.growth(100.0), 1.0) and is_equal_approx(WGVisitors.growth(1e6), WGVisitors.MOST),
			"they stop growing when the view is far away")
	var bad := "\n".join(WGTables.load_from(["res://tests/broken_tables"]).errors)
	for word in ["via must", "home must be one of", "Giant \"g1\": unknown body", "stay_stops"]:
		ok(bad.contains(word), "a broken giant is reported (%s)" % word)
	var shapes := WGCreatures.new(null, tables)
	for s in [5, 77, 912]:
		var w := build({"world_seed": s, "sea_player_count": 2})
		var before := digest(w)
		var g := WGGiants.new(w, tables)
		for id: String in g.kinds:
			if s == 5:
				_check_model(WGCreatureMesh.arrays(shapes.make(id, []), 30), id)
			var t := Time.get_ticks_msec()
			var v := g.call_one(id)
			t = Time.get_ticks_msec() - t
			ok(not v.is_empty() and t < 400, "seed %d: %s finds a way (%d ms)" % [s, id, t])
			if v.is_empty():
				continue
			ok(g.call_one(id) == v and g.visits.size() == 1, "there is only one %s" % id)
			_check_visit(w, g, v)
			g.visits.clear()
		ok(digest(w) == before, "giants leave the world itself alone")
	# By themselves, and the same for every player.
	var w := build({"world_seed": 5})
	var a := WGGiants.new(w, tables)
	var b := WGGiants.new(w, tables)
	var log_a: Array = []
	var most := [0]
	a.arrived.connect(func(v): log_a.append([v.giant, roundi(a.clock)]))
	a.left.connect(func(v): log_a.append([v.giant, "left"]))
	for i in 14400:
		a.pass_time(0.5)
		b.pass_time(0.5)
		most[0] = maxi(most[0], a.visits.size())
	ok(log_a.filter(func(l): return l[1] is String).size() > 5 and most[0] <= int(a.rules.most_at_once), "giants come and go for two hours, %d at most (%d times)" % [most[0], log_a.size()])
	ok(str(a.to_dict()) == str(b.to_dict()), "the same giants come for everybody")
	if a.visits.is_empty():
		a.call_one()
	var v: Dictionary = a.visits[0]
	a.send_off(v)
	a.pass_time(WGGiants.RISE + 0.1)
	ok(not a.visits.has(v), "a giant can be sent away")
	a.call_one()
	w.giants = a.to_dict()
	w.save("user://test_giants.bgw")
	var back := WGWorld.load_file("user://test_giants.bgw")
	DirAccess.remove_absolute("user://test_giants.bgw")
	ok(str(WGGiants.from_dict(back.giants, back, tables).to_dict()) == str(a.to_dict()), "giants come back from a file")
	ok(WGGiants.from_dict({}, w, tables).untouched(), "a world from before the giants opens")
	a.come = false
	a.visits.clear()
	for i in 2000:
		a.pass_time(1.0)
	ok(a.visits.is_empty(), "they stay away when told to")
	# A map without anything they need does no harm.
	var dry := build({"world_seed": 5, "land_amount": 0.85, "entrance_count": 0, "underground_layers": 0})
	var d := WGGiants.new(dry, tables)
	for id in d.kinds:
		d.call_one(id)
	ok(true, "giants cope with a map without caves (%d of %d come)" % [d.visits.size(), d.kinds.size()])


## Follows a visit from its first to its last second.
func _check_visit(w: WGWorld, g: WGGiants, v: Dictionary) -> void:
	var kind: Dictionary = g.kinds[v.giant]
	var cell := w.cell_meters()
	var first := g.whereabouts(v, v.begun)
	var last := g.whereabouts(v, v.ends)
	ok(first.sunk > 0.99 and last.sunk > 0.99 and first.at.distance_to(v.path[0]) < 0.1 and last.at.distance_to(v.path[-1]) < 0.5, "%s comes and leaves out of sight" % v.giant)
	var old := first
	var jump := 0.0
	var spin := 0.0
	var dry := 0
	var near := INF
	var steps := 0
	var t: float = v.begun
	while t < v.ends:
		t += 0.5
		var now := g.whereabouts(v, t)
		jump = maxf(jump, now.at.distance_to(old.at) * cell)
		spin = maxf(spin, absf(angle_difference(now.yaw, old.yaw)))
		old = now
		steps += 1
		var i := w.index(Vector2i(now.at).clampi(0, w.size - 1))
		if kind.home == "sea" and w.water[i] != WGWorld.Water.OCEAN:
			dry += 1
		if kind.home == "land":
			for s in w.starts:
				near = minf(near, Vector2(s.pos).distance_to(now.at) * cell)
	ok(jump < kind.speed * 0.5 * 1.3 + 0.5, "%s moves without jumps (%.1f m in half a second)" % [v.giant, jump])
	ok(spin < 0.7, "%s doesn't spin round (%.2f at most)" % [v.giant, spin])
	ok(dry < steps * 0.04, "%s stays in the sea (%d of %d outside)" % [v.giant, dry, steps])
	ok(near > 150.0, "%s keeps away from home bases (%.0f m)" % [v.giant, near])
	var minutes: float = (v.ends - v.begun) / 60.0
	ok(minutes > 1.0 and minutes < 40.0, "%s stays for a while (%.1f minutes)" % [v.giant, minutes])


func dragon() -> void:
	var tables := WGTables.load_default()
	var bad := "\n".join(WGTables.load_from(["res://tests/broken_tables"]).errors)
	for word in ["Dragon: lines", "Dragon: think_seconds"]:
		ok(bad.contains(word), "a broken dragon is reported (%s)" % word)
	for s in [5, 77]:
		var w := build({"world_seed": s})
		var far := INF
		var at := WGDragon.new(w, tables, WGBogarite.new(w, tables)).lair
		for start in w.starts:
			far = minf(far, Vector2(start.pos).distance_to(at) * w.cell_meters())
		ok(w.water[w.index(Vector2i(at))] == WGWorld.Water.NONE and far > 1200.0, "seed %d: the lair is on dry land, away from everybody (%.0f m)" % [s, far])
	var w := build({"world_seed": 5})
	var power := WGBogarite.new(w, tables)
	var d := WGDragon.new(w, tables, power)
	_check_model(WGCreatureMesh.arrays(WGCreatures.new(null, tables).make("dragon", []), 30), "the dragon")
	# Every situation has a line, and every answer does something.
	for kind in Array(WGDragon.MOODS) + ["greet", "greet_again", "gift", "no_gift", "demand", "pay", "refuse", "ignore", "pact", "alliance", "not_yet", "taken", "tired",
			"favour", "asked_raid", "insult", "broken", "raid", "offer_pact", "offer_alliance"]:
		ok(d._line(kind, 0) != "", "the dragon has words for \"%s\"" % kind)
	var stock := power.nations[0]
	stock.spheres = 0
	stock.power = 0.0
	var liked: float = d.nations[0].attitude
	d.act(0, "gift_sphere")
	ok(d.nations[0].attitude == liked and d.hoard.spheres == 3, "an empty hand is no gift")
	d.act(0, "ask_pact")
	ok(d.nations[0].treaty == "", "strangers get no pact")
	stock.spheres = 6
	d.act(0, "gift_sphere")
	d.act(0, "gift_sphere")
	ok(stock.spheres == 4 and d.hoard.spheres == 5 and d.nations[0].attitude > liked + 40.0, "gifts go on the pile and are liked")
	d.act(0, "ask_pact")
	ok(d.nations[0].treaty == "pact", "a friend gets a pact")
	d.act(0, "gift_sphere")
	d.act(0, "gift_sphere")
	d.act(0, "ask_alliance")
	ok(d.nations[0].treaty == "alliance" and d.ally() == 0, "a good friend becomes its ally")
	d.nations[1].attitude = 90.0
	d.nations[1].treaty = "pact"
	d.act(1, "ask_alliance")
	ok(d.nations[1].treaty == "pact", "it has only one ally")
	var had: float = stock.power
	d.act(0, "ask_favour")
	ok(stock.power > had, "the ally may ask for power")
	d.pass_time(200.0)
	d.journey = {}
	d._next = INF
	power.nations[2].spheres = 2
	power.nations[2].power = 500.0
	var raids: Array = []
	d.raided.connect(func(p, loot): raids.append([p, loot]))
	d.act(0, "raid_2")
	ok(d.journey.get("player", -1) == 2, "the ally may send it to somebody")
	var place := d.whereabouts()
	var jump := 0.0
	var burnt := 0.0
	var ahead := 1.0
	var spin := 0.0
	for i in 4000:
		d.pass_time(0.1)
		if d.journey.is_empty():
			break
		var now := d.whereabouts()
		var way: Vector2 = now.at - place.at
		if way.length() > 0.01:
			ahead = minf(ahead, way.normalized().dot(Vector2(-sin(now.yaw), -cos(now.yaw))))
		spin = maxf(spin, absf(angle_difference(place.yaw, now.yaw)))
		jump = maxf(jump, now.at.distance_to(place.at) * w.cell_meters())
		burnt = maxf(burnt, now.breath)
		place = now
	ok(raids.size() == 1 and raids[0][0] == 2 and power.nations[2].spheres == 1 and power.nations[2].power < 500.0, "a raid takes spheres and power")
	ok(d.journey.is_empty() and burnt > 0.9 and jump < 60.0 and place.at.distance_to(d.lair) * w.cell_meters() < 60.0, "it flies there, burns and comes home without jumps (%.0f m at most)" % jump)
	ok(ahead > 0.99, "it looks where it flies, all the way (%.2f at worst, 1 is straight ahead)" % ahead)
	ok(spin < 0.25, "it turns without snapping round (%.2f at most in a tenth of a second)" % spin)
	d.act(0, "break")
	ok(d.nations[0].treaty == "" and d.nations[0].attitude < 45.0, "a broken alliance is remembered")
	# A bill.
	d._arrive(3, "demand")
	ok(not d.nations[3].demand.is_empty() and d.options(3)[0].id == "pay", "a bill can be paid")
	power.nations[3].spheres = 2
	power.nations[3].power = 500.0
	var before: float = d.nations[3].attitude
	d.act(3, "pay")
	ok(d.nations[3].demand.is_empty() and d.nations[3].attitude > before, "paying helps")
	d._arrive(3, "demand")
	before = d.nations[3].attitude
	d.pass_time(d.rules.demand_seconds + 1.0)
	ok(d.nations[3].demand.is_empty() and d.nations[3].attitude < before - 15.0, "not answering is taken badly")
	# Three hours by itself. Nobody may be left out, and the others answer for themselves.
	var a := WGDragon.new(w, tables, WGBogarite.new(w, tables))
	var b := WGDragon.new(w, tables, WGBogarite.new(w, tables))
	var seen := {"raid": 0, "demand": 0, "offer": 0}
	a.raided.connect(func(_p, _l): seen.raid += 1)
	a.demanded.connect(func(_p): seen.demand += 1)
	a.offered.connect(func(_p, _t): seen.offer += 1)
	for one in [a, b]:
		one.people.assign([0])
		for i in 21600:
			if i % 400 == 0:
				for n in one.bogarite.nations:
					n.power += 60.0
			if i % 2000 == 0:
				one.bogarite.nations[1 + i / 2000 % 5].spheres += 1
			one.pass_time(0.5)
	ok(seen.raid > 0 and seen.demand > 20, "it keeps busy: %s" % str(seen))
	ok(str(a.to_dict()) == str(b.to_dict()), "the same dragon for everybody")
	ok(a.nations.all(func(n): return absf(n.attitude) <= 100.0), "feelings stay in bounds")
	print("after three hours: ", a.nations.map(func(n): return "%d %s" % [n.attitude, n.treaty]))
	w.dragon = a.to_dict()
	w.save("user://test_dragon.bgw")
	var back := WGWorld.load_file("user://test_dragon.bgw")
	DirAccess.remove_absolute("user://test_dragon.bgw")
	var again := WGDragon.from_dict(back.dragon, back, tables, a.bogarite)
	ok(str(again.nations) == str(a.nations) and again.lair.distance_to(a.lair) < 0.01 and again.hoard == a.hoard, "it comes back from a file and forgets nothing")
	ok(WGDragon.from_dict({}, w, tables, power).untouched(), "a world from before the dragon opens")
	# Tables without a dragon.
	tables.dragon = {}
	var none := WGDragon.new(w, tables, power)
	none.pass_time(1000.0)
	ok(not none.exists() and none.journey.is_empty(), "no dragon, no trouble")


## Giants and the dragon in the World tab.
func visitor_screen() -> void:
	var ui: Control = load("res://addons/world_generator/ui/world_preview.tscn").instantiate()
	ui._config.size = 512
	root.add_child(ui)
	ui._build.pressed.emit()
	while ui.world == null or ui._thread.is_started() or ui._space.terrain.relief == null:
		await process_frame
	var space: WGView3D = ui._space
	var tools: WGVisitorTools = ui._visitor_tools
	ui._show_creatures.button_pressed = true
	ok(tools.visible and not tools._call.disabled and not tools._talk.disabled, "the row for giants opens")
	tools._which.select(1)
	tools._call.pressed.emit()
	var id: String = tools._which.get_item_metadata(1)
	for i in 1500:
		await process_frame
		if space.visitors._bodies.has(id) and i > 60:
			break
	ok(space.following == id and space.visitors.moving and space.visitors._bodies.has(id), "a called giant is drawn and followed")
	ui._giants.pass_time(60.0)
	for i in 120:
		await process_frame
	var spot := space.visitors.spot_of(id)
	ok(spot != Vector3.INF and Vector2(spot.x, spot.z).distance_to(space._focus) < 40.0, "the camera goes along")
	ui._describe(Vector2i(space.visitors.shown.filter(func(v): return v.key == id)[0].at))
	ok(ui._hover.text.begins_with(ui._giants.kinds[id].name), "the line below names it")
	space._drag(Vector2(100, 100), Vector2(120, 100))
	ok(space.following == "" and not tools._follow.button_pressed, "dragging the map lets go")
	tools._stir.pressed.emit()
	for i in 200:
		await process_frame
	ok(not ui._dragon.journey.is_empty() and space.following == "dragon", "the dragon flies out and is followed")
	# Talking stops the time.
	ui._bogarite.nations[0].spheres = 1
	tools._talk.pressed.emit()
	var hud: WGDragonHud = ui._dragon_hud
	for i in 900:
		await process_frame
		if hud.settled():
			break
	var clock: float = ui._dragon.clock
	var liked: float = ui._dragon.nations[0].attitude
	for i in 20:
		await process_frame
	ok(hud.visible and hud.settled() and ui._dragon.clock == clock, "the dragon listens, and the world waits")
	hud.press("say", "gift_sphere")
	ok(ui._dragon.nations[0].attitude > liked and ui._bogarite.nations[0].spheres == 0, "a sphere changes hands")
	hud.press("leave")
	await process_frame
	ok(not hud.visible, "and the talk ends")
	tools._lives.button_pressed = false
	var kept: String = str(ui._dragon.nations)
	ui._build.pressed.emit()
	await process_frame
	while ui._thread.is_started():
		await process_frame
	ok(str(ui._dragon.nations) == kept and not ui._giants.visits.is_empty(), "generating the same world again keeps the giants and the dragon's opinions")
	space.show_all(true)
	for i in 300:
		await process_frame
		if not space.is_processing():
			break
	ok(not space.is_processing(), "the view still rests when nothing close by moves")
	ui.queue_free()
	await process_frame


## Towns: work, goods, buildings, borders, supply lines and nations that run themselves.
func towns() -> void:
	var tables := WGTables.load_default()
	var w := build({"world_seed": 5}, tables)
	var t := WGTowns.new(w, tables)
	ok(t.towns.size() == w.starts.size() and t.untouched(), "every nation has a town, and nothing happened yet")
	ok(t.towns.all(func(n): return n.folk.size() == int(tables.town.folk) and n.buildings.size() == 1), "they start with a hearth and a few villagers")
	ok(not t.towns[0].auto and t.towns.slice(1).all(func(n): return n.auto), "the first nation waits for orders and the others run themselves")
	for n in t.towns:
		var home: String = n.home
		ok(t._stands(home, n.buildings[0].at) and n.buildings[0].at.distance_to(Vector2(w.starts[n.player].pos)) * w.cell_meters() < 400.0, "nation %d has its hearth close to its start" % n.player)
		ok(t.owner_at(n.buildings[0].at) == n.player, "nation %d owns its hearth" % n.player)

	# Work by hand.
	var heard: Array = []
	t.happened.connect(func(who, what, id): heard.append([who, what, id]))
	var me := t.towns[0]
	var hearth: Vector2 = me.buildings[0].at
	var bush := t._find_node(me, "food", hearth, 900.0)
	var tree := t._find_node(me, "wood", hearth, 900.0)
	ok(bush.x >= 0 and tree.x >= 0, "there is something to gather near the first town")
	var first: Dictionary = me.folk[0]
	ok(t.assign(0, first.id, {"node": tree}) == "" and first.job.do == "gather", "a villager takes work")
	ok(t.assign(0, first.id, {"node": Vector2i(1, 1)}) != "" and first.job.do == "gather", "bad orders are refused and change nothing")
	ok(t.assign(0, 9999, {"node": tree}) != "", "nobody can't work")
	var before: float = me.goods.wood
	t.pass_time(90.0)
	ok(me.goods.wood > before, "wood arrives at the hearth (%.0f)" % (me.goods.wood - before))
	var gone: int = t.node(tree).amount - t.node(tree).left
	ok(gone >= me.goods.wood - before and gone <= me.goods.wood - before + 10, "what arrives was taken from the trees")

	# Picking up and dropping.
	t.lift(0, first.id)
	var held: Vector2 = first.at
	t.pass_time(5.0)
	ok(first.at == held and first.phase == "held", "a lifted villager stays in the hand")
	t.let_go(0, first.id)
	ok(first.phase in ["go", "back"], "and goes on with its work after that")
	t.lift(0, first.id)
	var drop := t._beside(me, {"at": hearth, "radius": 60.0}, 3)
	ok(t.assign(0, first.id, {"node": bush, "from": drop}) == "" and first.at == drop and first.phase == "dizzy", "it is set down where the hand opens")
	var away := Vector2(w.starts[1].pos) + Vector2(0.5, 0.5)
	t.lift(0, first.id)
	t.assign(0, first.id, {"cell": away, "from": away})
	ok(first.at.distance_to(away) > 10.0, "a hand can't carry anybody over the border")
	t.assign(0, first.id, {"node": bush})

	# Building.
	me.goods = {"food": 400.0, "wood": 400.0, "stone": 400.0, "flint": 400.0, "hides": 400.0, "bone": 400.0}
	ok(t.build(0, "hearth", hearth) != "" and t.build(0, "nonsense", hearth) != "", "only known buildings go up")
	ok(t.build(0, "hut", hearth) != "", "not on top of another building")
	ok(t.build(0, "hut", away) != "", "not outside the border")
	ok(me.goods.wood == 400.0 and me.buildings.size() == 1, "a refusal costs nothing")
	var spot := t._choose_spot(me, "hut")
	ok(spot != Vector2.INF and t.build(0, "hut", spot) == "", "a hut goes up")
	ok(me.goods.wood == 400.0 - float(t.kinds.hut.cost.wood) and me.buildings[1].done == 0.0, "it costs its price and has to be built")
	ok(t.workers(0, me.buildings[1].id) == 1, "somebody comes to build it")
	var beds := t.beds(0)
	t.pass_time(120.0)
	ok(me.buildings[1].done == 1.0 and t.beds(0) > beds, "the hut is done and has beds")
	ok(heard.any(func(h): return h[0] == 0 and h[1] == "built"), "and somebody says so")
	ok(me.folk.size() > 6 and heard.any(func(h): return h[0] == 0 and h[1] == "born"), "beds and food bring more villagers")
	me.goods.wood = 0.0
	ok("wood" in t.lacks(0, "hut") and t.build(0, "hut", spot) != "", "too little wood is refused")

	# Supply lines.
	me.goods = {"food": 400.0, "wood": 400.0, "stone": 400.0, "flint": 400.0, "hides": 400.0, "bone": 400.0}
	var site := t._choose_spot(me, "camp")
	ok(t.build(0, "camp", site) == "", "a camp goes up")
	t.pass_time(120.0)
	var camp: Dictionary = me.buildings[2]
	ok(camp.done == 1.0 and t.supply_lines(0).size() == 1, "a finished camp has a supply line")
	var line: PackedVector2Array = t.supply_lines(0)[0].path
	ok(line.size() >= 2 and line[0].is_equal_approx(camp.at) and line[-1].is_equal_approx(hearth), "it leads from the camp to the hearth")
	for v: Dictionary in me.folk:
		t.assign(0, v.id, {"cell": t._beside(me, me.buildings[0], v.id)})
	t.pass_time(60.0)
	camp.store = {"stone": 100.0}
	var stone: float = me.goods.stone
	t.pass_time(30.0)
	ok(me.goods.stone == stone, "goods at a camp don't count until they are hauled")
	var hauler: Dictionary = me.folk[1]
	ok(t.assign(0, hauler.id, {"id": camp.id}) == "" and hauler.job.do == "haul", "a villager hauls")
	for i in 600:
		t.pass_time(0.2)
		if not hauler.load.is_empty():
			break
	ok(hauler.load.get("stone", 0.0) == float(tables.town.haul), "with a full sledge")
	t.pass_time(120.0)
	ok(is_equal_approx(me.goods.stone, stone + 100.0), "all of it arrives (%.0f)" % (me.goods.stone - stone))

	_check_rates(w, tables)

	# Hunger.
	me.goods.food = 0.0
	var many: int = me.folk.size()
	t.pass_time(20.0)
	ok(me.hungry and me.folk.size() == many and heard.any(func(h): return h[0] == 0 and h[1] == "hungry"), "without food nobody new comes, and they complain")

	# Saving in the middle of it all goes on in the same way.
	w.towns = t.to_dict()
	var path := "user://test_towns.bgw"
	ok(w.save(path) == OK, "a world with towns saves")
	var back := WGWorld.load_file(path)
	DirAccess.remove_absolute(path)
	var again := WGTowns.from_dict(back.towns, back, tables)
	w.towns = {}
	ok(again.towns.size() == t.towns.size() and again.clock == t.clock and again.towns[0].buildings.size() == me.buildings.size(), "towns come back from a file")
	var twin := WGTowns.from_dict(again.to_dict(), back, tables)
	again.pass_time(60.0)
	for i in 300:
		twin.pass_time(0.2)
	ok(absf(again.clock - twin.clock) < 0.5 and again.towns.map(func(n): return n.buildings.size()) == twin.towns.map(func(n): return n.buildings.size()), "and go on alike")
	ok(WGTowns.from_dict(back.towns, build({"world_seed": 5, "size": 256}, tables), tables).untouched(), "with another map size they start over")

	# Everybody for themselves, twice.
	var a := WGTowns.new(w, tables)
	var b := WGTowns.new(w, tables)
	for x: WGTowns in [a, b]:
		x.towns[0].auto = true
	var from := Time.get_ticks_msec()
	a.pass_time(480.0)
	var took := Time.get_ticks_msec() - from
	for i in 960:
		b.pass_time(0.5)
	ok(a.to_dict().towns.hash() == b.to_dict().towns.hash(), "the same time gives the same towns, in large or small steps")
	ok(took < 9600, "eight minutes of six towns pass in under ten seconds (%d ms)" % took)
	for n in a.towns:
		ok(n.folk.size() >= (14 if n.player == 0 else 8) and n.buildings.size() >= 6, "nation %d grows by itself (%d villagers, %d buildings)" % [n.player, n.folk.size(), n.buildings.size()])
		ok(GOODS_OK.call(n), "nation %d never owes goods" % n.player)
		ok(n.folk.all(func(v): return a._stands(n.home, v.at)), "nation %d keeps its villagers on the ground they live on" % n.player)
		var edge := a.border(n.player)
		ok(edge.size() > 10 and Array(edge).all(func(p): return a.owner_at(p) == n.player), "nation %d has a border around its own land" % n.player)
		for i in n.buildings.size():
			for k in i:
				var x: Dictionary = n.buildings[i]
				var y: Dictionary = n.buildings[k]
				if x.at.distance_to(y.at) * w.cell_meters() < float(a.kinds[x.kind].radius) + float(a.kinds[y.kind].radius):
					ok(false, "buildings of nation %d stand in each other" % n.player)

	# Without tables there are no towns, and nothing breaks.
	var none := WGTables.load_default()
	none.town = {}
	none.town_buildings.clear()
	var empty := WGTowns.new(w, none)
	empty.pass_time(5.0)
	ok(not empty.exists() and empty.towns.is_empty() and empty.untouched(), "a game can leave towns out")
	var bad := WGTables.load_from([WGTables.BUILT_IN, "res://tests/broken_tables"])
	ok(Array(bad.errors).any(func(e): return "Building \"t1\"" in e), "broken town tables are reported")

	# Models.
	for kind in a.kinds:
		var mesh := WGTownMeshes.building(kind)
		ok(mesh.get_faces().size() / 3 in range(100, 6000) and mesh.get_aabb().size.y > 5.0, "%s has a model" % kind)
	_check_model(WGTownMeshes.goblin(WGPeople.COARSE), "villager")


## The rates shown to the player against what the stock really does.
func _check_rates(w: WGWorld, tables: WGTables) -> void:
	var t := WGTowns.new(w, tables)
	var me := t.towns[0]
	var hearth: Vector2 = t.hearth(0).at
	me.goods = {"food": 5.0, "wood": 0.0, "stone": 0.0}
	var eats: float = me.folk.size() * float(tables.town.eat)
	var f := t.flow(0)
	ok(f.food.income == 0.0 and f.food.eaten == eats and f.food.net == -eats and f.wood.net == 0.0, "with nobody at work the town only eats")
	t.pass_time(30.0)
	ok(is_equal_approx(me.goods.food, 5.0 - eats * 0.5) or me.goods.food == 0.0, "and the stock shrinks by just that")
	me.goods.food = 1000.0
	ok(t.flow(0).food.born == 0.0, "without a free bed nobody new eats")
	var tree := t._find_node(me, "wood", hearth, 900.0)
	var stone := t._find_node(me, "stone", hearth, 1500.0)
	var bush := t._find_node(me, "food", hearth, 900.0)
	for i in 6:
		t.assign(0, me.folk[i].id, {"node": [tree, tree, bush, bush, bush, stone][i]})
	t.pass_time(150.0)
	# Loads come in lumps, so it takes some minutes to see the true pace.
	var before: Dictionary = me.goods.duplicate()
	var shown := {"food": 0.0, "wood": 0.0, "stone": 0.0}
	for i in 1500:
		f = t.flow(0)
		for good in WGTowns.GOODS:
			shown[good] += f[good].net / 300.0
		t.pass_time(0.2)
	for good in WGTowns.GOODS:
		var real: float = me.goods[good] - before[good]
		ok(absf(real - shown[good]) <= 20.0 + absf(real) * 0.05, "%s changes as shown (%.0f, shown %.0f)" % [good, real, shown[good]])
	ok(f.wood.income > 0.0 and f.stone.income > 0.0, "wood and stone come in")
	# Another job, and the old rate is gone at once.
	for v: Dictionary in me.folk:
		if v.job.get("node", Vector2i(-1, -1)) == tree or v.load.has("wood"):
			t.assign(0, v.id, {"cell": t._beside(me, me.buildings[0], v.id)})
	ok(t.flow(0).wood.income == 0.0, "whoever stops brings nothing")
	# A camp takes goods without the hearth getting any, until somebody hauls.
	var camp := t._add_building(me, "camp", t._beside(me, {"at": Vector2(stone) + Vector2(0.5, 0.5), "radius": 30.0}, 1), 1.0)
	t.pass_time(150.0)
	var digger: Dictionary = me.folk[5]
	ok(camp.store.get("stone", 0.0) > 0.0 and t.flow(0).stone.income == 0.0 and t.flow(0).stone.camps == camp.store.stone, "what lies at a camp is not income")
	ok(t.brings(digger, false).get("stone", 0.0) > 0.0 and t.brings(digger).is_empty(), "but its gatherer still has a pace")
	t.assign(0, me.folk[0].id, {"id": camp.id})
	t.pass_time(200.0)
	ok(t.flow(0).stone.income > 0.0, "with a hauler it is")
	# A bed, and somebody new to fill it.
	t._add_building(me, "hut", hearth, 1.0)
	f = t.flow(0)
	ok(is_equal_approx(f.food.born, float(tables.town.birth_food) * 60.0 / float(tables.town.birth_seconds)), "a new goblin on its way takes food")
	# Saved, and from a file that knows no rates.
	var back := WGTowns.from_dict(t.to_dict(), w, tables)
	ok(back.flow(0) == t.flow(0), "the rates come back with a saved town")
	var old := t.to_dict()
	for v: Dictionary in old.towns[0].folk:
		v.erase("trips")
	back = WGTowns.from_dict(old, w, tables)
	ok(back.flow(0).stone.income == 0.0, "an older save starts without rates")
	back.pass_time(300.0)
	ok(back.flow(0).stone.income > 0.0, "and has them after a few trips")


var GOODS_OK := func(n: Dictionary) -> bool: return n.goods.values().all(func(g): return g >= 0.0)


## The town played by mouse in the World tab.
func town_screen() -> void:
	var ui: Control = load("res://addons/world_generator/ui/world_preview.tscn").instantiate()
	ui._config.size = 512
	var small := root.size
	root.size = Vector2i(1280, 860)
	ui._config.world_seed = 5
	root.add_child(ui)
	ui._build.pressed.emit()
	while ui.world == null or ui._thread.is_started() or ui._space.terrain.relief == null:
		await process_frame
	ui._in_3d.button_pressed = true
	await process_frame
	var view: WGView3D = ui._space
	var hud: WGTownHud = ui._town_hud
	ok(ui._towns.untouched() and not hud.visible and not ui._town_tools.visible, "towns wait until they are opened")
	ui._show_town.button_pressed = true
	for i in 30:
		await process_frame
	var t: WGTowns = ui._towns
	ok(hud.visible and t.clock > 0.0, "time passes for an open town")
	ok(view.towns.seen.any(func(v): return v.player == 0), "its villagers are on show")
	var on_shelf := 0
	for part in hud.shelves():
		hud.tab = part
		hud.queue_redraw()
		await process_frame
		await process_frame
		on_shelf += hud._shelf.size()
	hud.tab = "town"
	ok(on_shelf == t.kinds.size() - 1, "everything that can be built lies on one of the shelves")
	await process_frame
	await process_frame
	ui._town_tools._pause.button_pressed = true
	await process_frame
	var stopped := t.clock
	for i in 10:
		await process_frame
	ok(t.clock == stopped, "pause stops the time")
	var move := func(at: Vector2) -> void:
		var e := InputEventMouseMotion.new()
		e.position = at
		view.overlay.gui_input.emit(e)
	var press := func(at: Vector2, down: bool) -> void:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		view.overlay.gui_input.emit(e)
	# A villager onto the nearest thing to gather.
	var home: Vector2 = t.hearth(0).at
	var cell := t._find_node(t.towns[0], "food", home, 1500.0)
	view.look_at_cell(home.lerp(Vector2(cell), 0.5), 700.0)
	for i in 20:
		await process_frame
	var some: Array = view.towns.seen.filter(func(v): return v.player == 0)
	var one: Dictionary = some[0]
	var from := hud._on_screen(one.at + Vector3(0, one.tall * 0.5, 0))
	move.call(from)
	press.call(from, true)
	ok(hud._held_id >= 0 and view.aiming and t.villager(0, hud._held_id).phase == "held", "the hand picks up a villager")
	var id := hud._held_id
	var there := hud._on_screen(view.terrain.to_world(Vector2(cell) + Vector2(0.5, 0.5), true))
	move.call(there)
	await process_frame
	ok(hud._target.has("node") and view.towns.held.id == id, "and holds it over a bush")
	press.call(there, false)
	ok(t.villager(0, id).job.get("do", "") == "gather" and hud._held_id < 0 and not view.aiming, "dropped there, it gathers")
	# A hut from the shelf.
	view.look_at_cell(home, 500.0)
	for i in 20:
		await process_frame
	var box: Rect2 = hud._shelf.filter(func(s): return s.kind == "hut")[0].box
	move.call(box.get_center())
	press.call(box.get_center(), true)
	ok(hud._held_kind == "hut", "the hand takes a hut from the shelf")
	press.call(box.get_center(), false)
	ok(hud._held_kind == "" and t.towns[0].buildings.size() == 1, "and can put it back")
	var good := Vector2.INF
	for i in 300:
		var c: Vector2 = home + Vector2.from_angle(i * 2.4) * sqrt(i) * 12.0 / ui.world.cell_meters()
		var p := hud._on_screen(view.terrain.to_world(c, true))
		if t.refusal(0, "hut", c) == "" and Rect2(Vector2(20, 140), hud.size - Vector2(40, 320)).has_point(p) and t.refusal(0, "hut", view.cell_under(p)) == "":
			good = p
			break
	ok(good != Vector2.INF, "there is room for a hut in view")
	press.call(box.get_center(), true)
	move.call(Vector2(hud.size.x * 0.5, 200))
	await process_frame
	ok(view.towns.guide.places.size() > 0 and view.towns.guide.streets.size() > 0 and hud.advice().begins_with("Ring Town"), "the template of a Ring Town lies on the ground")
	var room := Rect2(Vector2(20, 140), hud.size - Vector2(330, 320))
	var snapped_to := {}
	for p: Dictionary in view.towns.guide.places:
		var on := hud._on_screen(view.terrain.to_world(p.at, true)) + Vector2(9, 6)
		if room.has_point(on) and snapped_to.is_empty():
			move.call(on)
			await process_frame
			if view.towns.ghost.get("cell", Vector2.INF) == p.at:
				snapped_to = p
	ok(not snapped_to.is_empty() and view.towns.ghost.fits and view.towns.ghost.turn == snapped_to.turn, "a hut jumps to the plot next to the hand")
	move.call(box.get_center())
	press.call(box.get_center(), false)
	ok(view.towns.guide.is_empty() and t.towns[0].buildings.size() == 1, "the template is gone when the hand is empty")
	press.call(box.get_center(), true)
	move.call(good)
	await process_frame
	ok(view.towns.ghost.get("fits", false), "it shows where the hut would stand")
	press.call(good, false)
	ok(t.towns[0].buildings.size() == 2 and view.towns.ghost.is_empty(), "and sets it down")
	ok(Array(view.scenery.keep_clear).any(func(c): return c.is_equal_approx(t.towns[0].buildings[1].at)), "trees make room for it")
	# A trench, drawn.
	t.towns[0].goods.wood = 900.0
	hud.tab = "defense"
	hud.queue_redraw()
	view.look_at_cell(home, 700.0, true)
	for i in 20:
		await process_frame
	var tool: Rect2 = hud._shelf.filter(func(x): return x.kind == "trench")[0].box
	press.call(tool.get_center(), true)
	press.call(tool.get_center(), false)
	ok(hud._draws and hud._held_kind == "trench", "a click takes the trench into the hand")
	var pull := func(kind: String) -> Array[Vector2]:
		for i in 240:
			var way := Vector2.from_angle(i * TAU / 60.0) * (1.0 + 0.25 * (i / 60))
			var spots: Array[Vector2] = []
			for k in 9:
				spots.append(hud._on_screen(view.terrain.to_world(home + (way * 130.0 + way.normalized().orthogonal() * (k - 4) * 24.0) / ui.world.cell_meters(), true)))
			if spots.all(func(x): return Rect2(Vector2(340, 140), hud.size - Vector2(660, 330)).has_point(x)):
				if ui._armies.defense.plan(0, kind, PackedVector2Array(spots.map(func(x): return view.cell_under(x)))).fits >= 3:
					return spots
		return []
	var track: Array[Vector2] = pull.call("trench")
	ok(not track.is_empty(), "there is room for a trench in view")
	if track:
		var count: int = t.towns[0].buildings.size()
		move.call(track[0])
		press.call(track[0], true)
		for spot in track:
			move.call(spot)
			await process_frame
		ok(view.towns.ghost.get("line", []).size() >= 3 and hud._line_text().contains("wood"), "the line shows where it would run, and its price: %s" % hud._line_text())
		press.call(track[-1], false)
		ok(t.towns[0].buildings.size() >= count + 3 and t.towns[0].buildings[-1].kind == "trench" and hud._draws, "letting go builds it, and the next one can be drawn")
		t.towns[0].buildings.resize(count)
		for v: Dictionary in t.towns[0].folk:
			if v.job.get("do", "") == "build":
				v.job = {}
	press.call(tool.get_center(), true)
	press.call(tool.get_center(), false)
	ok(hud._held_kind == "" and not hud._draws and view.towns.ghost.is_empty() and not view.aiming, "a click on the shelf puts it away")
	# What towers cover.
	move.call(Vector2(hud.size.x * 0.5, hud.size.y * 0.5))
	var stands: Dictionary = t._add_building(t.towns[0], "turret", home + Vector2(0, 90.0 / ui.world.cell_meters()), 1.0)
	hud._over = {}
	hud._show_cover()
	ok(hud._covered.size() == 1 and not hud._covered[0].ready and view.terrain._material.get_shader_parameter("cover_count") == 1, "on the defense shelf the land shows what a tower covers, and that nobody mans it")
	hud._held_kind = "net_cage"
	view.towns.ghost = {"player": 0, "kind": "net_cage", "cell": home, "fits": true}
	hud._show_cover()
	ok(hud._covered.size() == 1 and hud._covered[0].what == "net_cage" and hud._covered[0].at == home, "a new cage shows its own reach before it stands")
	hud._let_go()
	hud.tab = "town"
	hud._show_cover()
	ok(hud._covered.is_empty() and view.terrain._material.get_shader_parameter("cover_count") == 0, "other shelves don't show it")
	hud._over = {"id": stands.id, "player": 0}
	hud._show_cover()
	ok(hud._covered.size() == 1, "but pointing at a tower does")
	hud._over = {}
	t.towns[0].buildings.erase(stands)
	# An alarm.
	t.clash.emit(0, 1, "army", home)
	await process_frame
	ok(hud._alarms.size() == 1 and hud._find(hud._alarm_spot(hud._alarms[0])).has("alarm"), "a foreign army puts a mark on the view that can be clicked")
	# How the stock changes.
	move.call(hud._stock.get_center())
	await process_frame
	ok(hud._over.has("stock"), "the hand can point at the stock")
	var lines := hud.flow_lines(t.flow(0))
	ok(lines[0].name == "Brought home" and lines[1].name == "Eaten" and lines[-1].name == "Net per minute" and lines[1].food < 0.0, "it shows what comes in and what is eaten")
	ok(WGTownHud.rate(24.4) == "+24" and WGTownHud.rate(-12.0) == "-12" and WGTownHud.rate(-0.3) == "0", "rates are whole numbers with a sign")
	ok("Food for" in hud.food_left(t.flow(0)), "it tells how long the food lasts")
	# Another world and back again.
	ui._town_tools._pause.button_pressed = false
	ui._keep_edits()
	ok(ui._kept.has(ui._editor.base.config.world_seed), "a town that was played is kept with its world")
	ui._show_town.button_pressed = false
	await process_frame
	var clock := t.clock
	for i in 5:
		await process_frame
	ok(not hud.visible and t.clock == clock, "closed again, time stands still")
	ui.queue_free()
	await process_frame
	root.size = small


## Where a town starts, and what it does to the land around it.
func grown_towns() -> void:
	var tables := WGTables.load_default()
	var w := build({"world_seed": 9}, tables)
	var t := WGTowns.new(w, tables)
	var m := w.cell_meters()
	var home: Vector2 = t.hearth(0).at
	ok(t.unsettled(0) and not t.unsettled(1), "only a nation with a player waits for a place")
	ok(t.settle_refusal(0, home) == "", "the town can start where it is")
	ok(t.settle_refusal(0, home + Vector2(700.0 / m, 0)) != "", "the hearth is too heavy to go far")
	var spot := Vector2.INF
	for i in 400:
		var c := home + Vector2.from_angle(i * 2.4) * sqrt(i) * 28.0 / m
		if c.distance_to(home) * m > 120.0 and t.settle_refusal(0, c) == "":
			spot = c
			break
	ok(spot != Vector2.INF, "there is another place for it")
	var near := t.around(0, spot)
	ok(near.food >= mini(t.around(0, home).food, 2) and near.wood >= mini(t.around(0, home).wood, 2), "with something to eat and to burn")
	ok(t.settle(0, spot) == "" and t.hearth(0).at == spot and t.towns[0].folk.all(func(v): return v.at.distance_to(spot) * m < 60.0), "everybody comes along")
	ok(t.settle(0, home) != "" and not t.unsettled(0), "but only once")
	ok(not WGTowns.from_dict(t.to_dict(), w, tables).unsettled(0), "a save remembers it")
	for n in t.towns:
		n.auto = true
	t.pass_time(700.0)
	ok(t.towns[0].buildings.size() > 4 and t._taken.size() > 2, "the town grows there")
	ok(t.towns.all(func(n): return t.places(n.player, "hut").size() >= 8), "every nation has room for huts")
	# The ground.
	var plain := WGRelief.build(w, -1)
	var ground := WGTownGround.new()
	var pads := ground._pads(t, t.towns, w, {})
	var dug := plain.leveled(w, pads)
	var rough := func(r: WGRelief) -> float:
		var out := 0.0
		for p in pads:
			for i in 8:
				out += absf(r.smooth_top_at(p.x, p.y, false) - r.smooth_top_at(p.x + cos(i * TAU / 8.0) * 18.0 / m, p.y + sin(i * TAU / 8.0) * 18.0 / m, false))
		return out
	ok(rough.call(dug) < rough.call(plain) * 0.7, "the ground under buildings is more level (%.0f of %.0f)" % [rough.call(dug), rough.call(plain)])
	var kept := true
	for i in w.height.size():
		kept = kept and absf(dug._raw[i] - w.height[i]) <= WGRelief.PAD_DEEP + 0.01 and (dug._raw[i] == w.height[i] or (not w.cliff[i] and w.water[i] <= WGWorld.Water.OCEAN))
	ok(kept, "rivers and cliffs stay as they are")
	var back := dug.leveled(w, PackedVector4Array())
	ok(back._raw == plain._raw and back._ground == plain._ground, "and the old ground can come back")
	ok(plain.updated(w, Rect2i(4, 4, 8, 8))._raw == plain._raw and dug.updated(w, Rect2i(4, 4, 8, 8))._raw == dug._raw, "level ground outlives a change of the world")
	var job := ground._survey(t, t.towns[0], {}, 0)
	var picture := WGTownGround.paint(job)
	ground._pictures.append(picture)
	ground.spots.append(Vector4(job.at.x, job.at.y, WGTownGround.REACH, 1.0))
	var at_hearth: Vector2 = (spot - Vector2.ONE * w.size * 0.5) * m
	ok(job.at.is_equal_approx(at_hearth) and ground.at(at_hearth) > 0.9 and ground.at(at_hearth + Vector2(690, 690)) < 0.05, "the ground is bare around the hearth, not far away")
	ok(t.towns[0].buildings.filter(func(b): return b.at.distance_to(spot) * m < WGTownGround.REACH).all(func(b): return ground.at((b.at - Vector2.ONE * w.size * 0.5) * m) > 0.3), "and at every building")
	ok(job.lines.size() >= t.towns[0].buildings.size() - 1 and job.lines.all(func(l): return l.line.size() > 1), "a path leads to everything (%d)" % job.lines.size())
	ok(ground._key(t, t.towns[0], {}) == ground._key(t, t.towns[0], {}), "nothing is painted twice")
	# Roads are worn paths until somebody learns to pave.
	var first := t.towns[0]
	var line: PackedVector2Array = [spot, spot + Vector2(200, 0) / m]
	var town := {"plan": {"streets": [{"line": line, "wide": 7.0, "kind": "street"}], "houses": [{"at": spot, "size": 1.0}]}, "far": INF, "shown": 1.0}
	var on_street := Vector2i(Vector2(100, 0) / (2.0 * WGTownGround.REACH) * WGTownGround.PIXELS + Vector2.ONE * WGTownGround.PIXELS * 0.5)
	var worn := WGTownGround.paint(ground._survey(t, first, town, 0)).get_pixelv(on_street)
	var was := ground._key(t, first, town)
	var gains: Dictionary = first.get("war", {}).get("gains", {})
	first.merge({"war": {}})
	first.war.gains = gains.merged({"paving": 1})
	var paved := WGTownGround.paint(ground._survey(t, first, town, 0)).get_pixelv(on_street)
	ok(worn.r > 0.5 and worn.g == 0.0 and paved.g > 0.5, "streets are worn paths until a nation can pave (%s, %s)" % [worn, paved])
	ok(ground._key(t, first, town) != was, "and then they are painted again")
	first.war.gains = gains
	ground._keys[0] = 1
	ground.renew()
	ok(ground._keys.is_empty(), "a change of the land paints them again too")


## Supply lines without a battle: only armies fight, and nobody is robbed by a single goblin with a club.
func raids() -> void:
	var tables := WGTables.load_default()
	var w := build({"world_seed": 5}, tables)
	var t := WGTowns.new(w, tables)
	var land: Array = t.towns.filter(func(n): return n.home == "land")
	var me: Dictionary = land[0]
	var p: int = me.player
	var them: Dictionary = {}
	for n in land.slice(1):
		if them.is_empty() and not t.route(p, me.buildings[0].at, n.buildings[0].at).is_empty():
			them = n
	ok(not them.is_empty(), "another nation can be reached on foot")
	var way := t.route(p, me.buildings[0].at, them.buildings[0].at)
	ok(range(way.size() - 1).all(func(i): return t._straight("land", way[i], way[i + 1])), "the long way there only crosses open ground (%d corners)" % way.size())
	var start := Time.get_ticks_msec()
	for i in 200:
		t._routes.clear()
		t.route(p, me.buildings[0].at + Vector2(i % 9, 0) * 0.2, them.buildings[0].at)
	var each := (Time.get_ticks_msec() - start) / 200.0
	ok(each < 60.0, "a long way is found quickly (%.1f ms)" % each)
	me.auto = false
	var yard := t._add_building(me, "yard", t._choose_spot(me, "yard"), 1.0)
	var one: Dictionary = me.folk[0]
	ok(t.assign(p, one.id, {"id": yard.id}) == "" and one.job.is_empty(), "a villager at the Clubbing Ground stays a villager")

	# Saves from when single goblins fought.
	var old := t.to_dict()
	for n: Dictionary in old.towns:
		for v: Dictionary in n.folk:
			v.merge({"arm": "", "health": 0.0, "foe": {}, "known": false, "leg": 0})
		var i := 0
		for job: Dictionary in [{"do": "raid", "player": 1}, {"do": "patrol", "id": 2}, {"do": "guard", "cell": Vector2(3, 3)}, {"do": "train", "id": yard.id}]:
			n.folk[i].job = job
			n.folk[i].phase = ["chase", "limp", "heal", "work"][i]
			n.folk[i].arm = "club" if i < 3 else ""
			i += 1
	var again := WGTowns.from_dict(old, w, tables)
	ok(again.towns.all(func(n): return n.folk.all(func(v): return not v.has("arm") and not v.job.get("do", "") in ["raid", "patrol", "guard", "train"])), "fighters of older saves put their clubs down")
	again.pass_time(60.0)
	ok(again.towns[1].folk.size() >= t.towns[1].folk.size() and again.idle(1).size() < 3, "and find work")

	# Everybody on their own, twice.
	var a := WGTowns.new(w, tables)
	var b := WGTowns.new(w, tables)
	for x: WGTowns in [a, b]:
		x.towns[0].auto = true
	a.pass_time(840.0)
	for i in 420:
		b.pass_time(2.0)
	ok(a.to_dict().towns.hash() == b.to_dict().towns.hash(), "the same time gives the same towns")
	ok(a.towns.all(func(n): return n.goods.values().all(func(g): return g >= 0.0)), "nobody owes goods")
	ok(a.towns.all(func(n): return n.folk.all(func(v): return [0, 1, 2, 3, 4].any(func(k): return a._stands(n.home, v.at + (Vector2.from_angle(k * PI / 2.0) * 0.4 if k < 4 else Vector2.ZERO))))), "everybody stands on good ground, or cuts a corner")


# --- Battles -------------------------------------------------------------------------------

func _gangs(ids: Array) -> Array:
	var out := []
	for i in ids.size():
		out.append({"kind": ids[i], "card": i})
	return out


func _battle(f: WGBattleField, tables: WGTables, type: String, a: Array, b: Array, luck := 1, talk := 0) -> WGBattle:
	return WGBattle.new({"type": type, "seed": luck, "sides": [{"player": 0, "talk": talk, "gangs": _gangs(a)}, {"player": 1, "talk": talk, "gangs": _gangs(b)}]}, f, tables)


## Plays a battle out in steps of any length and returns its digest.
func _play(b: WGBattle, step := 0.2) -> int:
	b.ready(0)
	b.ready(1)
	while b.stage == "fight":
		b.pass_time(step)
	return b.digest()


func battles() -> void:
	var tables := WGTables.load_default()
	ok(tables.errors.is_empty() and tables.gangs.size() >= 7, "battle tables are valid: %s" % tables.errors)
	var w := build({"world_seed": 42})
	var t := WGTowns.new(w, tables)
	var land: Array = t.towns.filter(func(n): return n.home == "land")
	var f := WGBattleField.cut(w, land[0].buildings[0].at, "land", Vector2.RIGHT)
	var again := WGBattleField.cut(w, land[0].buildings[0].at, "land", Vector2.RIGHT)
	ok(f.world.height == again.world.height and f.starts == again.starts and f.plants == again.plants, "the same place gives the same field")
	ok(f.stands(f.starts[0]) and f.stands(f.starts[1]) and f.starts[0].distance_to(f.starts[1]) > 200.0 and not f.way(f.starts[0], f.starts[1]).is_empty(), "both sides have room and a way to each other")
	var steep := 0.0
	for n in land:
		var place := WGBattleField.cut(w, n.buildings[0].at, "land", Vector2.UP)
		steep = maxf(steep, absf(place.height(place.starts[0]) - place.height(place.starts[1])))
	ok(steep < WGBattleField.HILLS * 2.0, "no side stands on a mountain (%.0f)" % steep)
	ok(_play(_battle(f, tables, "kingdom", ["clubs", "slings", "shields"], ["ragers", "tuskers"])) == _play(_battle(f, tables, "kingdom", ["clubs", "slings", "shields"], ["ragers", "tuskers"]), 0.7), "the same orders give the same battle at any speed")
	# Every type ends, and every plan can win something.
	var hill := WGBattleField.cut(w, land[1].buildings[0].at, "land", Vector2.RIGHT, [], 13.0)
	var won := {}
	var long: Array[float] = []
	for type in ["kingdom", "town", "bogarite", "ambush"]:
		for a in tables.battle_plans:
			for b in tables.battle_plans:
				if a == b:
					continue
				var x: WGBattle = _battle(hill if type == "bogarite" else f, tables, type, a.gangs.slice(0, 2 if "tuskers" in a.gangs else 3), b.gangs.slice(0, 2 if "tuskers" in b.gangs else 3), long.size())
				_play(x)
				var r := x.result()
				long.append(x.clock)
				ok(x.stage == "over" and x.clock <= float(tables.battle.types[type].seconds) + 1.0 and r.fates.size() >= 4, "%s: %s against %s ends" % [type, a.id, b.id])
				if r.winner >= 0:
					var who: String = [a.id, b.id][r.winner]
					won[who] = won.get(who, 0) + 1
	long.sort()
	print("  battles won: ", won, ", half are over after %d s" % long[long.size() / 2])
	ok(tables.battle_plans.all(func(p): return won.get(p.id, 0) >= 5), "every plan wins now and then")
	ok(long[long.size() / 2] > 30.0, "there is time to step in")
	# Setting up.
	var c := _battle(f, tables, "kingdom", ["clubs", "slings", "drums"], ["clubs", "slings", "shields"])
	ok(c.place(0, 0, f.near(f.starts[0] + Vector2(20, 20))) == "" and c.place(0, 0, f.starts[1]) != "" and c.place(1, 0, f.starts[1]) != "", "gangs are set down near their own line only")
	ok(c.order(0, 0, "go", Vector2.ZERO) != "", "no orders before the horn")
	c.sides[1].ready = false
	c.ready(0)
	ok(c.stage == "muster", "the horn needs both sides")
	c.ready(1)
	c.sides[0].auto = false
	# Orders and how far they carry.
	var chief := c.chief_of(0)
	ok(c.order(0, 0, "guard", 1) != "" and c.order(0, 0, "steer", Vector2.ZERO) != "", "shouting only covers go and attack")
	c.groups[0].at = chief.at + Vector2(400, 0)
	ok(c.order(0, 0, "go", f.middle).contains("earshot"), "shouting does not carry far")
	c.groups[0].at = chief.at
	var why := c.order(0, 0, "go", f.middle)
	c.pass_time(4.0)
	ok(why == "" and c.groups[0].order.get("do", "") == "go", "an order close by is heard after a moment")
	var drums := _battle(f, tables, "kingdom", ["clubs", "slings", "drums"], ["clubs"], 1, 1)
	drums.ready(0)
	drums.ready(1)
	ok(drums.refusal(0, 1, "guard", 0) == "" and drums.refusal(0, 0, "steer", Vector2.ZERO) != "", "drums can say guard")
	var hive := _battle(f, tables, "kingdom", ["clubs", "slings", "drums"], ["clubs"], 1, 2)
	hive.ready(0)
	hive.ready(1)
	hive.groups[0].at = hive.chief_of(0).at + Vector2(400, 0)
	ok(hive.refusal(0, 0, "steer", Vector2.ZERO) == "", "a hive mind steers from anywhere")
	hive._hurt(hive.chief_of(0), 0, 999.0, {})
	ok(hive.sides[0].stunned > 0.0 and hive.refusal(0, 0, "go", Vector2.ZERO) != "", "it reels when the chief falls")
	# Every card works.
	for id: String in c.cards:
		var x := _battle(f, tables, "kingdom", ["clubs", "slings", "shields"], ["clubs", "slings", "shields"])
		x.ready(0)
		x.ready(1)
		x.sides[0].hand = [id]
		x.sides[0].rest = 0.0
		var there: Vector2 = x.groups[0].at if x.cards[id].on != "foe" else x.on_field(1)[0].at
		for g in x.groups:
			g.nerve = 0.8
			for one in g.folk:
				one.health -= 0.5
		var before := x.groups.map(func(g): return [g.nerve, g.folk.map(func(one): return one.health), x._under(g, "slow"), x._under(g, "haste"), x._under(g, "hide"), x._under(g, "blind"), g.heard, g.dizzy]).hash()
		ok(x.play(0, id, Vector2(5000, 0)) != "" and x.play(0, id, there) == "" and not id in x.sides[0].hand, "%s can be played" % id)
		x._step()
		ok(x.groups.map(func(g): return [g.nerve, g.folk.map(func(one): return one.health), x._under(g, "slow"), x._under(g, "haste"), x._under(g, "hide"), x._under(g, "blind"), g.heard, g.dizzy]).hash() != before, "%s does something" % id)
		ok(WGDeckHud.picture(id) != null, "%s has a picture" % id)
	for i in tables.ideas:
		ok(WGDeckHud.picture(i.id) != null or i.has("icon"), "%s has a picture" % i.id)
	# Slingers keep the stones they have picked up.
	var s := _battle(f, tables, "kingdom", ["slings"], ["clubs"])
	s.ready(0)
	s.ready(1)
	s.groups[0].stones = 0
	s.groups[0].mode = "pick_up"
	s.groups[0].clock = 0.0
	s.groups[0].think = 99.0
	s.pass_time(3.0)
	ok(s.groups[0].stones > 3 and s.groups[0].stones < int(s.kinds.slings.stones), "stones are picked up one by one")
	s.give_up(0)
	ok(s.stage == "over" and s.result().winner == 1, "giving up loses")


func sea_battles() -> void:
	var tables := WGTables.load_default()
	var w := build({"world_seed": 5, "sea_player_count": 2})
	var t := WGTowns.new(w, tables)
	var sea: Array = t.towns.filter(func(n): return n.home == "sea")
	ok(sea.size() >= 2, "somebody lives in the sea")
	for n in sea.slice(0, 2):
		var f := WGBattleField.cut(w, n.buildings[0].at, "sea", Vector2.RIGHT, [], 13.0)
		ok(f.stands(f.starts[0]) and f.stands(f.starts[1]) and "sea" in f.tags, "there is room for a battle under water")
		for type in ["kingdom", "town", "bogarite", "ambush"]:
			var b := _battle(f, tables, type, ["clubs", "slings", "sneaks"], ["tuskers", "drums"])
			_play(b)
			ok(b.stage == "over" and not b.fallen.is_empty(), "%s under water is fought" % type)
			ok(b.deck_here().any(func(c): return str(c.id if c is Dictionary else c) == "ink_cloud"), "the deck fits the place")


func _rich(t: WGTowns, a: WGArmies, player: int) -> void:
	var town: Dictionary = t.towns[player]
	town.goods = {"food": 5000.0, "wood": 5000.0, "stone": 5000.0, "flint": 5000.0, "hides": 5000.0, "bone": 5000.0}
	for i in 24:
		t._add_villager(town, i)
	for k in ["guild", "yard", "rock", "camp", "hut", "hut", "hut"]:
		t._add_building(town, k, t._choose_spot(town, k), 1.0)
	for army in a.armies(player):
		_led(t, player, army)
	while a.armies(player).size() < 3:
		a._add_army(town, t.person(town, WGTowns.take_id(town)))


## Gives an army a commander out of nowhere.
func _led(t: WGTowns, player: int, army: Dictionary) -> void:
	if army.chief.is_empty():
		army.chief = t.person(t.towns[player], WGTowns.take_id(t.towns[player]))


## The first army of a nation. If there is none, a goblin out of nowhere makes one.
func _first(a: WGArmies, player: int) -> Dictionary:
	if a.armies(player).is_empty():
		a._add_army(a.towns.towns[player], a.towns.person(a.towns.towns[player], WGTowns.take_id(a.towns.towns[player])))
	return a.armies(player)[0]


func armies() -> void:
	var tables := WGTables.load_default()
	var w := build({"world_seed": 5})
	var crystals := WGBogarite.new(w, tables)
	var t := WGTowns.new(w, tables)
	var a := WGArmies.new(t, tables, crystals)
	ok(t.towns.all(func(n): return n.war.armies.is_empty()) and a.most_armies(0) == 3 and a.slots(0) == 3, "nobody has an army yet, and there is room for three with three slots each")
	var one := _first(a, 0)
	ok(a.recruit(0, one.id, "clubs") != "", "units need a Clubbing Ground")
	_rich(t, a, 0)
	var folk: int = t.towns[0].folk.size()
	ok(a.recruit(0, one.id, "tuskers") == "" and a.slots_used(one) == 2, "large units take two slots")
	ok(a.recruit(0, one.id, "tuskers") != "" and a.recruit(0, one.id, "clubs") == "" and a.recruit(0, one.id, "clubs") != "", "an army is full at three slots")
	ok(t.towns[0].folk.size() < folk, "somebody from the town goes along")
	ok(a.order(0, one.id, {"cell": t.hearth(0).at}) != "", "an army in training stays")
	for i in 160:
		a.pass_time(1.0)
	ok(a.fit(one).size() == 2, "training ends")
	var other: Dictionary = a.armies(0)[1]
	ok(a.move_card(0, one.id, one.cards[0].id, other.id) == "" and one.cards.size() == 1 and other.cards.size() == 1, "cards move between armies")
	# Ideas.
	ok(a.study(0, "hive_mind") != "" and a.study(0, "fourth_name") == "" and a.study(0, "talking_drums") != "", "one idea at a time, in order")
	for i in 100:
		a.pass_time(1.0)
	ok(a.slots(0) == 4, "a fourth slot")
	t.towns[0].goods = {"food": 5000.0, "wood": 5000.0, "stone": 5000.0, "flint": 5000.0, "hides": 5000.0, "bone": 5000.0}
	# Enough to charge all that follows.
	crystals.nations[0].power = 150.0
	ok(a.study(0, "spare_hat") == "", "a spare hat can be thought of")
	for i in 190:
		a.pass_time(1.0)
	ok(a.armies(0).size() == 3 and a.most_armies(0) == 4 and a.guild.raise(0, t.towns[0].folk[-1].id) == "" and a.armies(0).size() == 4 and a.armies(0)[3].cards.is_empty(), "room for a fourth army, once somebody commands it")
	t.towns[0].goods = {"food": 5000.0, "wood": 5000.0, "stone": 5000.0, "flint": 5000.0, "hides": 5000.0, "bone": 5000.0}
	ok(a.talk(0) == 0 and a.study(0, "talking_drums") == "", "drums can be thought of")
	for i in 130:
		a.pass_time(1.0)
	ok(a.talk(0) == 1, "drums carry orders")
	# A storm, by hand.
	var foe: Dictionary = {}
	for n in t.towns:
		if n.player != 0 and n.home == t.towns[0].home and a.order_refusal(0, one.id, {"player": n.player, "town": true}) == "":
			foe = n
			break
	ok(not foe.is_empty(), "there is somebody to storm")
	if foe.is_empty():
		return
	for n in t.towns:
		n.war.rest = 100000.0
	var due: Array = []
	a.battle_due.connect(func(war): due.append(war))
	ok(a.order(0, one.id, {"player": foe.player, "town": true}) == "" and not a.is_home(0, one), "an army sets out")
	var guard := 0
	while due.is_empty() and guard < 900:
		a.pass_time(1.0)
		guard += 1
	ok(due.size() >= 1 and due[0].type == "town" and one.busy == due[0].id, "it arrives and a town battle is due")
	if due.is_empty():
		return
	# Saved in the middle of a war.
	var saved := WGTowns.from_dict(bytes_to_var(var_to_bytes(t.to_dict())), w, tables)
	var back := WGArmies.new(saved, tables, crystals)
	ok(back.armies(0).size() == 4 and back.slots(0) == 4 and back.army(0, one.id).cards.size() == one.cards.size(), "armies and ideas are saved")
	ok(back.army(0, one.id).busy < 0 and back.order(0, one.id, {"home": true}) == "", "an army is free again after loading")
	foe.goods.food = 100.0
	var b := a.begin(due[0])
	ok(b.type == "town" and b.field.buildings.size() > 0, "the town stands on the field")
	b.give_up(1)
	var before: float = t.towns[0].goods.food
	var report := a.settle(due[0], b.result())
	ok(report.winner == 0 and report.loot.food > 0.0 and is_equal_approx(t.towns[0].goods.food, before + report.loot.food), "the winner carries something home")
	ok(one.busy < 0 and one.job.do == "home", "and the army goes home")
	# Whoever is wiped out is gone.
	var lost := WGArmies.new(WGTowns.new(w, tables), tables, crystals)
	_rich(lost.towns, lost, 0)
	var x: Dictionary = lost.armies(0)[0]
	lost.recruit(0, x.id, "clubs")
	x.cards[0].done = 1.0
	lost._declare("kingdom", [lost.towns.towns[0], x], [lost.towns.towns[foe.player], _first(lost, foe.player)], x.at, {})
	var war: Dictionary = lost.wars[0]
	var r := lost.settle(war, {"winner": 1, "best": {}, "fates": [{"side": 0, "card": x.cards[0].id, "kind": "clubs", "out": "dead", "left": 0.0, "kills": 1}]})
	ok(x.cards.is_empty() and r.lost[0] == ["clubs"], "a gang that falls is lost for good")


## Commanders, loyalty and what comes of taking somebody away.
func guild() -> void:
	var tables := WGTables.load_default()
	ok(tables.errors.is_empty() and not tables.commander.is_empty(), "the rules for commanders are fine: %s" % tables.errors)
	var broken := WGTables.load_default()
	broken.add_data({"commander": {"retire": {"defect": 0.9, "shrink": 0.4}, "bond_seconds": 0}})
	broken.validate()
	ok(broken.errors.size() == 2, "wrong chances are refused")
	var w := build({"world_seed": 5})
	var t := WGTowns.new(w, tables)
	var a := WGArmies.new(t, tables, WGBogarite.new(w, tables))
	var g := a.guild
	var me: Dictionary = t.towns[0]
	# Everybody is somebody.
	ok(me.folk.all(func(v): return v.who.id == v.id and v.who.name != "" and Array(WGTowns.SKILLS).all(func(k): return v.who[k] >= 1 and v.who[k] <= 5)), "every goblin has a name and skills")
	ok(WGTowns.new(w, tables).towns[0].folk.map(func(v): return v.who) == me.folk.map(func(v): return v.who), "the same ones on the same island")
	var spread := {}
	for i in 400:
		var who := t.person(me, 5000 + i)
		spread[who.brawn] = spread.get(who.brawn, 0) + 1
	ok(spread.size() == 5 and spread[3] > spread[1] and spread[3] > spread[5], "most are nothing special: %s" % spread)
	var one: int = me.folk[0].id
	var old: String = me.folk[0].who.name
	ok(g.rename(0, one, "  Sir\nPotato  ") == "Sir Potato" and t.villager(0, one).who.own, "the player can name a goblin")
	ok(g.rename(0, one, "x".repeat(99)).length() == WGTowns.NAME_LONG and g.rename(0, one, "  ") == old and not me.folk[0].who.own, "names have an end, and nobody goes without")
	g.rename(0, one, "Potato")
	# Every commander makes an army.
	me.goods = {"food": 5000.0, "wood": 5000.0, "stone": 5000.0, "flint": 5000.0, "hides": 5000.0, "bone": 5000.0}
	t._add_building(me, "yard", t._choose_spot(me, "yard"), 1.0)
	ok(a.armies(0).is_empty() and "Guild Hall" in g.raise(0, one) and a.armies(0).is_empty(), "an army needs a commander, and that takes a Guild Hall")
	for i in 24:
		t._add_villager(me, i)
	ok(t.build(0, "guild", t._choose_spot(me, "guild")) == "", "a Guild Hall can be built")
	me.buildings[-1].done = 1.0
	a.pass_time(5.0)
	ok(a.armies(0).is_empty() and g.raise_refusal(0) == "", "the hall alone makes no army")
	var people := t.people(0)
	ok(g.raise(0, one) == "" and a.armies(0).size() == 1, "a commander does")
	var first: Dictionary = a.armies(0)[0]
	ok(first.cards.is_empty() and a.slots_used(first) == 0 and a.is_home(0, first), "and takes none of its slots")
	ok(first.chief.name == "Potato" and t.villager(0, one).is_empty() and t.people(0) == people, "a goblin of the town becomes commander, and still eats")
	ok(g.appoint(0, first.id, me.folk[0].id) != "" and g.raise(0, one) != "" and g.raise(0, 99999) != "" and a.armies(0).size() == 1, "one commander for one army")
	for kind in ["clubs", "slings", "shields"]:
		ok(a.recruit(0, first.id, kind) == "", "now it can have " + kind)
	ok(first.cards.all(func(c): return c.who.name != "" and not c.who.own), "somebody leads every gang")
	ok(t.people(0) == people and g.everybody(0).size() == people, "everybody is on the list")
	ok(a.slots_used(first) == a.slots(0) and a.recruit(0, first.id, "clubs") != "", "all three slots are for gangs")
	# As many armies as there is room for, and none that nobody commands.
	var trio := [me.folk[0].id, me.folk[1].id, me.folk[2].id]
	ok(g.raise(0, trio[0]) == "" and g.raise(0, trio[1]) == "" and "more than 3" in g.raise(0, trio[2]) and a.armies(0).size() == 3, "three commanders, three armies")
	ok(a.armies(0).map(func(x): return WGWarBook.army_name(x)) == ["First army", "Second army", "Third army"], "each has a name")
	var third: int = a.armies(0)[2].id
	ok(g.relieve(0, a.armies(0)[1].id, "retire").do == "nothing" and a.armies(0).size() == 2 and WGWarBook.army_name(a.army(0, third)) == "Third army", "an army without gangs is gone with its commander, and the others keep their names")
	ok(g.relieve(0, third, "retire", trio[2]).do == "nothing" and a.army(0, third).chief.id == trio[2], "but it stays if somebody takes over")
	ok(g.raise(0, trio[0]) == "" and a.armies(0).size() == 3 and WGWarBook.army_name(a.armies(0)[2]) == "Second army", "a new one gets the free name")
	ok(g.relieve(0, a.armies(0)[2].id, "rest").do == "nothing" and g.relieve(0, third, "retire").do == "nothing" and a.armies(0) == [first], "one army again")
	ok(g.raise(0, trio[0]) == "" and g.bench(0).is_empty(), "somebody off duty can command a new army too")
	people = t.people(0)
	ok(g.appoint_refusal(0, a.armies(0)[1].id, first.cards[0].who.id) != "" and g.raise_refusal(0, first.cards[0].who.id) != "", "whoever leads a gang has no time for an army")
	# What a commander is good for.
	first.chief.merge({"brawn": 5, "voice": 5, "nerve": 1, "charm": 3}, true)
	for c in first.cards:
		c.done = 1.0
	var setup := a.setup_of({"type": "kingdom", "seed": 1, "sides": [{"player": 0, "army": first.id}, {"player": 1, "army": -1}]})
	var at: Vector2 = t.hearth(0).at
	var b := WGBattle.new(setup, WGBattleField.cut(w, at, "land", Vector2.RIGHT, [], 0.0), tables)
	var chiefs := [b.chief_of(0), b.chief_of(1)]
	ok(b.name_of(chiefs[0]) == "Potato" and b.name_of(chiefs[1]) == "Chief", "the commander is there by name")
	ok(chiefs[0].k.health > chiefs[1].k.health * 1.2 and b.sides[0].talk.reach > b.sides[1].talk.reach * 1.2, "brawn and voice count in a battle")
	ok(b.groups[0].k.steady < b.kinds[b.groups[0].kind].steady and tables.battle.talk[0].reach == b.sides[1].talk.reach, "so does a lack of nerve, and only there")
	# Loyalty.
	ok(g.loyalty(first) == 0.0 and g.outlook(0, first.id, "retire").size() == 1, "strangers can part without trouble")
	for n in t.towns:
		n.war.rest = INF
	for i in 450:
		a.pass_time(1.0)
	ok(absf(g.loyalty(first) - 0.5) < 0.02 and g.level(g.loyalty(first)) == "Loyal", "an army grows loyal in time: %.2f" % g.loyalty(first))
	var before := g.loyalty(first)
	g.fought(first, true, 4)
	ok(g.loyalty(first) > before + 0.1 and first.chief.won == 1 and first.chief.kills == 4, "and faster by winning")
	for c in first.cards:
		c.bond = 1.0
	for how in WGGuild.HOW:
		var some := g.outlook(0, first.id, how)
		var sum := 0.0
		for o in some:
			sum += o.chance
		ok(some.map(func(o): return o.do) == ["defect", "shrink", "nothing"] and absf(sum - 1.0) < 0.0001, "all outcomes are known before: %s" % [some.map(func(o): return o.chance)])
	ok(g.outlook(0, first.id, "retire")[0].chance > g.outlook(0, first.id, "rest")[0].chance, "retiring somebody is riskier than a rest")
	ok(g.outlook(0, first.id, "rest") == g.outlook(0, first.id, "rest"), "asking changes nothing")
	# Gangs that were moved away before still follow.
	var second: Dictionary = a.armies(0)[1]
	a.move_card(0, first.id, first.cards[0].id, second.id)
	ok(g.followers(0, one).size() == 3 and g.outlook(0, first.id, "rest")[0].gangs == 3, "hiding gangs in another army does not help")
	a.move_card(0, second.id, second.cards[0].id, first.id)
	# Everything that can happen does, as often as it says, and nothing else.
	var kept := var_to_bytes(t.to_dict())
	var chance := {}
	for o in g.outlook(0, first.id, "retire"):
		chance[o.do] = o.chance
	var came := {"defect": 0, "shrink": 0, "nothing": 0}
	var fair := true
	var split: WGArmies = null
	for i in 200:
		var t2 := WGTowns.from_dict(bytes_to_var(kept), w, tables)
		t2.clock += i * 3.0
		var a2 := WGArmies.new(t2, tables)
		var folk := t2.people(0)
		var out := a2.guild.relieve(0, first.id, "retire")
		came[out.do] += 1
		var left: Dictionary = a2.army(0, first.id)
		if out.do == "defect":
			fair = fair and left.is_empty()
			left = {"chief": {}, "cards": []}
		match out.do:
			"defect":
				fair = fair and left.cards.is_empty() and t2.towns.size() == t.towns.size() + 1 and t2.people(0) == folk - 4
				split = a2
			"shrink": fair = fair and left.cards.size() == 2 and t2.people(0) == folk - 1 and t2.villager(0, one).who.name == "Potato"
			"nothing": fair = fair and left.cards.size() == 3 and t2.people(0) == folk and t2.villager(0, one).who.name == "Potato"
		fair = fair and left.chief.is_empty() and left.cards.all(func(c): return c.bond == 0.0)
	ok(fair, "what happens is what was said")
	ok(chance.keys().all(func(k): return absf(came[k] / 200.0 - chance[k]) < 0.11), "as often as it was said: %s of 200 for %s" % [came, chance])
	# Off duty, swapped and back again.
	for c in first.cards:
		c.bond = 0.0
	ok(a.order_refusal(0, first.id, {"cell": at + Vector2(3, 3)}) == "", "a led army can march")
	var next: int = me.folk[0].id
	ok(g.relieve(0, first.id, "rest", next).do == "nothing" and first.chief.id == next and g.bench(0).size() == 1 and g.bench(0)[0].id == one, "a swap puts the old one off duty")
	ok(g.relieve(0, first.id, "rest", one).do == "nothing" and first.chief.id == one and g.bench(0)[0].id == next, "and they can swap back")
	ok(g.send_to_work(0, next) == "" and g.bench(0).is_empty() and not t.villager(0, next).is_empty(), "somebody off duty can go back to work")
	ok(g.relieve(0, first.id, "rest").do == "nothing" and a.order_refusal(0, first.id, {"cell": at + Vector2(3, 3)}) != "" and a.recruit_refusal(0, first.id, "clubs") != "", "nobody leads, nobody marches")
	ok(a.setup_of({"type": "kingdom", "seed": 1, "sides": [{"player": 0, "army": first.id}, {"player": 1, "army": -1}]}).sides[0].lead.reach < 1.0, "the loudest one has to do")
	for i in 2:
		g.appoint(0, first.id, me.folk[0].id)
		g.relieve(0, first.id, "rest")
	ok(g.bench(0).size() == 3 and g.appoint(0, first.id, me.folk[0].id) == "" and g.relieve(0, first.id, "rest").has("why"), "the bench is full at some point")
	ok(g.relieve_refusal(0, first.id, "rest", g.bench(0)[0].id) == "", "but a swap with somebody on it works")
	first.job = {"do": "stand", "cell": at}
	ok(g.relieve(0, first.id, "retire").has("why"), "only at home")
	first.job = {"do": "home"}
	# Files, also from before there were commanders.
	var back := WGArmies.new(WGTowns.from_dict(bytes_to_var(var_to_bytes(t.to_dict())), w, tables), tables)
	ok(back.towns.to_dict() == t.to_dict(), "commanders, names and loyalty are saved")
	var ancient: Dictionary = bytes_to_var(kept)
	ancient.towns[0].war.armies.append(ancient.towns[0].war.armies[0].duplicate(true).merged({"id": 7000, "cards": []}, true))
	for n in ancient.towns:
		n.war.erase("bench")
		for v in n.folk:
			v.erase("who")
		for army in n.war.armies:
			army.erase("n")
			army.erase("chief")
			for c in army.cards:
				for key in ["who", "to", "bond"]:
					c.erase(key)
	var woken := WGArmies.new(WGTowns.from_dict(ancient, w, tables), tables)
	ok(woken.armies(0).size() == 1 and woken.armies(0)[0].chief.name != "" and woken.armies(0)[0].n == 0 and woken.guild.everybody(0).all(func(o): return o.who.name != ""), "older saves get names, commanders for armies that have gangs, and lose the empty ones")
	ok(woken.order_refusal(0, first.id, {"cell": at + Vector2(3, 3)}) == "", "so those armies still march")
	woken.pass_time(20.0)
	# The rebels.
	ok(split != null, "somebody split off")
	if split == null:
		return
	var them := split.towns.towns.size() - 1
	var t2 := split.towns
	var own: Dictionary = split.armies(them)[0]
	ok(t2.is_rebel(them) and own.chief.name == "Potato" and own.cards.size() == 3 and split.armies(them).size() == 1 and t2.habit(them) == t2.habit(0), "they have their commander and their gangs, and one army")
	ok(t2.towns.all(func(n): return n.player == them or n.buildings.all(func(q): return q.at.distance_to(t2.hearth(them).at) * w.cell_meters() > 400.0)) and t2.owner_at(t2.hearth(them).at) == them, "their hearth is on nobody's land")
	var files := WGArmies.new(WGTowns.from_dict(bytes_to_var(var_to_bytes(t2.to_dict())), w, tables), tables)
	ok(files.towns.to_dict() == t2.to_dict() and files.towns.is_rebel(them), "rebels are saved")
	var guard := 0
	while not split.is_home(them, own) and guard < 400:
		split.pass_time(1.0)
		guard += 1
	ok(split.is_home(them, own) and own.at.distance_to(t2.hearth(them).at) * w.cell_meters() < 200.0, "they walk to their new home")
	t2.towns[them].goods = {"food": 900.0, "wood": 900.0, "stone": 900.0, "flint": 900.0, "hides": 900.0, "bone": 900.0}
	for i in 600:
		split.pass_time(1.0)
	ok(t2.towns[them].buildings.size() >= 5 and t2.people(them) <= 14 and t2.towns[them].buildings.any(func(q): return q.kind == "guild"), "they build, and stay small")
	ok(split.order_refusal(0, 99, {}) != "" and split.army(0, first.id).is_empty(), "the army they left is gone")
	split.guild.raise(0, split.guild.best(0))
	var fresh: Dictionary = split.armies(0)[-1]
	split.recruit(0, fresh.id, "clubs")
	fresh.cards[0].done = 1.0
	ok(split.order_refusal(0, fresh.id, {"player": them, "town": true}) == "", "they can be stormed like anybody else")
	# The caves have rebels too, and theirs stay down there.
	var under := build({"world_seed": 5, "homes": PackedStringArray(["deep", "land", "land", "sea"]), "player_count": 4})
	var t3 := WGTowns.new(under, tables)
	var a3 := WGArmies.new(t3, tables)
	var spot := t3.rebel_spot(0, 700.0, 1900.0)
	ok(t3.towns[0].home == "deep" and spot != Vector2.INF and t3.layer_at(spot) == 0 and t3._stands("deep", spot), "there is room for rebels in the Deep Dark")
	if spot != Vector2.INF:
		var more := t3.add_rebels(0, spot, tables.commander.rebels)
		a3.settle_in(more, 1)
		more.goods = {"food": 900.0, "wood": 900.0, "stone": 900.0, "flint": 900.0, "hides": 900.0, "bone": 900.0}
		for i in 400:
			a3.pass_time(1.0)
		ok(more.home == "deep" and more.buildings.size() >= 3, "and they build there")
	# In a campaign.
	var c := _campaign()
	var land: Array = c.towns.towns.filter(func(n): return n.home == "land").map(func(n): return n.player)
	var p: int = land[0]
	for n in c.towns.towns:
		n.auto = false
	var mine := _gang(c, p)
	_rich(c.towns, c.armies, p)
	mine.who = c.towns.person(c.towns.towns[p], WGTowns.take_id(c.towns.towns[p]))
	var led: Dictionary = c.armies.armies(p)[0]
	c.owned.append({"id": "honest_axe", "player": p, "card": -1, "island": 1, "story": ""})
	var prize: String = c.items.keys().filter(func(id): return c.items[id].for == "gang" and c._fits(id, mine))[0]
	c.owned.append({"id": prize, "player": p, "card": mine.id, "island": 1, "story": ""})
	mine.item = prize
	mine.merge({"to": led.chief.id, "bond": 1.0}, true)
	var nations := c.towns.towns.size()
	var tries := 0
	while c.towns.towns.size() == nations and tries < 200:
		tries += 1
		var out := c.armies.guild.relieve(p, led.id, "retire")
		if out.do != "defect":
			# Once more, with the same people.
			c.towns.clock += 1.0
			for n in c.towns.towns[p].folk.duplicate():
				if n.who.id == mine.to or c.armies.guild.bench(p).has(n.who) or n == c.towns.towns[p].folk[-1]:
					c.towns.towns[p].folk.erase(n)
					led.chief = n.who
					break
			if not led in c.armies.armies(p):
				c.towns.towns[p].war.armies.push_front(led)
			if not mine in led.cards:
				led.cards.append(mine)
			mine.to = led.chief.id
			mine.bond = 1.0
	ok(c.towns.towns.size() == nations + 1 and c.stands.size() == nations + 1 and c.wins.size() == nations, "a campaign takes note of rebels")
	var r := nations
	ok(c._record(prize).player == r and c._record("honest_axe").player == p, "a gang takes its rare item along")
	ok(not c.is_cold(r) and c.towns.boon(r, "gather") > 0.99, "they have no embers, and don't mind")
	led = _first(c.armies, p)
	_storm(c, p, r)
	ok(c.stands[p].taken == 0 and c.stands[r].taken == 0, "there is no ember to win from them")
	_storm(c, r, p)
	ok(c.stands[r].taken == 1 and c.stands[p].home == 2, "but they can take one")
	_storm(c, p, r)
	ok(c.stands[p].taken == 1 and c.stands[r].taken == 0, "and lose it again")
	for n in c.nodes.all():
		c.nodes.owners[n.id] = r
	c.pass_time(2.0)
	ok(c.over.is_empty() and c.reset.is_empty() and not c.can_win(r) and c._leader() != r, "rebels can't win an island")
	c.nodes.owners.clear()
	var again := WGCampaign.from_dict(bytes_to_var(var_to_bytes(c.to_dict())), tables)
	again.open(WGArmies.new(WGTowns.from_dict(bytes_to_var(var_to_bytes(c.towns.to_dict())), c.towns._world, tables), tables), c.towns._world.config)
	ok(again.wins.size() == nations and again.stands.size() == nations + 1 and again.to_dict() == c.to_dict(), "a campaign with rebels comes back as it was")
	c.towns.towns[p].war.rest = 0.0
	c.pass_time(12.0)
	ok(c.armies.grudges.get(r, {}).get("player", -1) == p, "they have a grudge")
	# On to the next island.
	var named: Dictionary = c.towns.towns[p].folk[-1].who
	c.armies.guild.rename(p, named.id, "Lady Turnip")
	var commander: String = led.chief.name
	c._end(p, "nodes")
	c.sail()
	ok(c._record(prize).is_empty() and not c._record("honest_axe").is_empty(), "what rebels had is lost to the world")
	_settle_on(c, c.config())
	ok(c.towns.towns.size() == nations and c.stands.size() == nations, "they stay behind")
	ok(c.armies.guild.bench(p).any(func(o): return o.name == commander) and c.towns.towns[p].folk.any(func(v): return v.who.name == "Lady Turnip" and v.who.id == v.id), "commanders and named goblins come along")
	var ids := c.armies.guild.everybody(p).map(func(o): return o.who.id)
	ok(ids.all(func(i): return ids.count(i) == 1), "nobody shares a number")


## Nations left alone for half an hour, at two speeds.
func wars() -> void:
	var tables := WGTables.load_default()
	var w := build({"world_seed": 5})
	var ends := []
	var fought := {}
	for step: float in [1.0, 2.5]:
		var t := WGTowns.new(w, tables)
		t.towns[0].auto = true
		var a := WGArmies.new(t, tables, WGBogarite.new(w, tables))
		a.battle_over.connect(func(r): fought[r.war.type] = fought.get(r.war.type, 0) + 1)
		while t.clock < 1799.9:
			a.pass_time(step)
		ends.append(t.to_dict().towns.hash())
		ok(t.towns.all(func(n): return n.folk.size() >= 3), "no nation dies out")
		ok(t.towns.any(func(n): return not n.war.ideas.is_empty()), "nations have ideas")
	print("  fought: ", fought)
	ok(ends[0] == ends[1], "wars go the same at any speed")
	ok(not fought.is_empty(), "nations go to war by themselves")


func battle_screen() -> void:
	var ui: Control = load("res://addons/world_generator/ui/world_preview.tscn").instantiate()
	ui._config.size = 512
	var small := root.size
	root.size = Vector2i(1280, 860)
	ui._config.world_seed = 5
	root.add_child(ui)
	ui._build.pressed.emit()
	while ui.world == null or ui._thread.is_started() or ui._space.terrain.relief == null:
		await process_frame
	ui._in_3d.button_pressed = true
	ui._show_town.button_pressed = true
	for i in 20:
		await process_frame
	ui._town_tools._pause.button_pressed = true
	var t: WGTowns = ui._towns
	var a: WGArmies = ui._armies
	_rich(t, a, 0)
	var mine: Dictionary = a.armies(0)[0]
	var hud: WGTownHud = ui._town_hud
	var move := func(o: Control, at: Vector2) -> void:
		var e := InputEventMouseMotion.new()
		e.position = at
		o.gui_input.emit(e)
	var press := func(o: Control, at: Vector2, down: bool) -> void:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		o.gui_input.emit(e)
	for i in 5:
		await process_frame
	ok(hud.book.spots.any(func(s): return s.what.get("unit", "") == "clubs"), "unit cards are in the book at the side")
	# A card dragged from the book into the first army.
	var card: Array = hud.book.spots.filter(func(s): return s.what.get("unit", "") == "clubs")
	var slot: Array = hud.book.spots.filter(func(s): return s.what.get("army", -1) == mine.id)
	if card and slot:
		move.call(ui._space.overlay, card[0].box.get_center())
		press.call(ui._space.overlay, card[0].box.get_center(), true)
		await process_frame
		move.call(ui._space.overlay, slot[0].box.get_center())
		await process_frame
		press.call(ui._space.overlay, slot[0].box.get_center(), false)
	ok(mine.cards.size() == 1 and mine.cards[0].kind == "clubs", "a card dropped on an army joins it")
	a.recruit(0, mine.id, "slings")
	a.recruit(0, mine.id, "shields")
	for c in mine.cards:
		c.done = 1.0
	var foe: Dictionary = t.towns.filter(func(n): return n.player != 0 and n.home == t.towns[0].home)[0]
	mine.at = foe.buildings[0].at + Vector2(3, 1)
	a._declare("town", [t.towns[0], mine], [foe, {}], foe.buildings[0].at, {})
	var b: WGBattleHud = ui._battle_hud
	var wait := 0
	while b.battle == null and wait < 2000:
		await process_frame
		wait += 1
	ok(b.visible and b.battle != null and b.battle.stage == "muster", "the battle opens on its own field")
	if b.battle == null:
		ui.queue_free()
		return
	for i in 4:
		await process_frame
	var o: Control = b.view.overlay
	var stopped := t.clock
	var g: Dictionary = b.battle.groups[0]
	ok(b.battle.groups.filter(func(q): return q.side == 0).all(func(q): return b._pennant(q) != Vector2.INF), "every gang of the player is in sight")
	# Set a gang down elsewhere.
	var was: Vector2 = g.at
	var to := b.battle.field.near(b.battle.field.starts[0] + (was - b.battle.field.starts[0]).rotated(1.6) * 2.5)
	move.call(o, b._pennant(g))
	press.call(o, b._pennant(g), true)
	move.call(o, b.on_screen(b.scene.ground(to)))
	await process_frame
	press.call(o, b.on_screen(b.scene.ground(to)), false)
	ok(g.at != was and g.at.distance_to(to) < 40.0, "a gang can be set down elsewhere before the horn")
	b._use("horn")
	wait = 0
	while b.battle.stage == "muster" and wait < 3000:
		await process_frame
		wait += 1
	ok(b.battle.stage == "fight" and not b.battle.sides[0].auto, "the horn starts the fight, and the player gives the orders")
	g.at = b.battle.chief_of(0).at
	for f in g.folk:
		f.at = g.at
	for i in 3:
		await process_frame
	b._use("glass")
	var clock := b.battle.clock
	for i in 5:
		await process_frame
	ok(b.battle.clock == clock, "the hourglass stops the time")
	b._use("glass")
	b.battle.sides[0].hand = ["courage_soup"]
	b.battle.sides[0].rest = 0.0
	for i in 2:
		await process_frame
	var spots: Array = b._spots.filter(func(s): return s.what.has("card"))
	ok(spots.size() == 1, "the hand lies at the bottom")
	if spots:
		var from: Vector2 = spots[0].box.position + Vector2(30, 30)
		move.call(o, from)
		await process_frame
		press.call(o, from, true)
		var there := Vector2(b.size.x * 0.5, b.size.y * 0.45)
		move.call(o, there)
		await process_frame
		press.call(o, there, false)
		ok(b.battle.sides[0].hand.is_empty() and b.battle.effects.any(func(e): return e.card == "courage_soup"), "a card dropped on the field works")
	b.battle.play_out()
	for i in 5:
		await process_frame
	ok(b.battle.stage == "over" and not b._report.is_empty() and mine.busy < 0, "the end is reported and settled")
	ok(t.clock == stopped, "the map waits for a battle")
	# The report ignores clicks for its first second.
	await create_timer(1.3).timeout
	press.call(o, Vector2(400, 400), true)
	press.call(o, Vector2(400, 400), false)
	for i in 5:
		await process_frame
	ok(not b.visible and a.wars.is_empty(), "a click leads back to the map")
	ui.queue_free()
	root.size = small
	await process_frame


# --- Campaigns -----------------------------------------------------------------------------

func _campaign(changes := {}) -> WGCampaign:
	var tables := WGTables.load_default()
	var conf := config({"world_seed": 5}.merged(changes, true))
	var c := WGCampaign.new(tables)
	_settle_on(c, conf)
	return c


## Puts the towns of a campaign on their next island. Every nation runs itself.
func _settle_on(c: WGCampaign, conf: WGConfig) -> WGWorld:
	var tables := WGTables.load_default()
	var w := WGGenerator.new(tables).generate(conf)
	var editor := WGEditor.new(w, null)
	editor.plays.assign(c.mark(w, tables).plays)
	editor.apply_all()
	w = editor.world
	var towns := WGTowns.new(w, tables)
	for t in towns.towns:
		t.auto = true
	c.open(WGArmies.new(towns, tables, WGBogarite.new(w, tables)), conf)
	return w


## Lets nation them lose a town battle against nation who. fates are of the gangs of both.
func _storm(c: WGCampaign, who: int, them: int, fates := [], winner := 0) -> void:
	var a := _first(c.armies, who)
	c.armies._declare("town", [c.towns.towns[who], a], [c.towns.towns[them], _first(c.armies, them)], c.towns.hearth(them).at, {})
	var war: Dictionary = c.armies.wars[-1]
	if war.has("task"):
		WorkerThreadPool.wait_for_task_completion(war.task)
		war.task = -1
	c.armies.settle(war, {"winner": winner, "type": "town", "fates": fates, "best": {}})


func _gang(c: WGCampaign, who: int, kind := "clubs") -> Dictionary:
	var t := c.towns.towns[who]
	var card := {"id": t.war.next, "kind": kind, "done": 1.0, "left": 1.0, "kills": 0, "won": 0}
	t.war.next += 1
	_first(c.armies, who).cards.append(card)
	return card


static func _fate(side: int, card: Dictionary, kills := 0, out := "", left := 0.8) -> Dictionary:
	return {"side": side, "card": card.id, "kind": card.kind, "out": out, "left": left, "kills": kills}


func campaign() -> void:
	var tables := WGTables.load_default()
	ok(tables.errors.is_empty() and tables.items.size() == 16 and tables.ages.size() == 6, "the campaign tables are fine")
	for i in tables.items + tables.ages.map(func(a): return {"id": "age_" + a.id}) + tables.endings.map(func(e): return {"id": e.picture}):
		ok(WGDeckHud.picture(i.id) != null, "there is a picture for " + i.id)
	var broken := WGTables.load_default()
	broken.add_data({"items": [{"id": "odd", "for": "gang", "gives": {"smell": 2}}]})
	broken.validate()
	ok(broken.errors.size() == 1, "an item with a boon nobody knows is refused")
	var better := WGBattle.better({"health": 10, "act": "line"}, {"health": 1.5, "range": 2.0})
	ok(better.health == 15.0 and not better.has("range"), "a boon changes only what a unit has")

	var c := _campaign()
	ok(c.untouched() and c.over.is_empty() and c.stands.size() == c.towns.towns.size(), "a campaign waits for the first second")
	var land: Array = c.towns.towns.filter(func(t): return t.home == "land").map(func(t): return t.player)
	var a: int = land[0]
	var b: int = land[1]
	var heard := []
	c.news.connect(func(who, _them, what): heard.append([who, what]))
	var found := []
	c.awarded.connect(func(one, how): found.append([one.id, one.player, how]))

	# Embers.
	_storm(c, a, b, [], 1)
	ok(c.stands[a].taken == 0 and c.stands[b].home == 3, "a town that holds keeps its embers")
	_storm(c, a, b)
	ok(c.stands[a].taken == 1 and c.stands[b].home == 2, "storming a town takes an ember")
	_storm(c, b, a)
	ok(c.stands[a].taken == 0 and c.stands[a].home == 3 and c.stands[b].taken == 1, "stolen embers are lost first")
	var haste := c.towns._haste(c.towns.towns[b])
	c.stands[b].home = 1
	c.stands[b].taken = 0
	_storm(c, a, b)
	ok(c.is_cold(b) and [a, "cold"] in heard and c.towns._haste(c.towns.towns[b]) < haste, "a cold hearth slows a town down")
	_storm(c, a, b)
	ok(c.stands[a].taken == 1, "a cold hearth has nothing left to take")

	# Rare items.
	var hero := _gang(c, a)
	var foe := _gang(c, b)
	_storm(c, a, b, [_fate(0, hero, 5), _fate(1, foe, 1, "ran")])
	ok(c.owned.is_empty(), "an ordinary battle earns nothing")
	_storm(c, a, b, [_fate(0, hero, 80), _fate(1, foe, 1, "ran")])
	ok(c.owned.size() == 1 and hero.has("item") and c.owned[0].card == hero.id and c.items[hero.item].for == "gang", "a gang that does insanely well earns a rare item")
	var boon: Dictionary = c.armies.setup_of({"type": "town", "seed": 1, "sides": [{"player": a, "army": c.armies.armies(a)[0].id}, {"player": b, "army": -1}]}).sides[0].gangs[0].boon
	ok(boon == c.items[hero.item].gives, "the item goes into battle with its gang")
	var prize: String = hero.item
	_storm(c, b, a, [_fate(0, foe, 3), _fate(1, hero, 2, "dead", 0.0)])
	ok(c.owned[0].player == b and c.owned[0].card == -1 and found[-1][2] == "taken", "whoever wipes a gang out takes its item")
	for army in c.armies.armies(b):
		army.path = PackedVector2Array()
		army.job = {"do": "home"}
		army.runs = false
	ok(c.give(a, prize, 1) != "" and c.give(b, prize, foe.id) == "" and foe.item == prize, "its new owner hands it to a gang")
	ok(c.give_refusal(b, prize, 99999) != "", "nobody can hold it")
	var few := _gang(c, a)
	var many := [_gang(c, b), _gang(c, b), _gang(c, b)]
	_storm(c, a, b, [_fate(0, few, 6)] + many.map(func(m): return _fate(1, m, 1, "ran")))
	ok(few.has("item") and c.feats.luck == 1, "winning against all odds is luck")
	var before := c.towns._haste(c.towns.towns[a])
	c.owned.append({"id": "honest_axe", "player": a, "card": -1, "island": 1, "story": ""})
	c.owned.append({"id": "second_hat", "player": a, "card": -1, "island": 1, "story": ""})
	var slots := c.armies.slots(a)
	c._refresh()
	ok(c.towns._haste(c.towns.towns[a]) > before * 1.1 and c.armies.slots(a) == slots + 1, "items for the town work for the whole town")

	# Files.
	var w: WGWorld = c.towns._world
	w.towns = c.towns.to_dict()
	w.campaign = c.to_dict()
	ok(w.save("user://test_campaign.bgw") == OK, "a campaign saves")
	var back := WGWorld.load_file("user://test_campaign.bgw")
	var again := WGCampaign.from_dict(back.campaign, tables)
	again.open(WGArmies.new(WGTowns.from_dict(back.towns, back, tables), tables, WGBogarite.new(back, tables)), back.config)
	ok(again.to_dict() == c.to_dict() and again.armies.slots(a) == slots + 1, "a campaign comes back as it was")
	w.campaign = {}
	w.towns = {}

	# The end of an island and the voyage.
	c.towns.towns[a].auto = false
	c._end(a, "nodes")
	ok(c.over.how == "nodes" and c.over.winner == a and c.wins[a] == 1 and c.final.is_empty(), "a victory is noted")
	var stopped := c.clock
	c.pass_time(5.0)
	ok(c.clock == stopped, "time stands still on an island that is over")
	var first := c.age()
	c.sail()
	var conf := c.config()
	ok(c.island == 2 and c.age() != first and c.age().id == "medieval" and conf.world_seed != 5 and "kings_roots" in c.cards(), "the great reset skips to the Medieval Age, and the next island remembers")
	ok(c.aboard.any(func(o): return o.card.item == prize and o.player == b), "gangs with rare items come along")
	w = _settle_on(c, conf)
	ok(w.starts.size() == c.wins.size(), "everybody finds room on the next island")
	ok(c.towns.towns[a].folk.size() == 6 + int(c.age().folk) and c.towns.towns[a].goods.food > 100.0, "the age brings more goblins and goods")
	ok(c.armies.armies(b).any(func(o): return o.cards.any(func(k): return k.get("item", "") == prize)) and c.item_of(b, c._record(prize).card).id == prize, "the item is still with its gang")

	# A match of two players has a clock.
	c.mode = "pvp"
	c.rules.modes.pvp.players = [a, b]
	c._end(b, "domination")
	c.sail()
	_settle_on(c, c.config())
	ok(c.age().id == "powder", "after the Medieval Age nothing is skipped any more")
	var omens := []
	c.omen.connect(func(card, _n): omens.append(card))
	for share: float in [0.51, 0.71, 0.88, 0.9999]:
		c.clock = share * float(c.rules.doom_seconds)
		c.pass_time(0.4)
	ok(omens.size() == 3 and omens.all(func(o): return tables.cards.any(func(k): return k.id == o)), "three omens announce the end")
	ok(c.over.how == "doom" and c.over.winner == -1 and c.final.is_empty(), "nobody is ahead, so the island is drawn")
	c.sail()
	_settle_on(c, c.config())
	for n in c.nodes.all().slice(0, c.nodes.needed() - 2):
		c.nodes.owners[n.id] = b
	c.clock = float(c.rules.doom_seconds) - 0.1
	c.omens = 3
	c.pass_time(0.4)
	ok(c.over.how == "doom" and c.over.winner == b and c.wins[b] == 2, "whoever is clearly ahead wins when the world ends")
	c.sail()
	_settle_on(c, c.config())
	c._end(-1, "doom")
	ok(c.island == 5 and c.past.size() == 5 and c.final.winner == b, "after five islands the most of them win the campaign")
	c.sail()
	ok(c.island == 5, "nobody sails on after that")
	var shifted := c.config()
	ok(shifted.land_amount >= 0.2 and shifted.temperature_shift <= 0.5, "the settings of an island stay within their limits")

	# The same campaign at any speed. Everybody runs themselves.
	var ends := []
	for step: float in [10.0, 3.7]:
		var one := _campaign({"world_seed": 11, "size": 256})
		while one.clock < 1300.0 and one.over.is_empty():
			one.pass_time(minf(step, 1300.0 - one.clock))
		ends.append([one.to_dict(), one.towns.towns.map(func(t): return [t.folk.size(), t.buildings.size()])].hash())
	ok(ends[0] == ends[1], "a campaign goes the same way at any speed")
	# A whole one.
	var whole := _campaign({"world_seed": 42, "size": 256})
	whole.mode = "pvp"
	for i in 5:
		while whole.over.is_empty():
			whole.pass_time(20.0)
		if whole.final:
			break
		whole.sail()
		_settle_on(whole, whole.config())
	ok(not whole.final.is_empty() and (whole.wins.max() == 3 or whole.island == 5), "a whole campaign plays itself: %s after %d islands" % [whole.wins, whole.island])


## Who controls the bogarite nodes, and the two ways to win.
func nodes() -> void:
	var c := _campaign()
	var n := c.nodes
	var w := c.towns._world
	ok(n.all().size() == w.crystals.filter(func(x): return x.layer <= 0).size() and n.needed() * 2 > n.all().size() and (n.needed() - 1) * 2 <= n.all().size(), "more than half of the %d nodes is %d" % [n.all().size(), n.needed()])
	ok(n.all().all(func(x): return x.layer <= 0) and not n.on("sea").is_empty() and not n.on("deep").is_empty(), "they lie on land, in the sea and in the first caves")
	ok(c.mode == "pve" and c.can_win(0) and not c.can_win(1) and not c.ends() and c.time_left() == INF, "alone, only the player can win and the world doesn't end")
	var heard := []
	c.news.connect(func(who, them, what): heard.append([who, them, what]))
	for t in c.towns.towns:
		t.auto = false
	var land: Array = c.towns.towns.filter(func(t): return t.home == "land").map(func(t): return t.player)
	var a := 0
	var b: int = land.filter(func(p): return p != a)[0]
	# An army takes a node by standing on it.
	var node: Dictionary = n.on(c.towns.towns[a].home).filter(func(x): return x.kind == "wild")[0]
	var stand := func(who: int) -> Dictionary:
		var army := _first(c.armies, who)
		army.job = {"do": "hold", "crystal": node.id}
		army.path = PackedVector2Array()
		army.busy = -1
		army.runs = false
		if c.armies.fit(army).is_empty():
			_gang(c, who)
		return army
	var led: Dictionary = stand.call(a)
	var most := float(c.rules.claim_seconds)
	n.look(most - 1.0)
	ok(n.owner_of(node.id) == -1 and n.claims[node.id].player == a, "it takes a while to take a node")
	var back := WGCampaign.from_dict(bytes_to_var(var_to_bytes(c.to_dict())), WGTables.load_default())
	ok(back._held.claims == n.claims, "a node that is being taken is saved")
	ok(n.look(1.0) == [[node.id, a, -1]] and n.owner_of(node.id) == a, "then it belongs to the nation")
	led.job = {"do": "home"}
	n.look(30.0)
	ok(n.owner_of(node.id) == a, "and stays with it when the army leaves")
	led = stand.call(b)
	n.look(most - 1.0)
	led.job = {"do": "home"}
	n.look(1.0)
	led = stand.call(b)
	n.look(most - 1.0)
	ok(n.owner_of(node.id) == a, "whoever leaves too early begins again")
	ok(n.look(1.0) == [[node.id, b, a]], "another army can take it")
	var other: Dictionary = stand.call(a)
	n.look(100.0)
	ok(n.owner_of(node.id) == b, "nobody takes it while two nations stand there")
	led.job = {"do": "home"}
	other.job = {"do": "home"}
	# Land.
	var near: Dictionary = n.on(c.towns.towns[a].home).filter(func(x): return x.near == a and x.kind == "home")[0]
	n.owners.erase(near.id)
	c.towns.towns[a].buildings.append(c.towns.towns[a].buildings[0].duplicate(true).merged({"id": 9901, "kind": "totem", "at": Vector2(near.pos) + Vector2(1, 1)}, true))
	n.look(1.0)
	ok(n.owner_of(near.id) == a, "a free node inside the border belongs to the nation")
	c.towns.towns[a].buildings.pop_back()
	ok(n.wanted(b) >= 0 and n.owner_of(n.wanted(b)) != b, "a nation knows which node it could go for")
	# People are left in peace, and their nodes as well.
	var calm: Dictionary = c.towns.towns[a]
	c.towns.towns[b].auto = true
	for x in n.all():
		n.owners[x.id] = a if x.id != node.id else -1
	n.owners[node.id] = a
	calm.war.calm = c.towns.clock + 100.0
	ok(n.wanted(b) == -1 and n.wanted(b, a) >= 0, "no computer nation goes for the nodes of a person during the peace")
	calm.war.calm = 0.0
	c.towns.clock += 2000.0
	ok(n.wanted(b) >= 0, "but later on it does")
	c.towns.clock -= 2000.0
	c.towns.towns[b].auto = false
	ok(c.armies._whose({"crystal": node.id}) == a and c.armies._whose({"player": b, "town": true}) == b and c.armies._whose({"cell": Vector2.ZERO}) == -1, "an order knows whom it is aimed at")

	# Towers and nodes.
	var d := _campaign()
	var held := d.nodes
	for t in d.towns.towns:
		t.auto = false
		t.war.ideas.tapping = 1.0
		t.goods = {"food": 5000.0, "wood": 5000.0, "stone": 5000.0}
	var out: Array = held.on("land").filter(func(x): return x.kind == "wild" and d.towns.owner_at(Vector2(x.pos) + Vector2(0.5, 0.5), "land") == -1)
	var far: Dictionary = out[0]
	var there := Vector2(far.pos) + Vector2(0.5, 0.5)
	ok(d.towns.place_refusal(a, "tower", there) != "" and d.towns.places(a, "tower", 99).all(func(p): return p.at != there), "no tower on a node outside the border that is nobody's")
	held.owners[far.id] = b
	ok("controls" in d.towns.place_refusal(a, "tower", there), "nor on one of somebody else")
	held.owners[far.id] = a
	ok(d.towns.place_refusal(a, "tower", there) == "" and d.towns.places(a, "tower", 99).any(func(p): return p.at == there), "but on one that the nation controls (%s)" % d.towns.place_refusal(a, "tower", there))
	ok(d.towns.build(a, "tower", there) == "", "it goes up")
	var tower: Dictionary = d.towns.towns[a].buildings[-1]
	d.towns.finish(d.towns.towns[a], tower)
	d.armies.works._look_after(1.0)
	d.armies.works._look_after(1.0)
	var full: float = tower.store.get("bogarite", 0.0)
	ok(full > 0.0 and d.armies.works.yield_of(tower) > 0.0, "and draws")
	held.owners[far.id] = b
	d.armies.works._look_after(1.0)
	ok(tower.store.bogarite == full and d.armies.works.yield_of(tower) == 0.0 and d.armies.works.taken_by(a, tower) == b, "until somebody else controls the node")
	held.owners[far.id] = a
	d.armies.works._look_after(1.0)
	ok(tower.store.bogarite > full, "and again once it is back")

	# More than half of them.
	n.owners.clear()
	for x in n.all().slice(-n.needed()):
		n.owners[x.id] = b
	c._watch_nodes()
	ok(c.reset.is_empty(), "a nation of the computer doesn't set off the great reset")
	for x in n.all().slice(-n.needed()):
		n.owners[x.id] = a
	c._watch_nodes()
	ok(c.reset.get("player", -1) == a and [a, -1, "reset"] in heard, "most of the nodes set off the great reset")
	c.pass_time(10.0)
	ok(c.over.is_empty() and c.reset.left < float(c.rules.reset_seconds) - 8.0, "which takes a while")
	# Some of the nodes at home are theirs as well by now.
	for x in n.all().slice(-5):
		n.owners[x.id] = b
	c.pass_time(2.0)
	ok(c.reset.is_empty() and [a, -1, "safe"] in heard, "and stops when a node is lost")
	for x in n.all().slice(-5):
		n.owners[x.id] = a
	c.pass_time(float(c.rules.reset_seconds) + 3.0)
	ok(c.over.get("how", "") == "nodes" and c.over.winner == a and c.reset.is_empty(), "or else wins the island")
	ok(c.ages[c.next_stage()].id == "medieval", "and leads to the Medieval Age")

	# Domination.
	c = _campaign()
	heard = []
	c.news.connect(func(who, them, what): heard.append([who, them, what]))
	for t in c.towns.towns:
		t.auto = false
	var them := c.rivals(0)
	ok(them.size() == c.towns.towns.size() - 1, "alone, everybody else has to be beaten")
	c.stands[0].home = 0
	c.pass_time(2.0)
	ok(not c.is_beaten(0) and c.over.is_empty(), "the player alone is never out")
	c.stands[0].home = 3
	b = land.filter(func(p): return p != 0)[0]
	c.nodes.owners[near.id] = b
	c.stands[b].home = 1
	_storm(c, 0, b)
	c.pass_time(2.0)
	ok(c.is_beaten(b) and [0, b, "beaten"] in heard and c.nodes.owner_of(near.id) == 0 and c.progress(0).domination > 0.1, "a nation without embers is beaten, and its nodes go to the winner")
	for p: int in them:
		c.stands[p].home = 0
		c.stands[p].taken = 0
	c.pass_time(2.0)
	ok(c.over.get("how", "") == "domination" and c.over.winner == 0, "beating everybody wins the island")

	# Two players.
	c = _campaign()
	c.mode = "pvp"
	ok(c.can_win(1) and c.ends() and c.rivals(0) == [1] and c.rivals(1) == [0], "two players only have to beat each other")
	c.stands[0].home = 0
	c.pass_time(2.0)
	ok(c.over.get("winner", -1) == 1 and c.over.how == "domination", "and the second one can win as well")

	# Saves from before there was an age in the middle.
	var tables := WGTables.load_default()
	var old := WGCampaign.from_dict({"island": 4, "clock": 3.0, "first": {}}, tables)
	ok(old.age().id == "powder", "an old campaign is still in the same age")
	ok(WGCampaign.from_dict({"island": 3}, tables).age().id == "iron" and WGCampaign.from_dict({"island": 5}, tables).age().id == "engine", "and so are the others")


func voyage() -> void:
	var ui: Control = load("res://addons/world_generator/ui/world_preview.tscn").instantiate()
	ui._config.size = 512
	var small := root.size
	root.size = Vector2i(1280, 860)
	ui._config.world_seed = 5
	root.add_child(ui)
	ui._fields_size.select(1)
	while ui.world == null or ui._thread.is_started() or ui._space.terrain.relief == null:
		await process_frame
	ui._show_town.button_pressed = true
	# Longer than one step of the towns, however fast the frames are.
	await create_timer(0.5).timeout
	var hud: WGVoyageHud = ui._voyage_hud
	var c: WGCampaign = ui._campaign
	ok(c.clock > 0.0, "the campaign goes on while the town is open")
	var mouse := func(at: Vector2, down: Variant = null) -> void:
		var e: InputEventMouse = InputEventMouseMotion.new() if down == null else InputEventMouseButton.new()
		e.position = hud._corner() + at * hud._scale()
		if down != null:
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = down
		hud._gui_input(e)
	var wait := func(seconds: float) -> void: await create_timer(seconds).timeout
	ui._town_hud._mouse = ui._town_hud._chart.get_center()
	ui._town_hud._grab(ui._town_hud._chart.get_center())
	await process_frame
	ok(hud.visible and hud.mode == "look", "the rolled chart opens")
	var stopped := c.clock
	await wait.call(0.8)
	ok(c.clock == stopped, "time stands still over the chart")
	mouse.call(hud.boat(), true)
	mouse.call(hud.goal(), false)
	ok(hud.visible and hud.mode == "look", "the boat stays as long as the island is not over")
	mouse.call(Vector2(30, 300), true)
	ok(not hud.visible, "the chart rolls up")
	# The world ends.
	var card: Dictionary = {"id": 900, "kind": "clubs", "done": 1.0, "left": 0.5, "kills": 30, "won": 3}
	_first(c.armies, 0).cards.append(card)
	c._award(0, card, "Test.", "glory")
	c.mode = "pvp"
	for n in c.nodes.all().slice(0, c.nodes.needed() - 2):
		c.nodes.owners[n.id] = 0
	c.omens = 3
	c.clock = float(c.rules.doom_seconds) - 0.1
	var plays: int = ui._deck.plays.size()
	c.pass_time(0.4)
	ui._deck_tools._scenes.button_pressed = false
	for i in 900:
		await process_frame
		if hud.visible:
			break
		if ui._hud.visible:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = true
			ui._hud._gui_input(click)
	ok(hud.visible and hud.mode == "over" and ui._deck.plays.size() >= plays, "the world ends with its card, and the chart opens")
	await wait.call(0.8)
	mouse.call(hud.boat(), true)
	mouse.call(hud.boat() + Vector2(20, 60))
	mouse.call(hud.boat() + Vector2(20, 60), false)
	ok(hud.mode == "over", "the boat goes back if it is dropped anywhere")
	mouse.call(hud.boat(), true)
	mouse.call(hud.goal())
	mouse.call(hud.goal(), false)
	ok(hud.mode == "sail", "the boat leaves")
	while hud.mode == "sail":
		await process_frame
	var next: WGCampaign = ui._campaign
	ok(hud.mode == "landed" and next != c and next.island == 2 and next.wins[0] == 1, "the boat arrives at the second island")
	ok(ui._config.size == 512 or ui.world.size == c.first.size, "it is as detailed as the first")
	ok(ui._deck.plays.size() >= 1 and ui._deck.plays.all(func(p): return p.lasts == 0), "the first island left its mark for good")
	ok(next.armies.armies(0)[0].cards.any(func(k): return k.get("item", "") == card.item), "the gang with the rare item came along")
	await wait.call(0.8)
	mouse.call(Vector2(600, 300), true)
	ok(not hud.visible, "everybody goes ashore")
	# Files, and the end of the campaign.
	ui._dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	while ui._space.terrain.relief == null:
		await process_frame
	for i in 10:
		await process_frame
	ui._town_tools._pause.button_pressed = true
	await ui._on_file("user://test_voyage.bgw")
	var saved := next.to_dict()
	ui._dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	ui._on_file("user://test_voyage.bgw")
	while ui._campaign == next:
		await process_frame
	ok(ui._campaign.to_dict() == saved, "a saved campaign opens where it was")
	c = ui._campaign
	c.wins[0] = 2
	c._end(0, "nodes")
	await wait.call(1.0)
	ok(hud.visible and hud.mode == "final" and c.final.winner == 0, "three islands win the campaign")
	mouse.call(hud.boat(), true)
	mouse.call(hud.goal())
	mouse.call(hud.goal(), false)
	while hud.mode == "sail":
		await process_frame
	ok(ui._campaign.island == 1 and ui._campaign.owned.is_empty() and ui._campaign.seed_value != 5 and ui._deck.plays.is_empty(), "another sea starts a new campaign")
	while ui._relief_thread:
		await process_frame
	root.size = small
	ui.queue_free()
	await process_frame


func cities() -> void:
	var tables := WGTables.load_default()
	ok(tables.errors.is_empty(), "the tables of cities are fine")
	var w := build({"world_seed": 5}, tables)
	# Which creature builds what.
	var c := WGCreatures.new(w, tables)
	var before := c.to_dict()
	var ids := c.habits(tables.habits)
	ok(ids.size() == w.starts.size() and ids[0] == "crowd" and c.to_dict() == before, "looking up habits changes no creature, and a player without one has plain goblins")
	for player in range(1, w.starts.size()):
		c.choose_for(player)
		ok(WGCity.habit_of(c.nations[player].body, [], tables.habits) == ids[player], "nation %d already built the way its creature turned out" % player)
	for pair in [["two_legged", "crowd"], ["four_legged", "herd"], ["winged", "roost"], ["serpent", "coil"], ["swimmer", "canal"], ["many_legged", "web"], ["cellar_mole", "burrow"]]:
		ok(WGCity.habit_of(pair[0], [], tables.habits) == pair[1], "%s builds a %s" % pair)
	ok(WGCity.habit_of("four_legged", ["stolen_goosewings"], tables.habits) == "roost", "wings from a card count for more than the legs")
	c.reset(0)
	c.practice.body = "mudsnout"
	c.give(0)
	ok(c.habits(tables.habits)[0] == "herd", "a creature made from a wild animal builds like that animal's body")
	# How much of it there is.
	var last := -1
	for age in 5:
		var n := WGCity.houses(tables.city, 40, age)
		ok(n > last, "age %d has more houses (%d)" % [age, n])
		last = n
	ok(WGCity.houses(tables.city, 6, 4) == 0 and WGCity.houses(tables.city, 9999, 4) == int(tables.city.most), "a camp has none, and there is an end to it")

	var m := w.cell_meters()
	var shapes := {}
	for habit in WGCity.HABITS:
		var t := WGTowns.new(w, tables)
		t.habit_ids.resize(t.towns.size())
		t.habit_ids.fill(habit)
		var me := t.towns[0]
		for kind in ["hut", "camp", "garden", "totem", "hut"]:
			var at := t._choose_spot(me, kind)
			ok(at != Vector2.INF and t._ground_refusal(me, kind, at) == "", "%s: there is room for a %s" % [habit, kind])
			t._add_building(me, kind, at, 1.0)
		var saved := t.to_dict()
		var plan := WGCity.plan(t, 0, 120, "star", 12)
		ok(plan == WGCity.plan(t, 0, 120, "star", 12) and t.to_dict() == saved, "%s: the same town gives the same city, and stays as it was" % habit)
		ok(WGCity.slots(habit, WGCity.salt_of(t, 0)) == WGCity._new_slots(habit, WGCity.salt_of(t, 0)), "%s: planning leaves the places for houses as they were" % habit)
		ok(plan.houses.size() >= 60, "%s: a city finds room for its houses (%d)" % [habit, plan.houses.size()])
		ok(plan.streets.size() > 0 and plan.wall.size() > 20 and plan.gates.size() > 0 and plan.fields.size() > 3, "%s: with streets, a wall, %d gates and %d fields" % [habit, plan.gates.size(), plan.fields.size()])
		var ways := t.supply_lines(0)
		var good := true
		for i in plan.houses.size():
			var h: Dictionary = plan.houses[i]
			good = good and t._stands(me.home, h.at) and t.owner_at(h.at) == 0
			good = good and me.buildings.all(func(b): return b.at.distance_to(h.at) * m > float(t.kinds[b.kind].radius) + WGCity.HOUSE * h.size)
			for j in i:
				good = good and plan.houses[j].at.distance_to(h.at) * m >= WGCity.APART - 0.01
			for way in ways:
				for p: Vector2 in way.path:
					good = good and p.distance_to(h.at) * m > 10.0
		ok(good, "%s: houses stand on their own land, apart, and in nobody's way" % habit)
		var smaller := WGCity.plan(t, 0, 48, "none", 0)
		ok(smaller.houses == plan.houses.slice(0, smaller.houses.size()) and smaller.wall.is_empty(), "%s: a city grows by adding houses, not by moving them" % habit)
		# A new building pushes houses aside, never the other way round.
		var spot: Vector2 = plan.houses[plan.houses.size() / 2].at
		if t._ground_refusal(me, "hut", spot) == "":
			t._add_building(me, "hut", spot, 1.0)
			ok(WGCity.plan(t, 0, 120, "none", 0).houses.all(func(h): return h.at.distance_to(spot) * m > 19.0), "%s: houses make room for a new building" % habit)
		shapes[habit] = hash(plan.houses.map(func(h): return h.at))
		for age in 5:
			for kind in 4:
				var made := WGCityMeshes.house(habit, age, kind)
				ok(made.get_surface_count() == 1 and made.get_aabb().size.y > 5.0 and made.get_aabb().size.y < 90.0, "%s: house %d of age %d has walls and a roof" % [habit, kind, age])
	for age in 6:
		for kind in 4:
			# Smoke wobbles a little.
			var above := WGCityMeshes.house("canal", age, kind).get_aabb()
			var below := WGCityMeshes.house("seabed", age, kind).get_aabb()
			ok(below.end.y > 5.0 and absf(above.end.y - below.end.y - 3.7) < 0.6, "under the sea, house %d of age %d has no stilts" % [kind, age])
	var wet := WGTowns.new(w, tables)
	wet.habit_ids.resize(wet.towns.size())
	wet.habit_ids.fill("canal")
	ok(wet.towns.all(func(n): return wet.style(n.player) == ("seabed" if n.home == "sea" else "canal")) and wet.towns.any(func(n): return n.home == "sea"), "only nations in the sea build on the seabed")
	for n in wet.towns:
		var kinds := {}
		for s in WGCity.plan(wet, n.player, 60, "none", 0).streets:
			kinds[s.kind] = true
		ok(not kinds.has("canal" if n.home == "sea" else "street"), "nobody digs canals into the seabed (%s: %s)" % [n.home, kinds.keys()])
	# Templates: a base that follows one.
	var plans := {}
	for habit in WGCity.HABITS:
		var t := WGTowns.new(w, tables)
		t.habit_ids.resize(t.towns.size())
		t.habit_ids.fill(habit)
		var me := t.towns[0]
		var before_that := t.to_dict()
		var salt := WGCity.salt_of(t, 0)
		var plots := WGCity.plots(habit, salt)
		var apart := true
		var streets := WGCity.streets(habit, salt, 300.0)
		for i in plots.size():
			if plots[i].role == "edge":
				continue
			for j in i:
				apart = apart and plots[i].at.distance_to(plots[j].at) >= 43.9
		ok(plots == WGCity.plots(habit, salt) and apart, "%s: the template is always the same, and its plots don't overlap" % habit)
		ok(plots.filter(func(p): return p.role == "home").size() >= 12 and plots.filter(func(p): return p.role == "work").size() >= 6 and plots.any(func(p): return p.role == "edge"), "%s: it has plots for homes, work and totems" % habit)
		for kind in t.kinds:
			# A new city has no place in the plan of the first one, and pits stand on their deposit.
			if t.kinds[kind].get("start", false) or t.kinds[kind].get("found", false) or t.kinds[kind].has("on"):
				continue
			var some := t.places(0, kind)
			ok(some.size() > 0 and some.all(func(p): return t._ground_refusal(me, kind, p.at) == "" and t.owner_at(p.at) == 0), "%s: free plots for a %s (%d)" % [habit, kind, some.size()])
		ok(t.to_dict() == before_that, "%s: looking at the template changes nothing" % habit)
		plans[habit] = hash(plots)
		for good in WGTowns.GOODS:
			me.goods[good] = 9000.0
		for kind in ["hut", "hut", "garden", "hut", "yard", "hut"]:
			var p: Dictionary = t.places(0, kind)[0]
			ok(t.build(0, kind, p.at, p) == "", "%s: a %s goes up on its plot" % [habit, kind])
			me.buildings[-1].done = 1.0
		var small := WGCity.plan(t, 0, 0, "none", 0)
		ok(small.houses.is_empty() and small.streets.size() > 0, "%s: streets lead to them before there is a city" % habit)
		var again := WGTowns.from_dict(bytes_to_var(var_to_bytes(t.to_dict())), w, tables)
		ok(again.towns[0].buildings[1].plot and is_equal_approx(again.towns[0].buildings[1].turn, me.buildings[1].turn), "%s: a save knows them" % habit)
		var town := WGCity.plan(t, 0, 48, "stone", 0)
		var ring := PackedVector2Array(town.wall.map(func(p): return p[0]))
		var home: Vector2 = t.hearth(0).at
		var most := 0.0
		for p in ring:
			most = maxf(most, p.distance_to(home))
		ok(me.buildings.all(func(b): return b.at.distance_to(home) < most) and town.houses.size() >= 20, "%s: the wall goes around them, and %d houses fit between" % [habit, town.houses.size()])
	var kinds_of_plan := {}
	for h in plans.values():
		kinds_of_plan[h] = true
	ok(kinds_of_plan.size() == WGCity.HABITS.size(), "every habit has its own template")
	var different := {}
	for h in shapes.values():
		different[h] = true
	ok(different.size() == WGCity.HABITS.size(), "every habit gives another city")
	# Nations that run themselves get along with all of them.
	var all := WGTowns.new(w, tables)
	all.habit_ids = PackedStringArray(["crowd", "herd", "roost", "burrow", "canal", "web"])
	all.pass_time(700.0)
	for t in all.towns.slice(1):
		ok(t.buildings.size() > 5 and t.most >= t.folk.size(), "nation %d builds as a %s (%d buildings, %d goblins)" % [t.player, all.habit(t.player), t.buildings.size(), t.folk.size()])
		ok(t.buildings.filter(func(b): return b.get("plot", false)).size() >= 2, "nation %d follows its template" % t.player)


func city_screen() -> void:
	var ui: Control = load("res://addons/world_generator/ui/world_preview.tscn").instantiate()
	ui._config.size = 512
	ui._config.world_seed = 5
	root.add_child(ui)
	ui._build.pressed.emit()
	while ui.world == null or ui._thread.is_started() or ui._space.terrain.relief == null:
		await process_frame
	ui._show_town.button_pressed = true
	ui._town_tools._pause.button_pressed = true
	await process_frame
	var t: WGTowns = ui._towns
	var show: WGTowns3D = ui._space.towns
	ok(t.habit(0) == "crowd" and t.age == 0, "a new game starts in the Stone Age with plain goblins")
	ui._space.look_at_cell(t.hearth(0).at, 500.0, true)
	for i in 5:
		await process_frame
	ok(not show._cities.has(0) or show._cities[0].plan.is_empty(), "a camp is no city")
	t.towns[0].most = 40
	show.dirty = true
	for i in 5:
		await process_frame
	ok(show._cities.has(0) and show._cities[0].rows.keys().any(func(k): return k.begins_with("city_home_crowd")), "houses appear when the town has grown")
	var plants: int = ui._space.scenery.keep_clear.size()
	ok(plants > 10, "and nothing grows through them (%d places)" % plants)
	# When everything changes at once, cities take turns, and none is gone in the meantime.
	for other in t.towns:
		other.most = 40
	show.dirty = true
	for i in 5:
		await process_frame
	var known: Array = show._cities.values()
	show.world = ui.world
	var was_running: bool = show.running
	show.running = true
	for i in known.size():
		show._planned = false
		show._waits = false
		show._put_places(ui._space.camera.position)
		ok(known.filter(func(c): return c.key == 0).size() == known.size() - 1 - i and show._waits == (i < known.size() - 1) and known.all(func(c): return not c.rows.is_empty()), "city %d of %d is planned in a frame of its own" % [i + 1, known.size()])
	show.running = was_running
	ok(known.size() > 1 and show._cities.values() == known, "there is more than one city")
	# A creature with wings.
	ui._creatures.choose_body(0, "winged")
	ui._creature_tools.changed.emit()
	t.age = 4
	show.dirty = true
	for i in 5:
		await process_frame
	ok(t.habit(0) == "roost" and show._cities[0].plan.habit == "roost" and show._cities[0].rows.keys().any(func(k): return k.ends_with("~4")), "a creature with wings and a later age change the city")
	ok(show._cities[0].rows.keys().any(func(k): return k.begins_with("city_wall_star")) and show._cities[0].rows.keys().any(func(k): return k.begins_with("city_bridge")), "with bastions and rope bridges")
	# One more house at a time.
	var count: float = show._cities[0].shown
	t.towns[0].most = 50
	ui._town_tools._pause.button_pressed = false
	for i in 40:
		await process_frame
	var now: float = show._cities[0].shown
	ok(now > count and now <= WGCity.houses(t.city, t.most_people(0), t.age), "new houses go up one after the other (%.1f, %.1f)" % [count, now])
	# The creature sails along to the next island.
	ui._town_tools._pause.button_pressed = true
	ui._campaign._end(0, "nodes")
	ui._on_sail(false)
	while ui._thread.is_started():
		await process_frame
	for i in 5:
		await process_frame
	ok(ui._campaign.island == 2 and ui._creatures.nations[0].body == "winged" and ui._towns.habit(0) == "roost" and ui._towns.age == ui._campaign.stage and ui._campaign.age().id == "medieval", "the creature and its way of building come along to the next island")
	ui.queue_free()
	await process_frame


## Spies: training, taking one thing, being noticed, being caught, and nations that send their own.
func spies() -> void:
	var tables := WGTables.load_default()
	ok(tables.errors.is_empty() and not tables.spy.is_empty(), "the rules for spies are fine")
	var c := _campaign()
	var t := c.towns
	var a := c.armies
	var sp := a.spies
	var land: Array = t.towns.filter(func(n): return n.home == "land").map(func(n): return n.player)
	var me: int = land[0]
	var them: int = -1
	for q in land.slice(1):
		if them < 0 and not t.route(me, t.hearth(me).at, t.hearth(q).at).is_empty():
			them = q
	ok(them >= 0, "there is somebody to steal from")
	for n in t.towns:
		n.auto = false
		n.war.rest = 100000.0
	# Nobody has a sense for spies to begin with.
	t.sharp = []
	t.habit_ids = PackedStringArray(range(t.towns.size()).map(func(_p): return "crowd"))
	sp._snow.clear()
	var heard := []
	sp.told.connect(func(who, what, other, item, _at): heard.append([who, what, other, item]))
	ok(sp.train(me) != "", "a spy needs a Clubbing Ground")
	_rich(t, a, me)
	_rich(t, a, them)
	var folk := t.people(me)
	var used: Array = a.armies(me).map(func(x): return a.slots_used(x))
	ok(sp.train(me) == "" and t.people(me) == folk and a.armies(me).map(func(x): return a.slots_used(x)) == used, "a goblin becomes a spy and takes no slot of an army")
	ok(sp.train(me) != "" and sp.order(me, {"steal": them}) != "", "there is only one, and it has to be trained first")
	a.pass_time(40.0)
	var s := sp.spy(me)
	ok(sp.fit(me) and [me, "trained", -1, ""] in heard, "training ends")
	ok(sp.order_refusal(me, {"steal": me}) != "", "nobody steals from home")
	var sea: Array = t.towns.filter(func(n): return n.home == "sea")
	if not sea.is_empty():
		ok(sp.order_refusal(me, {"steal": sea[0].player}) != "", "a spy from land can't breathe down there")

	# One rare item, unseen all the way.
	c.owned.append({"id": "honest_axe", "player": them, "card": -1, "island": 1, "story": ""})
	c.owned.append({"id": "itchy_map", "player": them, "card": -1, "island": 1, "story": ""})
	c._refresh()
	var gone := func(until: Callable, most: float) -> bool:
		var left := most
		while left > 0.0 and not until.call():
			a.pass_time(0.2)
			left -= 0.2
		return until.call()
	ok(sp.order(me, {"steal": them}) == "" and s.phase == "go", "it sets out")
	ok(gone.call(func(): return s.phase == "take", 900.0) and not sp.seen_by(them, me), "it stands in the middle of their town and nobody sees it")
	ok(sp.watches(me, them), "and tells home what it sees there")
	ok(gone.call(func(): return sp.carries(s), 60.0) and c.items_of(them).size() == 1 and c.items_of(me).is_empty(), "it takes one thing, and nobody has that thing until it is home")
	ok(heard.any(func(h): return h[0] == them and h[1] == "gone"), "the owner misses it")
	ok(sp.order(me, {"steal": them}) != "", "its hands are full")
	var saved: Dictionary = bytes_to_var(var_to_bytes(t.to_dict()))
	ok(gone.call(func(): return s.phase == "home", 900.0) and c.items_of(me).size() == 1 and c.items_of(them).size() == 1, "at home the item belongs to the thief")
	var boon: String = c.items_of(me)[0].id
	ok(t.boon(me, c.items[boon].gives.keys()[0]) > 1.0, "and works for the town of the thief")
	var twin := WGTowns.from_dict(saved, t._world, tables)
	var b := WGArmies.new(twin, tables)
	ok(b.spies.carries(b.spies.spy(me)), "a spy with its hands full is saved")

	# No rare items: one sack.
	c.owned.clear()
	c._refresh()
	sp.order(me, {"steal": them})
	gone.call(func(): return s.phase == "take", 900.0)
	var had: float = 0.0
	for good in WGTowns.ALL:
		t.towns[them].goods[good] = 0.0
	t.towns[them].goods.wood = 90.0
	ok(gone.call(func(): return sp.carries(s), 60.0) and s.load == {"wood": float(tables.spy.sack)} and t.towns[them].goods.wood < 60.0, "without anything rare it takes one sack")
	had = t.towns[me].goods.wood
	gone.call(func(): return s.phase == "home", 900.0)
	ok(t.towns[me].goods.wood >= had + float(tables.spy.sack), "which counts at home")

	# What gives it away.
	var home: Vector2 = t.hearth(them).at
	var spot := t._beside(t.towns[them], {"at": home, "radius": 90.0}, 2)
	ok(sp.noticed(them, me, spot, true) == "", "a town of plain goblins notices nothing")
	t.habit_ids[them] = "web"
	var clock := t.clock
	var shook := 0
	for i in 400:
		t.clock = clock + i
		shook += int(sp.noticed(them, me, spot, true) == "web")
		ok(sp.noticed(them, me, spot, false) == "", "webs don't shake under somebody who stands") if i % 100 == 0 else null
	ok(shook > 50 and shook < 200, "webs shake under somebody who walks (%d of 400)" % shook)
	t.habit_ids[them] = "herd"
	var smelled := 0
	var saw := 0
	for i in 400:
		t.clock = clock + i * 7.0
		smelled += int(sp.noticed(them, me, spot, false) == "nose")
	ok(smelled > 60 and smelled < 220, "noses depend on the wind (%d of 400)" % smelled)
	t.habit_ids[them] = "crowd"
	t.sharp = [them]
	for i in 400:
		t.clock = clock + i * 1.0
		saw += int(sp.noticed(them, me, spot, false) == "eyes")
	ok(saw > 40 and saw < 200, "true sight blinks (%d of 400)" % saw)
	t.clock = clock
	t.sharp = []
	t.towns[them].war.ideas.third_eye = 1.0
	a.research.refresh(t.towns[them])
	ok("eyes" in sp.senses(them), "true sight can be thought of")
	t.towns[them].war.ideas.erase("third_eye")
	for i in t._world.biomes.size():
		sp._snow[i] = true
	ok(sp.noticed(them, me, spot, true) == "snow" and sp.noticed(them, me, spot, false) == "", "snow shows tracks")
	sp._snow.clear()
	var beasts: Dictionary = a.armies(them)[0]
	_led(t, them, beasts)
	beasts.cards.append({"id": 901, "kind": "tuskers", "done": 1.0, "left": 1.0, "kills": 0, "won": 0})
	ok(sp.noticed(them, me, beasts.at, false) == "beasts", "beasts smell it")
	beasts.cards.clear()
	t.towns[them].goods = {"food": 900.0, "wood": 900.0, "stone": 900.0, "flint": 900.0, "hides": 900.0, "bone": 900.0}
	ok(sp.train(them) == "", "the others train a spy too")
	sp.spy(them).done = 1.0
	var met := 0
	for i in 40:
		t.clock = clock + i
		met += int(sp.noticed(them, me, sp.spy(them).at, false) == "spy")
	t.clock = clock
	ok(met > 5 and met < 20, "a spy at home notices another one, when it is awake")
	t.towns[them].war.spy = {}

	# Noticed spies can't take anything, and an army nearby catches them. No battle comes of it.
	var due := []
	a.battle_due.connect(func(war): due.append(war))
	c.owned.append({"id": "honest_axe", "player": them, "card": -1, "island": 1, "story": ""})
	sp.order(me, {"steal": them})
	gone.call(func(): return s.phase == "take", 900.0)
	s.wait = 3.0
	for i in 40:
		s.seen[them] = 5.0
		a.pass_time(0.2)
	ok(s.phase == "take" and not sp.carries(s) and is_equal_approx(s.wait, 3.0), "nobody takes anything while somebody looks")
	s.seen.clear()
	ok(gone.call(func(): return sp.carries(s), 20.0), "once they look away it goes on")
	var guards: Dictionary = a.armies(them)[1]
	_led(t, them, guards)
	guards.cards.append({"id": 902, "kind": "clubs", "done": 1.0, "left": 1.0, "kills": 0, "won": 0})
	ok(a.order(them, guards.id, {"spy": me}) != "", "nobody can chase what nobody sees")
	guards.at = s.at
	guards.was = s.at
	a.pass_time(0.4)
	ok(not sp.spy(me).is_empty(), "an army next to it walks right past")
	s.seen[them] = 60.0
	guards.at = t.hearth(them).at + Vector2(1, 0)
	guards.was = guards.at
	s.at = t._beside(t.towns[them], {"at": home, "radius": 300.0}, 4)
	s.was = s.at
	s.path = PackedVector2Array()
	s.phase = "watch"
	s.job = {"do": "watch", "cell": s.at, "player": them}
	ok(a.order(them, guards.id, {"spy": me}) == "", "now an army can be sent after it")
	ok(gone.call(func(): return s.phase == "back", 30.0), "it runs from the army")
	s.path = PackedVector2Array()
	s.phase = "watch"
	s.seen[them] = 60.0
	guards.at = s.at
	a.pass_time(0.4)
	ok(sp.spy(me).is_empty() and due.is_empty(), "an army that gets hold of it catches it without a battle")
	ok(c.items_of(them).size() == 1 and c.items_of(them)[0].player == them, "what it had goes back")
	ok(heard.any(func(h): return h[1] == "caught" and h[0] == me) and heard.any(func(h): return h[1] == "got" and h[0] == them), "both sides hear about it")
	a.pass_time(120.0)
	ok(a.is_home(them, guards), "the army goes home again")
	ok(sp.train(me) == "", "the slot is free for the next one")

	# An island ends while a spy carries something.
	s = sp.spy(me)
	s.done = 1.0
	s.item = "honest_axe"
	s.of = them
	c.owned[0].player = -1
	sp.bring_in()
	ok(c.items_of(me).size() == 1 and not sp.carries(s), "what is on the way comes along on the boat")

	# A save without spies, and everybody on their own at two speeds.
	var old := t.to_dict()
	for n: Dictionary in old.towns:
		n.war.erase("spy")
		n.war.erase("spy_rest")
	var again := WGArmies.new(WGTowns.from_dict(old, t._world, tables), tables)
	again.pass_time(10.0)
	ok(again.spies.spy(me).is_empty(), "older saves get an empty slot")
	var ends := []
	var did := {}
	var long := 2100.0
	for step: float in [1.0, 2.5]:
		var free := WGTowns.new(t._world, tables)
		free.towns[0].auto = true
		free.habit_ids = PackedStringArray(["web", "herd", "roost", "coil", "burrow", "crowd", "canal", "web"].slice(0, free.towns.size()))
		var x := WGArmies.new(free, tables)
		x.spies.told.connect(func(_who, what, _other, _item, _at): did[what] = did.get(what, 0) + 1)
		while free.clock < long - 0.1:
			x.pass_time(step)
			# Few spies get home with something, so this waits for the first one.
			if ends.is_empty() and free.clock > long - 0.1 and not did.has("home") and long < 3600.0:
				long += 300.0
		ends.append(free.to_dict().towns.hash())
	print("  spies: %s in %d s" % [did, long])
	ok(ends[0] == ends[1], "spies do the same at any speed")
	ok(did.has("stole") and did.has("home") and did.has("spotted"), "nations send spies and notice them")


func spy_screen() -> void:
	var ui: Control = load("res://addons/world_generator/ui/world_preview.tscn").instantiate()
	ui._config.size = 512
	var small := root.size
	root.size = Vector2i(1280, 860)
	ui._config.world_seed = 5
	root.add_child(ui)
	ui._build.pressed.emit()
	while ui.world == null or ui._thread.is_started() or ui._space.terrain.relief == null:
		await process_frame
	ui._in_3d.button_pressed = true
	ui._show_town.button_pressed = true
	for i in 20:
		await process_frame
	ui._town_tools._pause.button_pressed = true
	var t: WGTowns = ui._towns
	var a: WGArmies = ui._armies
	var hud: WGTownHud = ui._town_hud
	_rich(t, a, 0)
	var o: Control = ui._space.overlay
	var move := func(at: Vector2) -> void:
		var e := InputEventMouseMotion.new()
		e.position = at
		o.gui_input.emit(e)
	var press := func(at: Vector2, down: bool) -> void:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		o.gui_input.emit(e)
	for i in 5:
		await process_frame
	var spot := func(key: String) -> Vector2: return hud.book.spots.filter(func(s): return s.what.has(key))[0].box.get_center()
	move.call(spot.call("novice"))
	press.call(spot.call("novice"), true)
	await process_frame
	move.call(spot.call("spy"))
	await process_frame
	press.call(spot.call("spy"), false)
	var s := a.spies.spy(0)
	ok(not s.is_empty() and a.armies(0).all(func(x): return x.cards.is_empty()), "the card of a spy goes into its own slot")
	s.done = 1.0
	var foe: int = t.towns.filter(func(n): return n.player != 0 and n.home == t.towns[0].home and a.spies.order_refusal(0, {"steal": n.player}) == "")[0].player
	ui._space.look_at_cell(t.hearth(foe).at, 500.0, true)
	for i in 20:
		await process_frame
	move.call(spot.call("spy"))
	press.call(spot.call("spy"), true)
	var there := hud._on_screen(ui._space.terrain.to_world(t.hearth(foe).at, true))
	move.call(there)
	await process_frame
	ok(hud._held.has("spy") and hud._target.get("steal", -1) == foe and hud._why == "", "held over another town, it would steal there")
	press.call(there, false)
	ok(s.phase == "go" and s.job.player == foe, "dropped there, it sets out")
	# It stands in their town. Its own nation sees it, theirs does not.
	s.at = t._beside(t.towns[foe], {"at": t.hearth(foe).at, "radius": 60.0}, 2)
	s.was = s.at
	s.path = PackedVector2Array()
	s.phase = "watch"
	var shown := func(who: int) -> bool:
		ui._space.towns.eyes = who
		ui._space.towns.dirty = true
		ui._space.wake()
		for i in 4:
			await process_frame
		return ui._space.towns.seen_spies.any(func(x): return x.player == 0)
	ok(await shown.call(0), "a player sees the own spy")
	ok(not await shown.call(foe), "the others don't")
	s.seen[foe] = 5.0
	ok(await shown.call(foe), "until they notice it")
	await shown.call(0)
	move.call(spot.call("spy"))
	await process_frame
	ok(hud.book.report().size() >= 2, "the slot tells what the spy sees")
	root.size = small
	ui.queue_free()


## The panel of the Guild Hall: opened from the map, names, picking commanders and the question before one goes.
func guild_screen() -> void:
	var ui: Control = load("res://addons/world_generator/ui/world_preview.tscn").instantiate()
	ui._config.size = 512
	var small := root.size
	root.size = Vector2i(1280, 860)
	ui._config.world_seed = 5
	root.add_child(ui)
	ui._build.pressed.emit()
	while ui.world == null or ui._thread.is_started() or ui._space.terrain.relief == null:
		await process_frame
	ui._in_3d.button_pressed = true
	ui._show_town.button_pressed = true
	for i in 20:
		await process_frame
	ui._town_tools._pause.button_pressed = true
	var t: WGTowns = ui._towns
	var a: WGArmies = ui._armies
	var hud: WGTownHud = ui._town_hud
	var panel: WGGuildHud = ui._guild_hud
	var o: Control = ui._space.overlay
	var click := func(at: Vector2) -> void:
		var m := InputEventMouseMotion.new()
		m.position = at
		o.gui_input.emit(m)
		await process_frame
		for down in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = down
			e.position = at
			o.gui_input.emit(e)
			await process_frame
	var button := func(text: String) -> Button:
		for b in panel._slab.find_children("*", "Button", true, false):
			if b.text == text and not b.is_queued_for_deletion():
				return b
		return null
	var all_text := func() -> String:
		return "\n".join(panel._slab.find_children("*", "Label", true, false).map(func(l): return l.text))
	await click.call(hud._stock.get_center())
	ok(panel.visible and "Build a Guild Hall" in all_text.call(), "a click on the stock shows everybody, also without a hall")
	ok(panel._lists.folk.find_children("*", "Button", true, false).size() == t.people(0), "one line for each goblin")
	var clock := t.clock
	ui._town_tools._pause.button_pressed = false
	for i in 20:
		await process_frame
	ok(t.clock == clock, "the world stands still meanwhile")
	ui._town_tools._pause.button_pressed = true
	button.call("Close").pressed.emit()
	ok(not panel.visible, "and it closes")
	_rich(t, a, 0)
	t.towns[0].war.armies.clear()
	t.towns[0].buildings.filter(func(b): return b.kind == "guild")[0].done = 1.0
	# A goblin on the map.
	var v: Dictionary = t.towns[0].folk[0]
	ui._space.look_at_cell(v.at, 60.0, true)
	for i in 20:
		await process_frame
	await click.call(hud._on_screen(ui._space.terrain.to_world(v.at, true)))
	ok(panel.visible and panel.chosen >= 0 and not t.villager(0, panel.chosen).is_empty(), "a click on a goblin opens it there")
	panel.choose(v.id)
	panel._field.text = "Grandma Fungus"
	panel._field.text_submitted.emit("Grandma Fungus")
	ok(v.who.name == "Grandma Fungus" and v.who.own, "a name can be written")
	for i in 3:
		await process_frame
	button.call("Command a new army").pressed.emit()
	var first: Dictionary = a.armies(0)[0]
	ok(first.chief.get("name", "") == "Grandma Fungus", "one click makes a commander")
	for kind in ["clubs", "slings"]:
		a.recruit(0, first.id, kind)
	for c in first.cards:
		c.done = 1.0
		c.bond = 1.0
		c.to = first.chief.id
	# The question. Everything it says is in the rules.
	for how in WGGuild.HOW:
		panel.ask(first.id, how)
		var said: String = all_text.call()
		ok(a.guild.outlook(0, first.id, how).all(func(x): return "%d%%" % roundi(x.chance * 100.0) in said), "%s: all chances are shown" % how)
		var before := var_to_bytes(t.to_dict())
		panel.back()
		ok(panel.visible and panel.asked.is_empty() and var_to_bytes(t.to_dict()) == before, "%s: thinking better of it costs nothing" % how)
	# It fits every window.
	for wide in [Vector2i(1024, 640), Vector2i(1920, 1080), Vector2i(1280, 860)]:
		root.size = wide
		for view in 2:
			if view == 1:
				panel.ask(first.id, "retire")
			for i in 4:
				await process_frame
			var room := Rect2(Vector2.ZERO, panel.size).grow(1.0)
			ok(room.encloses(panel._slab.get_rect()) and panel._slab.get_rect().grow(1.0).encloses(Rect2(panel._slab.position, panel._slab.get_combined_minimum_size())), "%s, view %d: it fits (%s, needs %s)" % [wide, view, panel._slab.size, panel._slab.get_combined_minimum_size()])
			panel.asked = {}
			panel._fill()
	panel.ask(first.id, "retire")
	panel.decide()
	ok(panel.asked.came.do in ["defect", "shrink", "nothing"] and first.chief.is_empty(), "it happens")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	panel._input(escape)
	ok(panel.visible and panel.asked.is_empty(), "Escape goes one step back")
	panel._input(escape)
	ok(not panel.visible, "and then out")
	# Goblins dropped on the book.
	root.size = Vector2i(1280, 860)
	t.towns[0].war.armies.clear()
	t.towns[0].war.bench.clear()
	var send := func(at: Vector2, down := -1) -> void:
		var e: InputEventMouse = InputEventMouseMotion.new()
		if down >= 0:
			e = InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = down == 1
		e.position = at
		o.gui_input.emit(e)
		await process_frame
	var line := func() -> Vector2: return hud.book.spots.filter(func(x): return x.what.has("raise"))[0].box.get_center()
	var take := func(id: int) -> void:
		ui._space.look_at_cell(t.villager(0, id).at, 60.0, true)
		for i in 20:
			await process_frame
		var at := hud._on_screen(ui._space.terrain.to_world(t.villager(0, id).at, true))
		await send.call(at)
		await send.call(at, 1)
	hud.book.page = 0
	await take.call(t.towns[0].folk[1].id)
	var id := hud._held_id
	var called: String = t.villager(0, id).who.name
	await send.call(line.call())
	ok(id >= 0 and hud._target.has("raise") and hud._why == "" and hud._order_text(hud._target) == "Command a new army", "a goblin can be held over the line for a new army")
	await send.call(line.call(), 0)
	ok(a.armies(0).size() == 1 and a.armies(0)[0].chief.name == called and a.slots_used(a.armies(0)[0]) == 0 and hud._held_id < 0 and not panel.visible, "and dropped there it commands one, with all slots free")
	await take.call(t.towns[0].folk[2].id)
	id = hud._held_id
	await send.call(hud.book.spots.filter(func(x): return x.what.has("army"))[0].box.get_center())
	ok(called in hud._why, "an army has only one commander")
	await send.call(hud.book.spots.filter(func(x): return x.what.has("unit"))[0].box.get_center())
	await send.call(hud.book.spots.filter(func(x): return x.what.has("unit"))[0].box.get_center(), 0)
	ok(not t.villager(0, id).is_empty() and hud._held_id < 0 and a.armies(0).size() == 1, "anywhere else in the book nothing happens")
	await send.call(hud.book.spots.filter(func(x): return x.what.has("unit"))[0].box.get_center(), 1)
	await send.call(line.call())
	ok(hud._held.has("unit") and "commander" in hud._why, "a unit card can't start an army")
	await send.call(line.call(), 0)
	ok(a.armies(0).size() == 1 and a.armies(0)[0].cards.is_empty(), "and doesn't")
	await send.call(line.call())
	await send.call(line.call(), 1)
	await send.call(line.call(), 0)
	ok(panel.visible, "a click on the line opens the Guild Hall")
	panel.close()
	a._add_army(t.towns[0], t.person(t.towns[0], 9001))
	a._add_army(t.towns[0], t.person(t.towns[0], 9002))
	await process_frame
	await process_frame
	ok(not hud.book.spots.any(func(x): return x.what.has("raise")), "with all armies there the line is gone")
	root.size = small
	ui.queue_free()


## The old map that takes over from far away.
func war_map() -> void:
	for changes: Dictionary in [{"world_seed": 5}, {"world_seed": 9, "size": 256, "land_amount": 0.2}, {"world_seed": 12, "land_amount": 0.85, "mountain_amount": 0.0}]:
		var w := build(changes)
		var before := digest(w)
		var s := WGSurvey.make(w)
		var name := "seed %d" % w.config.world_seed
		var again := WGSurvey.make(w)
		ok(s.signs == again.signs and s.names == again.names and s.title == again.title and s.land.get_data() == again.land.get_data(), name + ": the same world gives the same map")
		ok(digest(w) == before, name + ": drawing a map does not change the world")
		var wrong := 0
		var land := 0
		for sign in s.signs:
			if sign.what in ["whirl", "cave"]:
				continue
			land += 1
			var c := Vector2i(sign.at * w.size)
			wrong += int(w.water[w.index(c)] != WGWorld.Water.NONE)
		ok(land > 40 and wrong <= land / 100, name + ": hills and trees stand on dry land (%d of %d do not)" % [wrong, land])
		# Along the drawn coast. Cells right on it may fall on either side.
		var off := 0
		var sure := 0
		for i in 4000:
			var at := Vector2(WGHash.unit(61, i), WGHash.unit(62, i))
			if absf(s.coast_at(at)) > 0.008:
				sure += 1
				off += int((s.coast_at(at) > 0.0) == (w.water[w.index(Vector2i(at * w.size))] == WGWorld.Water.OCEAN))
		ok(sure > 2000 and off < sure / 100, name + ": the drawn coast is the real one (%d of %d wrong)" % [off, sure])
		for one in s.names:
			ok(Rect2(0, 0, 1, 1).has_point(one.at) and one.text != "", name + ": %s is on the map" % one.text)
	var ui: Control = load("res://addons/world_generator/ui/world_preview.tscn").instantiate()
	ui._config.size = 512
	ui._config.world_seed = 5
	var small := root.size
	root.size = Vector2i(1280, 860)
	root.add_child(ui)
	ui._fields_size.select(1)
	while ui.world == null or ui._thread.is_started() or ui._space.terrain.relief == null or ui._space.war_map.working():
		await process_frame
	var space: WGView3D = ui._space
	var map := space.war_map
	var w: WGWorld = ui.world
	var settle := func() -> void:
		for i in 400:
			if not space.is_processing():
				break
			space._process(0.05)
	space.show_all(true)
	settle.call()
	ok(map.covers() and map.shown(), "the whole world is a map")
	ok(not space.is_processing(), "the view rests on the map")
	var apart := 0.0
	for s in w.starts:
		var cell := Vector2(s.pos) + Vector2(0.5, 0.5)
		apart = maxf(apart, map.spot(cell).distance_to(space.to_screen(cell)))
		apart = maxf(apart, map.spot(space.cell_under(map.spot(cell))).distance_to(map.spot(cell)))
	ok(apart < 5.0, "what is under the pointer is what the map shows there (%.1f pixels off)" % apart)
	ok(space.aim().pitch > 1.4, "the map is seen from above")
	# Everything that needs the land takes the map away.
	ui._edit.button_pressed = true
	settle.call()
	ok(map.amount == 0.0 and is_equal_approx(space.terrain.height_scale, space.tallness), "the brush works on the land, not on paper")
	ui._edit.button_pressed = false
	settle.call()
	ok(map.covers(), "the map comes back after editing")
	space.tallness = 3.0
	settle.call()
	map.enabled = false
	settle.call()
	ok(map.amount == 0.0 and is_equal_approx(space.terrain.height_scale, 3.0), "without the map the land has the height that was chosen")
	map.enabled = true
	space.tallness = 2.0
	settle.call()
	space.start_driving(w)
	ok(map.amount == 0.0 and is_equal_approx(space.terrain.height_scale, 2.0) and space.car.position.y >= space.terrain.smooth_height(Vector2(space.car.position.x, space.car.position.z)) - 1.0, "a car starts on the land")
	space.stop_driving()
	space.show_all(true)
	settle.call()
	space.directed = true
	ok(map.amount == 0.0 and is_equal_approx(space.terrain.height_scale, 2.0), "cutscenes start on the land")
	space.directed = false
	space.look_at_cell(space.looking_at(), 3000.0, true)
	settle.call()
	ok(map.amount == 0.0 and not map.visible and is_equal_approx(space.terrain.height_scale, 2.0), "from close by there is no map")
	await ui._show_layer(0)
	space.show_all(true)
	settle.call()
	ok(map.amount == 0.0, "caves have no war map")
	await ui._show_layer(-1)
	# Armies on it.
	ui._show_town.button_pressed = true
	for i in 6:
		await process_frame
	ui._town_tools.visible = false
	space.show_all(true)
	settle.call()
	var armies: WGArmies = ui._armies
	for who in 2:
		_gang(ui._campaign, who)
	var seen := map._armies()
	ok(seen.size() == 2, "armies are on the map (%d)" % seen.size())
	for one in seen:
		var found: Dictionary = ui._town_hud._find(one.at)
		ok(found.get("army", -1) == one.army and found.get("player", -1) == one.player, "the army of nation %d can be picked up from the map" % (one.player + 1))
	# A world that changed gets a new map once somebody looks.
	space.look_at_cell(Vector2(w.starts[0].pos), 800.0, true)
	settle.call()
	var old := map._survey
	map.show_world(w)
	for i in 20:
		await process_frame
	ok(map._survey == old and map._task < 0, "nobody draws maps while nobody looks")
	space.show_all(true)
	var tries := 0
	while map.working() and tries < 2000:
		tries += 1
		await process_frame
	ok(map._survey != old and not map.working(), "the map is drawn anew when it is looked at")
	ui.queue_free()
	root.size = small
	await process_frame


# --- The game around it ----------------------------------------------------------------------

## The main menu, F1, the pause menu, and a campaign that is saved and continued.
func menu() -> void:
	var small := root.size
	root.size = Vector2i(1280, 800)
	var game := WGGameShell.new()
	# Never touches the campaign somebody is playing.
	game.save_file = "user://test_campaign.bgw"
	game.settings_file = "user://test_settings.cfg"
	for file in ["user://test_campaign.bgw", "user://test_campaign_before.bgw", "user://test_settings.cfg"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
	root.add_child(game)
	await process_frame
	var key := func(code: Key) -> void:
		var e := InputEventKey.new()
		e.keycode = code
		e.pressed = true
		root.push_input(e)
	var arrive := func() -> void:
		while game.at == WGGameShell.At.LOADING:
			await process_frame
	var plates := game.menu.buttons
	ok(game.menu.visible and game.tool == null, "the game starts in the main menu, without a world")
	ok(plates.multi.disabled and plates.cont.disabled and not plates.new.disabled, "what is not there yet cannot be pressed")
	for shape in [Vector2(800, 600), Vector2(1920, 1080), Vector2(3440, 1440)]:
		game.menu.size = shape
		game.menu._lay_out()
		ok(plates.values().all(func(b): return Rect2(Vector2.ZERO, shape).encloses(b.get_rect())), "every plate is on a screen of %s" % shape)
	plates.new.pressed.emit()
	ok(game._kind == "new", "New Game asks for the island first")
	key.call(KEY_ESCAPE)
	ok(game._kind == "" and game.at == WGGameShell.At.MENU, "Esc goes back")
	game.start_game({"world_seed": 5, "size": 512, "player_count": 4, "sea_player_count": 1})
	await arrive.call()
	var tab: Control = game.tool
	ok(game.at == WGGameShell.At.WORLD and tab.world.starts.size() == 4, "a new game makes its island")
	ok(not tab.dev and not tab._panel.visible and not tab._toolbar.visible and not tab._town_tools.visible, "the dev tools are hidden")
	for i in 20:
		await process_frame
	ok(tab._town_hud.visible and tab._town_hud.settling() and tab._towns.clock == 0.0, "time waits until the player has chosen where the town starts")
	for i in 60:
		await process_frame
	var hearth: Vector2 = tab._towns.hearth(0).at
	var on: Vector2 = tab._town_hud._on_screen(tab._space.terrain.to_world(hearth, true)) + Vector2(60, 25)
	var move := InputEventMouseMotion.new()
	move.position = on
	tab._space.overlay.gui_input.emit(move)
	await process_frame
	ok(tab._space.towns.ghost.get("moves", false) and tab._town_hud._place.text != "", "the hand carries the hearth (%s)" % tab._town_hud._place.get("text", ""))
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = on
		tab._space.overlay.gui_input.emit(click)
	if tab._town_hud.settling():
		tab._towns.settle(0, hearth)
	var wait := Time.get_ticks_msec() + 5000
	while tab._towns.clock == 0.0 and Time.get_ticks_msec() < wait:
		await process_frame
	ok(not tab._town_hud.settling() and tab._space.towns.ghost.is_empty() and tab._towns.clock > 0.0, "the town is played without them")
	key.call(KEY_F1)
	ok(tab.dev and tab._panel.visible and tab._toolbar.visible and tab._town_tools.visible, "F1 shows the dev tools")
	key.call(KEY_F1)
	ok(not tab.dev and not tab._panel.visible and tab._town_hud.visible, "F1 hides them again")
	var space: WGView3D = tab._space
	var strokes := func(node: GeometryInstance3D) -> float:
		var width = node.material_override.get_shader_parameter("smooth_ink")
		return 0.0 if width == null else width
	ok(space._holder.stretch_shrink > 1 and strokes.call(space.terrain) == 0.0, "the game starts in large pixels")
	game._show_settings(game._close_sheet)
	var tick: CheckBox = game._sheet.find_children("", "CheckBox", true, false)[2]
	tick.button_pressed = false
	ok(space._holder.stretch_shrink == 1 and strokes.call(space.terrain) >= 1.0 and strokes.call(space._ink) >= 1.0, "without the pixelated look the world is drawn smoothly")
	ok(tab._town_hud._art > WGTownHud.ART, "and so are the buildings on the shelf")
	var late := MeshInstance3D.new()
	late.material_override = ShaderMaterial.new()
	late.material_override.shader = preload("res://addons/world_generator/view3d/prop.gdshader")
	space.stage().add_child(late)
	space.wake()
	for i in 3:
		await process_frame
	ok(strokes.call(late) >= 1.0, "what is built later is drawn smoothly too")
	late.queue_free()
	game._keep_settings()
	var again := WGGameShell.new()
	again.settings_file = game.settings_file
	again._load_settings()
	ok(again.settings.pixelated == false, "the choice is remembered")
	ok(again.settings.cutscenes == true, "cutscenes are on at first")
	var scenes_too: CheckBox = game._sheet.find_children("*", "CheckBox", true, false).filter(func(c): return c.get_parent().get_child(0).text == "Cutscenes")[0]
	scenes_too.button_pressed = false
	ok(not tab._deck_tools.cutscenes and not tab._deck_tools._scenes.button_pressed, "the settings turn cutscenes off in a running game")
	tab._deck_tools._scenes.button_pressed = true
	again._load_settings()
	ok(game.settings.cutscenes and again.settings.cutscenes, "and the dev tools turn them on again")
	again.free()
	tick.button_pressed = true
	ok(space._holder.stretch_shrink > 1 and strokes.call(space.terrain) == 0.0 and tab._town_hud._art == WGTownHud.ART, "the large pixels come back")
	game._close_sheet()
	# Esc first lets go of what is in the hand.
	tab._town_hud._pressed = true
	key.call(KEY_ESCAPE)
	ok(not paused, "Esc does not pause while the hand is full")
	tab._town_hud._let_go()
	key.call(KEY_ESCAPE)
	ok(paused and game._kind == "pause", "Esc pauses")
	var clock: float = tab._towns.clock
	for i in 10:
		await process_frame
	ok(tab._towns.clock == clock, "nothing happens during the pause")
	key.call(KEY_ESCAPE)
	ok(not paused and game._kind == "", "and Esc goes on")
	_rich(tab._towns, tab._campaign.armies, 0)
	tab._towns.towns[0].most = 150
	tab._campaign.owned.append({"id": "honest_axe", "player": 0, "card": -1, "island": 1, "story": ""})
	tab._campaign._refresh()
	ok(tab._campaign.armies.spies.train(0) == "", "a spy is trained")
	tab._towns.towns[0].goods.wood = 77.0
	var houses := WGCity.houses(tab._towns.city, 150, tab._towns.age)
	var habits: PackedStringArray = tab._towns.habit_ids
	# The war map has no need for the toolbar.
	tab._space._distance_to = tab._space._farthest()
	tab._space._jump()
	tab._space.wake()
	# It is drawn by a thread, which takes a while on a busy computer.
	var patience := Time.get_ticks_msec() + 60000
	while not tab._space.war_map.covers() and Time.get_ticks_msec() < patience:
		await process_frame
	ok(tab._space.war_map.covers(), "the war map opens without the dev tools")
	ok(await game.save_game(), "the campaign is saved")
	clock = tab._towns.clock
	game.to_menu()
	ok(game.menu.visible and game.tool == null and not plates.cont.disabled, "the main menu offers to continue")
	plates.cont.pressed.emit()
	await arrive.call()
	ok(game.campaign and game.tool._towns.clock >= clock and game.tool._towns.towns[0].goods.wood >= 77.0, "Continue goes on where it was saved")
	var back: WGTowns = game.tool._towns
	ok(not game.tool._campaign.armies.spies.spy(0).is_empty() and game.tool._campaign.items_of(0).size() == 1, "with its spy and its rare item")
	ok(houses > 0 and WGCity.houses(back.city, back.most_people(0), back.age) >= houses and back.habit_ids == habits, "and its grown city")
	game.to_menu()
	# A new campaign keeps the old file.
	game.start_game({"world_seed": 6, "size": 256, "player_count": 2, "sea_player_count": 0})
	await arrive.call()
	ok(game.at == WGGameShell.At.WORLD and FileAccess.file_exists(game.save_file), "a new game does not touch the save by itself")
	await game.save_game()
	ok(FileAccess.file_exists("user://test_campaign_before.bgw"), "the campaign before is kept")
	game.to_menu()
	key.call(KEY_F1)
	await arrive.call()
	ok(game.tool.dev and not game.campaign and not game.tool._show_town.button_pressed, "F1 in the main menu opens the world generator")
	ok(not await game.save_game(), "its worlds never replace the campaign")
	game.queue_free()
	auto_accept_quit = true
	root.size = small
	await process_frame


func lobby() -> void:
	var small := root.size
	root.size = Vector2i(1280, 720)
	var t := WGTables.load_default()
	# Rules of the table.
	for roll in 12:
		var l := WGLobby.new(2 + roll % 11, roll, t)
		l.size = Vector2(1280, 720)
		root.add_child(l)
		l.set_process(false)
		var body: String = l.creatures.bodies.keys()[roll % l.creatures.bodies.size()]
		var home := l.creatures.spawn_of(body)
		for i in roll * 20:
			l._others_play(0.1)
		l.press("body", body)
		l.press("crate")
		ok(l.creatures.nations[0].hand.is_empty(), "no cards before the body")
		ok(Rect2(0.3, 0.3, 0.4, 0.4).has_point(l._guy.eye()), "the Shady Guy's eye glows in his face")
		l.press("bell")
		ok(l.step == WGLobby.Step.CARDS and l.creatures.nations[0].body == body, "the bell takes the %s" % body)
		ok(range(1, l.seats.size()).any(func(i): return l.creatures.spawn_of(l.creatures.nations[i].body) == home), "somebody else starts in the %s too" % home)
		ok(["sea", "deep"].all(func(h): return l.result().homes.count(h) <= 5), "caves and seabed are not crowded")
		l.press("bell")
		ok(l.step == WGLobby.Step.CARDS, "the bell waits for the cards")
		l.press("crate")
		var hand: Array = l.creatures.nations[0].hand
		ok(hand.size() == l.creatures.draws_of(body), "the crate holds the cards of the body")
		var first: String = hand[0]
		var before: Array = hand.duplicate()
		l.press("card", first)
		l.press("crate")
		hand = l.creatures.nations[0].hand
		ok(first in hand and hand.size() == before.size() and l.creatures.nations[0].redrawn, "the redraw leaves the kept card")
		before = hand.duplicate()
		l.press("crate")
		ok(l.creatures.nations[0].hand == before, "and there is only one")
		# Twice, because a lunchbox makes room for cards that did not fit before.
		for id: String in before + before:
			if id in l.creatures.nations[0].hand:
				l.play(id)
		l.press("bell")
		ok(l.step == WGLobby.Step.NAME and not l.creatures.nations[0].done, "a full creature gets a name")
		l.press("back")
		ok(l.step == WGLobby.Step.CARDS and l.creatures.take_back(0, l.creatures.nations[0].cards[-1]), "there is a way back to the cards")
		for id: String in l.creatures.nations[0].hand.duplicate():
			if id in l.creatures.nations[0].hand:
				l.creatures.play(0, id)
		l.press("bell")
		l._name.text = "  Uncle [b]Leg{s}  " if roll % 2 else "   "
		l.press("bell")
		ok(l.step == WGLobby.Step.REVEAL, "the bell confirms it")
		var mine := l.creatures.creature(0)
		ok(mine.name == ("Uncle b Leg s" if roll % 2 else mine.kind), "it has its name, or is called what it is")
		ok(l.creatures.nations.all(func(n): return n.done), "and so are all the others")
		l.press("share")
		ok(not l.can_see(1) or l.seats[1].shows, "a cloth hides a creature")
		ok(not l.seats[0].shows, "and the player can use one too")
		l.queue_free()
	var l := WGLobby.new(2, 3, t)
	root.add_child(l)
	l.press("drop")
	ok(l.seats.size() == 2, "two nations are the least")
	for i in 20:
		l.press("add")
	ok(l.seats.size() == WGLobby.MOST_SEATS and l.creatures.nations.size() == l.seats.size(), "the table has an end")
	var mood: String = l.seats[1].temper
	l.press("temper", "1")
	ok(l.seats[1].temper != mood, "a click changes a mood")
	for shape in [Vector2(800, 600), Vector2(1920, 1080), Vector2(3440, 1440)]:
		l.size = shape
		for box: Rect2 in [WGLobby.BAR, WGLobby.BELL, WGLobby.PANEL, WGLobby.CRATE]:
			ok(Rect2(Vector2.ZERO, shape).grow(1).encloses(l._r(box)), "everything is on a screen of %s" % shape)
	l.queue_free()
	await process_frame

	# The album stays from game to game.
	var folder := "user://test_creature_book"
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	var album := WGAlbum.new(folder)
	var some := WGCreatures.new(null, t)
	some.gather(1, 9)
	some.choose_for(0)
	some.call_it(0, "A name that is much too long for any tag")
	var image := Image.create_empty(176, 132, false, Image.FORMAT_RGBA8)
	image.fill(Color.TOMATO)
	ok(album.add(some.creature(0), "sea", image) == OK and album.add(some.creature(0).merged({"name": "Two"}, true), "land", null) == OK, "creatures are added")
	album = WGAlbum.new(folder)
	ok(album.pages.size() == 2 and album.pages[0].name.length() <= WGAlbum.LONGEST and album.pages[0].home == "sea", "and read again")
	ok(album.picture(album.pages[0]).get_size() == Vector2(176, 132) and album.picture(album.pages[1]) != null, "with their pictures")
	var book := WGHandbook.new(t, "album", album)
	root.add_child(book)
	ok(book.chapter == "album" and book.chapters[-1].id == "album" and book._text.find_children("*", "HFlowContainer", true, false)[0].get_child_count() == 2, "they are in the back of the handbook")
	book.queue_free()
	var broken := FileAccess.open(folder.path_join(WGAlbum.LIST), FileAccess.WRITE)
	broken.store_string("[{")
	broken.close()
	album = WGAlbum.new(folder)
	ok(album.pages.is_empty() and FileAccess.file_exists(folder.path_join(WGAlbum.LIST + ".broken")), "a broken list is kept aside")
	album.add(some.creature(0), "sea", image)
	ok(album.pages[0].picture != "0001.png", "and no old picture is written over")
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))

	# From the menu into the caves, and back again from the save.
	var game := WGGameShell.new()
	game.album_folder = folder
	game.save_file = "user://test_campaign.bgw"
	if FileAccess.file_exists(game.save_file):
		DirAccess.remove_absolute(game.save_file)
	root.add_child(game)
	await process_frame
	var key := func(code: Key) -> void:
		var e := InputEventKey.new()
		e.keycode = code
		e.pressed = true
		root.push_input(e)
	game.menu.buttons.new.pressed.emit()
	game._sheet.find_children("*", "Button", true, false).filter(func(b): return b.text == "Begin")[0].pressed.emit()
	ok(game.at == WGGameShell.At.LOBBY and game.lobby and game._kind == "", "Begin opens the lobby")
	key.call(KEY_H)
	ok(game._kind == "handbook", "H opens the handbook there")
	key.call(KEY_ESCAPE)
	ok(game._kind == "" and game.at == WGGameShell.At.LOBBY and game.lobby.has_focus(), "and Esc closes it")
	key.call(KEY_ESCAPE)
	ok(game._kind == "leave", "Esc asks before leaving")
	game.to_menu()
	ok(game.lobby == null and game.menu.visible, "and the way out leads to the menu")
	game.open_lobby({"world_seed": 5, "size": 512, "player_count": 4})
	var table := game.lobby
	table.press("body", "many_legged")
	key.call(KEY_ENTER)
	table.press("crate")
	table.press("crate")
	for id: String in table.creatures.nations[0].hand.duplicate():
		table.play(id)
	key.call(KEY_ENTER)
	ok(table.step == WGLobby.Step.NAME and table._name.has_focus(), "the tag waits for a name")
	key.call(KEY_H)
	ok(game._kind == "", "H is a letter there")
	table._name.text = "Aunt Beetle"
	key.call(KEY_ENTER)
	ok(table.step == WGLobby.Step.REVEAL, "Enter confirms it")
	while table._taking:
		await process_frame
	ok(game.album.pages.size() == 1 and game.album.pages[0].name == "Aunt Beetle" and game.album.pages[0].home == "deep", "it is stamped into the album")
	key.call(KEY_ENTER)
	ok(game.at == WGGameShell.At.LOBBY, "the first bell only turns the page")
	table._step_time = 10.0
	var brought := table.result()
	var name: String = table.creatures.creature(0).name
	key.call(KEY_ENTER)
	ok(game.at == WGGameShell.At.LOADING and game.lobby == null, "the last bell starts the match")
	while game.at == WGGameShell.At.LOADING:
		await process_frame
	ok(game.at == WGGameShell.At.WORLD, "the island is there")
	for round in 2:
		var tab: Control = game.tool
		var world: WGWorld = tab.world
		ok(world.starts.size() == 4 and range(4).all(func(i): return world.starts[i].get("home", "land") == brought.homes[i]), "everybody starts where the body belongs")
		ok(tab._towns.layer_of(0) == 0, "the many-legged one starts in the Deep Dark")
		ok(tab._creatures.creature(0).name == name, "its creature came along with its name")
		ok(tab._config.tempers == brought.tempers or world.config.tempers == brought.tempers, "and the moods")
		for i in 30:
			await process_frame
		ok(tab._town_hud.settling() == (round == 0), "the hearth is set down once, and a save remembers it")
		if round == 0:
			var home: Vector2 = tab._towns.hearth(0).at
			ok(tab._towns.clock == 0.0 and tab._towns.settle(0, home) == "", "there is a place for it in the Deep Dark")
		var wait := Time.get_ticks_msec() + 5000
		while tab._towns.clock == 0.0 and Time.get_ticks_msec() < wait:
			await process_frame
		ok(tab._town_hud.visible and tab._towns.clock > 0.0, "the town lives down there")
		ok(tab._space.towns.people(0).spec.get("name", "") == name, "and everybody in it looks like the creature")
		if round == 0:
			ok(await game.save_game(), "it can be saved")
			game.to_menu()
			game.continue_game()
			while game.at == WGGameShell.At.LOADING:
				await process_frame
	game.queue_free()
	auto_accept_quit = true
	root.size = small
	await process_frame


func handbook() -> void:
	var small := root.size
	root.size = Vector2i(1280, 800)
	var t := WGTables.load_default()
	var words := func(book: WGHandbook) -> String:
		var out := ""
		for l in book._text.find_children("*", "RichTextLabel", true, false):
			out += l.get_parsed_text() + "\n"
		for l in book._text.find_children("*", "Label", true, false):
			out += l.text + "\n"
		return out
	var book := WGHandbook.new(t)
	root.add_child(book)
	await process_frame
	ok(book.chapters.size() > 15 and book.chapter == "start", "the handbook opens at its first chapter")
	var all := ""
	var texts := {}
	for c: Dictionary in book.chapters:
		book.turn_to(c.id)
		await process_frame
		texts[c.id] = words.call(book)
		all += texts[c.id]
		ok(book.chapter == c.id and texts[c.id].length() > 100, "%s has something to say" % c.title)
		ok(not "{" in texts[c.id] and not "**" in texts[c.id] and not "<null>" in texts[c.id], "every number of %s is in the tables" % c.title)
		for block: Variant in c.text:
			if block is Dictionary and block.has("picture"):
				ok(WGHandbook.picture(block.picture + ".webp") != null, "the picture %s is there" % block.picture)
			if block is Dictionary and block.has("cards"):
				ok(not book._faces(block.cards).is_empty(), "there are cards of the kind %s" % block.cards)
	for list: Array in [t.town_buildings, t.gangs, t.ideas, t.habits, t.giants, t.make_bases, t.make_parts]:
		for one: Dictionary in list:
			ok(one.name in all, "%s is in the handbook" % one.name)
	var cards := {"battle_cards": t.battle_cards, "items": t.items, "ages": t.ages, "endings": t.endings.filter(func(e): return e.how != WGCampaign.PAST), "bodies": t.bodies, "creature_cards": t.creature_cards, "world_cards": t.cards}
	for kind: String in cards:
		var faces: Array = book._faces(kind)
		var used: bool = book.chapters.any(func(c): return c.text.any(func(b): return b is Dictionary and b.get("cards", "") == kind))
		ok(used and faces.size() == cards[kind].size(), "every one of the %s is shown" % kind)
		ok(faces.all(func(f): return ["name", "text", "rule", "color", "label", "corner"].all(func(k): return f[0].has(k)) and WGDeckHud.picture(f[1]) != null), "with words and a picture")
	for g in t.gangs:
		ok(g.has("animal") or g.id in WGHandbook.SHEETS.units[1], "%s has its picture" % g.name)
	for b in t.town_buildings:
		ok(WGHandbook.SHEETS.values().any(func(s): return b.id in s[1]), "%s has its picture" % b.name)
	# The numbers follow the tables.
	t.campaign.reset_seconds = 77
	t.campaign.claim_seconds = 21
	var other := WGHandbook.new(t, "winning")
	root.add_child(other)
	var said: String = words.call(other)
	ok(other.chapter == "winning" and "77 seconds" in said and "21 seconds" in said, "it reads the numbers from the tables")
	ok(other.fill("a {no.such} {campaign.reset_seconds}") == "a {no.such} 77", "what it does not know stays as it is")
	other.queue_free()
	for shape in [Vector2(640, 400), Vector2(1280, 720), Vector2(1920, 1080), Vector2(3440, 1440)]:
		book.set_anchors_preset(Control.PRESET_TOP_LEFT)
		book.size = shape
		for id in ["screen", "buildings", "units", "battle_cards"]:
			book.turn_to(id)
			for i in 4:
				await process_frame
			var page := book._page.get_global_rect().grow(1)
			ok(Rect2(Vector2.ZERO, shape).encloses(book._slab.get_global_rect()), "the slab fits on %s with %s" % [shape, id])
			if id == "screen":
				var shown: Control = book._text.get_child(1).get_child(0)
				ok(absf(shown.size.aspect() - 16.0 / 9.0) < 0.05 and shown.size.x > book._text.size.x * 0.6, "its picture keeps its shape on %s" % shape)
			ok(book._text.get_global_rect().end.x <= page.end.x and book._text.size.x > 200.0, "%s is not cut off at the side on %s" % [id, shape])
	book.queue_free()
	await process_frame

	var game := WGGameShell.new()
	game.save_file = "user://test_campaign.bgw"
	game.settings_file = "user://test_settings.cfg"
	for file in ["user://test_campaign.bgw", "user://test_campaign_before.bgw", "user://test_settings.cfg"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
	root.add_child(game)
	await process_frame
	var key := func(code: Key) -> void:
		var e := InputEventKey.new()
		e.keycode = code
		e.pressed = true
		root.push_input(e)
	game.menu.buttons.book.pressed.emit()
	ok(game._sheet is WGHandbook and not paused, "the main menu opens it")
	key.call(KEY_RIGHT)
	ok(game._sheet.chapter == "screen", "an arrow turns the page")
	key.call(KEY_ESCAPE)
	ok(game._kind == "" and game.menu.visible, "Esc closes it")
	key.call(KEY_H)
	ok(game._kind == "handbook" and game._sheet.chapter == "screen", "H opens it where it was closed")
	key.call(KEY_H)
	ok(game._kind == "", "and H closes it")
	game.menu.buttons.new.pressed.emit()
	key.call(KEY_H)
	ok(game._kind == "new", "it stays shut over another sheet")
	key.call(KEY_ESCAPE)
	game.start_game({"world_seed": 5, "size": 256, "player_count": 2, "sea_player_count": 0})
	key.call(KEY_H)
	ok(game._kind == "", "and while an island is made")
	while game.at == WGGameShell.At.LOADING:
		await process_frame
	ok("handbook" in game._toast.text and game._toast.modulate.a > 1.0, "a new campaign tells where the handbook is")
	key.call(KEY_H)
	ok(paused and game._kind == "handbook", "H stops the game and opens it")
	var clock: float = game.tool._towns.clock
	for i in 10:
		await process_frame
	ok(game.tool._towns.clock == clock, "nothing happens while reading")
	key.call(KEY_ESCAPE)
	ok(not paused and game._kind == "", "closing it goes on with the game")
	key.call(KEY_ESCAPE)
	game._sheet.find_children("*", "Button", true, false).filter(func(b): return b.text == "Handbook (H)")[0].pressed.emit()
	ok(game._kind == "handbook", "the pause menu has it")
	game._sheet.closed.emit()
	ok(paused and game._kind == "pause", "and closing it leads back there")
	key.call(KEY_ESCAPE)
	ok(not paused, "and from there to the game")
	paused = true
	key.call(KEY_H)
	ok(game._kind == "", "a card that stops the world is not covered")
	paused = false
	key.call(KEY_F1)
	game.tool._fields.world_seed.get_line_edit().grab_focus()
	key.call(KEY_H)
	ok(game._kind == "", "H can be written into a field")
	game.queue_free()
	auto_accept_quit = true
	root.size = small
	await process_frame


func nation() -> void:
	var t := WGTables.load_default()
	var usual: Array[Color] = preload("res://addons/world_generator/ui/world_preview.gd").PLAYER_COLORS
	var n := WGNation.new()
	ok(n.colors(usual) == usual and not n.has_flag(), "nothing changes until the player wants it")
	ok(n.lines(t, "town").lift == t.town_lines.lift and n.lines(t, "battle").win == t.battle_lines.win, "nor what they say")
	# Every moment is said somewhere, and nothing is said that cannot be changed.
	for place in [["town", t.town_lines], ["battle", t.battle_lines]]:
		for moment: String in place[1]:
			ok(WGNation.is_moment(place[0] + "/" + moment), "%s/%s can be changed" % [place[0], moment])
	ok(WGNation.voices(t).size() >= 5, "there are ways of speaking to choose from")
	for v in t.voices:
		n.voice = v.id
		for m in WGNation.MOMENTS:
			var some := n.pool(t, m[0], m[1])
			ok(some == v[m[0]].get(m[1]) and some == WGNation.tidy(some) and not some.is_empty(), "%s has words for %s" % [v.name, m[1]])
	# Colors.
	for dye in WGNation.DYES:
		n.color = dye
		var all := n.colors(usual)
		ok(all[0] == dye and range(1, 12).all(func(i): return not WGNation._alike(all[i], dye)), "nobody else looks like %s" % dye.to_html())
	n.color = usual[1]
	ok(n.colors(usual)[1] == usual[0] and n.colors(usual).slice(2) == usual.slice(2), "who had the color takes the one that is free")
	ok(usual[0] == Color("#e0483b"), "the usual colors stay")
	# Flags.
	var seen := {}
	for p in WGNation.PATTERNS:
		n.pattern = p[0]
		seen[n.image().get_data()] = true
	ok(seen.size() == WGNation.PATTERNS.size(), "every pattern looks different")
	for s: String in WGNation.SIGNS:
		var rows: Array = WGNation.SIGNS[s][1]
		ok(rows.all(func(r): return r.length() == rows[0].length() and r.length() <= WGNation.SIZE.x) and rows.size() <= WGNation.SIZE.y, "the sign %s fits" % s)
		n.sign_id = s
		seen[n.image().get_data()] = true
	ok(seen.size() == WGNation.PATTERNS.size() + WGNation.SIGNS.size() - 1, "and every sign")
	ok(WGBattleMeshes.flag_cloth(n.image()).get_surface_count() == 1, "a flag becomes cloth")
	# Own lines and the file.
	n.voice = "court"
	n.write(t, "town", "lift", "  Whee!  \n\n" + "x".repeat(300))
	ok(n.lines(t, "town").lift == ["Whee!", "x".repeat(WGNation.LONGEST)], "own lines are tidied and take the place of the pool")
	ok(n.lines(t, "town").rest == t.voices[0].town.rest, "the others stay with the pool")
	var path := "user://test_nation.json"
	ok(n.save(path) == OK and WGNation.load_file(path).to_dict() == n.to_dict(), "a nation is kept in its file")
	n.write(t, "town", "lift", "")
	ok(n.own.is_empty() and n.lines(t, "town").lift == t.voices[0].town.lift, "an empty field goes back to the pool")
	for bad in ["", "[1]", "{\"color\": 5, \"pattern\": \"zigzag\", \"sign\": [], \"voice\": 3, \"own\": {\"town/lift\": \"no list\", \"x\": [1]}}"]:
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(bad)
		f.close()
		var back := WGNation.load_file(path)
		ok(back.color == WGNation.DYES[0] and back.pattern == "plain" and back.own.is_empty() and back.lines(t, "town").lift == t.town_lines.lift, "a broken file does no harm")
	DirAccess.remove_absolute(path)
	await _nation_screen(t, path)


func _nation_screen(t: WGTables, path: String) -> void:
	var small := root.size
	root.size = Vector2i(1280, 800)
	var game := WGGameShell.new()
	# Never touches what somebody is playing with.
	game.save_file = "user://test_nation_campaign.bgw"
	game.nation_file = path
	root.add_child(game)
	await process_frame
	var press := func(text: String) -> void:
		game._sheet.find_children("*", "Button", true, false).filter(func(b): return b.text == text)[0].pressed.emit()
	var choose := func(what: String, value: Variant) -> void:
		game._sheet.find_children("*", "Button", true, false).filter(func(b): return b.get_meta("choice", []) == [what, value])[0].pressed.emit()
		await process_frame
	var key := func(code: Key) -> void:
		var e := InputEventKey.new()
		e.keycode = code
		e.pressed = true
		root.push_input(e)
	game._show_new_game({"world_seed": 77})
	press.call("Flag, color and speech")
	ok(game._kind == "nation", "New Game leads to the nation")
	for shape in [Vector2(800, 450), Vector2(1280, 800), Vector2(3440, 1440)]:
		game._sheet.set_anchors_preset(Control.PRESET_TOP_LEFT)
		game._sheet.size = shape
		await process_frame
		await process_frame
		ok(Rect2(Vector2.ZERO, shape).encloses(game._sheet._slab.get_rect()), "it fits on a screen of %s" % shape)
	await choose.call("color", WGNation.DYES[1])
	await choose.call("pattern", "cross")
	await choose.call("sign_id", "hen")
	key.call(KEY_ESCAPE)
	ok(game._kind == "new" and FileAccess.file_exists(path), "Esc keeps the nation and goes back")
	ok(game._sheet.find_children("*", "SpinBox", true, false)[0].value == 77, "to the same island")
	game.start_game({"world_seed": 5, "size": 512, "player_count": 4, "sea_player_count": 1})
	while game.at == WGGameShell.At.LOADING:
		await process_frame
	var tab: Control = game.tool
	var towns3d: WGTowns3D = tab._space.towns
	ok(towns3d.colors[0] == WGNation.DYES[1] and towns3d.colors[1] == WGNation.DYES[0], "the game wears the color")
	ok(towns3d.flags.has(0) and towns3d._many.flag.mesh != null and tab._voyage_hud.flags.has(0), "and the flag")
	key.call(KEY_ESCAPE)
	press.call("Your nation")
	game._sheet.turn_to(1)
	await choose.call("voice", "cooks")
	ok(tab._towns.lines.lift == t.voices[1].town.lift and tab._battle_hud.lines.win == t.voices[1].battle.win, "a way of speaking is heard at once")
	game._sheet._field.grab_focus()
	game._sheet._field.text = "My own words."
	game._sheet._field.text_changed.emit()
	key.call(KEY_H)
	ok(game._kind == "nation", "H is a letter while writing")
	tab._town_hud.say(0, "lift")
	ok(tab._town_hud._says[-1].text == "My own words.", "and so are own lines")
	game._sheet.turn_to(0)
	await choose.call("pattern", "plain")
	await choose.call("sign_id", "none")
	ok(not towns3d.flags.has(0), "a plain flag is the banner from before")
	game._sheet.surprise()
	ok(towns3d.flags.has(0), "a surprise is on show at once")
	key.call(KEY_ESCAPE)
	ok(game._kind == "pause" and WGNation.load_file(path).to_dict() == game.nation.to_dict(), "Esc keeps it and goes back to the pause menu")
	key.call(KEY_ESCAPE)
	for i in 10:
		await process_frame
	game.to_menu()
	game.queue_free()
	DirAccess.remove_absolute(path)
	auto_accept_quit = true
	root.size = small
	await process_frame


## The switch that lets the player's nation decide for itself.
func runs_itself() -> void:
	var ui: Control = load("res://addons/world_generator/ui/world_preview.tscn").instantiate()
	ui._config.size = 512
	var small := root.size
	root.size = Vector2i(1280, 860)
	ui._config.world_seed = 5
	root.add_child(ui)
	ui._build.pressed.emit()
	while ui.world == null or ui._thread.is_started() or ui._space.terrain.relief == null:
		await process_frame
	ui._in_3d.button_pressed = true
	ui._show_town.button_pressed = true
	for i in 20:
		await process_frame
	ui._town_tools._pause.button_pressed = true
	var t: WGTowns = ui._towns
	var a: WGArmies = ui._armies
	var hud: WGTownHud = ui._town_hud
	var o: Control = ui._space.overlay
	var click := func() -> void:
		var e := InputEventMouseMotion.new()
		e.position = hud._switch.get_center()
		o.gui_input.emit(e)
		for down in [true, false]:
			var b := InputEventMouseButton.new()
			b.button_index = MOUSE_BUTTON_LEFT
			b.pressed = down
			b.position = e.position
			o.gui_input.emit(b)
	ok(hud._switch.has_area() and not hud._switch.intersects(hud._stock) and not hud._switch.intersects(hud._chart), "the switch has a place of its own")
	t.pass_time(20.0)
	ok(not t.towns[0].auto and t.idle(0).size() == t.towns[0].folk.size(), "nobody does anything before it is on")
	click.call()
	ok(t.towns[0].auto, "a click turns it on")
	ok(not hud._pressed and ui._space.aiming, "the hand stays empty and the land stays put")
	ui._town_tools._tell()
	ok(ui._town_tools._auto.button_pressed, "the dev tools show the same")
	t.pass_time(20.0)
	ok(t.idle(0).size() < t.towns[0].folk.size(), "goblins find work")
	t.pass_time(500.0)
	ok(t.towns[0].buildings.size() > 1, "and build")
	ok(WGTowns.from_dict(t.to_dict(), ui.world, WGTables.load_default()).towns[0].auto, "a saved game remembers it")
	# A battle without the battle screen, in both directions.
	_rich(t, a, 0)
	var mine: Dictionary = a.armies(0)[0]
	for kind in ["clubs", "slings", "shields"]:
		a.recruit(0, mine.id, kind)
	for c in mine.cards:
		c.done = 1.0
	var foe: Dictionary = t.towns.filter(func(n): return n.player != 0 and n.home == t.towns[0].home)[0]
	mine.at = foe.buildings[0].at + Vector2(3, 1)
	hud._news.clear()
	a._declare("town", [t.towns[0], mine], [foe, {}], foe.buildings[0].at, {})
	ok(ui._battles.is_empty() and a.wars.size() == 1, "its battles don't wait for the player")
	a.pass_time(WGArmies.FAR_BATTLE + 1.0)
	ok(a.wars.is_empty() and Array(hud._news).any(func(n): return "battle with nation %d" % (foe.player + 1) in n), "the news tells how it went")
	print("  news: ", hud._news)
	# One battle that is only told, and one that is watched.
	for watch in [false, true]:
		for c in mine.cards:
			c.done = 1.0
			c.left = 1.0
		mine.at = foe.buildings[0].at + Vector2(3, 1)
		mine.path = PackedVector2Array()
		mine.runs = false
		a._declare("town", [t.towns[0], mine], [foe, {}], foe.buildings[0].at, {})
		var war: Dictionary = a.far_battles(0)[0]
		if not watch:
			WorkerThreadPool.wait_for_task_completion(war.task)
			war.task = -1
			var again := a.begin(war)
			again.play_out()
			ok(str(again.result()) == str(war.out[0]), "a battle told is the battle that would be watched")
			a.settle(war, war.out[0])
			continue
		await process_frame
		await process_frame
		ok(hud._watch.size() == 1 and not hud._watch[0].box.intersects(hud._switch), "a battle that goes on can be watched")
		var spot: Vector2 = hud._watch[0].box.get_center()
		for down in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = down
			e.position = spot
			o.gui_input.emit(e)
		var b: WGBattleHud = ui._battle_hud
		while b.battle == null:
			await process_frame
		await process_frame
		ok(b.visible and b.battle.stage == "fight" and b.battle.sides[0].auto, "it starts without the horn, with the chief in charge")
		a.pass_time(WGArmies.FAR_BATTLE + 5.0)
		ok(war in a.wars, "and is not settled behind the player's back")
		while b.battle.stage == "fight":
			b.battle.pass_time(1.0)
		var seen := str(b.battle.result())
		WorkerThreadPool.wait_for_task_completion(war.task)
		war.task = -1
		ok(seen == str(war.out[0]), "it ends the way it would have without anybody watching")
		while b._report.is_empty():
			await process_frame
		ok(not war in a.wars and a.far_battles(0).is_empty() and mine.busy < 0, "and is settled once")
		b.close()
		ok(t.towns[0].auto, "the nation still runs itself")
	click.call()
	ok(not t.towns[0].auto, "another click takes the nation back")
	var before: int = t.towns[0].buildings.size()
	t.pass_time(120.0)
	ok(t.towns[0].buildings.size() == before, "and nobody builds unasked")
	# It stays on for the next island, but not in a new campaign.
	for fresh in [false, true]:
		hud.run_itself(true)
		var old: WGTowns = ui._towns
		ui._on_sail(fresh)
		while ui._towns == old or ui._thread.is_started():
			await process_frame
		ok(ui._towns.towns[0].auto != fresh, "a new campaign starts with it off" if fresh else "it stays on when everybody sails on")
	while ui._space.terrain.relief == null or ui._relief_thread:
		await process_frame
	ui.queue_free()
	root.size = small
	await process_frame


## Bases and pieces for homes, tools and weapons, what the world does to towns, and world cards.
func makes() -> void:
	var tables := WGTables.load_default()
	ok(tables.errors.is_empty(), "the tables of the makes are right %s" % [tables.errors])
	var w := build({"world_seed": 5}, tables)
	var t := WGTowns.new(w, tables)
	var k := t.makes
	var me := t.towns[0]
	k.look(w, [])
	ok(k.base(0, "home").id == "bone_hut" and k.base(0, "tool").is_empty() and k.pool("tool").size() == 3, "a nation starts with bone huts, and three tools to choose from")
	var seen := {}
	for id: String in k.parts:
		var p: Dictionary = k.parts[id]
		ok(k.bases.values().filter(func(b): return b.for == p.for and p.slot in b.slots).size() >= 2, "%s fits at least two bases" % p.name)
		for card in p.from:
			seen[card] = true
	ok(k.rules.world_cards.all(func(id): return seen.has(id)), "every world card of the players brings pieces")

	# Bases.
	me.goods = {"food": 0.0, "wood": 0.0, "stone": 0.0}
	ok(k.take_base(0, "hand_axe") != "" and me.makes.tool.base == "", "a base has to be paid for")
	me.goods = {"food": 900.0, "wood": 900.0, "stone": 900.0, "flint": 900.0, "hides": 900.0, "bone": 900.0}
	ok(k.take_base(0, "hand_axe") == "" and me.goods.wood == 885.0, "and then it is")
	ok(is_equal_approx(k.gain(0, "tool", "wood"), 1.3) and k.gain(0, "tool", "food") == 1.0, "an axe helps with wood alone")
	ok(t.cost_of(0, "hut").get("stone", 0) == 0, "bone huts need no stone")
	ok(k.take_base(0, "mud_den") == "" and t.cost_of(0, "hut").stone == 25, "mud dens do")
	var spot := t._choose_spot(me, "hut")
	ok(t.build(0, "hut", spot) == "", "a den can be built")
	var den: Dictionary = me.buildings[-1]
	var had := t.beds(0)
	den.done = 1.0
	ok(t.beds(0) == had + 4, "and sleeps four")

	# Pieces.
	ok(k.fit(0, "stilt_feet") != "", "nobody can use a piece the world has not taught")
	k.offer("weeping_cap")
	k.offer("low_moon")
	ok(me.makes.offers.size() == 1 and me.makes.offers[0].parts.size() == 3, "a flood brings three pieces, and a second one no more while they lie there")
	ok(k.fit(0, "stilt_feet").contains("no foot slot"), "a den has no feet")
	k.take_base(0, "bone_hut")
	ok(k.fit(0, "stilt_feet") == "" and k.does(0, "floats"), "a bone hut goes up on stilts")
	ok(me.makes.offers.is_empty() and k.fit(0, "fish_hook") != "", "and the other two are gone")
	k.offer("low_moon")
	ok(me.makes.offers.size() == 1 and not "stilt_feet" in me.makes.offers[0].parts, "the next flood brings what is left")
	k.take_base(0, "mud_den")
	ok(not k.does(0, "floats") and "stilt_feet" in me.makes.own, "a piece without a slot is put away")
	k.take_base(0, "bone_hut")
	var wood: float = me.goods.wood
	ok(k.fit(0, "stilt_feet") == "" and me.goods.wood == wood, "and goes back on for nothing")
	k.offer("long_thirst")
	ok(k.fit(0, "deep_well") == "" and not k.does(0, "floats"), "two pieces for one slot take turns")
	var saved: Dictionary = bytes_to_var(var_to_bytes(t.to_dict()))
	ok(str(WGTowns.from_dict(saved, w, tables).towns[0].makes) == str(me.makes), "all of it is saved")

	# Weather.
	var home: Vector2 = t.hearth(0).at
	var deck := WGDeck.new(tables, 5)
	deck.hearths = k.hearths()
	var snow := deck.place(deck.cards["white_feathers"], w, -1, home)
	var e := WGEditor.new(w)
	var full := {-1: Rect2i(0, 0, w.size, w.size)}
	var white: WGWorld = e.rebuild_all(e.edits, full, [snow] as Array[Dictionary]).world
	t.use(white)
	k.look(white, [snow])
	ok(k.woe(0) == "cold", "snow at the hearth is felt")
	var slow := k.pace(0, "food", home)
	ok(is_equal_approx(slow, 0.65) and k.growth(0) < 1.0, "everybody works slower in it")
	k.offer("white_feathers")
	ok(k.fit(0, "fur_mittens") == "" and is_equal_approx(k.pace(0, "food", home), 1.0) and k.pace(0, "food", home, true) < 1.0, "mittens help the hands, and not the patches")
	k.take_base(0, "heavy_club")
	k.offer("pale_helm")
	ok(k.fit(0, "ice_tooth") == "" and is_equal_approx(k.boon(0, home).hit, 1.25), "an ice tooth bites on snow")
	t.use(w)
	k.look(w, [])
	ok(k.woe(0) == "" and k.boon(0, home).hit < 1.1, "and it all passes with the weather")

	# A flood.
	me.goods = {"food": 900.0, "wood": 900.0, "stone": 900.0, "flint": 900.0, "hides": 900.0, "bone": 900.0}
	var far := Vector2.INF
	for b in 5:
		var at := t._choose_spot(me, "totem")
		if at != Vector2.INF and t.build(0, "totem", at) == "":
			me.buildings[-1].done = 1.0
	var flood := deck.place(deck.cards["weeping_cap"], w, -1, home)
	flood.effects = [{"do": "water", "metres": 60}]
	var wet: WGWorld = e.rebuild_all(e.edits, full, [flood] as Array[Dictionary]).world
	ok(wet.water[wet.index(Vector2i(home))] == WGWorld.Water.NONE, "no flood reaches a hearth")
	var worker: Dictionary = me.folk[0]
	t.assign(0, worker.id, {"node": t._find_node(me, "wood", home, 900.0)})
	t.pass_time(20.0)
	t.use(wet)
	k.look(wet, [flood])
	var ruins: Array = me.buildings.filter(func(b): return b.get("ruin", false))
	ok(not ruins.is_empty() and not me.buildings[0].get("ruin", false), "what stood in the water is a ruin (%d of %d)" % [ruins.size(), me.buildings.size()])
	ok(me.folk.all(func(v): return v.phase == "held" or t._stands("land", v.at)), "nobody is left in the water")
	if not ruins.is_empty():
		ok(t.assign(0, worker.id, {"id": ruins[0].id}) != "", "nobody builds under water")
		t.use(w)
		k.look(w, [])
		var before: float = me.goods.wood
		ok(t.assign(0, worker.id, {"id": ruins[0].id}) == "" and me.goods.wood < before and not ruins[0].has("ruin"), "once it is gone, a ruin goes up again for a share")
		t.pass_time(240.0)
		ok(ruins[0].done > 0.0, "and it gets built")
		k.take_base(0, "hide_tent")
		k.fit(0, "stilt_feet")
		for b in me.buildings:
			b.done = 1.0
			b.erase("ruin")
		t.use(wet)
		k.look(wet, [flood])
		ok(not me.buildings.any(func(b): return b.get("ruin", false)), "on stilts everything stays")

	# Rafts.
	t.use(w)
	k.look(w, [])
	k.take_base(0, "digging_stick")
	me.makes.own.append("reed_raft")
	var lakes: Array[Vector2] = []
	for i in range(0, w.water.size(), 7):
		if w.water[i] == WGWorld.Water.LAKE:
			lakes.append(Vector2(i % w.size, i / w.size) + Vector2(0.5, 0.5))
	var better := 0
	var worse := 0
	var goals := t.towns.filter(func(o): return o.home == "land" and o.player != 0).map(func(o): return o.buildings[0].at)
	for goal: Vector2 in goals:
		me.makes.tool.parts.erase("bag")
		var round_way := _length(t.march(0, home, goal))
		k.fit(0, "reed_raft")
		var raft_way := _length(t.march(0, home, goal))
		better += int(raft_way < round_way - 1.0 or round_way == 0.0 and raft_way > 0.0)
		worse += int(raft_way > round_way * 1.12 and round_way > 0.0)
	ok(worse == 0, "rafts never make a way longer (%d shorter, %d longer of %d)" % [better, worse, goals.size()])
	for one in lakes.slice(0, 1):
		ok(t._stands("raft", one) and not t._stands("land", one), "rafts float on lakes")

	# Nations that run themselves.
	var them := t.towns.filter(func(o): return o.auto and o.home == "land")
	for o in them:
		o.goods = {"food": 600.0, "wood": 600.0, "stone": 600.0, "flint": 600.0, "hides": 600.0, "bone": 600.0}
	k.offer("weeping_cap")
	k.offer("violet_cough")
	for i in 6:
		for o in them:
			k.think(o.player)
	ok(them.all(func(o): return o.makes.tool.base != "" and not o.makes.own.is_empty()), "nations that run themselves choose tools and pieces")
	ok(them.map(func(o): return str(o.makes)).all(func(one): return one != "") and _unlike(them.map(func(o): return str([o.makes.home, o.makes.tool, o.makes.weapon]))) > 1, "and not all the same")

	# The world cards of the two players.
	var hands := k.deal(deck, 1)
	ok(k.players() == PackedInt32Array([0, 1]) and hands.size() == 2 and hands[0].player == 0 and hands[1].player == 1, "only the two players get world cards")
	ok(hands.all(func(h): return h.cards.size() == 1) and k._lesson(hands[0].cards[0]) != k._lesson(hands[1].cards[0]) and str(hands) == str(k.deal(deck, 1)), "one each, and they teach different things")
	var before_now := {}
	for n in range(1, 13):
		for h in k.deal(deck, n):
			before_now[k._lesson(h.cards[0])] = true
	ok(before_now.size() == 4, "floods, snow, blight and drought all come up")
	deck.plays.append({"card": hands[0].cards[0], "layer": -1})
	ok(range(1, 13).all(func(n): return k.deal(deck, n).all(func(h): return h.cards[0] != hands[0].cards[0])), "what is still going on can wait")
	deck.plays.clear()
	t.towns[0].boons = {"picks": 2.0}
	hands = k.deal(deck, 1)
	ok(k.picks(0) == 3 and k.picks(1) == 1 and hands[0].cards.size() == 3 and hands[1].cards.size() == 1 and _unlike(Array(hands[0].cards).map(k._lesson)) == 3, "rare items give more cards to choose from")
	ok(k.choice(0, hands[0].cards, 1) in hands[0].cards, "nations that run themselves choose one")
	t.towns[0].boons = {}
	# Where they land.
	deck.spare_starts = false
	deck.plays.clear()
	var towns_hit := 0
	var most_far := true
	for n in range(1, 41):
		var play: Dictionary = deck.play_card(k.rules.world_cards[n % 7], w).play
		if play.is_empty():
			continue
		var full_size: float = play.radius
		k.tame(play)
		ok(play.radius < full_size and play.lasts >= 1 and play.lasts <= 2, "%s is smaller than an omen and gone in a round or two" % play.card) if n <= 7 else null
		var reaches := func(at: Vector2) -> bool: return t.towns.any(func(o): return o.home == "land" and t.hearth(o.player).at.distance_to(at) * w.cell_meters() < play.radius)
		var at := k.aim(1, deck, play)
		towns_hit += int(reaches.call(at))
		var quiet_place := k.wild(deck, play)
		most_far = most_far and quiet_place != Vector2.INF and deck.refusal(play, w, quiet_place) == ""
		deck.plays.clear()
	ok(towns_hit >= 1 and towns_hit <= 18, "nation 2 mostly leaves towns alone (%d of 40 hit one)" % towns_hit)
	ok(most_far, "there is always a place to suggest")
	# One piece for each round, even when its cards land minutes apart.
	for o in t.towns:
		o.makes = {"own": [], "offers": [], "home": {"base": "bone_hut", "parts": {}}, "tool": {"base": "", "parts": {}}, "weapon": {"base": "", "parts": {}}}
	me.goods = {"food": 900.0, "wood": 900.0, "stone": 900.0, "flint": 900.0, "hides": 900.0, "bone": 900.0}
	k.offer("weeping_cap", 1001)
	t.clock += 100.0
	k.offer("violet_cough", 1001)
	ok(me.makes.offers.size() == 1 and me.makes.offers[0].parts.size() == 6, "both cards of a round share one offer")
	ok(k.fit(0, "stilt_feet") == "" and me.makes.offers.is_empty(), "one piece is taken")
	k.offer("long_thirst", 1001)
	ok(me.makes.offers.is_empty() and t.towns[1].makes.offers[0].parts.size() == 9, "and nothing more until the next round")
	k.offer("long_thirst", 1002)
	k.offer("pale_helm")
	ok(me.makes.offers.size() == 2, "omens bring their own")
	var armies := WGArmies.new(t, tables)
	var c := WGCampaign.new(tables)
	c.open(armies, w.config)
	var called: Array = []
	c.cards_due.connect(func(n): called.append(n))
	while c.clock < float(c.rules.doom_seconds) - 5.0 and c.over.is_empty():
		c.clock += 1.0
		c._deal_cards(c.rules.omens)
	ok(called.size() == 4, "there are %d rounds of world cards on an island" % called.size())

	var broken := WGTables.load_default()
	broken.make_parts.append({"id": "bad", "for": "home", "slot": "head", "from": ["nothing"], "cost": {}, "gives": {"hurt": 2}})
	broken.errors.clear()
	broken._check_makes()
	ok(broken.errors.size() == 3, "mistakes in the tables are found %s" % [broken.errors])


## Nations learn only from cards that change their land, and only what is of use to their people.
func learning() -> void:
	var tables := WGTables.load_default()
	var w := build({"world_seed": 5, "homes": ["sea", "land", "land", "deep"]}, tables)
	var t := WGTowns.new(w, tables)
	var k := t.makes
	k.look(w, [])
	var names := func(some: Array) -> Array: return some.map(func(p): return p.id)
	var kinds := func(player: int) -> Array: return k.of(player).offers.map(func(o): return o.parts)
	ok(t.towns[0].home == "sea" and t.towns[1].home == "land" and t.towns[3].home == "deep", "one nation in the sea, one on land, one in the caves")

	# What makes sense.
	ok(not k.suits(0, "stilt_feet") and k.suits(1, "stilt_feet") and not k.suits(3, "stilt_feet"), "stilts are for those who live on land")
	ok(names.call(k.lessons(0, "pale_helm")) == ["ice_tooth", "ice_shot"] and k.lessons(1, "pale_helm").size() == 5, "the sea learns weapons from ice, and no mittens")
	ok(k.rules.world_cards.all(func(id): return id == "pale_helm" or k.lessons(0, id).is_empty()) and k.rules.world_cards.all(func(id): return k.lessons(3, id).is_empty()), "other weather teaches the sea nothing, and the caves feel none of it")
	t.natures = [{}, {"ways": ["sea"]}, {}, {}]
	ok(not k.suits(1, "reed_raft") and k.suits(2, "reed_raft") and k.suits(1, "stilt_feet"), "who can swim needs no raft, but a house still drowns")
	k.of(1).offers.append({"card": "low_moon", "parts": ["reed_raft"], "at": 0.0, "round": 0})
	ok(k.fit_refusal(1, "reed_raft") == "No use to your people.", "and can't take one")
	k.of(1).offers.clear()
	t.natures = []

	# What reaches them.
	var deck := WGDeck.new(tables, 5)
	deck.hearths = k.hearths()
	var e := WGEditor.new(w)
	var full := {-1: Rect2i(0, 0, w.size, w.size)}
	var land_on := func(card: String, cell: Vector2, metres := 0.0) -> Dictionary:
		var play := deck.place(deck.cards[card], w, -1, cell)
		k.tame(play)
		if metres != 0.0:
			play.effects = [{"do": "water", "metres": metres}]
		var after: WGWorld = e.rebuild_all(e.edits, full, [play] as Array[Dictionary]).world
		t.use(after)
		k.look(after, [play])
		for o in t.towns:
			o.erase("makes")
		k.offer(card, 0, play, w)
		return play
	var sea: Vector2 = t.hearth(0).at
	var shore: Vector2 = t.hearth(1).at
	var snow: Dictionary = land_on.call("white_feathers", shore)
	ok(k.touched(1, snow, w) and "fur_wall" in kinds.call(1)[0], "snow on a town teaches it furs")
	var far := [0, 2, 3].filter(func(p): return p == 3 or t.hearth(p).at.distance_to(shore) * w.cell_meters() > 4000.0)
	ok(far.size() >= 2 and far.all(func(p): return kinds.call(p).is_empty() and k.of(p).seen.is_empty()), "and nothing to those far away or below")
	land_on.call("white_feathers", sea)
	ok(kinds.call(0).is_empty(), "snow means nothing under the sea")
	land_on.call("weeping_cap", sea, 60.0)
	ok(kinds.call(0).is_empty() and k.of(0).seen.is_empty(), "nor does a flood")
	var flood: Dictionary = land_on.call("weeping_cap", shore, 60.0)
	ok(k.touched(1, flood, w) and "stilt_feet" in kinds.call(1)[0] and "float_skins" in names.call(k.shelf(1, "ride")), "a flood on a town teaches stilts and float skins")
	land_on.call("pale_helm", sea)
	var icy: bool = t._world.ice.size() > 0 and t._world.ice[w.index(Vector2i(sea))] == 1
	ok(kinds.call(0) == ([["ice_tooth"]] if icy else []), "ice over the town teaches the sea an ice tooth (%s, %.0f m deep)" % [icy, -w.height[w.index(Vector2i(sea))]])
	land_on.call("long_thirst", sea)
	ok(kinds.call(0).is_empty(), "a drought is not felt in the sea")
	t.use(w)
	k.look(w, [])

	# Older saves.
	var old: Dictionary = bytes_to_var(var_to_bytes(t.to_dict()))
	for p in [0, 1]:
		old.towns[p].makes = {"own": ["stilt_feet", "fish_hook"], "offers": [{"card": "low_moon", "parts": ["reed_raft"], "at": 0.0}], "home": {"base": "bone_hut", "parts": {"foot": "stilt_feet"}},
			"tool": {"base": "", "parts": {}}, "weapon": {"base": "heavy_club", "parts": {"head": "fish_hook"}}}
		old.towns[p].goods.wood = 10.0
		old.towns[p].goods.bone = 0.0
	var again := WGTowns.from_dict(old, w, tables)
	var wet: Dictionary = again.towns[0]
	ok(not again.makes.does(0, "floats") and wet.makes.home.parts.is_empty() and wet.makes.own == ["fish_hook"] and wet.makes.offers.is_empty(), "a town in the sea comes down from its stilts")
	ok(wet.goods.wood == 70.0 and wet.goods.bone == 10.0 and wet.makes.weapon.parts.head == "fish_hook", "gets back what they cost, and keeps the rest")
	ok(again.makes.does(1, "floats") and again.towns[1].goods.wood == 10.0 and again.towns[1].makes.offers.size() == 1, "one on land keeps its stilts")
	var twice := WGTowns.from_dict(bytes_to_var(var_to_bytes(again.to_dict())), w, tables)
	ok(twice.towns[0].goods.wood == 70.0, "and that happens only once")

	var broken := WGTables.load_default()
	broken.make_parts.append({"id": "bad", "for": "home", "slot": "foot", "from": ["low_moon"], "cost": {}, "homes": ["moon"], "unless": ["wishing"]})
	broken.errors.clear()
	broken._check_makes()
	ok(broken.errors.size() == 2, "mistakes in the tables are found %s" % [broken.errors])


## The Makes page of the book, the table with the world cards, and a card that hits a town.
func makes_screen() -> void:
	var ui: Control = load("res://addons/world_generator/ui/world_preview.tscn").instantiate()
	ui._config.size = 512
	var small := root.size
	root.size = Vector2i(1280, 860)
	ui._config.world_seed = 5
	root.add_child(ui)
	ui._build.pressed.emit()
	while ui.world == null or ui._thread.is_started() or ui._space.terrain.relief == null:
		await process_frame
	ui._in_3d.button_pressed = true
	ui._show_town.button_pressed = true
	for i in 20:
		await process_frame
	ui._town_tools._pause.button_pressed = true
	var t: WGTowns = ui._towns
	var hud: WGTownHud = ui._town_hud
	var me := t.towns[0]
	me.goods = {"food": 900.0, "wood": 900.0, "stone": 900.0, "flint": 900.0, "hides": 900.0, "bone": 900.0}
	hud.book.page = 3
	var o: Control = ui._space.overlay
	var drag := func(key: String, id: String, kind: String) -> void:
		for i in 3:
			await process_frame
		var at := func(k: String, what: String) -> Vector2: return hud.book.spots.filter(func(s): return s.what.get(k, "") == what)[0].box.get_center()
		var steps := [[at.call(key, id), null], [at.call(key, id), true], [at.call("make", kind), null], [at.call("make", kind), false]]
		for step in steps:
			var e: InputEventMouse = InputEventMouseMotion.new() if step[1] == null else InputEventMouseButton.new()
			e.position = step[0]
			if step[1] != null:
				e.button_index = MOUSE_BUTTON_LEFT
				e.pressed = step[1]
			o.gui_input.emit(e)
			await process_frame
	await drag.call("base", "hand_axe", "tool")
	ok(me.makes.tool.base == "hand_axe", "a base is dragged onto its row")
	await drag.call("base", "heavy_club", "tool")
	ok(me.makes.weapon.base == "", "and does nothing on another row")
	await drag.call("base", "mud_den", "home")
	ok(me.makes.home.base == "mud_den" and hud.describe_building(0, 0) == "", "homes can change too")
	await drag.call("base", "bone_hut", "home")
	for page in 4:
		hud.book.page = page
		await process_frame
	ui._space.show_all(true)

	# A round of world cards. That of nation 2 lands while the game goes on, and the player's waits.
	var deck: WGDeck = ui._deck
	var number := 0
	me.boons = {"picks": 1.0}
	for n in range(1, 60):
		if number == 0 and "weeping_cap" in t.makes.deal(deck, n)[0].cards:
			number = n
	ui._hud.reading_seconds = 0.01
	ui._deck_tools._scenes.button_pressed = false
	var plays_before := deck.plays.size()
	ui._campaign.ballots = number
	ui._campaign.cards_due.emit(number)
	await process_frame
	await process_frame
	var table: WGVoteHud = ui._vote_hud
	var stopped := false
	while ui._landing:
		stopped = stopped or hud.busy.call() or table.visible or ui._hud.visible
		await process_frame
	ok(not stopped, "nobody has to wait for the card of nation 2")
	ok(deck.plays.size() == plays_before + 1 and not ui.can_save() == ui._landing, "it has landed")
	ok(ui._campaign.waiting.size() == 2 and "weeping_cap" in ui._campaign.waiting, "the player's cards wait")
	var first: Dictionary = deck.plays[-1]
	ok(t.towns.all(func(n): return t.makes.of(n.player).offers.size() == int(t.makes.touched(n.player, first, ui._editor.base) and t.makes.lessons(n.player, first.card).any(func(p): return p.for in WGMakes.KINDS))), "only nations whose land the first card changed learn from it")
	ok(WGCampaign.from_dict(bytes_to_var(var_to_bytes(ui._campaign.to_dict())), WGTables.load_default()).waiting == ui._campaign.waiting, "a save keeps the cards that wait")
	for i in 3:
		await process_frame
	ok(hud._card.has_area() and hud._find(hud._card.get_center()).has("card"), "they lie beside the map")
	hud._grab(hud._card.get_center())
	for i in 3:
		await process_frame
	ok(table.visible and hud.busy.call() and table._cards.size() == 2, "a click opens them, and now the game waits")
	ok(table._cards.all(func(c): return c.card.rule != deck.cards[c.card.id].rule or c.card.id in ["golden_rain"]), "the cards say what they do to towns")
	table.put_back()
	while ui._showing:
		await process_frame
	ok(ui._campaign.waiting.size() == 2 and not hud.busy.call(), "they can be put back")
	ui._take_card()
	for i in 3:
		await process_frame
	ok(not table.take("angry_goose"), "only your own cards can be taken")
	table._time = 5.0
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	for i in 2:
		if table._cards[i].card.id == "weeping_cap":
			press.position = table._place(i).get_center()
	table._gui_input(press)
	ok(table._taken == "weeping_cap" and table._stage == "leave", "a card is picked up")
	while ui._deck_tools._placing.is_empty():
		await process_frame
	var home: Vector2 = t.hearth(0).at
	var place := Vector2.INF
	for i in 900:
		var c: Vector2 = home + Vector2.from_angle(i * 2.4) * sqrt(i) * 4.0
		if place == Vector2.INF and Rect2(0, 0, ui.world.size, ui.world.size).has_point(c) and deck.refusal(ui._deck_tools._placing, ui.world, c) == "":
			place = c
	ok(place != Vector2.INF and place.distance_to(home) * ui.world.cell_meters() < 2600.0, "it may land on a town (%.0f m away)" % (place.distance_to(home) * ui.world.cell_meters()))
	ui._deck_tools._placed.emit(place)
	while ui._showing:
		await process_frame
	ok(deck.plays.size() == plays_before + 2 and deck.plays[-1].card == "weeping_cap" and deck.plays[-1].has("spare") and deck.spare_starts, "it lands there, and the next omen spares towns again")
	ok(ui._campaign.waiting.is_empty(), "and waits no more")
	ok(t._stands("land", home), "the hearth is dry")
	ok(t.makes.touched(0, deck.plays[-1], ui._editor.base) and me.makes.offers.size() == 1 and "stilt_feet" in me.makes.offers[0].parts, "a flood on the own town teaches stilts")
	ok(t.towns.all(func(n): return ("weeping_cap" in n.makes.seen) == t.makes.touched(n.player, deck.plays[-1], ui._editor.base)), "and nothing to those it never reached")
	hud.book.page = 3
	await drag.call("piece", "stilt_feet", "home")
	ok(me.makes.home.parts.get("foot", "") == "stilt_feet" and me.makes.offers.is_empty(), "a piece is dragged onto the home")
	# The nation runs itself, but the game waits for the player to choose.
	me.auto = true
	var draws_before := deck.draws
	ui._campaign.ballots += 1
	hud._pressed = true
	ui._campaign.cards_due.emit(number + 2)
	await process_frame
	await process_frame
	while ui._landing:
		await process_frame
	for i in 3:
		await process_frame
	ok(not table.visible and deck.draws == draws_before + 1, "the table doesn't open while something is in the hand")
	hud._pressed = false
	ui._town_tools._pause.button_pressed = false
	for i in 3:
		await process_frame
	ok(table.visible and hud.busy.call() and ui._campaign.waiting.size() == 2, "then it opens by itself")
	var stood := t.clock
	table._time = 5.0
	press.position = Vector2(4, 4)
	table._gui_input(press)
	for i in 30:
		await process_frame
	ok(table.visible and table._stage == "choose" and t.clock == stood and deck.draws == draws_before + 1, "a click beside the cards changes nothing, and the game waits")
	ui._town_tools._pause.button_pressed = true
	table.put_back()
	while ui._showing:
		await process_frame
	ok(ui._campaign.waiting.size() == 2 and not table.visible, "Esc keeps them for later")
	ui._campaign.waiting = []
	ui._shrine_card(0)
	for i in 5:
		await process_frame
	ok(table.visible and not ui._campaign.waiting.is_empty(), "the card of the shrine waits in the same way")
	table.take(table._cards[0].card.id)
	while ui._deck_tools._placing.is_empty():
		await process_frame
	ok(ui._showing, "the player also chooses where it lands")
	place = Vector2.INF
	for i in 900:
		var c: Vector2 = home + Vector2.from_angle(i * 2.4) * sqrt(i) * 8.0
		if place == Vector2.INF and Rect2(0, 0, ui.world.size, ui.world.size).has_point(c) and deck.refusal(ui._deck_tools._placing, ui.world, c) == "":
			place = c
	ui._deck_tools._placed.emit(place)
	while ui._showing:
		await process_frame
	ok(ui._campaign.waiting.is_empty() and deck.draws == draws_before + 2, "and it lands once")
	# With nobody there, as in the check of the computer, nobody is asked.
	ui.asks = false
	var before_two := deck.draws
	ui._campaign.ballots += 1
	ui._campaign.cards_due.emit(number + 1)
	await process_frame
	await process_frame
	while ui._landing:
		await process_frame
	ok(deck.draws == before_two + 2 and ui._campaign.waiting.is_empty() and not table.visible, "a nation that runs itself plays its card alone")
	ui.queue_free()
	await process_frame
	root.size = small


## Markets, and what nations trade with each other.
func trade() -> void:
	var tables := WGTables.load_default()
	ok(tables.errors.is_empty(), "the tables are fine (%s)" % ", ".join(tables.errors))
	var w := build({"world_seed": 5}, tables)
	var t := WGTowns.new(w, tables)
	for n in t.towns:
		n.auto = false
	var m := t.trade
	var them: int = t.towns.filter(func(n): return n.player > 0 and n.home == t.towns[0].home)[0].player
	ok(m.exists() and m.market(0).is_empty() and m.refusal(0, them) == "You have no market." and m.find(0).is_empty(), "without a market nobody trades")
	var place := func(player: int) -> Dictionary:
		var spot := t._choose_spot(t.towns[player], "market")
		return t._add_building(t.towns[player], "market", spot, 1.0)
	var mine: Dictionary = place.call(0)
	ok(m.refusal(0, them) == "No market yet", "it takes two")
	place.call(them)
	ok(m.refusal(0, them) == "", "with two markets there is trade")
	ok(m.of(0).open, "a new market is open")
	var a := t.towns[0]
	var b := t.towns[them]
	var stock := func() -> Dictionary:
		var out := {}
		for n in [a, b]:
			for good in WGTrade.goods():
				out[good] = out.get(good, 0.0) + n.goods.get(good, 0.0)
			for v: Dictionary in n.folk:
				for good: String in v.load:
					out[good] = out.get(good, 0.0) + v.load[good]
		return out
	var set_up := func() -> void:
		a.goods = {"food": 5000.0, "wood": 500.0, "stone": 10.0, "flint": 0.0, "hides": 0.0, "bone": 0.0}
		b.goods = {"food": 5000.0, "wood": 10.0, "stone": 500.0}
		for good in WGTrade.goods():
			for n in [a, b]:
				if not n.goods.has(good):
					n.goods[good] = 0.0
				m.choose_way(n.player, good, "keep")
				m.keep(n.player, good, 0.0)
		m.choose_way(0, "wood", "sell")
		m.choose_way(0, "stone", "buy")
		m.choose_way(them, "stone", "sell")
		m.choose_way(them, "wood", "buy")
	set_up.call()
	var d := m.find(0)
	ok(d.get("them", -1) == them and d.give == "wood" and d.get == "stone", "a trader finds who has what it wants")
	ok(d.much == float(tables.trade.load) and is_equal_approx(d.much * m.worth("wood"), d.back * m.worth("stone")), "both loads are worth the same (%d wood for %d stone)" % [d.much, d.back])
	m.keep(0, "wood", 450.0)
	ok(m.find(0).much <= 50.0, "what should be kept is not sold")
	m.keep(0, "wood", 495.0)
	ok(m.find(0).is_empty(), "and nobody walks for next to nothing")
	set_up.call()
	# What can be turned off.
	m.open(0, false)
	ok(m.find(0).is_empty() and m.find(them).is_empty() and m.refusal(them, 0) == "Their market is closed to you", "a closed market trades with nobody, in either direction")
	m.open(0, true)
	m.admit(0, them, false)
	ok(m.find(0).is_empty() and m.find(them).is_empty(), "a nation can be shut out")
	m.admit(0, them, true)
	m.choose_way(0, "stone", "keep")
	ok(m.find(0).is_empty(), "a good that is off is not bought")
	m.choose_way(0, "stone", "buy")
	ok(not m.find(0).is_empty(), "and all of it can be turned on again")
	m.choose_way(0, "stone", "nonsense")
	ok(m.way(0, "stone") == "buy", "bad orders change nothing")

	# A whole trip, with everything counted.
	var heard := []
	m.happened.connect(func(player: int, what: String, who: int): heard.append([player, what, who]))
	var v: Dictionary = a.folk[0]
	ok(t.assign(0, v.id, {"id": mine.id}) == "" and v.job.do == "trade", "a goblin becomes a trader")
	var before: Dictionary = stock.call()
	var wood: float = a.goods.wood
	for i in 600:
		t.pass_time(0.2)
		if v.has("deal"):
			break
	ok(v.has("deal") and v.phase == "sell" and a.goods.wood == wood - d.much and v.load.get("wood", 0.0) == d.much, "it sets out with the goods from the stock")
	var saved := WGTowns.from_dict(t.to_dict(), w, tables)
	for x: WGTowns in [t, saved]:
		for i in 6000:
			x.pass_time(0.2)
			if x.trade.count(0) > 0:
				break
	ok(a.goods.stone == 10.0 and v.load.get("stone", 0.0) == d.back and not v.load.has("wood") and b.goods.wood == 10.0 + d.much and b.goods.stone == 500.0 - d.back, "at the other market the goods change hands")
	ok(absf(saved.clock - t.clock) < 0.01 and saved.towns[0].goods.hash() == a.goods.hash(), "a saved trader goes on in the same way")
	ok([0, "first", them] in heard and [them, "first", 0] in heard, "both sides hear of the first trade")
	var after: Dictionary = stock.call()
	ok(after.wood == before.wood and after.stone == before.stone, "nothing is made or lost")
	for i in 6000:
		t.pass_time(0.2)
		if a.goods.stone > 10.0:
			break
	ok(a.goods.stone == 10.0 + d.back, "and it brings home what it got")
	ok(t.flow(0).stone.trade > 0.0 and t.flow(0).wood.trade < 0.0 and t.flow(them).wood.trade > 0.0, "the rates show it")
	ok(t.brings(v).is_empty(), "and don't count it twice")

	# Everything that can go wrong on the way.
	for how in ["closed", "sold out", "half", "quarrel", "called away"]:
		set_up.call()
		for x in a.folk:
			x.load = {}
			x.erase("deal")
		b.folk.map(func(x): x.load = {})
		m.of(0).quarrels.clear()
		m.of(them).quarrels.clear()
		m.open(them, true)
		v.job = {"do": "trade", "id": mine.id}
		v.at = mine.at
		v.path = PackedVector2Array()
		v.phase = "work"
		v.wait = 0.0
		before = stock.call()
		t.pass_time(0.2)
		ok(v.has("deal"), "%s: it sets out" % how)
		var gone: float = v.load.wood
		match how:
			"closed": m.open(them, false)
			"sold out": b.goods.stone = 0.0
			"half": b.goods.stone = 30.0
			"quarrel":
				heard.clear()
				m.quarrel(0, them)
				ok([0, "quarrel", them] in heard and m.anger(them, 0) > 0.0, "a fight ends the trade on both sides")
			"called away": t.assign(0, v.id, {"id": t.hearth(0).id})
		before = stock.call()
		var got := 0.0
		for i in 6000:
			t.pass_time(0.2)
			got = maxf(got, v.load.get("stone", 0.0))
			if how != "called away" and not v.has("deal") and m.of(0).open:
				m.of(0).open = false
			if v.load.is_empty():
				break
		m.of(0).open = true
		after = stock.call()
		ok(v.load.is_empty() and after.wood == before.wood and after.stone == before.stone, "%s: the goods come home" % how)
		if how == "half":
			ok(got == 30.0 and a.goods.wood == 500.0 - 45.0, "what could be sold was sold")
		else:
			ok(got == 0.0 and a.goods.wood == 500.0 and gone > 0.0, "%s: nothing changed hands" % how)
	t.pass_time(float(tables.trade.quarrel_seconds) + 1.0)
	ok(m.anger(0, them) == 0.0 and m.refusal(0, them) == "", "after a while they trade again")

	# Traders come and go.
	for x in a.folk:
		x.job = {}
		x.load = {}
		x.erase("deal")
	for i in 3:
		ok(m.add_trader(0) == "", "trader %d" % (i + 1))
	ok(m.add_trader(0) != "" and t.workers(0, mine.id) == 3, "there is room for three")
	m.send_back(0)
	ok(t.workers(0, mine.id) == 2, "one can be sent back")

	# On land and under water.
	var wet: Array = t.towns.filter(func(n): return n.home != t.towns[0].home)
	for n in wet:
		place.call(n.player)
		var spot: Vector2 = m.meet(0, n.player).at
		if spot != Vector2.INF:
			ok(t._stands(t.towns[0].home, spot) and spot.distance_to(m.market(n.player).at) * w.cell_meters() <= float(tables.trade.apart) + 100.0, "nation %d is met on the shore" % (n.player + 1))
	ok(not wet.is_empty() and wet.any(func(n): return m.meet(0, n.player).at != Vector2.INF), "nations under water can be traded with")

	# A battle between two nations.
	var arms := WGArmies.new(t, tables)
	m.of(0).quarrels.clear()
	arms._declare("kingdom", [a, arms._add_army(a)], [b, arms._add_army(b)], t.hearth(0).at, {})
	ok(m.anger(0, them) > 0.0, "a battle stops their trade")

	# Nations by themselves, twice.
	var one := WGTowns.new(w, tables)
	var two := WGTowns.new(w, tables)
	for x: WGTowns in [one, two]:
		x.towns[0].auto = true
	one.pass_time(840.0)
	for i in 1680:
		two.pass_time(0.5)
	ok(one.to_dict().towns.hash() == two.to_dict().towns.hash(), "trade goes the same way in large or small steps")
	ok(one.towns.all(func(n): return not one.trade.market(n.player).is_empty()), "nations that run themselves build a market")
	ok(one.towns.any(func(n): return one.trade.count(n.player) > 0) and one.towns.all(GOODS_OK), "and trade without owing anything (%s deals)" % str(one.towns.map(func(n): return one.trade.count(n.player))))
	# From before there were markets.
	var old := one.to_dict()
	for n: Dictionary in old.towns:
		n.erase("market")
		for x: Dictionary in n.folk:
			x.erase("deal")
	var back := WGTowns.from_dict(old, w, tables)
	back.pass_time(30.0)
	ok(back.trade.of(0).open, "older saves go on")
	var none := WGTables.load_default()
	none.trade = {}
	none.town_buildings = none.town_buildings.filter(func(k): return k.id != "market")
	none.town.plan = none.town.plan.filter(func(k): return k != "market")
	var plain := WGTowns.new(w, none)
	plain.pass_time(60.0)
	ok(not plain.trade.exists() and plain.trade.find(0).is_empty() and plain.flow(0).wood.trade == 0.0, "a game can leave trade out")


func market_screen() -> void:
	var ui: Control = load("res://addons/world_generator/ui/world_preview.tscn").instantiate()
	ui._config.size = 512
	var small := root.size
	root.size = Vector2i(1280, 860)
	ui._config.world_seed = 5
	root.add_child(ui)
	ui._build.pressed.emit()
	while ui.world == null or ui._thread.is_started() or ui._space.terrain.relief == null:
		await process_frame
	ui._in_3d.button_pressed = true
	ui._show_town.button_pressed = true
	for i in 20:
		await process_frame
	ui._town_tools._pause.button_pressed = true
	var t: WGTowns = ui._towns
	var hud: WGTownHud = ui._town_hud
	var panel: WGMarketHud = ui._market_hud
	var o: Control = ui._space.overlay
	panel.open(t, 0, ui._space.towns.colors)
	ok(not panel.visible, "without a market there is nothing to open")
	var b := t._add_building(t.towns[0], "market", t._choose_spot(t.towns[0], "market"), 1.0)
	for n in t.towns.slice(1):
		t._add_building(n, "market", t._choose_spot(n, "market"), 1.0)
	t.towns[0].goods.merge({"food": 300.0, "wood": 400.0, "stone": 20.0}, true)
	ui._space.look_at_cell(b.at, 300.0, true)
	for i in 20:
		await process_frame
	var at: Vector2 = hud._on_screen(ui._space.terrain.to_world(b.at, true))
	var e := InputEventMouseMotion.new()
	e.position = at
	o.gui_input.emit(e)
	await process_frame
	ok(hud._is_market(hud._over) and "Click it to trade" in hud.describe_building(0, b.id), "the hand can point at the market")
	for down in [true, false]:
		var p := InputEventMouseButton.new()
		p.button_index = MOUSE_BUTTON_LEFT
		p.pressed = down
		p.position = at
		o.gui_input.emit(p)
		await process_frame
	ok(panel.visible and hud.busy.call(), "a click opens it, and the world waits")
	var with := func(key: String, value: Variant) -> Button:
		for x in panel._slab.find_children("*", "Button", true, false):
			if x.get_meta(key, null) == value and not x.is_queued_for_deletion():
				return x
		return null
	ok(panel._lists.goods.find_children("*", "Button", true, false).size() >= WGTrade.goods().size() * 3 and panel._lists.nations.find_children("*", "Button", true, false).size() == t.towns.size() - 1, "every good and every other nation has a line")
	panel._content.get_child(0).get_child(1).pressed.emit()
	ok(not t.trade.of(0).open and "closed" in panel._summary(), "the switch closes it")
	panel._content.get_child(0).get_child(1).pressed.emit()
	ok(t.trade.of(0).open, "and opens it again")
	with.call("way", "wood/sell").pressed.emit()
	with.call("way", "stone/buy").pressed.emit()
	ok(t.trade.way(0, "wood") == "sell" and t.trade.way(0, "stone") == "buy", "every good can be set")
	var other: int = t.towns[1].player
	with.call("nation", other).pressed.emit()
	ok(t.trade.of(0).shut == [other], "a nation can be shut out")
	with.call("nation", other).pressed.emit()
	ok(t.trade.of(0).shut.is_empty(), "and let in again")
	for shape in [Vector2i(800, 600), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = shape
		for i in 4:
			await process_frame
		ok(panel.get_global_rect().encloses(panel._slab.get_global_rect()), "it fits on %s" % shape)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc)
	ok(not panel.visible and not hud.busy.call(), "Esc closes it")
	ui.queue_free()
	root.size = small
	await process_frame


func _unlike(some: Array) -> int:
	var out := {}
	for one in some:
		out[one] = true
	return out.size()


func _length(way: PackedVector2Array) -> float:
	var out := 0.0
	for i in way.size() - 1:
		out += way[i].distance_to(way[i + 1])
	return out


func leaderboard() -> void:
	var wrong := WGTables.load_default()
	wrong.campaign = wrong.campaign.duplicate(true)
	wrong.campaign.scores = {"smell": 3}
	wrong.validate()
	ok(wrong.errors.size() == 1, "points for unknown things are reported")
	var ui: Control = load("res://addons/world_generator/ui/world_preview.tscn").instantiate()
	ui._config.size = 512
	var small := root.size
	root.size = Vector2i(1280, 860)
	ui._config.world_seed = 5
	root.add_child(ui)
	ui._build.pressed.emit()
	while ui.world == null or ui._thread.is_started() or ui._space.terrain.relief == null:
		await process_frame
	ui._in_3d.button_pressed = true
	ui._show_town.button_pressed = true
	for i in 20:
		await process_frame
	ui._town_tools._pause.button_pressed = true
	ui.dev = false
	var t: WGTowns = ui._towns
	var c: WGCampaign = ui._campaign
	var hud: WGTownHud = ui._town_hud
	var ranks := hud.ranks
	var many := t.towns.size()

	# Counting.
	c.nodes.owners.clear()
	var before := JSON.stringify(c.to_dict())
	var list := c.ranking()
	ok(JSON.stringify(c.to_dict()) == before, "looking at the leaderboard changes nothing")
	ok(list.size() == many and list.all(func(r): return r.points == t.people(r.player) and r.place >= 1), "every nation is on it, with a point for each goblin")
	var same := true
	for i in many - 1:
		same = same and (list[i].place == list[i + 1].place) == (list[i].points == list[i + 1].points)
	ok(same and list[0].place == 1, "nations with the same points share a place")
	var all := c.nodes.all()
	for i in 5:
		c.nodes.owners[all[i].id] = 2
	for i in range(5, 8):
		c.nodes.owners[all[i].id] = 0
	list = c.ranking()
	ok(list[0].player == 2 and list[0].nodes == 5 and list[0].points == 50 + t.people(2) and list[1].player == 0 and list[1].place == 2, "whoever has more nodes is ahead")
	ranks._marks.clear()
	ranks.refresh()
	c._take_ember(0, 1)
	ok(c.score(0).embers == 1 and c.score(0).points == 40 + t.people(0), "a stolen ember counts")
	while not c.is_cold(1):
		c._take_ember(0, 1)
	c._look_for_defeat(t.towns[1])
	list = c.ranking()
	ok(list[0].player == 0 and list[0].beat == 1 and list[-1].player == 1 and list[-1].beaten, "beating a nation puts it last and the winner ahead")
	ranks.refresh()
	ok(ranks.climbed(ranks.row_of(0)) == 1 and ranks.climbed(ranks.row_of(2)) == -1, "the arrows know who went up and down")
	c.clock += WGRankBoard.LOOK_BACK
	ranks.refresh()
	c.clock += WGRankBoard.LOOK_BACK
	ranks.refresh()
	ok(ranks.climbed(ranks.row_of(0)) == 0, "and forget it after a while")

	# The slab.
	for i in 3:
		await process_frame
	var o: Control = ui._space.overlay
	var click := func(at: Vector2) -> void:
		var e := InputEventMouseMotion.new()
		e.position = at
		o.gui_input.emit(e)
		for down in [true, false]:
			var b := InputEventMouseButton.new()
			b.button_index = MOUSE_BUTTON_LEFT
			b.pressed = down
			b.position = at
			o.gui_input.emit(b)
	ok(ranks.spots.size() == many + 1, "every nation has a line")
	for wide in [1280, 1600]:
		root.size = Vector2i(wide, 860)
		for i in 3:
			await process_frame
		ok(ranks.box.has_area() and not ranks.box.intersects(hud.board.box) and not ranks.box.intersects(hud.book._box) and not hud._shelf.any(func(s): return ranks.box.intersects(s.box)) and not hud._tabs.any(func(s): return ranks.box.intersects(s.box)), "it has a place of its own at %d" % wide)
	ok(ranks.tell({"nation": 0}).contains("1 nation beaten") and ranks.tell({"nation": 2}).begins_with("Nation 3: 5 bogarite nodes"), "a line says where the points come from")
	ranks.met = func(who: int) -> bool: return who != 2
	ok(ranks.name_of(2) == "Unknown" and not ranks.tell({"nation": 2}).contains("node"), "a nation nobody has met keeps its secrets")
	ranks.met = func(_who: int) -> bool: return true
	ok(ranks._shown(2).any(func(r): return r.player == 0) and ranks._shown(1)[0].player == 0, "the player is on a short list as well")
	click.call(ranks.spots[0].box.get_center())
	for i in 2:
		await process_frame
	ok(WGRankBoard.folded and ranks.box.size.y < 50.0, "it folds up")
	click.call(ranks.spots[0].box.get_center())
	for i in 2:
		await process_frame
	ok(not WGRankBoard.folded, "and opens again")
	click.call(ranks.spots[1].box.get_center())
	ok(ui._voyage_hud.visible, "a click on a nation opens the sea chart")
	ui._voyage_hud.close()
	ok(WGRankBoard.nth(1) == "1st" and WGRankBoard.nth(2) == "2nd" and WGRankBoard.nth(12) == "12th" and WGRankBoard.nth(23) == "23rd", "places are spelled right")
	ui.queue_free()
	root.size = small
	await process_frame


func goals() -> void:
	# The tables.
	var tables := WGTables.load_default()
	ok(tables.errors.is_empty() and tables.goals.size() > 20 and tables.ways.size() >= 2, "the goals are valid: %s" % tables.errors)
	var wrong := WGTables.load_default()
	wrong.add_data({"goals": [{"id": "x", "order": 1, "name": "X", "text": "X", "done": {"built:castle": 1}, "show": "shelf:castle"}, {"id": "y", "order": 1, "name": "Y", "text": "Y"}]})
	wrong.validate()
	ok(wrong.errors.size() >= 3, "goals about unknown things are reported")
	tables.add_data({"goals": [{"id": "flags", "order": 1, "name": "Raise {flags} flags", "text": "Test.", "when": {"folk": 6}, "done": {"flags": 3}}]})

	var ui: Control = load("res://addons/world_generator/ui/world_preview.tscn").instantiate()
	ui._config.size = 512
	var small := root.size
	root.size = Vector2i(1280, 860)
	ui._config.world_seed = 5
	root.add_child(ui)
	ui._build.pressed.emit()
	while ui.world == null or ui._thread.is_started() or ui._space.terrain.relief == null:
		await process_frame
	ui._in_3d.button_pressed = true
	ui._show_town.button_pressed = true
	for i in 20:
		await process_frame
	ui._town_tools._pause.button_pressed = true
	ui.dev = false
	var t: WGTowns = ui._towns
	var a: WGArmies = ui._armies
	var c: WGCampaign = ui._campaign
	var hud: WGTownHud = ui._town_hud
	var board := hud.board
	var ids := func() -> Array:
		board.refresh()
		return board.shown.map(func(g): return g.id)

	# Every fact a goal or a way names is one that somebody can count, and every place exists.
	var g: WGGoals = board.goals
	for one in g.goals:
		for some: Dictionary in [one.get("when", {}), one.done]:
			for key: String in some:
				ok(g.knows(key), "goal %s: %s is a fact" % [one.id, key])
				for much in some[key] if some[key] is Array else [some[key]]:
					ok(not much is String or g.knows(much), "goal %s: %s is a fact" % [one.id, much])
		var show: String = one.get("show", "")
		ok(show == "" or show.get_slice(":", 0) in WGGoals.SHOWS or g.places.has(show), "goal %s shows something" % one.id)
		ok(not g.words(one.name + one.text, 0).contains("{"), "goal %s has all of its words" % one.id)
	for w in g.ways:
		ok(w.steps.all(func(s): return g.knows(s.fact) and (not s.of is String or g.knows(s.of))) and not g.words(w.text, 0).contains("{"), "way %s can be counted" % w.id)

	# A feature adds a goal and its own fact.
	var more := WGGoals.new(tables, t, a, c)
	var flags := [1.0]
	more.facts["flags"] = func(_p): return flags[0]
	ok(more.open(0)[0].id == "flags" and more.count(more.open(0)[0], 0).now == 1.0 and more.words("{flags}", 0) == "1", "a new goal with a new fact is on show")
	flags[0] = 3.0
	ok(more.look(0).any(func(o): return o.id == "flags") and more.open(0)[0].id != "flags", "and is reached")
	t.towns[0].goals.erase("flags")

	# The first steps, one after the other.
	ok(ids.call() == ["work", "homes"], "the first goal is work")
	var foods := t._find_node(t.towns[0], "food", t.hearth(0).at, 1500.0)
	for v: Dictionary in t.towns[0].folk:
		t.assign(0, v.id, {"node": foods})
	ok(ids.call()[0] == "homes" and board.ticks.size() == 1, "then homes, and the first one is ticked off")
	for v: Dictionary in t.towns[0].folk:
		t.assign(0, v.id, {"cell": t.hearth(0).at})
	ok(not "work" in ids.call(), "a goal that was reached stays reached")
	var kept := WGTowns.from_dict(t.to_dict(), ui.world, WGTables.load_default())
	ok("work" in kept.towns[0].goals, "also in a saved game")
	hud.board.refresh()
	for i in 3:
		await process_frame

	# The slab.
	var o: Control = ui._space.overlay
	var click := func(at: Vector2) -> void:
		var e := InputEventMouseMotion.new()
		e.position = at
		o.gui_input.emit(e)
		for down in [true, false]:
			var b := InputEventMouseButton.new()
			b.button_index = MOUSE_BUTTON_LEFT
			b.pressed = down
			b.position = at
			o.gui_input.emit(b)
	var spot := func(key: String) -> Rect2: return board.spots.filter(func(s): return s.what.has(key))[0].box
	ok(board.box.end.y - board.spots[-1].box.end.y < 34.0, "the slab is no larger than what it says")
	ok(board.box.has_area() and not board.box.intersects(hud._switch) and not hud._shelf.any(func(s): return board.box.intersects(s.box)), "the slab has a place of its own")
	click.call(spot.call("goal").get_center())
	ok(hud._nudge.get("kind", "") == "hut" and not hud._pressed, "a click on a goal points at the shelf")
	click.call(spot.call("fold").get_center())
	await process_frame
	await process_frame
	ok(WGGoalBoard.folded and board.box.size.y < 50.0 and hud.advice() == board.first().text, "folded up, the goal moves to the top of the screen")
	click.call(spot.call("fold").get_center())
	await process_frame
	await process_frame
	ok(not WGGoalBoard.folded and board.spots.filter(func(s): return s.what.has("way")).size() == g.ways.size(), "and it opens again")
	for w in g.ways:
		ok(board.tell({"way": w.id}) != "", "a way explains itself")

	# Ways to win.
	var nodes := c.nodes
	nodes.owners.clear()
	ok(g.standing(g.ways[0], 0) == "0 of %d" % nodes.needed() and g.rival(g.ways[0], 0).player == -1, "nobody has a node")
	for n in nodes.all().slice(0, nodes.needed() - 1):
		nodes.owners[n.id] = 1
	ok(g.rival(g.ways[0], 0).player == 1 and not "danger" in ids.call(), "in a sandbox no other nation is a threat")
	c.mode = "pvp"
	ok("danger" in ids.call() and g.words("{rival}", 0) == "2", "the other player close to winning is the first goal")
	ok(g.place(g.goals[0], 0) == t.hearth(1).at, "and the goal shows its town")
	c.mode = "pve"
	nodes.owners.clear()
	nodes.owners[nodes.all()[0].id] = 0
	ok(g.best_way(0).id == "nodes" and is_equal_approx(g.far(g.ways[0], 0), 1.0 / nodes.needed()), "the way the nation is furthest on is known")
	nodes.owners.clear()
	t.towns[0].auto = true
	ok(ids.call().is_empty(), "a nation that runs itself needs no goals")
	await process_frame

	# There is always something to do until the island is over.
	var none := 0
	var kinds := {}
	while c.over.is_empty() and c.clock < 2100.0:
		c.pass_time(20.0)
		g.look(0)
		var now := g.open(0)
		none += int(now.is_empty() and c.over.is_empty())
		for one in now:
			kinds[one.id] = true
	ok(none == 0, "there is a goal at any time (%d gaps)" % none)
	print("goals seen in one game: %d of %d" % [kinds.size(), g.goals.size()])
	ui.queue_free()
	root.size = small
	await process_frame


## The research tree: three branches, a building for each, and the next age at the end.
func research() -> void:
	var tables := WGTables.load_default()
	ok(tables.errors.is_empty(), "the tables are fine: %s" % tables.errors)
	var round_about := WGTables.load_default()
	round_about.add_data({"ideas": [{"id": "thick_skin", "needs": "hive_mind"}], "town_buildings": [{"id": "pool", "idea": "nonsense"}]})
	round_about.validate()
	ok(round_about.errors.size() >= 2, "ideas that need each other, or don't exist, are refused")
	var w := build({"world_seed": 5})
	var crystals := WGBogarite.new(w, tables)
	var t := WGTowns.new(w, tables)
	var a := WGArmies.new(t, tables, crystals)
	var c := WGCampaign.new(tables)
	c.open(a, w.config)
	var r := a.research
	var me: Dictionary = t.towns[0]
	var rich := func(): me.goods = {"food": 5000.0, "wood": 5000.0, "stone": 5000.0}; crystals.nations[0].power = 150.0
	rich.call()
	for n in t.towns:
		n.auto = false
		n.war.rest = 100000.0
	ok("Elder Stone" in r.refusal(0, "tapping"), "the tech branch needs an Elder Stone")
	ok("Brood Pool" in r.refusal(0, "thick_skin"), "evolution needs a Brood Pool")
	ok("Refinery" in r.refusal(0, "crystal_lore"), "bogarite needs a refinery")
	ok("Tapping" in t.lacks(0, "tower") and "Tapping" in t.lacks(0, "refinery"), "bogarite buildings have to be researched first")
	ok(t.lacks(0, "pool") == "", "a pool can be built right away")
	t._add_building(me, "rock", t._choose_spot(me, "rock"), 1.0)
	t._add_building(me, "pool", t._choose_spot(me, "pool"), 1.0)
	ok(t.lacks(0, "rock") == "You can build only one.", "one research building of each kind")
	ok(a.study(0, "tapping") == "" and a.study(0, "thick_skin") == "" and a.study(0, "fourth_name") != "", "two branches are studied at once, each one idea at a time")
	for i in 80:
		a.pass_time(1.0)
	ok(a.knows(0, "tapping") and a.knows(0, "thick_skin"), "both are learned")
	ok(a.setup_of({"type": "kingdom", "seed": 1, "at": Vector2.ONE, "sides": [{"player": 0, "army": -1}, {"player": 1, "army": -1}]}).sides.size() == 2 and me.war.gains.gang.health > 1.1, "thick skin counts for the gangs")
	# Towers on crystals.
	rich.call()
	crystals.nations[0].power = 0.0
	var spots := t.places(0, "tower")
	ok(not spots.is_empty(), "there is a crystal to build on inside the border")
	ok(t.build(0, "tower", t.hearth(0).at) != "", "a tower only stands on a crystal")
	if spots:
		ok(t.build(0, "tower", spots[0].at, spots[0]) == "", "a tower goes up on it: %s" % t.refusal(0, "tower", spots[0].at))
		ok(t.places(0, "tower").all(func(p): return p.at != spots[0].at), "and nobody can build a second one there")
		for i in 120:
			a.pass_time(1.0)
		ok(crystals.towers.size() == 1 and crystals.nations[0].power > 3.0 and a.works.income(0) > 2.0, "its builder stays and hauls bogarite home (%.1f, %.1f a minute)" % [crystals.nations[0].power, a.works.income(0)])
	# More buildings, more at once.
	rich.call()
	t._add_building(me, "refinery", t._choose_spot(me, "refinery"), 1.0)
	ok(a.study(0, "second_circle") == "" and a.study(0, "crystal_lore") == "" and crystals.nations[0].power == 150.0, "no bogarite is paid when a study begins")
	for v: Dictionary in me.folk:
		v.job = {}
		v.load = {}
	for i in 105:
		a.pass_time(1.0)
	ok(is_equal_approx(crystals.nations[0].power, 150.0 - r.idea("second_circle").charge - r.idea("crystal_lore").charge), "but the studies use it up (%.2f left)" % crystals.nations[0].power)
	ok(r.most_halls(0) == 2 and t.lacks(0, "rock") == "", "The Second Circle allows a second building")
	ok(crystals.towers.values().all(func(o): return o.tier == 1), "Crystal Lore makes the towers better")
	t._add_building(me, "rock", t._choose_spot(me, "rock"), 1.0)
	rich.call()
	ok(a.study(0, "fourth_name") == "" and a.study(0, "talking_drums") == "" and a.study(0, "spare_hat") != "", "two Elder Stones study two ideas")
	# Saved on the way.
	var saved := WGTowns.from_dict(bytes_to_var(var_to_bytes(t.to_dict())), w, tables)
	var again := WGArmies.new(saved, tables, WGBogarite.from_dict(crystals.to_dict(), w, tables))
	ok(again.research.studies(0, "tech").size() == 2 and again.towns.gained(0, "halls") == 1, "studies are saved")
	saved.towns[0].war.erase("studies")
	saved.towns[0].war.study = "fourth_name"
	ok(WGArmies.new(saved, tables, null).research.studies(0, "tech") == ["fourth_name"], "older saves keep what they studied")
	# To the end.
	var ways: int = t.nature(0).get("ways", []).size()
	var stirred: Array = []
	c.stirred.connect(func(n): stirred.append(n))
	ok("Requires" in r.refusal(0, "next_age"), "the next age is at the very end")
	var guard := 0
	while not a.knows(0, "next_age") and guard < 3000:
		rich.call()
		for i in tables.ideas:
			a.study(0, i.id)
		a.pass_time(1.0)
		guard += 1
	print("the whole tree takes %d minutes with nothing to wait for" % (guard / 60))
	ok(a.knows(0, "next_age") and t.age_of(0) == 1 and t.age == 0 and t.age_of(1) == 0, "only this nation is in the next age")
	ok(t.boon(0, "gather") > 1.1 and t.boon(1, "gather") == 1.0, "and has what the age gives")
	ok(t.nature(0).ways.size() == ways + 1, "its people have learned another way")
	ok(stirred.size() >= 1, "the world answers all this learning")
	ok(t.lacks(0, "shipyard") == "" and "Copper Age" in t.lacks(1, "shipyard"), "now it can build a shipyard")
	# Spheres and the shrine.
	t._add_building(me, "assembly", t._choose_spot(me, "assembly"), 1.0)
	t._add_building(me, "shrine", t._choose_spot(me, "shrine"), 1.0)
	var due: Array = []
	crystals.world_due.connect(func(p): due.append(p))
	for i in 240:
		rich.call()
		a.pass_time(1.0)
	ok(due == [0], "three spheres make the world listen, once")
	ok(not a.works.switch_assembly(0) and me.buildings.any(func(b): return b.get("off", false)), "the assembly can be paused")


## Bogarite has to be hauled home before it is worth anything: vats, sledges, roads, raids and sacks.
func supply() -> void:
	var tables := WGTables.load_default()
	ok(tables.errors.is_empty(), "the tables are fine: %s" % tables.errors)
	var wrong := WGTables.load_default()
	wrong.add_data({"ideas": [{"id": "wheel", "charge": "much"}], "town": {"roads": [{"name": "Mud", "pace": 1.1, "cost": {"gold": 2}}]}})
	wrong.validate()
	ok(wrong.errors.size() >= 2, "wrong numbers are refused")
	var w := build({"world_seed": 5})
	var crystals := WGBogarite.new(w, tables)
	var t := WGTowns.new(w, tables)
	var a := WGArmies.new(t, tables, crystals)
	for n in t.towns:
		n.auto = false
		n.war.rest = 100000.0
	var run := func(seconds: int): for i in seconds: a.pass_time(1.0)
	# Any nation will do, so this is not about the first one.
	var who := -1
	for n in t.towns:
		n.war.ideas.tapping = 1.0
		if who < 0 and n.player > 0 and n.home == "land" and not t.places(n.player, "tower").is_empty():
			who = n.player
	ok(who > 0, "somebody has a crystal inside the border")
	var me: Dictionary = t.towns[who]
	me.goods = {"food": 5000.0, "wood": 5000.0, "stone": 5000.0}
	var stock := func() -> float: return crystals.nations[who].power
	var spot: Dictionary = t.places(who, "tower")[0]
	ok(t.build(who, "tower", spot.at, spot) == "", "a tower goes up")
	var b: Dictionary = me.buildings[-1]
	t.finish(me, b)
	for v: Dictionary in me.folk:
		v.job = {}
		v.phase = ""
		v.path = PackedVector2Array()
	run.call(120)
	ok(b.store.bogarite > 15.0 and stock.call() == 0.0, "without haulers the bogarite stays in the vat (%.1f)" % b.store.bogarite)
	run.call(300)
	ok(is_equal_approx(b.store.bogarite, a.works.vat()), "until the vat is full")
	var before: float = crystals.power_of(b.crystal)
	run.call(5)
	ok(crystals.power_of(b.crystal) >= before, "then the crystal is left alone")
	ok(t.assign(who, me.folk[0].id, {"id": b.id}) == "" and me.folk[0].job.do == "haul", "a goblin hauls it")
	var guard := 0
	while me.folk[0].load.is_empty() and guard < 300:
		run.call(1)
		guard += 1
	ok(me.folk[0].load.get("bogarite", 0.0) > 5.0 and stock.call() == 0.0, "a load on the sledge doesn't count yet")
	while stock.call() == 0.0 and guard < 600:
		run.call(1)
		guard += 1
	ok(stock.call() > 5.0, "at the hearth it does")
	ok(not me.goods.has("bogarite") and t.flow(who).food.has("net"), "and it is no good like the others")
	# With more in the vat than one goblin can haul.
	var busy := func(seconds: int):
		for i in seconds:
			b.store.bogarite = 40.0
			crystals.nations[who].power = minf(stock.call(), 60.0)
			a.pass_time(1.0)
	busy.call(180)
	var slow: float = a.works.income(who)
	ok(slow > 0.0, "the line brings %.1f a minute" % slow)
	var line: Dictionary = t.supply_lines(who).filter(func(l): return l.id == b.id)[0]
	ok(line.liquid and line.haulers == 1 and line.road == 0 and not line.cut, "the line knows about itself")
	# Roads.
	me.goods.stone = 0.0
	ok("stone" in t.pave(who, b.id), "a road costs stone")
	me.goods.stone = 5000.0
	ok(t.pave(who, b.id) == "" and t.pave(who, b.id) == "" and me.goods.stone < 5000.0, "it gets better twice")
	ok(t.pave(who, b.id) != "" and t.road_pace(b) > 1.5, "and no more")
	ok(t.pave(who, t.hearth(who).id) != "", "the hearth has no road of its own")
	busy.call(180)
	ok(a.works.income(who) > slow * 1.2, "sledges on it bring more (%.1f instead of %.1f)" % [a.works.income(who), slow])
	# A full hearth.
	crystals.nations[who].power = a.works.room(who)
	run.call(120)
	ok(crystals.nations[who].power <= a.works.room(who) and b.store.bogarite > 10.0, "nobody hauls to a full hearth")
	# Studies.
	crystals.nations[who].power = 0.0
	t.leave(me, b.id)
	t._add_building(me, "refinery", t._choose_spot(me, "refinery"), 1.0)
	ok(a.study(who, "crystal_lore") == "", "a study begins without any bogarite")
	run.call(20)
	var crept: float = me.war.ideas.crystal_lore
	ok(crept > 0.0 and a.research.starves(who, "crystal_lore"), "but it creeps along")
	crystals.nations[who].power = 100.0
	run.call(20)
	ok(me.war.ideas.crystal_lore - crept > crept * 4.0 and stock.call() < 100.0 and not a.research.starves(who, "crystal_lore"), "charged, it is five times as fast")
	crystals.nations[who].power = 0.0
	run.call(500)
	ok(a.knows(who, "crystal_lore"), "it gets done either way")
	# Raiders take what is on the way and in the vat, and close the line for a while.
	ok(t.assign(who, me.folk[0].id, {"id": b.id}) == "", "the hauler is back")
	guard = 0
	while me.folk[0].phase != "back" and guard < 300:
		run.call(1)
		guard += 1
	b.store.bogarite = 30.0
	var foe: int = t.towns.filter(func(n): return n.player != who)[0].player
	var force: Dictionary = a._add_army(t.towns[foe]) if a.armies(foe).is_empty() else a.armies(foe)[0]
	force.cards.append({"id": 9001, "kind": "clubs", "done": 1.0, "left": 1.0, "kills": 0, "won": 0, "who": t.person(me, 77), "to": -1, "bond": 0.0})
	force.chief = t.person(me, 78)
	var war := {"id": 1, "type": "ambush", "seed": 1, "at": b.at, "come": Vector2.ONE, "prize": {"building": b.id}, "home": me.home, "sides": [{"player": foe, "army": force.id}, {"player": who, "army": -1}]}
	var report := {"loot": {}}
	stock = func() -> float: return crystals.nations[foe].power
	a._share_out(war, 0, report)
	ok(report.loot.power >= 35.0 and is_equal_approx(force.sack, minf(force.sack, a.works.sacks())) and me.folk[0].load.is_empty() and b.store.bogarite < 0.1, "raiders empty the vat and the sledge (%d)" % report.loot.power)
	ok(t.is_cut(b) and t.pave_refusal(who, b.id) != "", "the line is closed")
	b.store.bogarite = 40.0
	run.call(30)
	ok(me.folk[0].load.is_empty(), "nobody sets out on it")
	run.call(60)
	ok(not t.is_cut(b), "it opens again")
	# Nobody left to gather.
	crystals.nations[who].power = a.works.room(who)
	for v: Dictionary in me.folk:
		v.load = {}
		v.then = {}
		v.job = {"do": "haul", "id": b.id}
		v.phase = "work"
	for i in 3:
		t._call_back(me)
	var left: int = me.folk.filter(func(v): return v.job.get("do", "") == "haul").size()
	ok(left == me.folk.size() - 3, "a nation that runs itself takes haulers off a line without work (%d of %d left)" % [left, me.folk.size()])
	for v: Dictionary in me.folk:
		if v.job.is_empty():
			v.job = {"do": "gather", "node": t.nodes()[0]}
	for i in me.folk.size():
		t._call_back(me)
		for v: Dictionary in t.idle(who):
			v.job = {"do": "gather", "node": t.nodes()[0]}
	left = me.folk.filter(func(v): return v.job.get("do", "") == "haul").size()
	ok(left > 0 and left < me.folk.size() - 1, "but only until enough of them gather")
	# What the raiders carry counts once they are home.
	var had: float = stock.call()
	if not a.is_home(foe, force):
		force.job = {"do": "home"}
		force.path = PackedVector2Array()
		force.sack = 35.0
		run.call(2)
	ok(crystals.nations[foe].power >= maxf(had, 30.0) and not force.has("sack"), "the raiders unload at home")
	# An army on a crystal fills its sacks.
	var wild: int = w.crystals.filter(func(c): return c.kind == "wild" and c.layer < 0)[0].id
	force.job = {"do": "hold", "crystal": wild}
	force.path = PackedVector2Array()
	run.call(60)
	ok(force.get("sack", 0.0) > 6.0, "an army draws from the crystal it holds (%.1f)" % force.get("sack", 0.0))
	run.call(600)
	ok(force.sack <= a.works.sacks(), "until its sacks are full")
	# Nations that run themselves.
	ok(a.may_rob(who), "a line can be raided")
	me.war.robbed = t.clock
	ok(not a.may_rob(who), "but not one time after the other")
	ok(a._best_line(who, me.buildings.filter(func(o): return tables.town_buildings.any(func(k): return k.id == o.kind and k.get("line", false)))) == b, "raiders go for bogarite first")
	me.auto = true
	t.leave(me, b.id)
	for i in 14:
		t._add_villager(me, i)
	run.call(240)
	ok(t.workers(who, b.id) >= 1, "a nation that runs itself mans its line (%d haulers)" % t.workers(who, b.id))
	# Saved and played again.
	var saved := WGTowns.from_dict(bytes_to_var(var_to_bytes(t.to_dict())), w, tables)
	var other := WGArmies.new(saved, tables, WGBogarite.from_dict(crystals.to_dict(), w, tables))
	run.call(60)
	for i in 60:
		other.pass_time(1.0)
	ok(saved.building(who, b.id).road == 2 and is_equal_approx(other.bogarite.nations[who].power, crystals.nations[who].power), "the same goes on after loading, on any computer")


## The tree on the screen: every idea has its own place, and scholars can be sent to one.
func research_screen() -> void:
	var ui: Control = load("res://addons/world_generator/ui/world_preview.tscn").instantiate()
	ui._config.size = 512
	ui._config.world_seed = 5
	var small := root.size
	root.size = Vector2i(1280, 860)
	root.add_child(ui)
	ui._build.pressed.emit()
	while ui.world == null or ui._thread.is_started() or ui._space.terrain.relief == null:
		await process_frame
	ui._in_3d.button_pressed = true
	await process_frame
	ui._show_town.button_pressed = true
	for i in 10:
		await process_frame
	var t: WGTowns = ui._towns
	var a: WGArmies = ui._armies
	var me: Dictionary = t.towns[0]
	me.goods.merge({"food": 900.0, "wood": 900.0, "stone": 900.0}, true)
	t._add_building(me, "rock", t._choose_spot(me, "rock"), 1.0)
	var tree: WGResearchTree = ui._research_tree
	ui._town_hud.research_wanted.emit("rock")
	for i in 5:
		await process_frame
	ok(tree.visible, "the tree opens from the town")
	var ids: Array = a.research.open_ideas(0).map(func(i): return i.id)
	ok(ids.all(func(id): return tree.spots.has(id)), "every idea has a place on it")
	var apart := INF
	for i in ids.size():
		for j in i:
			apart = minf(apart, tree.spots[ids[i]].distance_to(tree.spots[ids[j]]))
	ok(apart > WGResearchTree.R * 2.0, "and none lies on another (%d)" % apart)
	ok(ids.all(func(id): return id == "next_age" or not tree.unlocks(id).is_empty() or a.research.idea(id).rule != ""), "each says what it brings")
	tree.send("thick_skin", "evolution")
	ok(me.war.studies.is_empty(), "nobody studies without the building for it")
	tree.send("tapping", "tech")
	for i in 5:
		await process_frame
	ok(me.war.studies == ["tapping"], "an elder can be sent to an idea")
	tree.close()
	for i in 5:
		await process_frame
	ok(not tree.visible, "and it closes again")
	ui.queue_free()
	root.size = small
	await process_frame


## Warships: which kind, how far they get, and how they fight.
func warships() -> void:
	var tables := WGTables.load_default()
	var w := build({"world_seed": 5, "homes": ["land", "sea", "deep", "land"]})
	var t := WGTowns.new(w, tables)
	var a := WGArmies.new(t, tables, WGBogarite.new(w, tables))
	a.ages = tables.ages.map(func(x): return x.battle)
	for n in t.towns:
		n.auto = false
	var natures: Array = []
	for n in t.towns:
		natures.append({})
	t.natures = natures
	var by_home := {}
	for n in t.towns:
		by_home[n.home] = n.player
	ok(by_home.size() == 3, "somebody lives in every place")
	var plain := {"ways": [], "pace": 1.0, "swim": 1.0, "fight": {}}
	ok(a.ships.kind_of(by_home.land) == "longboat" and a.ships.kind_of(by_home.sea) == "submarine" and a.ships.kind_of(by_home.deep) == "burrower", "every home has its own warship")
	for home: String in by_home:
		var me: int = by_home[home]
		_rich(t, a, me)
		t.towns[me].war.ideas.next_age = 1.0
		t.towns[me].era = 1
		a.research.refresh(t.towns[me])
		a.bogarite.nations[me].power = 1000.0
		var one: Dictionary = a.armies(me)[0]
		var kind := a.ships.kind_of(me)
		ok("Shipyard" in a.recruit_refusal(me, one.id, kind), "%s: a warship needs a shipyard" % home)
		t._add_building(t.towns[me], "shipyard", t._choose_spot(t.towns[me], "yard"), 1.0)
		for any: String in ["airship", "burrower", "longboat", "submarine"]:
			ok(a.offers(me, any) and a.recruit_refusal(me, one.id, any) == "", "%s: may choose the %s: %s" % [home, any, a.recruit_refusal(me, one.id, any)])
		ok(a.recruit(me, one.id, kind) == "" and "One warship" in a.recruit_refusal(me, one.id, kind), "%s: one %s for an army: %s" % [home, kind, a.recruit_refusal(me, one.id, kind)])
		ok(a.recruit(me, one.id, "clubs") == "", "%s: clubs go along" % home)
		for c in one.cards:
			c.done = 1.0
	# Everywhere from everywhere, with every kind of ship.
	for home: String in by_home:
		for how: String in ["longboat", "airship", "submarine", "burrower"]:
			var me: int = by_home[home]
			var one: Dictionary = a.armies(me)[0]
			for c in one.cards:
				if tables.gangs.any(func(g): return g.id == c.kind and g.has("ship")):
					c.kind = how
			for there: String in by_home:
				if there == home:
					continue
				var target := {"player": by_home[there], "town": true}
				ok(a.order_refusal(me, one.id, target) == "", "%s from %s reaches %s: %s" % [how, home, there, a.order_refusal(me, one.id, target)])
	# One whole trip.
	var me: int = by_home.land
	var one: Dictionary = a.armies(me)[0]
	for c in one.cards:
		if a.kinds[c.kind].has("ship"):
			c.kind = "longboat"
	var due: Array = []
	a.battle_due.connect(func(war): due.append(war))
	for there: String in ["sea", "deep"]:
		due.clear()
		ok(a.order(me, one.id, {"player": by_home[there], "town": true}) == "", "to the %s" % there)
		var guard := 0
		while due.is_empty() and guard < 1500:
			a.pass_time(1.0)
			guard += 1
		ok(due.size() == 1 and due[0].type == "town" and due[0].home == there, "it takes %d seconds to storm a town in the %s" % [guard, there])
		if due.is_empty():
			return
		var b := a.begin(due[0])
		ok(b.field.home == ("land" if there == "deep" else there) and b.field.deep == (there == "deep"), "the battle is fought there")
		b.play_out()
		one.cards.map(func(c): c.left = 1.0)
		a.settle(due[0], {"winner": 0, "best": {}, "fates": []})
		ok(one.job.do == "home", "and then they go home")
		guard = 0
		while not a.is_home(me, one) and guard < 1500:
			a.pass_time(1.0)
			guard += 1
		ok(a.is_home(me, one) and not one.has("on") and t._stands("land", one.at), "they are back home after %d seconds" % guard)
	# Without the ship nobody gets into the sea, and whoever loses it abroad still gets home.
	a.order(me, one.id, {"player": by_home.sea, "town": true})
	for i in 60:
		a.pass_time(1.0)
	one.cards = one.cards.filter(func(c): return not a.kinds[c.kind].has("ship"))
	a.order(me, one.id, {"home": true})
	for i in 900:
		a.pass_time(1.0)
	ok(a.is_home(me, one) and not one.has("on"), "an army without its ship finds its way back")
	ok("warship" in a.order_refusal(me, one.id, {"player": by_home.sea, "town": true}), "on foot nobody gets into the sea")
	# Those who live in the caves are not helped by a submarine, whatever else they can do.
	t.natures[by_home.deep] = {"ways": ["sea", "climb"], "pace": 1.0, "swim": 1.0, "fight": {}}
	ok(a.ships.kind_of(by_home.deep) == "burrower", "a nation in the caves digs")
	# How they fight.
	var f := WGBattleField.cut(w, t.hearth(me).at, "land", Vector2.RIGHT, [], 0.0)
	for kind: String in ["airship", "burrower", "longboat", "submarine"]:
		var won := 0
		var kills := 0
		var even := 0
		for i in 8:
			var b := _battle(f, tables, "kingdom", [kind, "clubs"], ["clubs", "slings", "clubs"], 100 + i)
			_play(b)
			ok(b.stage == "over", "%s: a battle ends" % kind)
			won += int(b.winner == 0)
			even += int(b.winner < 0)
			kills += b.groups[0].kills
		print("%s with clubbers against three gangs: won %d and drew %d of 8, %.1f kills" % [kind, won, even, kills / 8.0])
		ok(kills > 8, "%s does something" % kind)
		var x := _battle(f, tables, "kingdom", [kind, "clubs"], ["clubs", "slings", "clubs"], 5)
		var y := _battle(f, tables, "kingdom", [kind, "clubs"], ["clubs", "slings", "clubs"], 5)
		_play(x)
		_play(y)
		ok(x.digest() == y.digest(), "%s: the same battle twice" % kind)
	var b := _battle(f, tables, "kingdom", ["airship"], ["clubs"])
	b.ready(0)
	b.ready(1)
	ok(b.groups[0].flies and b.refusal(1, b.groups.filter(func(g): return g.side == 1)[0].id, "hit", 0) != "", "clubs can't reach an airship")


## Armies on foot between the land, the caves and the sea.
func crossings() -> void:
	var tables := WGTables.load_default()
	var w := build({"world_seed": 5, "homes": ["land", "sea", "deep", "land"]})
	var t := WGTowns.new(w, tables)
	var a := WGArmies.new(t, tables, WGBogarite.new(w, tables))
	a.ages = tables.ages.map(func(x): return x.battle)
	var natures: Array = []
	for n in t.towns:
		n.auto = false
		natures.append({})
	t.natures = natures
	var by_home := {}
	for n in t.towns:
		if not by_home.has(n.home):
			by_home[n.home] = n.player
	var ready := func(me: int) -> Dictionary:
		_rich(t, a, me)
		var one: Dictionary = a.armies(me)[0]
		one.cards.clear()
		for i in 2:
			a.recruit(me, one.id, "clubs")
		for c in one.cards:
			c.done = 1.0
		return one
	var due: Array = []
	a.battle_due.connect(func(war): due.append(war))
	# From the start: down through a cave entrance, and up again.
	for pair: Array in [["land", "deep"], ["deep", "land"]]:
		due.clear()
		var me: int = by_home[pair[0]]
		var them: int = by_home[pair[1]]
		var one: Dictionary = ready.call(me)
		ok(a.order_refusal(me, one.id, {"player": by_home.sea, "town": true}) in ["", "Requires Diving Bells or a warship."] and (pair[0] == "deep" or a.order_refusal(me, one.id, {"player": by_home.sea, "town": true}) != ""), "%s: the sea is out of reach" % pair[0])
		ok(a.order(me, one.id, {"player": them, "town": true}) == "" and one.get("afoot", false), "%s: an army sets out on foot to the %s" % pair)
		var guard := 0
		var hidden := 0
		var passed := INF
		var slowest := INF
		while due.is_empty() and guard < 3000:
			var before: Vector2 = one.at
			a.pass_time(1.0)
			guard += 1
			hidden += int(a.away(t.towns[me], one))
			for e in w.entrances:
				passed = minf(passed, (Vector2(e.pos) + Vector2(0.5, 0.5)).distance_to(one.at) * w.cell_meters())
			if one.path:
				slowest = minf(slowest, before.distance_to(one.at))
		ok(due.size() == 1 and due[0].type == "town" and due[0].home == pair[1], "%s: it takes %d seconds to storm a town in the %s" % [pair[0], guard, pair[1]])
		if due.is_empty():
			return
		ok(passed < 25.0 and slowest < 0.4, "%s: through a cave entrance, one behind the other (%.0f m)" % [pair[0], passed])
		ok(hidden < guard * 0.1, "%s: in the open for all but %d of %d seconds" % [pair[0], hidden, guard])
		var b := a.begin(due[0])
		b.play_out()
		one.cards.map(func(c): c.left = 1.0)
		a.settle(due[0], {"winner": 0, "best": {}, "fates": []})
		guard = 0
		while not a.is_home(me, one) and guard < 3000:
			a.pass_time(1.0)
			guard += 1
		ok(a.is_home(me, one) and not one.has("on") and not one.has("afoot") and t._stands(pair[0], one.at) and guard > 60, "%s: they walk home in %d seconds" % [pair[0], guard])
	# Somebody in the mouth of a cave stops whoever comes through, above and below.
	for on: String in ["land", "deep"]:
		due.clear()
		var me: int = by_home.land
		var them: int = by_home.deep
		var one: Dictionary = ready.call(me)
		var guard_of: Dictionary = ready.call(them)
		var goal := a._open_spot(t.towns[them], t.hearth(them).at, 46.0, "deep")
		var legs := a.ships.walk(me, one.at, "land", goal, "deep")
		ok(legs.size() == 2 and legs[0].on == "land" and legs[1].on == "deep", "one leg above and one below")
		var gate: Vector2 = legs[1].path[0]
		ok(a.ships.gate_near(gate + Vector2(1, 0), 60.0) == gate, "the entrance is found")
		ok(a.order(them, guard_of.id, {"cell": gate, "on": on}) == "", "a guard goes to the entrance, on the side of the %s: %s" % [on, a.order_refusal(them, guard_of.id, {"cell": gate, "on": on})])
		for i in 3000:
			if guard_of.path.is_empty():
				break
			a.pass_time(1.0)
		ok(a.ships.ground(t.towns[them], guard_of) == on and guard_of.at.distance_to(gate) < 1.0, "and stands there")
		ok(a.order(me, one.id, {"player": them, "town": true}) == "", "the others come")
		for i in 3000:
			if due:
				break
			a.pass_time(1.0)
		ok(due.size() == 1 and due[0].type == "kingdom" and due[0].home == on and due[0].at.distance_to(gate) * w.cell_meters() < 150.0, "and are stopped at the entrance")
		if due:
			a.settle(due[0], {"winner": 1, "best": {}, "fates": []})
		a.order(them, guard_of.id, {"home": true})
		for i in 3000:
			if a.is_home(me, one) and a.is_home(them, guard_of):
				break
			a.pass_time(1.0)
	# A trench and a mine beside the entrance work against whoever comes out of it, but not against whoever is below them.
	var mine: Dictionary = t.towns[by_home.land]
	var below: Dictionary = t.towns[by_home.deep]
	var goer: Dictionary = ready.call(below.player)
	due.clear()
	ok(a.order(below.player, goer.id, {"player": mine.player, "town": true}) == "", "the caves come up")
	var up: Dictionary = goer.legs[-1]
	var beside: Vector2 = up.path[0].lerp(up.path[1], minf(60.0 / w.cell_meters() / maxf(up.path[0].distance_to(up.path[1]), 0.01), 1.0))
	var ditch: Dictionary = t._add_building(mine, "trench", beside, 1.0)
	var under: Dictionary = t._add_building(mine, "trench", goer.at + (goer.path[0] - goer.at).limit_length(1.0), 1.0)
	ok(a.defense.drag(below, goer) == 1.0, "a trench above does nothing in the caves")
	t.towns[mine.player].buildings.erase(under)
	var slowed := false
	for i in 3000:
		if a.ships.ground(below, goer) == "land" and goer.at.distance_to(beside) * w.cell_meters() < 15.0:
			slowed = a.defense.drag(below, goer) < 1.0
			break
		a.pass_time(0.2)
	ok(slowed, "a trench at the entrance slows whoever comes out")
	var trap: Dictionary = t._add_building(mine, "mine", goer.at, 1.0)
	a.pass_time(0.4)
	ok(t.building(mine.player, trap.id).is_empty() and goer.has("held") and goer.cards.any(func(c): return c.left < 1.0), "and a mine goes off under them")
	mine.buildings.erase(ditch)
	for i in 60:
		a.pass_time(1.0)
	ok(goer.busy >= 0 or not goer.path.is_empty() and a.ships.ground(below, goer) == "land", "then they march on")
	for war in due:
		a.settle(war, {"winner": 1, "best": {}, "fates": []})
	a.order(below.player, goer.id, {"home": true})
	for i in 3000:
		if a.is_home(below.player, goer):
			break
		a.pass_time(1.0)
	# Diving Bells lead into the sea and out of it.
	ok(tables.ideas.any(func(i): return i.id == "diving_bells" and i.gives.crossing == 1), "there are Diving Bells")
	for pair: Array in [["land", "sea"], ["sea", "land"], ["sea", "deep"]]:
		due.clear()
		var me: int = by_home[pair[0]]
		var them: int = by_home[pair[1]]
		var one: Dictionary = ready.call(me)
		t.towns[me].war.ideas.erase("diving_bells")
		a.research.refresh(t.towns[me])
		if pair[1] != "deep":
			ok("Diving Bells" in a.order_refusal(me, one.id, {"player": them, "town": true}), "%s to %s: not without bells" % pair)
		t.towns[me].war.ideas.diving_bells = 1.0
		a.research.refresh(t.towns[me])
		var why := a.order(me, one.id, {"player": them, "town": true})
		ok(why == "", "%s to %s: with bells: %s" % (pair + [why]))
		var guard := 0
		while due.is_empty() and guard < 4000:
			a.pass_time(1.0)
			guard += 1
		ok(due.size() == 1 and due[0].home == pair[1], "%s to %s: there after %d seconds" % (pair + [guard]))
		if due:
			a.settle(due[0], {"winner": 0, "best": {}, "fates": []})
		for i in 4000:
			if a.is_home(me, one):
				break
			a.pass_time(1.0)
		ok(a.is_home(me, one) and not one.has("on"), "%s to %s: and home again" % pair)
	# Nations that run themselves send armies through the caves too.
	var me: int = by_home.deep
	t.towns[me].auto = true
	var one: Dictionary = ready.call(me)
	a._go_to_war(t.towns[me], one)
	ok(one.job.do != "home" and one.job.get("player", -1) in [by_home.land, 3, by_home.sea] and one.get("afoot", false), "a nation that runs itself uses the entrances: %s" % one.job)


## Walls, towers, nets, trenches and mines, on the map and in battles.
func defenses() -> void:
	var tables := WGTables.load_default()
	ok(tables.errors.is_empty() and not tables.defense.is_empty(), "the defenses are valid: %s" % [tables.errors])
	var w := WGGenerator.new(tables).generate(WGConfig.from_dict({"size": 512, "world_seed": 42}))
	var t := WGTowns.new(w, tables)
	var a := WGArmies.new(t, tables)
	var d := a.defense
	for n in t.towns:
		n.auto = false
	var land: Array = t.towns.filter(func(n): return n.home == "land")
	var mine: Dictionary = land[0]
	var foe: Dictionary = land[1]
	_rich(t, a, mine.player)
	_rich(t, a, foe.player)
	for n: Dictionary in [mine, foe]:
		n.auto = false
	var put := func(kind: String) -> Dictionary:
		var p: Array = t.places(mine.player, kind, 1)
		ok(not p.is_empty(), "there is a place for a %s" % kind)
		var b: Dictionary = t._add_building(mine, kind, p[0].at, 1.0)
		b.turn = p[0].turn
		return b
	# The wall.
	ok(d.standing(mine.player).is_empty() and d.raise(mine.player) != "", "no wall without a yard")
	put.call("mason")
	for i in 400:
		d.step()
	ok(WGDefense.level_of(t, mine.player) == 1 and d.standing(mine.player).kind == "palisade", "the yard puts up a palisade")
	for good in ["wood", "stone"]:
		mine.goods[good] = 900.0
	var had: float = mine.goods.stone
	ok(d.raise(mine.player) == "" and mine.goods.stone < had and d.raise(mine.player) != "", "the next step is paid once")
	for i in 900:
		d.step()
	ok(WGDefense.level_of(t, mine.player) == 2, "and gets finished")
	# A tower and its crew.
	var tower: Dictionary = put.call("turret")
	var one: Dictionary = _first(a, foe.player)
	_led(t, foe.player, one)
	one.cards.clear()
	for kind in ["clubs", "clubs"]:
		a.recruit(foe.player, one.id, kind)
	for c in one.cards:
		c.done = 1.0
		c.left = 1.0
	one.at = tower.at + Vector2(100, 0) / w.cell_meters()
	one.was = one.at
	one.job = {"do": "storm", "player": mine.player, "id": t.hearth(mine.player).id}
	d.step()
	ok(one.cards.all(func(c): return c.left == 1.0), "an empty tower does not shoot")
	var v: Dictionary = mine.folk[0]
	ok(t.assign(mine.player, v.id, {"id": tower.id}) == "" and v.job.do == "man", "a goblin mans it")
	v.phase = "work"
	for i in 3000:
		d.step()
	ok(one.cards.any(func(c): return c.left < 1.0) and one.cards.all(func(c): return c.left > 0.1), "then it wears an army down, but never to nothing")
	var land_covered := d.cover(mine.player)
	ok(land_covered.any(func(c): return c.id == tower.id and c.what == "turret" and c.ready and c.reach == d.rules.turret.reach) and d.covers("watch_fire").reach == t.kinds.watch_fire.sight and d.covers("hut").is_empty(), "it covers as much land as it shoots over")
	# A mine, a trench and a net.
	for c in one.cards:
		c.left = 1.0
	var trap: Dictionary = put.call("mine")
	one.at = trap.at
	d.step()
	ok(one.cards.all(func(c): return c.left < 1.0) and t.building(mine.player, trap.id).is_empty() and one.has("held"), "a mine goes off once")
	var ditch: Dictionary = put.call("trench")
	one.erase("held")
	one.at = ditch.at
	one.path = PackedVector2Array([one.at + Vector2(5, 0)])
	ok(d.drag(foe, one) < 1.0 and d.drag(mine, one) == 1.0, "a trench slows enemies only")
	var cage: Dictionary = put.call("net_cage")
	one.at = cage.at
	one.goes = "fly"
	d.step()
	ok(one.goes == "" and d.drag(foe, one) == 0.0, "a net pulls flyers down and holds them")
	one.erase("held")
	# Lines.
	var heart: Vector2 = t.hearth(mine.player).at
	var m := w.cell_meters()
	var ask := func(kind: String, line: PackedVector2Array) -> int: return d.plan(mine.player, kind, line).fits
	var line := PackedVector2Array()
	for i in 72:
		var way := Vector2.from_angle(i * TAU / 72.0)
		var row := PackedVector2Array([heart + (way * 250.0 + way.orthogonal() * 120.0) / m, heart + (way * 250.0 - way.orthogonal() * 120.0) / m])
		if line.is_empty() or ask.call("trench", row) > ask.call("trench", line):
			line = row
	mine.goods.wood = 900.0
	var idea := d.plan(mine.player, "trench", line)
	ok(idea.fits >= 4 and idea.cost.wood == idea.fits * 12, "a drawn line becomes stretches of trench, for their price: %d" % idea.fits)
	var along := (line[1] - line[0]).normalized()
	ok(idea.pieces.all(func(x): return absf(Vector2.from_angle(x.turn).dot(along)) > 0.99 and Vector2(sin(x.turn), -cos(x.turn)).dot(x.at - heart) > 0.0), "that lie along it and face away from home")
	mine.goods.wood = 30.0
	ok(ask.call("trench", line) == 2, "the line ends where the wood does")
	mine.goods.wood = 900.0
	for n: Dictionary in mine.folk:
		n.job = {}
		n.then = {}
		n.load = {}
	ok(d.draw(mine.player, "trench", line) == "" and mine.goods.wood == 900.0 - idea.fits * 12, "it is paid at once")
	var stretches: Array = mine.buildings.filter(func(b): return b.has("row"))
	ok(stretches.size() == idea.fits and mine.folk.filter(func(n): return n.job.get("do", "") == "build").size() in [2, 3], "and a few goblins go and dig")
	ok(ask.call("trench", line) == 0, "nothing fits there twice")
	for i in 900:
		t.pass_time(1.0)
		if stretches.all(func(b): return b.done >= 1.0):
			break
	ok(stretches.all(func(b): return b.done >= 1.0), "they go on until the whole line is dug")
	ok(mine.folk.all(func(n): return n.job.get("do", "") != "build"), "then they are free again")
	var middle: Dictionary = stretches[stretches.size() / 2]
	one.at = middle.at
	one.path = PackedVector2Array([one.at + Vector2(5, 0)])
	one.erase("held")
	ok(d.drag(foe, one) < 1.0 and t.owner_at(heart + (middle.at - heart) * 20.0, mine.home) != mine.player, "enemies are slow in it")
	ok(t.border(mine.player).size() > 0 and not d.spots(t, mine.player, "mine", 12).is_empty(), "there is a line to recommend")
	for b: Dictionary in stretches:
		mine.buildings.erase(b)
	var far := PackedVector2Array([heart + Vector2(3000, 0) / m, heart + Vector2(3000, 200) / m])
	ok(d.draw(mine.player, "mine", far) != "" and d.draw(mine.player, "hut", line) != "" and d.draw(mine.player, "mine", PackedVector2Array()) != "", "not far from home, not with huts, and not without a line")
	# In the field.
	var scouts: Dictionary = _first(a, mine.player)
	scouts.cards.clear()
	_led(t, mine.player, scouts)
	a.recruit(mine.player, scouts.id, "clubs")
	for c in scouts.cards:
		c.done = 1.0
	var dug := false
	for i in 60:
		scouts.at = t.hearth(mine.player).at + Vector2.from_angle(i * 2.4) * (500.0 + i * 12.0) / w.cell_meters()
		scouts.path = PackedVector2Array()
		if t.owner_at(scouts.at, mine.home) == -1 and t.build(mine.player, "mine", scouts.at) == "":
			dug = true
			break
	ok(dug and mine.buildings[-1].get("army", false), "an army buries a mine out in the land")
	ok(a.can_topple(mine.player, tower.id) and not a.can_topple(mine.player, mine.buildings[-1].id), "armies pull towers down, but not mines")
	mine.buildings.pop_back()
	# Battles at the wall.
	var fight := func(ways: Array, level: int) -> Dictionary:
		mine.wall = {"level": level, "left": 1.0, "next": -1.0}
		var war := {"type": "town", "seed": 1, "at": t.hearth(mine.player).at, "come": Vector2(1, 0.2), "sides": [{"player": foe.player}, {"player": mine.player}]}
		var setup := {"type": "town", "seed": 1, "sides": [{"player": foe.player, "gangs": _gangs(["clubs", "ragers", "clubs", "clubs"]), "ways": ways}, {"player": mine.player, "gangs": []}]}
		var b := WGArmies._make(setup, a._land_of(war), w, tables)
		var heard := {}
		b.happened.connect(func(_s, what, _i): heard[what] = heard.get(what, 0) + 1)
		if level:
			ok(b.field.parted(b.field.starts[0], b.heart) or not b.field.walls.is_empty(), "the wall stands on the field")
		b.play_out()
		return {"result": b.result(), "heard": heard, "seconds": b.clock, "walls": b.field.walls.size()}
	var open: Dictionary = fight.call([], 0)
	var shut: Dictionary = fight.call([], 1)
	var high: Dictionary = fight.call(["air"], 3)
	ok(open.walls == 0 and not open.heard.has("breach"), "without a wall there is nothing to break")
	ok(shut.walls > 3 and shut.heard.has("breach"), "gangs on foot break through a palisade")
	ok(high.heard.has("netted") and not high.heard.has("breach"), "flyers skip the wall, and a cage nets them")
	# An airship over a cage.
	mine.wall = {"level": 0, "left": 1.0, "next": -1.0}
	var above := WGArmies._make({"type": "town", "seed": 1, "sides": [{"player": foe.player, "gangs": _gangs(["airship"])}, {"player": mine.player, "gangs": _gangs(["clubs", "clubs"])}]},
		a._land_of({"type": "town", "seed": 1, "at": t.hearth(mine.player).at, "come": Vector2(1, 0.2), "sides": [{"player": foe.player}, {"player": mine.player}]}), w, tables)
	var trapped := above.works.filter(func(x): return x.kind == "net_cage")
	ok(not trapped.is_empty(), "there is a cage on the field")
	if trapped:
		var blimp: Dictionary = above.groups.filter(func(g): return g.kind == "airship")[0]
		var guard: Dictionary = above.groups.filter(func(g): return g.kind == "clubs")[0]
		above.stage = "fight"
		guard.at = above.groups.filter(func(g): return g.side == 1 and g.kind == "chief")[0].at
		ok(above._aloft(blimp) and above.refusal(1, guard.id, "hit", blimp.id) == "Only stones and shots reach it up there.", "an airship flies out of reach")
		blimp.at = trapped[0].at + Vector2(20, 0)
		trapped[0].wait = 0.0
		above._work_works()
		ok(blimp.netted > 0.0 and not above._aloft(blimp) and above.refusal(1, guard.id, "hit", blimp.id) == "", "until a net pulls it down, then clubs can hit it")
		blimp.netted = 0.01
		trapped[0].wait = 99.0
		for x in above.works:
			x.wait = 99.0
		above._work_works()
		ok(above._aloft(blimp), "and it rises again when it gets free")
	var again: Dictionary = fight.call([], 1)
	ok(str(again.result) == str(shut.result), "the same battle ends the same")
	d.after(shut.result)
	ok(mine.wall.left < 1.0, "the wall keeps its damage")
	for i in 2000:
		d.step()
	ok(mine.wall.left == 1.0, "until it is mended")
	# Siege engines: what they throw breaks walls, and leaves the mines alone.
	put.call("mine")
	var site := {"type": "town", "seed": 3, "at": t.hearth(mine.player).at, "come": Vector2(1, 0.2), "sides": [{"player": foe.player}, {"player": mine.player}]}
	for body in ["catapult", "ballista", "star_mortar"]:
		var crew := _with_machine(t, foe.player, body, 1)
		var siege := WGArmies._make({"type": "town", "seed": 3, "sides": [{"player": foe.player, "gangs": [crew, crew.merged({"card": 2}, true)], "ways": ["air"]}, {"player": mine.player, "gangs": []}]}, a._land_of(site), w, tables)
		ok(siege.groups.all(func(g): return g.kind != "siege" or not g.wings), "a crew stays on the ground with its %s" % body)
		var struck := {}
		for i in 900:
			siege._step()
			for x in siege.works:
				if x.left < x.whole and x.kind in ["wall", "gate"]:
					struck.wall = true
		ok(struck.has("wall"), "and a %s hits the wall" % body)
	# Saving.
	var kept := WGTowns.from_dict(JSON.parse_string(JSON.stringify(t.to_dict())), w, tables)
	ok(WGDefense.level_of(kept, mine.player) == 1, "the wall is saved")
	# Nations that run themselves.
	ok(d.wants(foe.player) == "mason", "other nations want a wall first")
	while t.people(foe.player) < int(d.rules.from_folk):
		t._add_villager(foe, foe.folk.size())
	foe.auto = true
	for i in 30:
		foe.goods = foe.goods.merged({"food": 900.0, "wood": 900.0, "stone": 900.0}, true)
		d._think(foe)
		for b: Dictionary in foe.buildings:
			b.done = 1.0
	ok(foe.buildings.any(func(b): return b.kind == "mason") and foe.buildings.any(func(b): return b.kind == "turret"), "and build it, with a tower")


# --- Mounts, vehicles and siege engines ----------------------------------------------------

func _with_machine(t: WGTowns, player: int, body: String, card: int) -> Dictionary:
	return {"kind": {"ride": "riders", "siege": "siege"}[t.makes.bases[body].for], "card": card, "left": 1.0, "rig": t.makes.rig(player, body)}


func machines() -> void:
	var tables := WGTables.load_default()
	ok(tables.errors.is_empty(), "the tables of the machines are right %s" % [tables.errors])
	var w := build({"world_seed": 5}, tables)
	var t := WGTowns.new(w, tables)
	var a := WGArmies.new(t, tables, WGBogarite.new(w, tables))
	var k := t.makes
	k.look(w, [])
	_rich(t, a, 0)
	var me: Dictionary = t.towns[0]

	# Mounts.
	ok(t.towns.all(func(n): return not k.region(n.player).is_empty()), "every nation has animals in its region")
	var mounts := k.pool("ride", 0)
	ok(not mounts.is_empty() and mounts.all(func(b): return b.has("animal") and b.animal in k.region(0)), "a nation can ride the animals around it, and nothing else yet")
	var all := k.bases.values().filter(func(b): return b.has("animal"))
	var clubs: Dictionary = a.kinds.clubs
	ok(all.size() == tables.animals.size() and all.all(func(b): return b.rig.pace > clubs.pace and b.rig.health > clubs.health), "every animal can be a mount, and makes its rider faster and tougher")
	var by := func(id: String) -> Dictionary: return k.bases["mount_" + id].rig
	ok(by.call("barkstag").pace > by.call("rusthide").pace and by.call("rusthide").health > by.call("barkstag").health, "each with its own speed and toughness")
	var far: Array = all.filter(func(b): return not b.animal in k.region(0))
	ok(k.take_base(0, far[0].id) != "", "an animal from elsewhere can't be ridden")
	var army: Dictionary = a.armies(0)[0]
	ok(a.recruit(0, army.id, "riders") != "", "riders need something to ride")
	var stag: String = mounts[0].id
	var wood: float = me.goods.wood
	ok(k.take_base(0, stag) == "" and me.goods.wood < wood and a.recruit(0, army.id, "riders") == "", "then they can be trained")
	ok(army.cards[0].body == stag and a.kind_of(army.cards[0]).pace == k.bases[stag].rig.pace, "a gang remembers its mount")

	# Research opens the rest.
	ok(k.take_base(0, "buggy") != "" and k.take_base(0, "catapult") != "" and a.recruit(0, army.id, "siege") != "", "wheels and engines need research")
	me.war.ideas.wheel = 1.0
	me.war.ideas.siege_craft = 1.0
	ok(k.take_base(0, "buggy") == "" and k.take_base(0, "catapult") == "" and k.take_base(0, "star_mortar") != "", "which opens them one by one")
	ok(k.of(0).ride.parts.engine == "bogarite_drive", "a buggy starts with a magic drive")
	ok(k.price(0, stag).is_empty(), "nobody pays for the same body twice")
	ok(army.cards[0].body == stag, "older gangs stay on their mounts")
	var plain := k.rig(0, "buggy")
	ok(k.fit(0, "gas_drive") == "" and k.fit(0, "ram_horns") == "", "pieces are for sale")
	var better := k.rig(0, "buggy")
	ok(better.hurt > plain.hurt and better.health > plain.health and better.pace < plain.pace and better.get("roars", false), "gas is stronger and louder, magic is faster")
	ok(k.fit(0, "log_wheels") == "" and k.rig(0, "catapult").pace > k.bases.catapult.rig.pace, "log wheels are quicker")
	ok(k.fit_refusal(0, "fire_pots") != "", "some pieces wait for a change of the world")
	k.offer("golden_rain")
	ok(k.fit_refusal(0, "fire_pots") == "" and not k.of(0).offers.any(func(o): return "fire_pots" in o.parts), "and are for sale after it")
	ok(k.rig(0, stag, ["dry"]).parts.size() <= 2, "a mount has no engine")

	# In battle.
	var land: Array = t.towns.filter(func(n): return n.home == "land")
	var f := WGBattleField.cut(w, land[0].buildings[0].at, "land", Vector2.RIGHT)
	var fight := func(one: Array, two: Array, luck: int) -> WGBattle:
		return WGBattle.new({"type": "kingdom", "seed": luck, "sides": [{"player": 0, "gangs": one}, {"player": 1, "gangs": two}]}, f, tables)
	var both := func(luck: int) -> WGBattle:
		return fight.call([_with_machine(t, 0, stag, 1), _with_machine(t, 0, "catapult", 2)], [_with_machine(t, 0, "buggy", 1), _with_machine(t, 0, "star_mortar", 2)] + _gangs(["clubs"]), luck)
	ok(_play(both.call(3)) == _play(both.call(3), 0.7), "a battle of machines goes the same at any speed")
	for body in ["catapult", "ballista", "star_mortar"]:
		var b: WGBattle = fight.call([_with_machine(t, 0, body, 1)], _gangs(["clubs", "clubs"]), 2)
		b.ready(0)
		b.ready(1)
		var most := 0
		while b.stage == "fight" and b.clock < 40.0:
			b.pass_time(0.2)
			most = maxi(most, b.shots.size())
		ok(most > 0 and b.groups[0].kills > 0, "the %s hits somebody (%d)" % [k.bases[body].name, b.groups[0].kills])
	var fallen: WGBattle = both.call(4)
	_play(fallen)
	ok(fallen.fallen.all(func(d): return d.has("gang")), "whoever falls is known by its gang")

	# The barrage.
	var foe: Dictionary = land.filter(func(n): return n.player != 0)[0]
	_rich(t, a, foe.player)
	foe.auto = false
	army.cards.clear()
	army.cards.append({"id": 9001, "kind": "siege", "body": "catapult", "done": 1.0, "left": 1.0, "won": 0, "kills": 0})
	ok(a.order_refusal(0, army.id, {"player": foe.player, "shell": true}) != "", "a catapult can't shell a town")
	army.cards[0].body = "star_mortar"
	var spot := a._battery(me, army, foe.player)
	ok(spot != Vector2.INF and spot.distance_to(t.hearth(foe.player).at) * w.cell_meters() > 400.0, "a battery stands far away")
	army.at = spot
	army.was = spot
	var heard := []
	a.happened.connect(func(p, what, _id): heard.append([p, what]))
	k.happened.connect(func(p, what, _id): heard.append([p, what]))
	ok(a.order(0, army.id, {"player": foe.player, "shell": true}) == "", "a Star Mortar can")
	ok(WGWarBook.state(a, 0, army) != "", "the book knows what it does")
	var most := 0
	for i in 200:
		a.pass_time(1.0)
		most = maxi(most, a.shells.size())
		if army.job.do == "home":
			break
	for i in 12:
		a.pass_time(1.0)
	var ruins: Array = foe.buildings.filter(func(b): return b.get("ruin", false))
	ok(most > 0 and ruins.size() == mini(int(a.rules.shell.shells), foe.buildings.size() - 1), "each star makes a ruin (%d)" % ruins.size())
	ok(not foe.buildings[0].get("ruin", false), "the hearth stands")
	ok([0, "barrage"] in heard and [foe.player, "shells"] in heard and [foe.player, "shelled"] in heard, "both nations hear about it")
	ok(army.job.do == "home", "then the artillery goes home")


func machines_screen() -> void:
	var ui: Control = load("res://addons/world_generator/ui/world_preview.tscn").instantiate()
	ui._config.size = 512
	var small := root.size
	root.size = Vector2i(1280, 860)
	ui._config.world_seed = 5
	root.add_child(ui)
	ui._build.pressed.emit()
	while ui.world == null or ui._thread.is_started() or ui._space.terrain.relief == null:
		await process_frame
	ui._in_3d.button_pressed = true
	ui._show_town.button_pressed = true
	for i in 20:
		await process_frame
	ui._town_tools._pause.button_pressed = true
	var t: WGTowns = ui._towns
	var a: WGArmies = ui._armies
	_rich(t, a, 0)
	var hud: WGTownHud = ui._town_hud
	var over: Control = ui._space.overlay
	var at := func(o: Control, spot: Vector2, down: Variant) -> void:
		var e: InputEventMouse = InputEventMouseMotion.new() if down == null else InputEventMouseButton.new()
		if down != null:
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = down
		e.position = spot
		o.gui_input.emit(e)
	var find := func(key: String, what: Variant) -> Rect2:
		var some: Array = hud.book.spots.filter(func(s): return str(s.what.get(key, "")) == str(what))
		return some[0].box if some else Rect2()
	var drag := func(from: Rect2, to: Rect2) -> void:
		at.call(over, from.get_center(), null)
		at.call(over, from.get_center(), true)
		await process_frame
		at.call(over, to.get_center(), null)
		await process_frame
		at.call(over, to.get_center(), false)
		for i in 3:
			await process_frame
	# Riders without a mount lead to the right page.
	await process_frame
	var card: Rect2 = find.call("unit", "riders")
	at.call(over, card.get_center(), null)
	at.call(over, card.get_center(), true)
	at.call(over, card.get_center(), false)
	for i in 3:
		await process_frame
	ok(hud.book.page == 3 and hud.book.yard, "riders without a mount lead to the war machines")
	var mount: Dictionary = t.makes.pool("ride", 0)[0]
	await drag.call(find.call("base", mount.id), find.call("make", "ride"))
	ok(t.makes.of(0).ride.base == mount.id, "an animal dropped on the row is the new mount")
	await drag.call(find.call("piece", "ram_horns"), find.call("make", "ride"))
	ok(t.makes.of(0).ride.parts.get("front", "") == "ram_horns", "and a piece goes to its place")
	ok(hud.book.make_face("ram_horns").corner == "In use" and hud.book.make_face("hide_barding").corner.contains("food"), "large cards tell the price")
	for body in ["mount_barkstag", "buggy", "bike"]:
		hud.book.art.paint(a.kinds, ui._space.towns.people(0), [a._with_body(a.kinds.riders, body)])
	hud.book.page = 0
	hud.queue_redraw()
	for i in 3:
		await process_frame
	var army: Dictionary = a.armies(0)[0]
	await drag.call(find.call("unit", "riders"), find.call("army", army.id))
	ok(army.cards.size() == 1 and army.cards[0].get("body", "") == mount.id, "riders join an army")
	# On the map.
	for body in ["buggy", "bike"]:
		army.cards.append({"id": 9100 + army.cards.size(), "kind": "riders", "body": body, "done": 1.0, "left": 1.0, "won": 0, "kills": 0})
	for body in ["catapult", "ballista", "star_mortar"]:
		army.cards.append({"id": 9100 + army.cards.size(), "kind": "siege", "body": body, "done": 1.0, "left": 1.0, "won": 0, "kills": 0})
	army.cards[0].done = 1.0
	army.at = t.hearth(0).at + Vector2(12, 2)
	ui._space.look_at_cell(army.at, 300.0, true)
	for i in 40:
		ui._space.towns.dirty = true
		await process_frame
	var drawn: WGTowns3D = ui._space.towns
	var tries := 0
	while not drawn._sculpting.is_empty() and tries < 2000:
		await process_frame
		tries += 1
	for i in 3:
		drawn.dirty = true
		await process_frame
	ok(drawn._many.keys().any(func(key): return str(key).begins_with("machine@buggy")) and drawn._many.keys().any(func(key): return str(key).begins_with("machine@star_mortar")), "an army shows its machines")
	ok(drawn._many.has("mount@" + str(mount.animal)), "and its animals")
	a.shells.append({"player": 0, "from": army.at, "to": t.hearth(0).at, "them": 0, "id": 0, "born": t.clock - 1.0, "due": t.clock + 5.0})
	drawn.dirty = true
	await process_frame
	await process_frame
	ok(drawn._many.has("star@") and drawn._many["star@"].visible_instance_count > 0, "a star is in the air")
	a.shells.clear()
	# In battle.
	var foe: Dictionary = t.towns.filter(func(n): return n.player != 0 and n.home == t.towns[0].home)[0]
	army.at = foe.buildings[0].at + Vector2(3, 1)
	a._declare("town", [t.towns[0], army], [foe, {}], foe.buildings[0].at, {})
	var b: WGBattleHud = ui._battle_hud
	var wait := 0
	while b.battle == null and wait < 2000:
		await process_frame
		wait += 1
	ok(b.battle != null, "the battle opens")
	if b.battle:
		b.battle.ready(0)
		b.battle.ready(1)
		for i in 40:
			b.battle.pass_time(1.0)
			await process_frame
		ok(b.scene._many.keys().any(func(key): return str(key).begins_with("hull_catapult")) and b.scene._engines.size() == 3, "every machine is on the field")
	ui.queue_free()
	root.size = small
	await process_frame


## The pictures of cards with the creature on them. Without a window only what would be taken can be checked.
func card_photos() -> void:
	var t := WGTables.load_default()
	var creatures := WGCreatures.new(null, t)
	creatures.gather(2, 4)
	creatures.choose_body(0, "two_legged")
	var photos := WGCardPhotos.new()
	root.add_child(photos)
	photos.set_process(false)
	photos.pose(creatures, 0, t)
	ok(photos.is_done(), "goblins stay on the drawn pictures")
	creatures.nation(0).cards = ["winter_coat"]
	creatures.nation(0).done = true
	t.items[0].photo = false
	t.items[1].photo = {"at": "right", "size": 0.4}
	photos.pose(creatures, 0, t)
	var ids: Array = photos._queue.map(func(q): return q.id)
	ok(not t.items[0].id in ids and photos._queue[0].id == t.items[1].id and photos._queue[0].how.at == "right", "a card can say how its picture is taken")
	for card: Dictionary in t.items.slice(1) + t.ideas + t.battle_cards + t.cards:
		ok(card.id in ids, card.id + " shows the creature")
	var before := photos._queue.size()
	photos.pose(creatures, 0, t)
	ok(photos._queue.size() == before, "the same creature is not taken twice")
	for i in 2:
		WGDeckHud.picture("crown_of_branches")
	ok(photos._queue.size() == before + 1 and photos._queue[-1].made.cards == ["winter_coat", "crown_of_branches"], "a creature card shows the creature with it on")
	photos.try_on(creatures, 0, ["stilts", "second_lunchbox"])
	ok(photos._queue.size() == 1 and photos._queue[0].made.cards == ["winter_coat", "stilts"], "and in the lobby those of the hand")
	ok(WGCardPhotos._drawn("no_such_card", {"color": "#8a5fb0"}).get_size() == WGCardPhotos.SIZE, "a card without a drawing gets paper")
	photos.queue_free()
	WGCardPhotos.forget()
	await process_frame


## Cities, deposits of scarce goods, and land that armies claim and take.
func land() -> void:
	var tables := WGTables.load_default()
	var w := build({"world_seed": 5})
	var t := WGTowns.new(w, tables)
	var a := WGArmies.new(t, tables, null)
	var m := w.cell_meters()
	for n in t.towns:
		n.auto = false
		var near := t.grounds.filter(func(g): return g.home == n.home and g.at.distance_to(n.buildings[0].at) * m < 700.0)
		ok(near.size() >= 1, "nation %d has a deposit nearby" % n.player)
	ok(Array(WGTowns.RARE).all(func(good): return t.grounds.any(func(g): return g.good == good)), "every scarce good lies somewhere")
	ok(t.grounds.all(func(g): return t._stands(g.home, g.at)), "goblins can stand on every deposit")
	# A pit on the deposit of the town.
	var me: Dictionary = t.towns[0]
	_rich(t, a, 0)
	var home: Vector2 = t.hearth(0).at
	var works := {}
	for kind: String in t.kinds:
		if t.kinds[kind].has("on"):
			works[t.kinds[kind].on] = kind
	var mine: Array = t.grounds.filter(func(g): return g.home == me.home)
	mine.sort_custom(func(x, y): return x.at.distance_to(home) < y.at.distance_to(home))
	var g: Dictionary = mine[0]
	ok(t.owner_at(g.at, me.home) == 0, "the closest deposit is inside the border")
	ok(t.build(0, works[g.good], home + Vector2(120, 0) / m) != "", "a pit needs a deposit")
	var other: String = works[WGTowns.RARE[(WGTowns.RARE.find(g.good) + 1) % 3]]
	ok(t.build(0, other, g.at) != "", "and the right one")
	ok(t.build(0, works[g.good], g.at) == "" and t.works_on(g).size() > 0, "it stands on the deposit")
	ok(t.build(0, works[g.good], g.at) != "", "but only once")
	t.finish(me, t.works_on(g))
	var had: float = me.goods[g.good]
	ok(t.assign(0, me.folk[0].id, {"id": t.works_on(g).id}) == "", "a goblin works there")
	for i in 150:
		a.pass_time(1.0)
	ok(me.goods[g.good] > had, "and brings home %s" % g.good)
	# Paying with scarce goods.
	me.goods.hides = 0.0
	ok(a.lacks(0, a.kinds.shields.cost) != "", "shields need hides")
	me.goods.hides = 5000.0
	ok(a.lacks(0, a.kinds.shields.cost) == "", "and get them")
	# An army claims a far deposit.
	var one := _first(a, 0)
	ok(a.recruit(0, one.id, "clubs") == "" and a.recruit(0, one.id, "slings") == "", "an army is trained")
	for i in 120:
		a.pass_time(1.0)
	var far: Dictionary = {}
	for some: Dictionary in mine:
		if t.owner_at(some.at, me.home) == -1 and a.order_refusal(0, one.id, {"cell": some.at}) == "":
			far = some
			break
	ok(not far.is_empty(), "there is a deposit nobody owns")
	var refused := t.refusal(0, "totem", far.at + Vector2(0, 70) / m)
	ok(refused.contains("border"), "a totem can't go there from afar (%s)" % refused)
	ok(a.order(0, one.id, {"cell": far.at}) == "", "the army marches there")
	for i in 400:
		a.pass_time(1.0)
		if one.path.is_empty():
			break
	ok(t._army_at(0, one.at) == one, "it stands there with its hands free")
	var put := false
	for i in 24:
		put = put or t.build(0, "totem", one.at + Vector2.from_angle(i * 2.4) * (8.0 + i * 3.0) / m) == ""
	ok(put, "beside it a totem can be set down")
	var totem: Dictionary = me.buildings[-1]
	for i in 200:
		a.pass_time(1.0)
	ok(totem.done >= 1.0 and t.owner_at(far.at, me.home) == 0, "the army builds it, and the deposit is claimed")
	# Somebody else pulls it down.
	var them: Dictionary = t.towns.filter(func(n): return n.player != 0 and n.home == me.home and not t.march(n.player, t.hearth(n.player).at, totem.at).is_empty())[0]
	_rich(t, a, them.player)
	var foe := _first(a, them.player)
	a.recruit(them.player, foe.id, "clubs")
	a.recruit(them.player, foe.id, "clubs")
	for i in 120:
		a.pass_time(1.0)
	a.order(0, one.id, {"home": true})
	for i in 400:
		a.pass_time(1.0)
	ok(a.order(them.player, foe.id, {"player": 0, "raze": t.hearth(0).id}) != "", "a hearth can't be pulled down")
	var why := a.order(them.player, foe.id, {"player": 0, "raze": totem.id})
	ok(why == "", "a totem can (%s)" % why)
	var wood: float = them.goods.wood
	foe.at = totem.at
	foe.path = PackedVector2Array()
	a.pass_time(5.0)
	ok(totem.get("fall", 0.0) > 0.0 and me.buildings.has(totem), "that takes a while")
	a.pass_time(60.0)
	ok(not me.buildings.has(totem) and them.goods.wood > wood, "it falls, and half of its price is theirs")
	ok(t.owner_at(far.at, me.home) == them.player, "and their own totem takes the land")
	# A second city.
	ok(t.build(0, "new_hearth", home + Vector2(300, 0) / m) != "", "a city can't stand beside another one")
	while me.folk.size() < 12:
		t._add_villager(me, me.folk.size())
	me.goods.merge({"food": 5000.0, "wood": 5000.0, "stone": 5000.0}, true)
	var spot := Vector2.INF
	for i in 400:
		var cell := home + Vector2.from_angle(i * 2.4) * (1000.0 + i * 6.0) / m
		if t.refusal(0, "new_hearth", cell) == "":
			spot = cell
			break
	ok(spot != Vector2.INF, "but there is room further out")
	var armies_before := a.most_armies(0)
	var folk_before := t._most(me)
	ok(t.build(0, "new_hearth", spot) == "" and t.hearths(0).size() == 1, "settlers set out")
	var city: Dictionary = me.buildings[-1]
	ok(t.workers(0, city.id) == int(t.kinds.new_hearth.settlers), "three of them")
	for i in 500:
		a.pass_time(1.0)
		if city.done >= 1.0:
			break
	ok(city.done >= 1.0 and t.hearths(0).size() == 2, "they found the city")
	ok(a.most_armies(0) == armies_before + 1 and t._most(me) == folk_before + int(tables.town.city_folk), "with room for an army and more goblins")
	ok(a.order(0, one.id, {"home": true, "base": city.id}) == "" and a.base_of(0, one) == city, "an army moves there")
	for i in 400:
		a.pass_time(1.0)
	ok(a.is_home(0, one) and one.at.distance_to(city.at) * m < 200.0, "and is at home there")
	# Saving, also from before there were deposits.
	var saved := t.to_dict()
	var again := WGTowns.from_dict(bytes_to_var(var_to_bytes(saved)), w, tables)
	ok(again.hearths(0).size() == 2 and str(again.grounds) == str(t.grounds), "cities and deposits are saved")
	saved = saved.duplicate(true)
	saved.erase("grounds")
	for n: Dictionary in saved.towns:
		for good in WGTowns.RARE:
			n.goods.erase(good)
	again = WGTowns.from_dict(bytes_to_var(var_to_bytes(saved)), w, tables)
	ok(not again.grounds.is_empty() and again.towns.all(func(n): return n.goods.has("flint")), "an older save gets deposits and starts with some scarce goods")
	again.pass_time(20.0)
	# The city falls.
	ok(a.capture(0, t.hearth(0).id, them.player) == -1, "the first hearth can't be taken")
	var theirs := t.hearths(them.player).size()
	var taken := a.capture(0, city.id, them.player)
	ok(taken >= 0 and t.hearths(0).size() == 1 and t.hearths(them.player).size() == theirs + 1, "another city can")
	ok(a.base_of(0, one) == t.hearth(0) and a.most_armies(0) == armies_before, "its army has to go back to the first one")
	a.pass_time(60.0)
	ok(t.owner_at(city.at, me.home) == them.player, "and the land around it changes hands")


## Nations that run themselves stay a little behind the player, and still do something.
func behind() -> void:
	var tables := WGTables.load_default()
	ok(tables.errors.is_empty(), "the tables are fine (%s)" % ", ".join(tables.errors))
	var w := build({"world_seed": 5}, tables)
	var start := func(with: WGTables, auto: bool) -> WGArmies:
		var a := WGArmies.new(WGTowns.new(w, with), with, WGBogarite.new(w, with))
		a.towns.towns[0].auto = auto
		return a
	# Deciding what is enough.
	var t: WGTowns = start.call(tables, false).towns
	var them := t.towns[1]
	for i in 2:
		t._add_villager(them, them.folk.size())
	t.pass_time(8.0)
	ok(t.enough(1, "folk") and t.tempo(1, "folk") < 1.0, "a nation larger than the player waits")
	for i in 14:
		t._add_villager(t.towns[0], t.towns[0].folk.size())
	t.pass_time(8.0)
	ok(not t.enough(1, "folk") and t.tempo(1, "folk") == 1.0, "and grows again once the player is far ahead")
	ok(t.tempo(0, "folk") == 1.0 and not t.enough(0, "folk"), "the player is never held back")
	t.towns[0].auto = true
	t.pass_time(8.0)
	ok(t.tempo(0) == 1.0 and not t.towns[0].has("paces"), "not even while the nation runs itself")
	them.auto = false
	ok(t.tempo(1) == 1.0 and not t.enough(1, "town"), "nor is another nation that is played")
	# A match against a player who grows, and against one who does nothing.
	var busy: WGArmies = start.call(tables, true)
	var lazy: WGArmies = start.call(tables, false)
	for a: WGArmies in [busy, lazy]:
		a.pass_time(900.0)
	for what in ["folk", "town", "ideas", "gangs"]:
		var most := busy.towns.size_of(0, what)
		var sum := 0.0
		for i in range(1, busy.towns.towns.size()):
			sum += busy.towns.size_of(i, what) / (busy.towns.towns.size() - 1)
		ok(sum < most and sum > most * 0.25, "in %s the others are clearly behind (%.1f to %.1f)" % [what, sum, most])
	for n in lazy.towns.towns.slice(1):
		ok(lazy.towns.size_of(n.player, "folk") >= 10.0 and lazy.towns.size_of(n.player, "town") > 400.0, "nation %d grows although the player does nothing (%d goblins, buildings worth %d)" % [n.player, lazy.towns.size_of(n.player, "folk"), lazy.towns.size_of(n.player, "town")])
	ok(busy.towns.towns.all(func(n): return busy.towns.size_of(n.player, "gangs") > 0.0), "everybody has an army (%s)" % str(busy.towns.towns.map(func(n): return busy.towns.size_of(n.player, "gangs"))))
	# Visits to a person.
	var foe: Dictionary = busy.towns.towns.filter(func(n): return n.player > 0 and n.home == busy.towns.towns[0].home)[0]
	busy.towns.towns[0].war.erase("calm")
	busy.towns.clock = 100.0
	ok(busy.leaves_alone(0) and not busy.leaves_alone(foe.player), "a person is left alone at first, others are not")
	busy.towns.clock = 1000.0
	ok(not busy.leaves_alone(0), "but not forever")
	busy._visits(foe.player)
	ok(not busy.leaves_alone(foe.player), "computer nations get no peace from each other")
	busy._visits(0)
	busy.towns.clock += 359.0
	ok(busy.leaves_alone(0), "after a visit there is peace")
	busy.towns.clock += 2.0
	ok(not busy.leaves_alone(0), "for a while")
	# Saving.
	var back := WGTowns.from_dict(bytes_to_var(var_to_bytes(busy.towns.to_dict())), w, tables)
	ok(range(1, 6).all(func(i): return back.tempo(i) == busy.towns.tempo(i)), "a saved match goes on at the same pace")
	# Without the numbers everything is as before.
	var none := WGTables.load_default()
	none.town.erase("behind")
	none.validate()
	var plain: WGTowns = start.call(none, false).towns
	plain.pass_time(60.0)
	ok(none.errors.is_empty() and plain.towns.all(func(n): return plain.tempo(n.player) == 1.0 and not plain.enough(n.player, "folk")), "a game can leave this out")


# --- Large battles around a base -----------------------------------------------------------

func large_battles() -> void:
	var tables := WGTables.load_default()
	var w := WGGenerator.new(tables).generate(WGConfig.from_dict({"size": 512, "world_seed": 42}))
	var t := WGTowns.new(w, tables)
	var a := WGArmies.new(t, tables)
	var m := w.cell_meters()
	for n in t.towns:
		n.auto = false
		n.war.rest = 100000.0
	var land: Array = t.towns.filter(func(n): return n.home == "land")
	var mine: Dictionary = land[0]
	var foe: Dictionary = land[1]
	for n: Dictionary in [mine, foe]:
		_rich(t, a, n.player)
		for one: Dictionary in a.armies(n.player):
			for kind in ["clubs", "slings", "shields"]:
				one.cards.append({"id": n.war.next, "kind": kind, "done": 1.0, "left": 1.0, "kills": 0, "won": 0, "who": {}, "to": -1, "bond": 0.0})
				n.war.next += 1
	var due: Array = []
	a.battle_due.connect(func(war): due.append(war))
	var heart: Vector2 = t.hearth(mine.player).at
	ok(a.defense.front(mine.player, heart, heart + Vector2(9, 0)) == 0.0, "nothing protects an open town")
	for kind in ["mason", "turret", "trench", "mine"]:
		for p in t.places(mine.player, kind, 6):
			var b: Dictionary = t._add_building(mine, kind, p.at, 1.0)
			b.turn = p.turn
			if kind in ["mason", "turret"]:
				break
	mine.wall = {"level": 1, "left": 1.0, "next": -1.0}
	# Three armies on their way to the same town, one of them far behind.
	var traps: Array = mine.buildings.filter(func(b): return b.kind == "mine")
	ok(not traps.is_empty(), "there are mines on the way")
	if traps.is_empty():
		return
	var way: Vector2 = (traps[0].at - heart).normalized()
	var some: Array = a.armies(foe.player).slice(0, 3)
	for i in 3:
		some[i].at = heart + way * [620.0, 760.0, 2600.0][i] / m
		some[i].was = some[i].at
		some[i].job = {"do": "storm", "player": mine.player, "id": mine.buildings[0].id}
		some[i].path = PackedVector2Array([heart])
	var front := a.defense.front(mine.player, heart, some[0].at)
	ok(front > traps[0].at.distance_to(heart) * m + 40.0, "the fight for a town begins outside its mines: %.0f m" % front)
	a._meet()
	ok(due.is_empty(), "not before they get there")
	some[0].at = heart + way * (front - 5.0) / m
	a._meet()
	ok(due.size() == 1 and due[0].type == "town" and mine.buildings.has(traps[0]), "then it begins, with all mines still there")
	if due.is_empty():
		return
	var war: Dictionary = due[0]
	ok(war.sides[0].allies == [some[1].id] and some[2].busy < 0, "whoever is close behind fights along, but not somebody far away")
	ok(war.sides[1].allies.size() == a.armies(mine.player).size() - 1 and a.armies(mine.player).all(func(o): return o.busy == war.id), "every army at home defends the town")
	var b := a.begin(war)
	var count: int = b.groups.reduce(func(sum, g): return sum + g.folk.size(), 0)
	ok(count > 450, "%d goblins fight" % count)
	ok(b.groups.all(func(g): return b.field.stands(g.at)) and b.works.filter(func(x): return x.kind == "mine").size() == traps.size(), "there is room for all of them, and every mine is on the field")
	var there := b.field.starts[0].distance_to(b.heart)
	ok(b.works.filter(func(x): return x.kind in ["mine", "trench"] and absf((x.at - b.heart).angle_to(b.field.starts[0] - b.heart)) < 0.6).all(func(x): return x.at.distance_to(b.heart) < there), "the attackers line up behind them")
	ok(b.groups.filter(func(g): return g.kind == "chief" and g.side == 0).size() == 2, "each army has its chief")
	# Two players, one battle, and what they did sent to somebody else.
	ok(b.sides.all(func(s): return not s.auto and not s.ready), "both sides wait for their player")
	var clubs := b.groups.filter(func(g): return g.kind == "clubs" and g.side == 0)
	b.place(0, clubs[0].id, b.field.near(clubs[0].at + Vector2(15, 10)))
	b.ready(0)
	ok(b.stage == "muster", "one horn is not enough")
	b.ready(1)
	b.pass_time(3.1)
	for g in clubs:
		b.order(0, g.id, "go", b.heart)
	b.pass_time(6.3)
	b.order(1, b.groups.filter(func(g): return g.kind == "clubs" and g.side == 1)[0].id, "go", b.heart)
	b.play(1, b.sides[1].hand[0], b.heart)
	b.let_run(0, true)
	b.pass_time(4.0)
	b.let_run(1, true)
	var took: Array[float] = []
	while b.stage == "fight":
		var began := Time.get_ticks_usec()
		b._step()
		took.append((Time.get_ticks_usec() - began) / 1000.0)
	took.sort()
	print("  %d goblins, %.0f s, a step takes %.1f ms, 1 in 100 more than %.1f, the longest %.1f" % [count, b.clock, took[took.size() / 2], took[int(took.size() * 0.99)], took[-1]])
	ok(took[took.size() / 2] < 30.0, "large battles are quick to work out")
	var again := a.begin(war)
	again.follow(bytes_to_var(var_to_bytes(b.deeds)))
	ok(again.digest() == b.digest() and str(again.result()) == str(b.result()), "the same deeds give the same battle on another computer: %d of them" % b.deeds.size())
	var result: Dictionary = bytes_to_var(var_to_bytes(b.result()))
	var report := a.settle(war, result)
	ok(a.wars.is_empty() and (a.armies(foe.player) + a.armies(mine.player)).all(func(o): return o.busy < 0), "everybody is free again")
	ok(report.fates.size() == 6 + a.armies(mine.player).size() * 3, "and every gang of every army is in the report")
	ok([some[0], some[1]].all(func(o): return o.job.do == "home"), "all attackers go home")
	# Stopped just outside, they still fight for the town.
	due.clear()
	for n: Dictionary in [mine, foe]:
		for one: Dictionary in a.armies(n.player):
			one.runs = false
			one.job = {"do": "home"}
			one.path = PackedVector2Array()
			one.at = t.hearth(n.player).at + Vector2(2, 0)
			for kind in ["clubs", "slings"]:
				one.cards.append({"id": n.war.next, "kind": kind, "done": 1.0, "left": 1.0, "kills": 0, "won": 0, "who": {}, "to": -1, "bond": 0.0})
				n.war.next += 1
	some = a.armies(foe.player)
	var guard: Dictionary = a.armies(mine.player)[0]
	var front2 := a.defense.front(mine.player, heart, heart + way * 700.0 / m)
	some[0].at = heart + way * (front2 + 150.0) / m
	some[0].job = {"do": "storm", "player": mine.player, "id": mine.buildings[0].id}
	some[0].path = PackedVector2Array([heart])
	guard.at = some[0].at + Vector2(1, 0)
	guard.job = {"do": "hunt", "player": foe.player, "id": some[0].id}
	a._meet()
	ok(due.size() == 1 and due[0].type == "town" and due[0].sides[0].player == foe.player and due[0].sides[1].army == guard.id, "whoever goes out to meet them still fights beside the walls")
	# Walls, towers and traps decide who wins.
	for p in t.places(mine.player, "turret", 3):
		t._add_building(mine, "turret", p.at, 1.0)
	var hands: Array = mine.folk.duplicate()
	for x: Dictionary in mine.buildings.filter(func(y): return y.kind == "turret"):
		for i in 2:
			var v: Dictionary = hands.pop_back()
			v.job = {"do": "man", "id": x.id}
			v.phase = "work"
	mine.wall.level = 3
	var held := {}
	for safe in [false, true]:
		var kept: Array = mine.buildings
		if not safe:
			mine.buildings = kept.filter(func(x): return not t.kinds[x.kind].has("works") and x.kind != "mason")
			mine.wall.level = 0
		held[safe] = 0
		for luck in 4:
			var site := {"type": "town", "seed": luck, "at": heart, "come": way, "sides": [{"player": foe.player}, {"player": mine.player}]}
			var gangs := _gangs(["clubs", "slings", "shields"])
			var x := WGArmies._make({"type": "town", "seed": luck, "sides": [{"player": foe.player, "gangs": gangs, "allies": [{"army": 1, "gangs": gangs}, {"army": 2, "gangs": gangs}]}, {"player": mine.player, "gangs": gangs, "allies": [{"army": 1, "gangs": gangs}], "mobs": 2}]}, a._land_of(site), w, tables)
			x.play_out()
			held[safe] += int(x.winner == 1)
		mine.buildings = kept
		mine.wall = {"level": 3, "left": 1.0, "next": -1.0}
	ok(held[true] > held[false], "against three armies, two hold a fortified town more often than an open one: %d and %d of 4" % [held[true], held[false]])


func crops() -> void:
	var tables := WGTables.load_default()
	ok(tables.errors.is_empty(), "the tables of crops are fine")
	for b in tables.bodies:
		ok(tables.crops.filter(func(c): return b.id in c.bodies).size() == 1, "%s eats one crop" % b.name)
	var names := {}
	var looks := {}
	var all := WGCrops.new(tables)
	for form in WGCrops.FORMS:
		for region in WGCrops.REGIONS:
			var key := "%s-%s" % [form, region]
			names[all.strain(key).patch] = true
			var big := WGCropMeshes.garden(key, 2)
			var small := WGCropMeshes.field(key)
			looks[hash(big.surface_get_arrays(0)[Mesh.ARRAY_COLOR])] = true
			ok(big.get_faces().size() / 3 in range(100, 6000) and big.get_aabb().size.y > 5.0 and small.get_faces().size() / 3 in range(50, 450), "%s has a garden and a field (%d and %d triangles)" % [key, big.get_faces().size() / 3, small.get_faces().size() / 3])
	for region in WGCrops.REGIONS:
		ok(WGCropMeshes.meadow(region).get_faces().size() / 3 in range(50, 450) and WGCropMeshes.hedge(region).get_aabb().size.y > 0.5, "%s has fields that rest, and hedges" % region)
	ok(names.size() == 63 and looks.size() == 63, "every race and region has its own crop (%d names, %d looks)" % [names.size(), looks.size()])
	var w := build({"world_seed": 5}, tables)
	for b in w.biomes:
		ok(all.region(b) in WGCrops.REGIONS, "%s has a region" % b.name)
	var c := WGCreatures.new(w, tables)
	var before := c.to_dict()
	ok(c.eats(tables.crops)[0] == "caps" and c.to_dict() == before, "plain goblins grow mushrooms, and asking changes no creature")
	c.reset(0)
	c.practice.body = "mudsnout"
	c.give(0)
	ok(c.eats(tables.crops)[0] == "grain", "an animal eats what its kind of body eats")
	# The land decides the strain, also after it changed.
	var t := WGTowns.new(w, tables)
	var saved := t.to_dict()
	t.crops.eaten = c.eats(tables.crops)
	var at := Vector2i(t.hearth(0).at.floor())
	for pair in [["grassland", "grain-green", "Barley Field"], ["desert", "grain-dry", "Red Millet Field"], ["snowfield", "grain-cold", "Winter Rye Field"], ["kelp_sea", "grain-sea", "Sea Oat Field"]]:
		w.biome[w.index(at)] = range(w.biomes.size()).filter(func(i): return w.biomes[i].id == pair[0])[0]
		ok(t.crop(0) == pair[1] and t.name_of(0, "garden") == pair[2], "%s grows a %s" % [pair[0], pair[2]])
	ok(t.name_of(0, "hut") == "Bone Hut" and t.to_dict() == saved, "other buildings keep their names, and a save stays as it was")
	ok(t.crops.said("Fresh caps for supper.", "clams-sea") == "Fresh reef clams for supper." and t.crops.said("Good caps.", "caps-dry") == "Good dustcaps.", "goblins know what they tend")
	# Only looks: a nation gathers the same food from any crop.
	var got := {}
	for body: String in ["caps", "clams"]:
		var one := WGTowns.new(build({"world_seed": 5}, tables), tables)
		one.crops.eaten = PackedStringArray([body])
		one._add_building(one.towns[0], "garden", one._choose_spot(one.towns[0], "garden"), 1.0)
		for v in one.towns[0].folk.slice(0, 2):
			one.assign(0, v.id, {"id": one.towns[0].buildings[-1].id})
		one.pass_time(120.0)
		got[one.towns[0].goods.food] = true
	ok(got.size() == 1, "every crop feeds a nation equally well")
	await _crops_on_screen()


func _crops_on_screen() -> void:
	var ui: Control = load("res://addons/world_generator/ui/world_preview.tscn").instantiate()
	ui._config.size = 512
	ui._config.world_seed = 5
	root.add_child(ui)
	ui._build.pressed.emit()
	while ui.world == null or ui._thread.is_started() or ui._space.terrain.relief == null:
		await process_frame
	ui._show_town.button_pressed = true
	ui._town_tools._pause.button_pressed = true
	var t: WGTowns = ui._towns
	var show: WGTowns3D = ui._space.towns
	t._add_building(t.towns[0], "garden", t._choose_spot(t.towns[0], "garden"), 1.0)
	t.towns[0].most = 40
	var garden: Dictionary = t.towns[0].buildings[-1]
	for body: String in ["", "winged"]:
		if body:
			ui._creatures.choose_body(0, body)
			ui._creature_tools.changed.emit()
		show.dirty = true
		ui._space.look_at_cell(garden.at, 300.0, true)
		for i in 5:
			await process_frame
		var form := "seeds" if body else "caps"
		var key: String = "house_garden_" + t.crop(0, garden.at)
		ok(key.contains(form) and show._many.has(key) and show._many[key].visible_instance_count != 0 and show._many[key].instance_count > 0, "the garden shows %s" % key)
		ok(show._cities[0].rows.keys().any(func(k): return k.begins_with("city_field_0_" + form)), "and so do the fields")
		ok(t.crops.strain(t.crop(0, garden.at)).patch in ui._town_hud.describe_building(0, garden.id), "and its name says so")
	ui.queue_free()
	await process_frame


## What the player knows of the island: see WGFog.
func fog() -> void:
	var c := _campaign()
	var t := c.towns
	var m := t._world.cell_meters()
	var f := WGFog.new(t, c.armies, c.nodes)
	var land: Array = t.towns.filter(func(n): return n.home == "land").map(func(n): return n.player)
	f.player = land[0]
	var them: int = land[1]
	var home: Vector2 = t.hearth(f.player).at
	var there: Vector2 = t.hearth(them).at
	var found := []
	f.found.connect(func(who): found.append(who))
	ok(f.look(), "the first look sees something")
	ok(f.sees(home, -1) and not f.hides(home, -1), "a town sees its own land")
	ok(not f.sees(there, -1) and f.hides(there, -1) and not f.met(them) and not f.knows(them, t.hearth(them)), "and not that of another nation")
	ok(f.hides(home, 0), "the caves below are still dark")
	var past := home + (there - home).normalized() * (f.sight_of(t.hearth(f.player)) + 350.0) / m
	ok(not f.hides(past, -1) and not f.sees(past, -1), "the land around a new town is known, but not watched")
	ok(not f.look(), "nothing changes while nobody moves")
	# An army goes there.
	var army := _first(c.armies, f.player)
	_gang(c, f.player)
	army.at = there + (home - there).normalized() * 300.0 / m
	army.was = army.at
	ok(f.look() and f.sees(there, -1) and f.met(them) and f.knows(them, t.hearth(them)) and found == [them], "an army finds the town it comes to")
	army.at = home
	army.was = home
	f.look()
	ok(not f.sees(there, -1) and not f.hides(there, -1) and f.met(them), "land it leaves is remembered")
	var hut := t._add_building(t.towns[them], "hut", there + Vector2(3, 0), 1.0)
	f.look()
	ok(not f.knows(them, hut), "what is built there later is not known")
	ok(found.size() == 1, "a town is only found once")
	# Another layer.
	army.on = "deep"
	f.look()
	ok(f.sees(home, 0), "an army in the caves sees around itself down there")
	army.erase("on")
	# Watch fires see further than other buildings, as far as their own number says.
	var post := there.lerp(home, 0.5)
	var fire := t._add_building(t.towns[f.player], "watch_fire", post, 1.0)
	f.look()
	var far := post + Vector2.from_angle(1.0) * 700.0 / m
	ok(f.sight_of(fire) == float(t.kinds.watch_fire.sight) and f.sees(far, -1), "a watch fire sees far")
	fire.done = 0.5
	f.look()
	ok(not f.sees(far, -1), "but not before it is finished")
	fire.done = 1.0
	# Nodes.
	var node: Dictionary = c.nodes.all().filter(func(x): return x.layer == -1 and not f.sees(Vector2(x.pos), -1))[0]
	c.nodes.owners[node.id] = f.player
	f.look()
	ok(f.sees(Vector2(node.pos), -1), "a node of the player keeps watch")
	# Saving.
	var again := WGFog.new(t, c.armies, c.nodes)
	again.player = f.player
	again.recall(bytes_to_var(var_to_bytes(f.to_dict())))
	ok(again.to_dict() == f.to_dict() and not again.hides(there, -1) and again.met(them), "what is known can be saved")
	again = WGFog.new(t, c.armies, c.nodes)
	again.player = f.player
	again.recall(f.to_dict().merged({"side": 7}, true))
	ok(again.hides(home, -1) and not again.met(them), "a save of a map of another size is left alone")
	f.enabled = false
	ok(f.sees(there, 1) and not f.hides(there, 1) and f.met(them) and f.knows(them, hut), "without fog everything shows")
	var began := Time.get_ticks_usec()
	for i in 20:
		f._key = 0
		f._still_key = 0
		f.look()
	print("a full look takes %.1f ms" % ((Time.get_ticks_usec() - began) / 20000.0))
	# In the game.
	var game := WGGameShell.new()
	game.save_file = "user://fog_test.bgw"
	game.settings_file = "user://fog_test.cfg"
	game.nation_file = "user://fog_nation.json"
	game.album_folder = "user://fog_book"
	root.add_child(game)
	await process_frame
	game.start_game({"world_seed": 5, "size": 512, "player_count": 4, "sea_player_count": 0})
	while game.at == WGGameShell.At.LOADING:
		await process_frame
	var tab: Control = game.tool
	tab.asks = false
	var view: WGView3D = tab._space
	var towns: WGTowns = tab._towns
	ok(tab.fogged and tab._fog.enabled and view.fog == tab._fog and view.fog_sheet.visible, "a campaign starts in the fog")
	var other := 1
	var place: Vector2 = towns.hearth(other).at
	var stands := func() -> int:
		view.towns.dirty = true
		view.look_at_cell(place, 500.0, true)
		for i in 4:
			view.wake()
			await process_frame
		return view.towns._many.house_new_hearth.visible_instance_count if view.towns._many.has("house_new_hearth") else 0
	var folk := func() -> int: return view.towns.seen.filter(func(v): return v.player == other).size()
	await stands.call()
	ok(folk.call() == 0, "goblins of an unknown town are not drawn")
	var hud: WGTownHud = tab._town_hud
	ok(not hud._place_at(view.size * 0.5).has("id"), "and the hand finds no building there")
	ok(view.war_map._homes().size() == 1, "the war map only has the town of the player")
	ok(not tab._voyage_hud.met.call(other), "and the sea chart doesn't know the others")
	var mine: Dictionary = _first(tab._armies, 0)
	tab._armies.recruit(0, mine.id, "clubs")
	if mine.cards.is_empty():
		mine.cards.append({"id": 900, "kind": "clubs", "done": 1.0, "left": 1.0})
	mine.cards[0].done = 1.0
	mine.at = place + Vector2(200.0 / towns._world.cell_meters(), 0)
	mine.was = mine.at
	tab._fog.look()
	await stands.call()
	ok(folk.call() > 0 and view.war_map._homes().size() == 2, "once an army is there, they are")
	# What is known comes back with a save.
	towns.towns[0].settled = true
	tab._campaign.clock = 5.0
	var before: Dictionary = tab._fog.to_dict()
	ok(await game.save_game(), "the campaign saves")
	game.to_menu()
	game.continue_game()
	while game.at == WGGameShell.At.LOADING:
		await process_frame
	ok(game.tool._fog.met(other) and game.tool._fog.to_dict().places == before.places, "a saved campaign remembers what was found")
	game.settings.fog = false
	game._apply_settings()
	ok(not game.tool._fog.enabled and not game.tool._fog.hides(Vector2(1, 1), -1), "the setting takes the fog away")
	game.settings.fog = true
	game.open_dev()
	while game.at == WGGameShell.At.LOADING:
		await process_frame
	ok(not game.tool.fogged, "worlds from the dev tools have none")
	game.free()
	for file in ["fog_test.bgw", "fog_test.cfg", "fog_nation.json"]:
		DirAccess.remove_absolute("user://" + file)
