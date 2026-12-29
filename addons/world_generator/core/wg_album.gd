class_name WGAlbum
extends RefCounted
## The creatures the player has made, with their pictures. They are stamped into the back of the handbook and stay
## there from game to game. A page is { name, kind, body, cards, home, day, picture }, the oldest first.

const LIST := "creatures.json"
const LONGEST := 24

var folder := ""
var pages: Array[Dictionary] = []

var _pictures := {}


func _init(at := "user://creature_book") -> void:
	folder = at
	var path := folder.path_join(LIST)
	if not FileAccess.file_exists(path):
		return
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) == OK and json.data is Array:
		for p: Variant in json.data:
			if p is Dictionary and p.get("name") is String and p.get("body") is String:
				pages.append(p)
	else:
		# Somebody may still want to repair it, so the next creature doesn't write over it.
		DirAccess.rename_absolute(path, path + ".broken")


## A name as it can be shown everywhere, or "" if nothing is left of it.
static func tidy(text: String) -> String:
	var out := ""
	for c in text:
		out += c if c.unicode_at(0) >= 32 and not c in "[]{}" else " "
	while "  " in out:
		out = out.replace("  ", " ")
	return out.strip_edges().left(LONGEST).strip_edges()


## Adds a creature as WGCreatures.creature() returns it. image may be null. home is where its nation starts.
func add(made: Dictionary, home: String, image: Image) -> Error:
	var err := DirAccess.make_dir_recursive_absolute(folder)
	if err != OK:
		return err
	var page := {"name": made.name, "kind": made.get("kind", made.name), "body": made.body, "cards": made.cards.duplicate(), "home": home,
		"day": Time.get_date_string_from_system(), "picture": ""}
	if image:
		var i := pages.size() + 1
		while FileAccess.file_exists(folder.path_join("%04d.png" % i)):
			i += 1
		page.picture = "%04d.png" % i
		err = image.save_png(folder.path_join(page.picture))
		if err != OK:
			return err
	pages.append(page)
	# The list is only replaced once the new one is complete.
	var path := folder.path_join(LIST)
	var file := FileAccess.open(path + ".new", FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(pages, "\t"))
	file.close()
	return DirAccess.rename_absolute(path + ".new", path)


## The picture of a page. Without one it is the picture on the card of its body, or null.
func picture(page: Dictionary) -> Texture2D:
	var file := str(page.get("picture", "")).get_file()
	if file != "" and not _pictures.has(file):
		var image := Image.new()
		var path := folder.path_join(file)
		var found := FileAccess.file_exists(path) and image.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) == OK
		_pictures[file] = ImageTexture.create_from_image(image) if found else null
	var out: Texture2D = _pictures.get(file)
	return out if out else WGDeckHud.picture("body_" + str(page.body))
