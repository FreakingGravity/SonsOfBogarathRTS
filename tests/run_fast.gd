extends SceneTree
## Runs the groups of run_tests.gd several at once, each with a save folder of its own, and picks the ones that a
## change can break.
##
##   godot --headless --path . -s res://tests/run_fast.gd                  what changed since the last commit
##   godot --headless --path . -s res://tests/run_fast.gd -- since <ref>   what changed since a commit, tag or branch
##   godot --headless --path . -s res://tests/run_fast.gd -- all           everything
##   godot --headless --path . -s res://tests/run_fast.gd -- failed        what failed in the last run
##   godot --headless --path . -s res://tests/run_fast.gd -- deck lobby    these groups
##   godot --headless --path . -s res://tests/run_fast.gd -- learn         everything, and notes which test uses what
##
## Also: jobs=4 (how many at once), limit=900 (seconds a group may take), list (only says what it would run).
## Tests are written in run_tests.gd as ever. A group that test_map.json doesn't know yet always runs.
## The map only has to be learned again now and then: what it doesn't know, it plays safe with.

const TESTS := "res://tests/run_tests.gd"
const MAP := "res://tests/test_map.json"
const NOTES := "res://.godot/fast_tests/"
const CODE := "addons/world_generator/"
## Called by Godot itself, so nobody in the code mentions them.
const BY_GODOT: Array[String] = ["_init", "_static_init", "_ready", "_process", "_physics_process", "_draw", "_input", "_gui_input",
	"_unhandled_input", "_unhandled_key_input", "_shortcut_input", "_notification", "_enter_tree", "_exit_tree", "_get_minimum_size",
	"_make_custom_tooltip", "_has_point", "_get", "_set", "_to_string"]
## Files that no test looks at.
const QUIET: Array[String] = ["export_presets.cfg", ".gitignore", "tests/test_map.json"]

var root_path := ProjectSettings.globalize_path("res://").trim_suffix("/")
var groups: PackedStringArray
## {"groups": [names], "seconds": {group: s}, "uses": {file: {function: "numbers of groups"}}}
var map := {}
var windows := OS.get_name() == "Windows"


func _init() -> void:
	run.call_deferred()


func run() -> void:
	var began := Time.get_ticks_msec()
	var asked: Array[String] = []
	var jobs := maxi(OS.get_processor_count(), 1)
	var limit := 900.0
	var since := "HEAD"
	var only_list := false
	var args := Array(OS.get_cmdline_user_args())
	while args:
		var a: String = args.pop_front()
		if a.begins_with("jobs="):
			jobs = maxi(int(a.get_slice("=", 1)), 1)
		elif a.begins_with("limit="):
			limit = float(a.get_slice("=", 1))
		elif a == "list":
			only_list = true
		elif a == "since" and args:
			since = args.pop_front()
			asked.append("changed")
		else:
			asked.append(a)
	groups = _read_groups()
	if groups.is_empty():
		print("No groups found in run_tests.gd")
		quit(2)
		return
	map = _read_json(MAP)
	var notes := _read_json(NOTES + "last.json")
	var learn := "learn" in asked
	var chosen: Array[String] = []
	if learn or "all" in asked:
		chosen.assign(Array(groups))
	elif "failed" in asked:
		chosen.assign(notes.get("failed", []).filter(func(g): return g in groups))
	elif asked.is_empty() or "changed" in asked:
		chosen = _changed_groups(since)
	for a in asked:
		if a in groups:
			if not a in chosen:
				chosen.append(a)
		elif not a in ["learn", "all", "failed", "changed"]:
			print("There is no group called %s. Groups: %s" % [a, ", ".join(groups)])
			quit(2)
			return
	print("%d of %d groups: %s" % [chosen.size(), groups.size(), " ".join(chosen)])
	if only_list or chosen.is_empty():
		quit(0)
		return
	if not _import():
		print("Godot could not prepare the project.")
		quit(2)
		return
	var project := _instrument() if learn else root_path
	var seconds: Dictionary = map.get("seconds", {}).merged(notes.get("seconds", {}), true)
	# Long ones first, so that none is left running alone at the end.
	chosen.sort_custom(func(a, b): return seconds.get(a, 1e6) > seconds.get(b, 1e6))
	var results := await _run_groups(chosen, project, jobs, limit)
	var failed: Array[String] = []
	var checks := 0
	var alone := 0.0
	for g in chosen:
		checks += results[g].checks
		alone += results[g].seconds
		if results[g].passed:
			seconds[g] = results[g].seconds
		else:
			failed.append(g)
	_write(NOTES + "last.json", JSON.stringify({"seconds": seconds, "failed": failed}, "\t"))
	if learn:
		_keep_map(results)
		_clear(project)
	for g in results:
		results[g].erase("trace")
	_write(NOTES + "results.json", JSON.stringify(results, "\t"))
	print("")
	for g in failed:
		print("FAILED %s: %s (all of it is in .godot/fast_tests/%s.log)" % [g, results[g].why, g])
		for line in results[g].lines.slice(0, 12):
			print("    ", line)
	print("%d groups, %d checks, %d groups failed, %.0f s (%.0f s of tests)" % [chosen.size(), checks, failed.size(),
		(Time.get_ticks_msec() - began) / 1000.0, alone])
	quit(1 if failed else 0)


