extends SceneTree
## godot --headless --path . -s res://tests/run_tests.gd -- <group>
## Groups: basics, worlds, extremes, large. No group runs all of them.

var _checks := 0
var _failed := 0


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	for group in ["basics", "worlds", "extremes", "large"]:
		if args.is_empty() or group in args:
			print("== ", group)
			call(group)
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
	return [w.height, w.water, w.water_level, w.cliff, w.passable, w.biome, w.underground, w.starts,
		w.entrances, w.shafts, w.resources, w.fairness, w.final_seed].hash()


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


func extremes() -> void:
	for changes: Dictionary in [{"player_count": 12}, {"player_count": 2, "size": 256}, {"land_amount": 0.2},
			{"land_amount": 0.85, "mountain_amount": 1.0, "cliff_amount": 1.0, "river_amount": 1.0},
			{"underground_layers": 0}, {"underground_layers": 3, "underground_amount": 0.75},
			{"underground_amount": 0.15}, {"entrance_count": 0}, {"river_amount": 0.0, "cliff_amount": 0.0},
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


## Rules every finished world must keep.
func check_world(w: WGWorld, name: String, need_starts := true) -> void:
	var n := w.size
	var cells := n * n
	ok(w.height.size() == cells and w.biome.size() == cells and w.passable.size() == cells, name + ": grids are complete")
	ok(w.starts.size() == w.config.player_count or (not need_starts and w.starts.is_empty()), name + ": every player has a start")
	var bad := 0
	for i in cells:
		if w.biome[i] >= w.biomes.size() or (w.passable[i] and (w.cliff[i] or w.water[i] in [1, 2, 3])):
			bad += 1
	ok(bad == 0, name + ": surface rules hold")
	if not w.starts.is_empty():
		var reached := flood(w.passable, n, w.index(w.starts[0].pos))
		ok(w.starts.all(func(s): return reached[w.index(s.pos)] == 1), name + ": all starts can reach each other")
		ok(w.entrances.all(func(e): return reached[w.index(e.pos)] == 1), name + ": all entrances can be reached")
		ok(w.starts.all(func(s): return w.biomes[w.biome[w.index(s.pos)]].zone != "mountain"), name + ": nobody starts on a peak")
	for l in w.underground.size():
		var u := w.underground[l]
		var first: int = u.open.find(1)
		var open: int = u.open.count(1)
		ok(flood(u.open, n, first).count(1) == open, name + ": layer %d is one connected space" % l)
		var share := float(open) / cells
		ok(absf(share - w.config.underground_amount) < 0.05, name + ": layer %d covers %.2f" % [l, share])
		var above: PackedFloat32Array = w.height if l == 0 else w.underground[l - 1].floor
		var clash := 0
		for i in cells:
			if u.open[i] and (u.ceiling[i] - u.floor[i] < 11.9 or above[i] - u.ceiling[i] < 14.9):
				clash += 1
		ok(clash == 0, name + ": layer %d has headroom and a solid roof" % l)
	ok(w.underground.is_empty() or w.entrances.all(func(e): return w.underground[0].open[w.index(e.pos)] == 1), name + ": entrances open into a cavern")
	ok(w.shafts.all(func(s): return w.underground[s.from].open[w.index(s.pos)] and w.underground[s.to].open[w.index(s.pos)]), name + ": shafts join two caverns")
	ok(w.underground.size() < 2 or w.shafts.size() >= w.underground.size() - 1, name + ": every layer can be reached")
	ok(w.resources.all(func(r): return (w.passable if r.layer < 0 else w.underground[r.layer].open)[w.index(r.pos)] == 1), name + ": resources can be reached")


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
