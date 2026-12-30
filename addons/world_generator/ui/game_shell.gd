class_name WGGameShell
extends Control
## The game around the World tab: main menu, loading, pause menu, settings and saving. The World tab itself is
## what the game is played on. Its panel and toolbar are the dev tools, which F1 shows and hides.

const SETTINGS := "user://settings.cfg"
const SAVE_EVERY := 180.0
const SIZES: Array[Array] = [["Small", 512], ["Normal", 1024], ["Large", 2048]]

enum At { MENU, LOADING, WORLD, LOBBY }

## The saved campaign. The one from before a new game took its place is kept beside it, as <name>_before.
var save_file := "user://campaign.bgw"
## Flag, color and words of the player. One for all campaigns.
var nation_file := "user://nation.json"
var nation: WGNation
## Where the pictures of the creatures are kept that the player has made.
var album_folder := "user://creature_book"
var album: WGAlbum
var at := At.MENU
var tool: Control
var menu: WGMainMenu
## The table where everybody builds a creature before the match.
var lobby: WGLobby
## Whether the world is a campaign started from the menu. Only those are saved by themselves.
var campaign := false
## Where the settings are kept.
var settings_file := SETTINGS
var settings := {"fullscreen": false, "vsync": true, "ui_size": 1.0, "pixelated": true, "art_pixels": WGView3D.ART_PIXELS, "cutscenes": true, "fog": true}

var _curtain: Control
var _loading: Control
var _step: Label
var _bar: ProgressBar
var _sheet: Control
var _kind := ""
var _back := Callable()
var _saved := 0.0
var _new_save := false
var _saving := false
var _busy_esc := false
var _toast: Label
## Where the handbook was closed.
var _chapter := ""


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	process_mode = PROCESS_MODE_ALWAYS
	mouse_filter = MOUSE_FILTER_IGNORE
	theme = WGStone.theme()


func _ready() -> void:
	get_tree().auto_accept_quit = false
	_load_settings()
	nation = WGNation.load_file(nation_file)
	album = WGAlbum.new(album_folder)
	menu = WGMainMenu.new()
	add_child(menu)
	menu.new_game.connect(_show_new_game)
	menu.settings.connect(_show_settings.bind(_close_sheet))
	menu.resume_save.connect(continue_game)
	menu.quit_game.connect(quit_game)
	menu.dev_stuff.connect(open_dev)
	menu.handbook.connect(_show_handbook.bind(_close_sheet))
	_build_loading()
	_curtain = ColorRect.new()
	_curtain.color = Color(0.03, 0.04, 0.03, 0.62)
	_curtain.set_anchors_preset(PRESET_FULL_RECT)
	_curtain.visible = false
	add_child(_curtain)
	_toast = Label.new()
	_toast.set_anchors_and_offsets_preset(PRESET_CENTER_BOTTOM)
	_toast.grow_horizontal = GROW_DIRECTION_BOTH
	_toast.position.y -= 205
	_toast.add_theme_color_override("font_shadow_color", WGStone.DARK)
	_toast.add_theme_font_size_override("font_size", 18)
	_toast.modulate.a = 0.0
	add_child(_toast)
	menu.open(FileAccess.file_exists(save_file))
	_apply_settings()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_game()


func _process(delta: float) -> void:
	_toast.modulate.a = maxf(_toast.modulate.a - delta * 0.5, 0.0)
	if at == At.LOADING and tool:
		_step.text = tool._status.text
		_bar.value = tool._bar.value
	if at == At.WORLD and campaign and not get_tree().paused:
		_saved += delta
		if _saved > SAVE_EVERY and tool.can_save():
			save_game()


# --- Starting and leaving ----------------------------------------------------------------------

## A world tab with nothing left over from the one before.
func _fresh_tool() -> void:
	if tool:
		remove_child(tool)
		tool.free()
	tool = preload("res://addons/world_generator/ui/world_preview.tscn").instantiate()
	tool.autostart = false
	tool.process_mode = PROCESS_MODE_PAUSABLE
	add_child(tool)
	move_child(tool, 0)
	tool.dev = false
	tool.nation = nation
	tool.settles = true
	# Edits are finished before saving, also from the pause menu.
	tool._edit_tools.process_mode = PROCESS_MODE_ALWAYS
	tool.shown.connect(_on_shown)
	tool._deck_tools.cutscenes_changed.connect(func(on: bool): settings.cutscenes = on; _keep_settings())
	_apply_settings()