# --- Running ----------------------------------------------------------------------------------

func _run_groups(chosen: Array[String], project: String, jobs: int, limit: float) -> Dictionary:
	var base := _temp("saves_%d" % OS.get_process_id())
	var waiting := chosen.duplicate()
	var going := {}
	var results := {}
	_make_folder(NOTES)
	while waiting or going:
		while waiting and going.size() < jobs:
			var g: String = waiting.pop_front()
			var saves := base + "/" + g
			_make_folder(saves)
			var logs := saves + "/said.log"
			# user:// lies below this folder, so no group sees the files of another, or those of the player.
			OS.set_environment("APPDATA" if windows else "XDG_DATA_HOME", saves)
			OS.set_environment("WG_TRACE", saves + "/trace.txt")
			var call: Array = [OS.get_executable_path(), "--headless", "--path", project, "--log-file", logs, "-s", TESTS, "--", g]
			if not windows:
				# What a group says goes to its log alone.
				call = ["/bin/sh", "-c", "exec \"$0\" \"$@\" > /dev/null 2>&1"] + call
			var pid := OS.create_process(call[0], call.slice(1))
			going[g] = {"pid": pid, "from": Time.get_ticks_msec(), "log": logs}
		await create_timer(0.1).timeout
		for g: String in going.keys():
			var job: Dictionary = going[g]
			var took: float = (Time.get_ticks_msec() - job.from) / 1000.0
			var late := took > limit
			if job.pid > 0 and OS.is_process_running(job.pid):
				if not late:
					continue
				OS.kill(job.pid)
			going.erase(g)
			var code := OS.get_process_exit_code(job.pid) if job.pid > 0 and not late else -1
			results[g] = _judge(job.log, code, late, took)
			if FileAccess.file_exists(job.log):
				DirAccess.copy_absolute(job.log, root_path + "/.godot/fast_tests/" + g + ".log")
			var trace := base + "/" + g + "/trace.txt"
			results[g].trace = FileAccess.get_file_as_string(trace) if FileAccess.file_exists(trace) else ""
			print("%s %s, %d checks, %.0f s" % ["ok    " if results[g].passed else "FAILED", g, results[g].checks, took])
	_clear(base)
	return results


func _judge(path: String, code: int, late: bool, took: float) -> Dictionary:
	var out := {"passed": false, "checks": 0, "seconds": snappedf(took, 0.1), "why": "", "lines": []}
	var ended := false
	var wrong := 0
	var broken := false
	for line in FileAccess.get_file_as_string(path).split("\n") if FileAccess.file_exists(path) else PackedStringArray():
		line = line.strip_edges(false)
		if line.begins_with("FAIL "):
			out.lines.append(line)
		elif line.begins_with("SCRIPT ERROR") or line.contains("Parse Error"):
			broken = true
			out.lines.append(line)
		elif line.contains(" checks, ") and line.ends_with(" failed"):
			ended = true
			out.checks = int(line.get_slice(" ", 0))
			wrong = int(line.get_slice(", ", 1).get_slice(" ", 0))
	if late:
		out.why = "took longer than allowed"
	elif not ended:
		out.why = "stopped before the end (exit code %d)" % code
	elif wrong:
		out.why = "%d checks failed" % wrong
	elif broken:
		out.why = "script errors"
	elif code != 0:
		out.why = "exit code %d" % code
	out.passed = out.why == ""
	return out


