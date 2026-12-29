extends SceneTree
## Plays battles out: every plan against every other, on real places of a few worlds.

func _init() -> void:
	run.call_deferred()

func gangs(ids: Array) -> Array:
	return ids.map(func(id): return {"kind": id, "card": id})

func fight(tables, field, type, a, b, seed, talk := [0, 0]) -> WGBattle:
	var w := WGBattle.new({"type": type, "seed": seed, "sides": [{"player": 0, "talk": talk[0], "gangs": gangs(a)}, {"player": 1, "talk": talk[1], "gangs": gangs(b)}]}, field, tables)
	w.ready(0)
	w.ready(1)
	while w.stage == "fight":
		w.pass_time(0.2)
	return w

func run() -> void:
	var tables := WGTables.load_default()
	print("errors ", tables.errors)
	var args := OS.get_cmdline_user_args()
	var c := WGConfig.from_dict({"size": 512, "world_seed": int(args[0])})
	var w := WGGenerator.new(tables).generate(c)
	var t := WGTowns.new(w, tables)
	var land: Array = t.towns.filter(func(n): return n.home == "land")
	var fields := []
	for n in land.slice(0, 3):
		var at: Vector2 = n.buildings[0].at
		var start := Time.get_ticks_msec()
		var f := WGBattleField.cut(w, at, "land", Vector2.from_angle(n.player), [], 13.0 if args[1] == "bogarite" else 0.0)
		print("field ", Time.get_ticks_msec() - start, " ms, room ", int(f.room()), " tags ", f.tags, " plants ", f.plants.size(), " apart ", int(f.starts[0].distance_to(f.starts[1])))
		fields.append(f)
	var plans := {}
	if args[2] == "plans":
		for p in tables.battle_plans:
			var some := []
			var slots := 0
			for id in p.gangs:
				var s := int(tables.gangs.filter(func(g): return g.id == id)[0].slots)
				if slots + s <= 3:
					some.append(id)
					slots += s
			plans[p.id] = some
	else:
		for id in ["clubs", "slings", "shields", "sneaks", "ragers"]:
			plans[id] = [id, id, id]
		plans.tuskers = ["tuskers", "clubs"]
	var count := 0
	var start := Time.get_ticks_msec()
	var steps := 0.0
	var worst := 0
	for a in plans:
		var line := "%-12s" % a
		for b in plans:
			if a == b:
				line += "      -     "
				continue
			var won := [0, 0, 0]
			var long := 0.0
			for i in fields.size():
				var s := Time.get_ticks_msec()
				var r := fight(tables, fields[i], args[1], plans[a], plans[b], 100 + i)
				worst = maxi(worst, Time.get_ticks_msec() - s)
				won[r.winner] += 1
				long += r.clock
				steps += r.clock * 5.0
				count += 1
			line += " %d-%d-%d %3ds " % [won[0], won[1], won[2], long / fields.size()]
		print(line, "  (against ", plans.keys(), ")")
	print(count, " battles, ", (Time.get_ticks_msec() - start) / steps, " ms a step, worst battle ", worst, " ms")
	quit()