## Everybody sits down and builds a creature. The island is made when the bell rings at the end.
func open_lobby(island: Dictionary) -> void:
	_leave_lobby()
	_close_sheet()
	at = At.LOBBY
	menu.visible = false
	lobby = WGLobby.new(island.get("player_count", 6), island.world_seed)
	lobby.nation = nation
	lobby.album = album
	lobby.set_anchors_preset(PRESET_FULL_RECT)
	add_child(lobby)
	move_child(lobby, _curtain.get_index())
	lobby.grab_focus()
	lobby.started.connect(func(brought: Dictionary):
		var all := island.merged(brought)
		all.player_count = brought.homes.size()
		start_game(all))


func _leave_lobby() -> void:
	if lobby:
		lobby.queue_free()
		lobby = null


## changes are the fields of the World tab, and from the lobby also homes, tempers and creatures.
func start_game(changes: Dictionary) -> void:
	_leave_lobby()
	campaign = true
	_fresh_tool()
	_new_save = true
	for key: String in changes:
		if key == "size":
			tool._fields_size.select(tool._fields_size.get_item_index(changes.size))
		elif key in ["homes", "tempers"]:
			tool._config.set(key, changes[key])
		elif key == "creatures":
			tool.brought = changes[key]
		else:
			tool._fields[key].value = changes[key]
	_wait("Generating the island")
	tool.generate(true)


func continue_game() -> void:
	campaign = true
	_fresh_tool()
	_new_save = false
	_wait("Loading the campaign")
	tool.open_from(save_file)


## The world generator with everything it can do.
func open_dev() -> void:
	_fresh_tool()
	tool.settles = false
	campaign = false
	tool.fogged = false
	_wait("Generating the island")
	tool.generate()


func _wait(title: String) -> void:
	_close_sheet()
	at = At.LOADING
	menu.visible = false
	_loading.visible = true
	_loading.get_meta("title").text = title


func _on_shown(made: bool) -> void:
	# The voyage to the next island makes worlds too, and shows that itself.
	if at != At.LOADING:
		return
	if not made or tool.world.starts.is_empty():
		var why: String = tool._status.text
		to_menu()
		_say_sheet("Something went wrong", why)
		return
	if campaign:
		tool._show_town.button_pressed = true
	while tool and (tool._space.terrain.relief == null or tool._relief_thread):
		await get_tree().process_frame
	# One more look, so the first picture is ready behind the curtain, and so is what cutscenes are made of.
	if tool:
		await tool._deck_tools.warm_up()
	if tool and campaign:
		tool._towns.warm_up()
	for i in 4:
		await get_tree().process_frame
	if at != At.LOADING:
		return
	_loading.visible = false
	at = At.WORLD
	_saved = 0.0
	tool.dev = not campaign
	tool._space.overlay.grab_focus()
	if campaign and _new_save:
		_tell("Press H for the handbook", 5.0)


func to_menu() -> void:
	_close_sheet()
	_leave_lobby()
	get_tree().paused = false
	if tool:
		remove_child(tool)
		tool.free()
		tool = null
	at = At.MENU
	campaign = false
	_loading.visible = false
	menu.open(FileAccess.file_exists(save_file))


func quit_game() -> void:
	if _kind == "nation":
		_keep_nation()
	if at == At.WORLD and campaign and tool.can_save():
		await save_game()
	get_tree().quit()


## Saves the campaign. The file from before is only replaced once the new one is complete.
func save_game() -> bool:
	if not campaign or tool == null or _saving or not tool.can_save():
		return false
	_saving = true
	var fresh := save_file.get_basename() + "_saving.bgw"
	var err: Error = await tool.save_to(fresh)
	if err == OK:
		if _new_save and FileAccess.file_exists(save_file):
			DirAccess.rename_absolute(save_file, save_file.get_basename() + "_before.bgw")
		_new_save = false
		err = DirAccess.rename_absolute(fresh, save_file)
	_saving = false
	_saved = 0.0
	_tell("Saved" if err == OK else "Could not save: %s" % error_string(err))
	return err == OK


func _tell(text: String, seen := 1.3) -> void:
	_toast.text = text
	_toast.modulate.a = seen


# --- Keys --------------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_F1:
		toggle_dev()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_H and not _writes():
		if toggle_handbook():
			get_viewport().set_input_as_handled()
	elif event.keycode == KEY_ESCAPE:
		if _sheet:
			if _back.is_valid():
				_back.call()
			get_viewport().set_input_as_handled()
		elif at == At.LOBBY:
			_show_leave_lobby()
			get_viewport().set_input_as_handled()
		else:
			# What this press is for, before anybody has answered it.
			_busy_esc = at != At.WORLD or _uses_esc()