## Prepares the project again if files came, went or changed that Godot has to import.
func _import() -> bool:
	const CLASSES := "res://.godot/global_script_class_cache.cfg"
	var state := []
	for f in _files(root_path + "/addons", []):
		state.append(f)
		if f.get_extension() in ["png", "webp", "ttf", "svg", "tscn", "gdshader", "gdshaderinc"]:
			state.append(FileAccess.get_modified_time(f))
		elif f.ends_with(".gd"):
			state.append(_class_of(FileAccess.get_file_as_string(f)))
	var now := str(state.hash())
	var stamp := NOTES + "import.txt"
	if FileAccess.file_exists(CLASSES) and FileAccess.file_exists(stamp) and FileAccess.get_file_as_string(stamp) == now:
		return true
	print("Preparing the project")
	var said := []
	OS.execute(OS.get_executable_path(), ["--headless", "--path", root_path, "--import"], said, true)
	if not FileAccess.file_exists(CLASSES):
		print("\n".join(said))
		return false
	_write(stamp, now)
	return true


func _class_of(code: String) -> String:
	var m := RegEx.create_from_string("(?m)^class_name (\\w+)").search(code)
	return m.get_string(1) if m else ""


# --- What a change can break ---------------------------------------------------------------------

func _changed_groups(since: String) -> Array[String]:
	var all: Array[String] = []
	all.assign(Array(groups))
	var diff := _git(["diff", "--no-color", "--no-ext-diff", "--no-renames", "--relative", "-U0", since, "--", "."])
	if diff.is_empty():
		print("Git can't tell what changed since %s here, so everything runs." % since)
		return all
	var changed := _read_diff(diff[0])
	var fresh := _git(["ls-files", "--others", "--exclude-standard"])
	for f: String in (fresh[0].split("\n", false) if fresh else PackedStringArray()):
		changed[f] = {"old": [], "new": range(1, FileAccess.get_file_as_string("res://" + f).count("\n") + 2) if f.ends_with(".gd") else []}
	var parts := _test_parts(FileAccess.get_file_as_string(TESTS))
	var hit := {}
	for f: String in changed:
		var found := _groups_for(f, changed[f], since, parts)
		if found == ["*"]:
			print("%s can change anything, so everything runs." % f)
			return all
		if found:
			print("%s: %d groups" % [f, found.size()])
		for g: String in found:
			hit[g] = true
	if hit.is_empty():
		return []
	# Nobody knows yet what a new group uses.
	for g in groups:
		if not g in map.get("groups", []):
			hit[g] = true
	return all.filter(func(g): return hit.has(g))


