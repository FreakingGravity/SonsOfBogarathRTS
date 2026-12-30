extends SceneTree
## Plays a few minutes of the real game in a window, runs all tests behind it, and leaves a report in check_reports.
## check_my_pc.bat starts it. Everything the game saves meanwhile goes to a folder of its own.
## It looks at the game from outside, without its classes, so that there is a report even when a script is broken.
##
## After "--": notests, noplay, seconds=<how long the fast part of the match takes>.

const OUT := "res://check_reports/"
const SEED := 5


## Hears every error, with the part of the check it came up in.
class Ears extends Logger:
	var found := {}
	var stage := "start"
	var turn := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		turn.lock()
		var what := "%s: %s (%s:%d, %s)" % ["warning" if type == ERROR_TYPE_WARNING else "error", rationale if rationale else code, file, line, function]
		if found.has(what):
			found[what].times += 1
		elif found.size() < 200:
			found[what] = {"times": 1, "stage": stage}
		turn.unlock()


var ears := Ears.new()
var folder := ""
var report := {}
var game: Control
var tab: Control
var _frames := PackedFloat32Array()
var _gpu := PackedFloat32Array()
var _records := false
var _last := 0
var _line: Label


func _init() -> void:
	OS.add_logger(ears)
	run.call_deferred()


func run() -> void:
	var asked := OS.get_cmdline_user_args()
	var stamp := Time.get_datetime_string_from_system().replace("-", "_").replace("T", "_").replace(":", "_")
	folder = OUT + stamp + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	# Godot must not import the pictures.
	_write(OUT + ".gdignore", "")
	var screen := DisplayServer.window_get_current_screen()
	report = {"when": stamp, "finished": false, "version": ProjectSettings.get_setting("application/config/version", ""),
		"pc": {"system": "%s %s" % [OS.get_distribution_name(), OS.get_version()], "processor": OS.get_processor_name(), "threads": OS.get_processor_count(),
			"memory_gb": snappedf(OS.get_memory_info().physical / 1073741824.0, 0.1), "graphics": RenderingServer.get_video_adapter_name(),
			"driver": " ".join(OS.get_video_adapter_driver_info()), "renderer": RenderingServer.get_current_rendering_driver_name() + " " + RenderingServer.get_current_rendering_method(),
			"screen": str(DisplayServer.screen_get_size(screen)), "screen_hz": roundi(clampf(DisplayServer.screen_get_refresh_rate(screen), 0.0, 1000.0)), "godot": Engine.get_version_info().string},
		"settings": {}, "stages": [], "tests": {}, "errors": []}
	process_frame.connect(_on_frame)
	if not "noplay" in asked:
		var fast := 45.0
		for a in asked:
			if a.begins_with("seconds="):
				fast = float(a.get_slice("=", 1))
		await _play(fast)
	if not "notests" in asked:
		await _test()
	report.finished = true
	_save()
	print("The report is in %s" % ProjectSettings.globalize_path(folder))
	if _line:
		_line.text = "Done. The report is in the folder check_reports.\nYou can close this window."
		await create_timer(6.0).timeout
	var bad: bool = report.stages.any(func(s): return s.stuck) or report.tests.get("failed", {}).size() > 0
	quit(1 if bad else 0)


# --- The match ---------------------------------------------------------------------------------------