## Esc goes to the pause menu when nothing in the world has a use for it.
func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE and at == At.WORLD and not _sheet and not _busy_esc:
		_show_pause()
		get_viewport().set_input_as_handled()


## Whether the keys go into a field of letters or numbers.
func _writes() -> bool:
	var field := get_viewport().gui_get_focus_owner()
	return (field is LineEdit or field is TextEdit) and field.is_visible_in_tree()


func _uses_esc() -> bool:
	return tool._space.driving or tool._space.directed or tool._town_hud._pressed or tool._hud.visible or tool._creature_hud.visible \
			or tool._dragon_hud.visible or tool._voyage_hud.visible or tool._guild_hud.visible or tool._research_tree.visible or tool._creature_tools._placing \
			or (tool._battle_hud.visible and tool._battle_hud._pressed)


func toggle_dev() -> void:
	match at:
		At.MENU:
			open_dev()
		At.WORLD:
			_close_sheet()
			tool.dev = not tool.dev
			tool._space.overlay.grab_focus()


## H opens the handbook and closes it again. False if this is no moment for it.
func toggle_handbook() -> bool:
	if _kind == "handbook":
		_back.call()
	elif _kind == "pause":
		_show_handbook(_show_pause)
	elif _sheet or at == At.LOADING:
		return false
	elif at == At.MENU:
		_show_handbook(_close_sheet)
	elif at == At.LOBBY:
		_show_handbook(_back_to_lobby)
	else:
		# Not over a card that stops the world, and not with something in the hand.
		if get_tree().paused or Input.get_mouse_button_mask() != 0:
			return false
		get_tree().paused = true
		_show_handbook(_resume)
	return true


# --- Sheets of stone -----------------------------------------------------------------------------

func _build_loading() -> void:
	_loading = Control.new()
	_loading.set_anchors_preset(PRESET_FULL_RECT)
	_loading.mouse_filter = MOUSE_FILTER_STOP
	_loading.visible = false
	add_child(_loading)
	var wall := TextureRect.new()
	wall.texture = WGStone.texture("wall")
	wall.stretch_mode = TextureRect.STRETCH_TILE
	wall.set_anchors_preset(PRESET_FULL_RECT)
	_loading.add_child(wall)
	var middle := CenterContainer.new()
	middle.set_anchors_preset(PRESET_FULL_RECT)
	_loading.add_child(middle)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 640
	box.add_theme_constant_override("separation", 18)
	middle.add_child(box)
	var title := WGStone.title("", 52)
	box.add_child(title)
	_loading.set_meta("title", title)
	_bar = ProgressBar.new()
	_bar.max_value = 1.0
	_bar.show_percentage = false
	_bar.custom_minimum_size.y = 22
	box.add_child(_bar)
	_step = Label.new()
	_step.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_step.add_theme_color_override("font_color", WGStone.MUTED)
	_step.add_theme_font_size_override("font_size", 16)
	box.add_child(_step)


## An empty slab in the middle. back is what Esc does.
func _open_sheet(kind: String, title: String, back: Callable, wide := 420.0) -> VBoxContainer:
	_close_sheet()
	_kind = kind
	_back = back
	_curtain.visible = true
	_sheet = CenterContainer.new()
	_sheet.set_anchors_preset(PRESET_FULL_RECT)
	add_child(_sheet)
	var slab := PanelContainer.new()
	slab.add_theme_stylebox_override("panel", WGStone._box("panel", 1.0, Vector2(34, 26)))
	_sheet.add_child(slab)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = wide
	box.add_theme_constant_override("separation", 12)
	slab.add_child(box)
	box.add_child(WGStone.title(title, 44))
	return box


func _close_sheet() -> void:
	if _sheet:
		if _sheet is WGHandbook:
			_chapter = _sheet.chapter
		_sheet.queue_free()
		_sheet = null
	_kind = ""
	_back = Callable()
	if _curtain:
		_curtain.visible = false


func _plate(box: Control, text: String, does: Callable, off := false) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = off
	b.custom_minimum_size = Vector2(0, 46)
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 18)
	b.pressed.connect(does)
	box.add_child(b)
	return b


func _words(box: Control, text: String, color := WGStone.MUTED) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", color)
	box.add_child(l)
	return l