## The groups that a changed file matters to. ["*"] is all of them.
func _groups_for(f: String, change: Dictionary, since: String, parts: Dictionary) -> Array:
	if f in QUIET or f.get_extension() in ["md", "uid", "bat", "txt"]:
		return []
	var now := FileAccess.get_file_as_string("res://" + f) if FileAccess.file_exists("res://" + f) else ""
	if f == "tests/run_tests.gd":
		return _test_groups(_touched(now, change.new) + _touched(_old(f, since), change.old), parts)
	if f.begins_with("tests/broken_tables/"):
		return ["basics"]
	if f.begins_with("tests/") and f.ends_with(".gd"):
		# A tool like this one.
		return []
	if not f.begins_with(CODE) or f.ends_with("plugin.cfg") or map.get("uses", {}).is_empty():
		return ["*"]
	f = f.trim_suffix(".import")
	if f.ends_with(".gd"):
		return _script_groups(f, now, change, since, parts)
	if f.contains("/tables/") and f.ends_with(".json"):
		var out := {"basics": true}
		for key: String in _json_keys(now).merged(_json_keys(_old(f, since))):
			# The table is read by whoever says tables.<key>, and handed on from there.
			var used := _mentions("(?i)(tables|words)\\.%s\\b" % key, ["core/wg_tables.gd"]) + _tests_with("\\.%s\\b" % key, parts)
			if used.is_empty():
				return ["*"]
			for g: String in used:
				out[g] = true
		return out.keys()
	# A picture, shader or scene matters to whoever names it, or its folder.
	var found := _mentions(_plain(f.get_file()), [])
	if found.is_empty():
		found = _mentions("\\b%s\\b" % _plain(f.get_file().get_basename()), [])
	if found.is_empty():
		found = _mentions("\\b%s/" % _plain(f.get_base_dir().get_file()), [])
	return found if found else ["*"]


func _script_groups(f: String, now: String, change: Dictionary, since: String, parts: Dictionary) -> Array:
	var short := f.trim_prefix(CODE)
	if not map.uses.has(short):
		# New since the map was learned. Whoever calls it has changed too, and those that name it count.
		var called := _class_of(now)
		var name := "\\b%s\\b" % called if called else _plain(short.get_file())
		return _mentions(name, [short]) + _tests_with(name, parts)
	var out := {}
	var known: Dictionary = map.uses[short]
	var before := _old(f, since)
	var had := _owners(before.split("\n"))
	for part: String in _touched(now, change.new) + _touched(before, change.old):
		if known.has(part):
			for g in _names(known[part]):
				out[g] = true
		elif part == "" or part in BY_GODOT or part in had:
			# Something between the functions, or a function that the map has never seen at work.
			return _whole(short)
	return out.keys()


## Every group that uses anything of this file.
func _whole(short: String) -> Array:
	var out := {}
	for part: String in map.uses.get(short, {}):
		for g in _names(map.uses[short][part]):
			out[g] = true
	return out.keys()


## The groups that use a function in which this is written. Outside of a function, those that use its file.
func _mentions(pattern: String, but: Array) -> Array:
	var look := RegEx.create_from_string(pattern)
	var out := {}
	for path in _files(root_path + "/" + CODE.trim_suffix("/"), []):
		var short := path.trim_prefix(root_path + "/" + CODE)
		if short in but or not short.get_extension() in ["gd", "tscn", "gdshader", "gdshaderinc"]:
			continue
		var code := FileAccess.get_file_as_string(path)
		if look.search(code) == null:
			continue
		if not short.ends_with(".gd"):
			for g: String in _mentions(_plain(short.get_file()), but + [short]):
				out[g] = true
			continue
		var lines := code.split("\n")
		var at := range(1, lines.size() + 1).filter(func(n): return look.search(lines[n - 1]) != null)
		var known: Dictionary = map.uses.get(short, {})
		for part: String in _touched(code, at):
			for g: String in (_names(known[part]) if known.has(part) else _whole(short)):
				out[g] = true
	return out.keys()


func _plain(text: String) -> String:
	return text.replace(".", "\\.")


## Names of the functions these lines are in, or "" for a line outside of all. Notes and empty lines don't count.
func _touched(code: String, numbers: Array) -> Array:
	var lines := code.split("\n")
	var owner := _owners(lines)
	var out := {}
	for n: int in numbers:
		if n < 1 or n > lines.size():
			continue
		var text := lines[n - 1].strip_edges()
		if text != "" and not text.begins_with("#"):
			out[owner[n - 1]] = true
	return out.keys()


## For each line the function that it belongs to.
func _owners(lines: PackedStringArray) -> PackedStringArray:
	var out := PackedStringArray()
	var name := ""
	var header := false
	for line in lines:
		if line.begins_with("func ") or line.begins_with("static func "):
			name = _func_name(line)
			header = not _ends_header(line)
		elif header:
			header = not _ends_header(line)
		elif line.strip_edges() != "" and not line[0] in ["\t", " ", "#", "}", "]", ")"]:
			name = ""
		out.append(name)
	return out


