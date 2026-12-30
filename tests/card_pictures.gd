extends SceneTree
## Shows what every card looks like with a creature on it, on one sheet.
## godot --path . -s res://tests/card_pictures.gd -- <body> <creature cards, with commas> <file.png>
## For example: two_legged ricochet_pot,winter_coat user://cards.png. Needs a window, so not with --headless.

const ACROSS := 10


func _init() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var tables := WGTables.load_default()
	var creatures := WGCreatures.new(null, tables)
	creatures.gather(2, 1)
	creatures.choose_body(0, args[0] if args.size() > 0 else "two_legged")
	var n := creatures.nation(0)
	n.cards = Array(args[1].split(",", false)) if args.size() > 1 else []
	n.done = true
	var photos := WGCardPhotos.new()
	root.add_child(photos)
	var began := Time.get_ticks_msec()
	photos.pose(creatures, 0, tables)
	var ids: Array = photos._queue.map(func(q): return q.id)
	for card: Dictionary in tables.creature_cards:
		if not card.id in ids:
			ids.append(card.id)
		WGDeckHud.picture(card.id)
	var frames: Array[float] = []
	var last := Time.get_ticks_usec()
	while not photos.is_done():
		await process_frame
		frames.append((Time.get_ticks_usec() - last) / 1000.0)
		last = Time.get_ticks_usec()
	frames.sort()
	var longest := frames.slice(-6)
	print("%d pictures in %.1f s, longest frames %s ms" % [ids.size(), (Time.get_ticks_msec() - began) / 1000.0, longest.map(func(f): return roundi(f))])
	var size := WGCardPhotos.SIZE
	var sheet := Image.create(size.x * ACROSS, size.y * ceili(ids.size() / float(ACROSS)), false, Image.FORMAT_RGBA8)
	for i in ids.size():
		var picture := WGDeckHud.picture(ids[i])
		if picture == null:
			print("No picture: ", ids[i])
			continue
		var image := picture.get_image()
		image.convert(Image.FORMAT_RGBA8)
		image.resize(size.x, size.y, Image.INTERPOLATE_NEAREST)
		sheet.blit_rect(image, Rect2i(Vector2i.ZERO, size), Vector2i(i % ACROSS, i / ACROSS) * size)
	var file := args[2] if args.size() > 2 else "user://cards.png"
	print(error_string(sheet.save_png(file)), " ", ProjectSettings.globalize_path(file))
	quit()