func _play(fast: float) -> void:
	var shell: GDScript = load("res://addons/world_generator/ui/game_shell.gd")
	if shell == null or not shell.can_instantiate():
		report.stages.append({"name": "The game doesn't start", "stuck": true})
		_save()
		return
	game = shell.new()
	root.add_child(game)
	await process_frame
	report.settings = game.settings.duplicate()
	# Without the wait for the screen, the numbers say how fast the game really is.
	game.settings.vsync = false
	if game.settings.has("cutscenes"):
		game.settings.cutscenes = true
	game._apply_settings()
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	await _stage("Main menu", 20.0, func(): await _wait(3.0))
	if not await _stage("Making the island", 240.0, _start_match):
		return
	RenderingServer.viewport_set_measure_render_time(tab._space._viewport.get_viewport_rid(), true)
	await _stage("Town, normal speed", 40.0, func(): await _wait(8.0))
	await _stage("Town, 8 times as fast", fast + 40.0, func():
		tab._town_tools._speed.select(2)
		await _wait(fast)
		tab._town_tools._speed.select(0))
	await _stage("Flying to every nation", 90.0, func():
		for t in tab._towns.towns:
			tab.call("_look_at", tab._towns.layer_of(t.player), tab._towns.hearth(t.player).at, 430.0)
			await _wait(2.5))
	await _stage("Out to the war map and back", 60.0, func():
		tab._space.show_all()
		await _wait(5.0)
		_picture("war_map")
		tab._town_tools.go_home()
		await _wait(4.0))
	for id: String in ["island_shrugs", "weeping_cap"]:
		await _stage("World card with its cutscene (%s)" % id, 120.0, func():
			while not tab.can_save():
				await process_frame
			_picture_later("cutscene_" + id, 6.0)
			await tab._deck_tools.play_for_world(id, "Check"))
	tab._town_tools.go_home()
	await _stage("Battle", 120.0, _fight)
	await _stage("Saving", 60.0, func():
		while not tab.can_save():
			await process_frame
		await game.save_game())
	paused = false
	root.remove_child(game)
	game.free()
	game = null
	tab = null
	await process_frame


func _start_match() -> void:
	game.start_game({"world_seed": SEED, "size": 1024, "player_count": 6})
	while game._loading.visible or not game.tool or game.tool._towns == null:
		await process_frame
	tab = game.tool
	await _wait(1.0)
	var towns = tab._towns
	if tab._town_hud.settling():
		towns.settle(0, towns.hearth(0).at)
	# The nation of the player runs itself, so the match goes on alone.
	towns.towns[0].auto = true
	tab.asks = false
	tab._town_tools.go_home()
	await _wait(1.0)


## A battle in town against the nearest nation that lives in the same element.
func _fight() -> void:
	var towns = tab._towns
	var armies = tab._armies
	var hud = tab._battle_hud
	while hud.visible or not tab.can_save():
		await process_frame
	var me: Dictionary = towns.towns[0]
	me.auto = false
	var foes: Array = towns.towns.filter(func(t): return t.player != 0 and t.home == me.home and not t.buildings.is_empty())
	if foes.is_empty():
		return
	me.goods = {"food": 5000.0, "wood": 5000.0, "stone": 5000.0}
	for i in 12:
		towns._add_villager(me, i)
	for kind in ["guild", "yard", "rock"]:
		towns._add_building(me, kind, towns._choose_spot(me, kind), 1.0)
	if armies.armies(0).is_empty():
		armies._add_army(me, towns.person(me, towns.take_id(me)))
	var mine: Dictionary = armies.armies(0)[0]
	for kind in ["clubs", "slings", "shields"]:
		armies.recruit(0, mine.id, kind)
	for card in mine.cards:
		card.done = 1.0
	mine.at = foes[0].buildings[0].at + Vector2(3, 1)
	armies._declare("town", [me, mine], [foes[0], {}], foes[0].buildings[0].at, {})
	while hud.battle == null:
		await process_frame
	await _wait(2.0)
	hud._use("horn")
	await _wait(10.0)
	_picture("battle")
	await _wait(8.0)
	hud.battle.play_out()
	await _wait(3.0)
	hud.close()
	me.auto = true
	await _wait(1.0)


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


# --- Measuring ---------------------------------------------------------------------------------------------

func _on_frame() -> void:
	var now := Time.get_ticks_usec()
	if _records and _last:
		_frames.append((now - _last) / 1000.0)
		var gpu := RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
		if is_instance_valid(tab):
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(tab._space._viewport.get_viewport_rid())
		_gpu.append(gpu)
	_last = now