func _func_name(line: String) -> String:
	return line.trim_prefix("static ").trim_prefix("func ").get_slice("(", 0).strip_edges()


## Whether the head of a function ends in this line. Only heads that go over several lines end without a colon.
func _ends_header(line: String) -> bool:
	return line.get_slice(" #", 0).strip_edges().ends_with(":") or (line.contains("func ") and _one_line(line) != null)


func _one_line(line: String) -> RegExMatch:
	return RegEx.create_from_string("^((?:static )?func \\w+\\(.*\\)(?: -> [\\w\\[\\], .]+)?:) ([^#\\s].*)$").search(line)


## {file: {"old": line numbers, "new": line numbers}}
func _read_diff(diff: String) -> Dictionary:
	var hunk := RegEx.create_from_string("^@@ -(\\d+)(?:,(\\d+))? \\+(\\d+)(?:,(\\d+))? @@")
	var out := {}
	var at := {}
	for line in diff.split("\n"):
		if line.begins_with("diff --git a/"):
			at = {"old": [], "new": []}
			var rest := line.trim_prefix("diff --git a/")
			out[rest.substr(0, (rest.length() - 3) / 2)] = at
			continue
		var m := hunk.search(line)
		if m:
			for i in (int(m.get_string(2)) if m.get_string(2) else 1):
				at.old.append(int(m.get_string(1)) + i)
			for i in (int(m.get_string(4)) if m.get_string(4) else 1):
				at.new.append(int(m.get_string(3)) + i)
	return out


func _old(f: String, since: String) -> String:
	var out := _git(["show", since + ":./" + f])
	return out[0] if out else ""


## What git says, in an array of one, or nothing if it failed.
func _git(args: Array) -> Array:
	var out := []
	var code := OS.execute("git", ["-C", root_path] + args, out)
	return [out[0]] if code == 0 and out else []


func _json_keys(text: String) -> Dictionary:
	var data = JSON.parse_string(text) if text else null
	return data if data is Dictionary else {}


# --- The tests themselves ----------------------------------------------------------------------------

func _read_groups() -> PackedStringArray:
	var m := RegEx.create_from_string("for group in \\[([^\\]]*)\\]").search(FileAccess.get_file_as_string(TESTS))
	var out := PackedStringArray()
	for g in m.get_string(1).split(",") if m else PackedStringArray():
		if g.strip_edges():
			out.append(g.strip_edges().trim_prefix("\"").trim_suffix("\""))
	return out


## {function: its text}
func _test_parts(code: String) -> Dictionary:
	var lines := code.split("\n")
	var owner := _owners(lines)
	var out := {}
	for i in lines.size():
		out[owner[i]] = out.get(owner[i], "") + lines[i] + "\n"
	return out


## The groups that come to one of these functions of run_tests.gd.
func _test_groups(names: Array, parts: Dictionary) -> Array:
	names = names.filter(func(n): return n != "run")
	if "" in names:
		return ["*"]
	var hit := {}
	var next := names.duplicate()
	while next:
		var n: String = next.pop_back()
		if hit.has(n):
			continue
		hit[n] = true
		if n in groups:
			continue
		var look := RegEx.create_from_string("\\b%s\\b" % n)
		for part: String in parts:
			if not part in ["", "run"] and not hit.has(part) and look.search(parts[part]):
				next.append(part)
	return Array(groups).filter(func(g): return hit.has(g))


func _tests_with(pattern: String, parts: Dictionary) -> Array:
	var look := RegEx.create_from_string(pattern)
	return _test_groups(parts.keys().filter(func(p): return p != "" and look.search(parts[p]) != null), parts)


# --- Learning which group uses which function ---------------------------------------------------------