func _row(box: Control, title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.custom_minimum_size.y = 34
	var l := Label.new()
	l.text = title
	l.custom_minimum_size.x = 170
	l.add_theme_font_size_override("font_size", 16)
	row.add_child(l)
	box.add_child(row)
	return row


## show turns the value into words. does gets every new value.
func _slide(box: Control, title: String, from: float, to: float, step: float, value: float, show: Callable, does: Callable) -> HSlider:
	var row := _row(box, title)
	var s := HSlider.new()
	s.min_value = from
	s.max_value = to
	s.step = step
	s.value = value
	s.size_flags_horizontal = SIZE_EXPAND_FILL
	s.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(s)
	var l := Label.new()
	l.custom_minimum_size.x = 54
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.text = show.call(value)
	row.add_child(l)
	s.value_changed.connect(func(v: float): l.text = show.call(v); does.call(v))
	return s


func _tick(box: Control, title: String, on: bool, does: Callable) -> void:
	var row := _row(box, title)
	var c := CheckBox.new()
	c.button_pressed = on
	c.toggled.connect(does)
	row.add_child(c)


func _say_sheet(title: String, text: String) -> void:
	var box := _open_sheet("say", title, _close_sheet)
	_words(box, text, WGStone.TEXT)
	_plate(box, "Back", _close_sheet).grab_focus(true)


## chosen are the choices made so far, when the player comes back from the nation.
func _show_new_game(chosen := {}) -> void:
	var box := _open_sheet("new", "New Game", _close_sheet, 520.0)
	chosen.merge({"world_seed": randi() & 0x7FFFFFFF, "size": 1024, "player_count": 6})
	var row := _row(box, "Island seed")
	var number := SpinBox.new()
	number.max_value = 2147483647
	number.value = chosen.world_seed
	number.size_flags_horizontal = SIZE_EXPAND_FILL
	number.value_changed.connect(func(v: float): chosen.world_seed = int(v))
	row.add_child(number)
	var dice := Button.new()
	dice.text = "Roll"
	dice.pressed.connect(func(): number.value = randi() & 0x7FFFFFFF)
	row.add_child(dice)
	row = _row(box, "Detail")
	var group := ButtonGroup.new()
	for s in SIZES:
		var b := Button.new()
		b.text = s[0]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = s[1] == chosen.size
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.pressed.connect(func(): chosen.size = s[1])
		row.add_child(b)
	var whole := func(v: float) -> String: return str(int(v))
	_slide(box, "Nations", 2, 12, 1, chosen.player_count, whole, func(v: float): chosen.player_count = int(v))
	row = _row(box, "Your nation")
	var flag := TextureRect.new()
	flag.texture = nation.texture()
	flag.texture_filter = TEXTURE_FILTER_NEAREST
	flag.custom_minimum_size = Vector2(48, 32)
	flag.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(flag)
	_plate(row, "Flag, color and speech", func(): _show_nation(_show_new_game.bind(chosen))).custom_minimum_size.y = 34
	_words(box, "You lead nation 1. Next, every nation creates its creature, and the creature's body decides where that nation starts. A campaign spans five islands. The first nation to win three wins the campaign.")
	if FileAccess.file_exists(save_file):
		_words(box, "Once the new campaign is saved, Continue will load it. Your old campaign is kept as campaign_before.bgw.", WGStone.AMBER)
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	box.add_child(foot)
	_plate(foot, "Back", _close_sheet)
	_plate(foot, "Begin", func(): open_lobby(chosen)).grab_focus(true)


func _show_leave_lobby() -> void:
	var box := _open_sheet("leave", "Leave the lobby?", _back_to_lobby)
	_words(box, "All creatures made here will be lost.", WGStone.TEXT)
	_plate(box, "Stay", _back_to_lobby).grab_focus(true)
	_plate(box, "Handbook (H)", _show_handbook.bind(_back_to_lobby))
	_plate(box, "Main menu", to_menu)


func _back_to_lobby() -> void:
	_close_sheet()
	lobby.grab_focus()


## How to play. back is what Close and Esc do. It opens where it was closed.
func _show_handbook(back: Callable) -> void:
	_close_sheet()
	_kind = "handbook"
	_back = back
	_curtain.visible = true
	_sheet = WGHandbook.new(null, _chapter, album)
	_sheet.closed.connect(back)
	add_child(_sheet)


## Where the player changes flag, color and words. back is what Done and Esc do. A running game shows it at once.
func _show_nation(back: Callable) -> void:
	_close_sheet()
	var done := func():
		_keep_nation()
		back.call()
	_kind = "nation"
	_back = done
	_curtain.visible = true
	_sheet = WGNationDesk.new(nation)
	_sheet.closed.connect(done)
	_sheet.changed.connect(func(): if tool: tool.wear(nation))
	add_child(_sheet)


func _keep_nation() -> void:
	var err := nation.save(nation_file)
	if err != OK:
		_tell("Could not save your nation: %s" % error_string(err))


func _show_pause() -> void:
	get_tree().paused = true
	var box := _open_sheet("pause", "Paused", _resume, 360.0)
	_plate(box, "Resume", _resume).grab_focus(true)
	if campaign:
		_plate(box, "Save", save_game, not tool.can_save())
	_plate(box, "Handbook (H)", _show_handbook.bind(_show_pause))
	_plate(box, "Your nation", _show_nation.bind(_show_pause))
	_plate(box, "Settings", _show_settings.bind(_show_pause))
	_plate(box, "Hide dev tools (F1)" if tool.dev else "Dev tools (F1)", func(): _resume(); toggle_dev())
	_plate(box, "Main menu", _leave)
	_plate(box, "Quit", quit_game)
	if not campaign:
		_words(box, "Unsaved worlds are lost when you leave. Use Save world in the dev tools to keep this one.")
	elif not tool.can_save():
		_words(box, "You can't save during a battle or while a world card is being played. If you leave now, you will continue from your last save.")
	else:
		_words(box, "The campaign saves automatically every few minutes and when you leave.")


func _resume() -> void:
	_close_sheet()
	get_tree().paused = false
	if tool:
		tool._space.overlay.grab_focus()


func _leave() -> void:
	if campaign and tool.can_save() and not await save_game():
		return
	to_menu()


# --- Settings --------------------------------------------------------------------------------------

func _show_settings(back: Callable) -> void:
	var done := func(): _keep_settings(); back.call()
	var box := _open_sheet("settings", "Settings", done, 520.0)
	_tick(box, "Full screen", settings.fullscreen, func(on: bool): settings.fullscreen = on; _apply_settings())
	_tick(box, "Vertical sync", settings.vsync, func(on: bool): settings.vsync = on; _apply_settings())
	var fine: Array[HSlider] = []
	_tick(box, "Pixelated look", settings.pixelated, func(on: bool):
		settings.pixelated = on
		fine[0].editable = on
		fine[0].get_parent().modulate.a = 1.0 if on else 0.4
		_apply_settings())
	fine.append(_slide(box, "Art pixels", 160, 900, 10, settings.art_pixels, func(v: float) -> String: return str(int(v)), func(v: float): settings.art_pixels = int(v); _apply_settings()))
	fine[0].editable = settings.pixelated
	fine[0].get_parent().modulate.a = 1.0 if settings.pixelated else 0.4
	_tick(box, "Cutscenes", settings.cutscenes, func(on: bool): settings.cutscenes = on; _apply_settings())
	_tick(box, "Fog of war", settings.fog, func(on: bool): settings.fog = on; _apply_settings())
	# The size changes when the slider is let go, or it would run away from the mouse.
	var s := _slide(box, "Size of the interface", 0.7, 2.0, 0.05, settings.ui_size, func(v: float) -> String: return "%d%%" % roundi(v * 100.0), func(v: float): settings.ui_size = v)
	s.drag_ended.connect(func(_changed: bool): _apply_settings())
	_words(box, "Without cutscenes, world cards still change the island, but the camera stays where it is.")
	_words(box, "Fewer art pixels look rougher and run faster. Turning off the pixelated look draws everything smoothly and needs the most from your graphics card.")
	_plate(box, "Back", func(): _apply_settings(); done.call()).grab_focus(true)


func _apply_settings() -> void:
	WGView3D.show_pixels(get_tree(), settings.pixelated)
	if tool:
		tool._space.art_pixels = int(settings.art_pixels)
		tool._deck_tools.cutscenes = settings.cutscenes
		tool.fogged = settings.fog and campaign
		tool._pixels_row.visible = settings.pixelated and tool._space.sketch
	if DisplayServer.get_name() == "headless":
		return
	var w := get_window()
	var full := w.mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]
	if full != settings.fullscreen:
		w.mode = Window.MODE_FULLSCREEN if settings.fullscreen else Window.MODE_WINDOWED
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if settings.vsync else DisplayServer.VSYNC_DISABLED)
	w.content_scale_factor = settings.ui_size


func _load_settings() -> void:
	var file := ConfigFile.new()
	if file.load(settings_file) == OK:
		for key: String in settings:
			settings[key] = file.get_value("game", key, settings[key])


func _keep_settings() -> void:
	var file := ConfigFile.new()
	for key: String in settings:
		file.set_value("game", key, settings[key])
	file.save(settings_file)