## Does one part of the match and measures its frames. A script error in it never comes back, so there is a limit.
func _stage(title: String, limit: float, does: Callable) -> bool:
	print(title)
	ears.stage = title
	var done := [false]
	var began := Time.get_ticks_msec()
	_frames.clear()
	_gpu.clear()
	_last = 0
	_records = true
	(func(): await does.call(); done[0] = true).call()
	while not done[0] and Time.get_ticks_msec() - began < limit * 1000.0:
		await process_frame
	_records = false
	var at := {"name": title, "stuck": not done[0], "seconds": snappedf((Time.get_ticks_msec() - began) / 1000.0, 0.1),
		"memory_mb": roundi(OS.get_static_memory_usage() / 1048576.0), "video_mb": roundi(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0),
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))}
	at.merge(_count(_frames, _gpu))
	report.stages.append(at)
	_picture("%02d_%s" % [report.stages.size(), title.get_slice(" (", 0).to_lower().replace(",", "").replace(" ", "_")])
	_save()
	return done[0]


func _count(frames: PackedFloat32Array, gpu: PackedFloat32Array) -> Dictionary:
	if frames.is_empty():
		return {}
	var sum := 0.0
	var stops := []
	for i in frames.size():
		sum += frames[i]
		if frames[i] > 50.0:
			stops.append({"at_seconds": snappedf(sum / 1000.0, 0.01), "ms": roundi(frames[i])})
	var sorted := frames.duplicate()
	sorted.sort()
	var worst := sorted.slice(-maxi(sorted.size() / 100, 1))
	var slow := 0.0
	for f in worst:
		slow += f
	var by_gpu := 0.0
	for g in gpu:
		by_gpu += g
	return {"frames": frames.size(), "fps": roundi(frames.size() * 1000.0 / sum), "fps_worst_1_percent": snappedf(1000.0 * worst.size() / slow, 0.1),
		"middle_ms": snappedf(sorted[sorted.size() / 2], 0.1), "worst_ms": roundi(sorted[-1]), "gpu_ms": snappedf(by_gpu / gpu.size(), 0.01) if is_finite(by_gpu) else 0.0,
		"stops_over_50_ms": stops.size(), "stops": stops.slice(0, 60)}


func _picture(title: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	root.get_texture().get_image().save_jpg(ProjectSettings.globalize_path(folder + title + ".jpg"), 0.85)


func _picture_later(title: String, seconds: float) -> void:
	await _wait(seconds)
	_picture(title)


# --- The tests ------------------------------------------------------------------------------------------------

func _test() -> void:
	ears.stage = "tests"
	_line = Label.new()
	_line.set_anchors_preset(Control.PRESET_FULL_RECT)
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_line.add_theme_font_size_override("font_size", 28)
	_line.text = "Now the tests run. This takes a few minutes."
	root.add_child(_line)
	Engine.max_fps = 20
	var logs := ProjectSettings.globalize_path(folder + "tests.log")
	var results := "res://.godot/fast_tests/results.json"
	if FileAccess.file_exists(results):
		DirAccess.remove_absolute(results)
	# Half of the threads, or the computer can't be used meanwhile.
	var jobs := clampi(OS.get_processor_count() / 2, 2, 8)
	var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--log-file", logs,
		"-s", "res://tests/run_fast.gd", "--", "all", "jobs=%d" % jobs])
	var began := Time.get_ticks_msec()
	while OS.is_process_running(pid):
		await _wait(1.0)
		var said := FileAccess.get_file_as_string(logs) if FileAccess.file_exists(logs) else ""
		_line.text = "The match is over. Now the tests run, which takes a few minutes.\n%d are done, %d of them failed." % [said.count("\nok  ") + said.count("\nFAILED") , said.count("\nFAILED")]
	var all = JSON.parse_string(FileAccess.get_file_as_string(results)) if FileAccess.file_exists(results) else null
	if not all is Dictionary:
		report.tests = {"failed": {"all": {"why": "the test runner stopped early, see tests.log", "lines": []}}}
		return
	var failed := {}
	var checks := 0
	for group in all:
		checks += int(all[group].checks)
		if not all[group].passed:
			failed[group] = {"why": all[group].why, "lines": all[group].lines.slice(0, 20)}
	report.tests = {"groups": all.size(), "checks": checks, "seconds": roundi((Time.get_ticks_msec() - began) / 1000.0), "failed": failed}
	_write(folder + "tests.log", _clean(FileAccess.get_file_as_string(logs)))