## A copy of the project in which every function says that it was called.
func _instrument() -> String:
	print("Making a copy that takes notes")
	var to := _temp("learn_%d" % OS.get_process_id())
	for path in _files(root_path, [".git", "fast_tests", "check_data", "check_reports"]):
		var short := path.trim_prefix(root_path + "/")
		_make_folder((to + "/" + short).get_base_dir())
		if short.begins_with(CODE) and short.ends_with(".gd"):
			_write(to + "/" + short, _with_notes(FileAccess.get_file_as_string(path), short.trim_prefix(CODE)))
		else:
			DirAccess.copy_absolute(path, to + "/" + short)
	_write(to + "/" + CODE + "core/wg_trace.gd", """@tool
class_name WGTrace

static var _turn := Mutex.new()
static var _file: FileAccess

static func hit(what: String) -> bool:
	_turn.lock()
	if _file == null and OS.get_environment("WG_TRACE"):
		_file = FileAccess.open(OS.get_environment("WG_TRACE"), FileAccess.WRITE)
	if _file:
		_file.store_line(what)
		_file.flush()
	_turn.unlock()
	return true
""")
	OS.set_environment("WG_TRACE", "")
	OS.execute(OS.get_executable_path(), ["--headless", "--path", to, "--import"])
	return to


func _with_notes(code: String, short: String) -> String:
	var out := PackedStringArray()
	var marks := PackedStringArray()
	var name := ""
	# A script and the one it extends must not use the same names.
	var own := "_wg%d_" % short.hash()
	for line in code.split("\n"):
		if line.begins_with("func ") or line.begins_with("static func "):
			name = _func_name(line)
		var note := "%s = %s or WGTrace.hit(\"%s:%s\")" % [own + name, own + name, short, name]
		if name and _ends_header(line):
			marks.append(name)
			var one := _one_line(line)
			if one:
				out.append("%s %s; %s" % [one.get_string(1), note, one.get_string(2)])
			else:
				out.append(line)
				out.append("\t" + note)
			name = ""
		else:
			out.append(line)
	for m in marks:
		out.append("static var %s := false" % (own + m))
	return "\n".join(out) + "\n"


func _keep_map(results: Dictionary) -> void:
	var uses := {}
	var seconds := {}
	# A group that failed may have stopped early. It stays unknown, so it always runs.
	var known := Array(groups).filter(func(g): return results[g].passed)
	for i in known.size():
		seconds[known[i]] = roundi(results[known[i]].seconds)
		for line: String in results[known[i]].trace.split("\n", false):
			var of: Dictionary = uses.get_or_add(line.get_slice(":", 0), {})
			var part := line.get_slice(":", 1).strip_edges()
			of[part] = (of[part] + " " if of.has(part) else "") + str(i)
	_write(MAP, JSON.stringify({"groups": known, "seconds": seconds, "uses": uses}, "\t", true) + "\n")
	print("Learned what %d of %d groups use." % [known.size(), groups.size()])


func _names(numbers: String) -> Array:
	return Array(numbers.split(" ")).map(func(n): return map.groups[int(n)]).filter(func(g): return g in groups)


# --- Files ---------------------------------------------------------------------------------------------

func _files(folder: String, but: Array) -> PackedStringArray:
	var out := PackedStringArray()
	var d := DirAccess.open(folder)
	if d == null:
		return out
	d.include_hidden = true
	for f in d.get_files():
		out.append(folder + "/" + f)
	for sub in d.get_directories():
		if not sub in but:
			out.append_array(_files(folder + "/" + sub, but))
	return out


func _temp(name: String) -> String:
	return OS.get_temp_dir().replace("\\", "/").trim_suffix("/") + "/bogarath_tests/" + name


## Only for the folders that this script made in the temp folder.
func _clear(folder: String) -> void:
	if not folder.contains("/bogarath_tests/"):
		return
	for f in _files(folder, []):
		DirAccess.remove_absolute(f)
	_clear_folders(folder)


func _clear_folders(folder: String) -> void:
	var d := DirAccess.open(folder)
	if d:
		d.include_hidden = true
		for sub in d.get_directories():
			_clear_folders(folder + "/" + sub)
	DirAccess.remove_absolute(folder)


func _make_folder(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))


func _read_json(path: String) -> Dictionary:
	var data = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	return data if data is Dictionary else {}


func _write(path: String, text: String) -> void:
	_make_folder(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(text)