# --- The report ---------------------------------------------------------------------------------------------------

func _save() -> void:
	report.errors = []
	ears.turn.lock()
	for what: String in ears.found:
		report.errors.append({"what": what, "times": ears.found[what].times, "stage": ears.found[what].stage})
	ears.turn.unlock()
	_write(folder + "report.json", _clean(JSON.stringify(report, "\t", false)))
	_write(folder + "report.md", _clean(_text()))


func _text() -> String:
	var pc: Dictionary = report.pc
	var lines := PackedStringArray(["# Check of %s" % report.when, ""])
	if not report.finished:
		lines.append("**The check isn't finished, or it was closed early.**\n")
	lines.append("%s, %s, %d threads, %s GB, %s" % [pc.graphics, pc.processor, pc.threads, pc.memory_gb, pc.system])
	lines.append("Game %s, Godot %s, %s, screen %s at %d Hz" % [report.version, pc.godot, pc.renderer, pc.screen, pc.screen_hz])
	lines.append("Settings: %s (measured without vertical sync)\n" % str(report.settings))
	lines.append("| Part | Seconds | Frames per second | Slowest 1% | Longest stop | Stops over 50 ms | Graphics card |")
	lines.append("|---|---|---|---|---|---|---|")
	for s: Dictionary in report.stages:
		lines.append("| %s%s | %s | %s | %s | %s ms | %s | %s ms |" % [s.name, " **(stuck or too slow)**" if s.stuck else "", s.get("seconds", ""), s.get("fps", ""),
			s.get("fps_worst_1_percent", ""), s.get("worst_ms", ""), s.get("stops_over_50_ms", ""), s.get("gpu_ms", "")])
	lines.append("")
	if report.tests:
		if report.tests.has("groups"):
			lines.append("Tests: %d groups, %d checks, %d groups failed, %d s\n" % [report.tests.groups, report.tests.checks, report.tests.failed.size(), report.tests.seconds])
		for group: String in report.tests.failed:
			lines.append("- **%s**: %s" % [group, report.tests.failed[group].why])
			for line: String in report.tests.failed[group].lines:
				lines.append("  - `%s`" % line)
	lines.append("\nErrors and warnings while playing: %d" % report.errors.size())
	for e: Dictionary in report.errors.slice(0, 40):
		lines.append("- %s, %d times, first in: %s" % [e.what, e.times, e.stage])
	return "\n".join(lines) + "\n"


## Nobody's name belongs in a report.
func _clean(text: String) -> String:
	for key in ["USERPROFILE", "HOME"]:
		var home := OS.get_environment(key)
		if home.length() > 3:
			for way in [home, home.replace("\\", "/"), home.replace("\\", "\\\\")]:
				text = text.replacen(way, "~")
	for key in ["USERNAME", "USER", "COMPUTERNAME"]:
		var name := OS.get_environment(key)
		if name.length() > 2:
			text = RegEx.create_from_string("(?i)(?<![\\w])%s(?![\\w])" % name.replace(".", "\\.").replace("+", "\\+").replace("(", "\\(").replace(")", "\\)")).sub(text, "someone", true)
	return text


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(text)
