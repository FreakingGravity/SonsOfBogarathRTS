@tool
class_name WGSurvey
extends RefCounted
## What a mapmaker would write down about a world: coast, lakes, rivers, where to draw hills and trees, and
## the names of places. Plain data without anything drawn, so it can be made on a thread.
## Places are shares of the map, from 0 to 1 across the world.

## Cells along one side of the pictures.
const GRID := 512
const ISLANDS: PackedStringArray = ["Wet Socks", "Second Helpings", "Lost Buckets", "the Long Sulk", "Cold Porridge",
	"Nobody's Aunt", "the Crooked Tooth", "Good Intentions", "Borrowed Boots", "the Loud Goose", "Bad Knees",
	"the Missing Spoon", "Slightly Too Late", "Old Turnips", "the Big Yawn", "Muddy Hats", "Three Elbows",
	"the Sour Pickle", "Unpaid Debts", "the Itchy Beard", "Warm Stones", "the Broken Ladder", "Mild Regret",
	"the Hungry Door"]
const LANDS: PackedStringArray = ["The Isle of", "The Land of", "The Rock of", "The Island of"]
const SEAS: PackedStringArray = ["The Damp Sea", "The Sea of No Refunds", "The Grumbling Sea", "The Sea Nobody Ordered",
	"The Cold Soup", "The Sea of Lost Hats"]
const PEAKS: PackedStringArray = ["Mount Ouch", "The Snorer", "Granny's Knuckle", "Mount Nope", "The Bad Tooth",
	"Big Uncle", "Mount Whose Idea", "The Lump"]
const WOODS: PackedStringArray = ["The Mumblewood", "Lost Boot Forest", "The Beard", "Itchwood", "The Wrong Forest",
	"Owl Complaints", "Splinter Hall", "The Dark Bit"]
const LAKES: PackedStringArray = ["Lake Spoon", "Soup Bowl", "Lake Oops", "The Drip", "Lake Still Here", "Frog Office",
	"The Bathtub", "Lake Lukewarm"]
const WASTES: PackedStringArray = ["The Big Nothing", "Sandy Pockets", "The Dry Mouth", "Regret Flats", "Dust Kitchen",
	"The Cracked Heel"]
const MARSHES: PackedStringArray = ["Shoe Eater", "The Squelch", "Warm Puddles", "Burp Marsh", "The Soft Floor"]
const NOTES: PackedStringArray = ["Drawn by somebody who was there once.", "Not to scale. Not to eat.",
	"The mapmaker got lost twice.", "North is up. Probably.", "Please return to the mapmaker. He is also lost.",
	"Mountains are larger than shown."]

## Red is the way to the coast, positive on land. Green is the way to the shore of a lake and blue to the bank of
## a river, both positive inside. In shares of the map. Alpha is the height from 0 to 1.
var land: Image
## Soft colours of the ground.
var wash: Image
## What to draw, from the back to the front: { what, at: Vector2, size, roll, white }.
var signs: Array[Dictionary] = []
## { text, at: Vector2, size, kind }.
var names: Array[Dictionary] = []
var title: PackedStringArray = []
var note := ""
var sea_name := ""

var _w: WGWorld
var _keep_free := Vector2.INF
var _n := 0
var _seed := 0
var _coast: PackedFloat32Array
var _lake: PackedFloat32Array
var _river: PackedFloat32Array


## No name is written over keep_free, such as the lair of the dragon.
static func make(w: WGWorld, keep_free := Vector2.INF) -> WGSurvey:
	var s := WGSurvey.new()
	s._keep_free = keep_free
	s._w = w
	s._seed = w.final_seed
	s._n = mini(GRID, w.size)
	s._measure()
	s._place_hills()
	s._place_plants()
	s._place_doors()
	s.signs.sort_custom(func(a, b): return a.at.y < b.at.y or (a.at.y == b.at.y and a.at.x < b.at.x))
	s._name_places()
	s._w = null
	return s


func _pick(from: PackedStringArray, salt: int) -> String:
	return from[int(WGHash.unit(_seed, 8801, salt) * from.size())]


# --- The ground ----------------------------------------------------------------------------

func _measure() -> void:
	var n := _n
	var step := _w.size / n
	var on_land := PackedByteArray()
	var in_lake := PackedByteArray()
	var in_river := PackedByteArray()
	for a: PackedByteArray in [on_land, in_lake, in_river]:
		a.resize(n * n)
	var high := PackedFloat32Array()
	high.resize(n * n)
	var paint := Image.create_empty(n, n, false, Image.FORMAT_RGB8)
	var palette := PackedColorArray()
	for b in _w.biomes:
		palette.append(Color(str(b.color)))
	var top := maxf(_w.config.max_height_m, 1.0)
	for y in n:
		for x in n:
			var i := y * n + x
			var sea := 0
			var lake := 0
			var stream := 0
			for k in step * step:
				var kind := _w.water[(y * step + k / step) * _w.size + x * step + k % step]
				sea += int(kind == WGWorld.Water.OCEAN)
				lake += int(kind == WGWorld.Water.LAKE)
				stream += int(kind == WGWorld.Water.RIVER or kind == WGWorld.Water.FORD)
			on_land[i] = int(sea * 2 < step * step)
			in_lake[i] = int(lake * 2 >= step * step)
			in_river[i] = int(stream > 0)
			var c := (y * step) * _w.size + x * step
			high[i] = clampf(_w.height[c] / top, 0.0, 1.0)
			# Under water the colour of the nearest land would be right, and paper comes close.
			paint.set_pixel(x, y, palette[_w.biome[c]] if on_land[i] else Color("#cbbb93"))
	_coast = _way_to_edge(on_land)
	_lake = _way_to_edge(in_lake)
	_river = _way_to_edge(in_river)
	var bytes := PackedFloat32Array()
	bytes.resize(n * n * 4)
	for i in n * n:
		bytes[i * 4] = _coast[i]
		bytes[i * 4 + 1] = _lake[i]
		bytes[i * 4 + 2] = _river[i]
		bytes[i * 4 + 3] = high[i]
	land = Image.create_from_data(n, n, false, Image.FORMAT_RGBAF, bytes.to_byte_array())
	land.convert(Image.FORMAT_RGBAH)
	# Shrinking and growing again blurs it.
	paint.resize(64, 64, Image.INTERPOLATE_LANCZOS)
	paint.resize(256, 256, Image.INTERPOLATE_CUBIC)
	wash = paint


## How far every cell is from the edge of a shape: positive inside, negative outside, in shares of the map.
func _way_to_edge(shape: PackedByteArray) -> PackedFloat32Array:
	var n := _n
	var inside := _way_out(shape, 0)
	var outside := _way_out(shape, 1)
	var both := PackedFloat32Array()
	both.resize(n * n)
	for i in n * n:
		both[i] = inside[i] - outside[i]
	# Blurred, or lines along it would show the cells.
	for turn in 2:
		var soft := both.duplicate()
		for y in range(1, n - 1):
			var i := y * n + 1
			for x in range(1, n - 1):
				soft[i] = both[i] * 0.25 + (both[i - 1] + both[i + 1] + both[i - n] + both[i + n]) * 0.125 \
						+ (both[i - n - 1] + both[i - n + 1] + both[i + n - 1] + both[i + n + 1]) * 0.0625
				i += 1
		both = soft
	for i in n * n:
		both[i] /= n
	return both


## Steps from every cell to the nearest one with this value. Two sweeps, right to within a few percent.
func _way_out(shape: PackedByteArray, value: int) -> PackedFloat32Array:
	var n := _n
	var out := PackedFloat32Array()
	out.resize(n * n)
	for i in n * n:
		out[i] = 0.0 if shape[i] == value else 1.0e4
	for y in n:
		for x in n:
			var i := y * n + x
			var d := out[i]
			if d == 0.0:
				continue
			if x > 0:
				d = minf(d, out[i - 1] + 1.0)
			if y > 0:
				d = minf(d, out[i - n] + 1.0)
				if x > 0:
					d = minf(d, out[i - n - 1] + 1.4)
				if x < n - 1:
					d = minf(d, out[i - n + 1] + 1.4)
			out[i] = d
	for y in range(n - 1, -1, -1):
		for x in range(n - 1, -1, -1):
			var i := y * n + x
			var d := out[i]
			if d == 0.0:
				continue
			if x < n - 1:
				d = minf(d, out[i + 1] + 1.0)
			if y < n - 1:
				d = minf(d, out[i + n] + 1.0)
				if x < n - 1:
					d = minf(d, out[i + n + 1] + 1.4)
				if x > 0:
					d = minf(d, out[i + n - 1] + 1.4)
			out[i] = d
	return out


func _cell(at: Vector2) -> int:
	return clampi(int(at.y * _n), 0, _n - 1) * _n + clampi(int(at.x * _n), 0, _n - 1)


## How far a place is from the coast. Positive on land, and negative past the edge of the world.
func coast_at(at: Vector2) -> float:
	if not Rect2(0, 0, 1, 1).has_point(at):
		return -0.1
	return _coast[_cell(at)]


func _dry(at: Vector2, room: float) -> bool:
	var i := _cell(at)
	return _coast[i] > room and _lake[i] < -room * 0.7 and _river[i] < -room * 0.3


func _height(at: Vector2) -> float:
	var c := Vector2i((at * _w.size).clampf(0, _w.size - 1))
	return _w.height[_w.index(c)]


func _biome(at: Vector2) -> Dictionary:
	return _w.biomes[_w.biome[_w.index(Vector2i((at * _w.size).clampf(0, _w.size - 1)))]]


# --- Signs ---------------------------------------------------------------------------------

## True if nothing of a list is closer than this.
func _free(list: Array[Dictionary], at: Vector2, apart: float) -> bool:
	for s in list:
		if absf(s.at.x - at.x) < apart and absf(s.at.y - at.y) * 1.5 < apart:
			return false
	return true


func _place_hills() -> void:
	var some: Array[Dictionary] = []
	var all := PackedFloat32Array()
	for k in 5200:
		var at := Vector2((k % 72 + WGHash.unit(_seed, 8811, k)) / 72.0, (k / 72 + WGHash.unit(_seed, 8812, k)) / 72.0)
		if at.y < 1.0 and _dry(at, 0.008):
			var h := _height(at)
			some.append({"at": at, "h": h})
			all.append(h)
	if some.is_empty():
		return
	all.sort()
	# On a flat island the hills are what stands out, but a pasture is no mountain.
	var low := maxf(all[int(all.size() * 0.60)], 60.0)
	var steep := maxf(all[int(all.size() * 0.78)], 130.0)
	var top := maxf(all[-1], steep + 60.0)
	some.sort_custom(func(a, b): return a.h > b.h)
	for s in some:
		if s.h < low:
			break
		var big: bool = s.h >= steep
		var size := lerpf(0.026, 0.050, clampf((s.h - steep) / (top - steep), 0.0, 1.0)) if big else lerpf(0.012, 0.019, (s.h - low) / maxf(steep - low, 1.0))
		if not _dry(s.at + Vector2(size * 0.45, 0), 0.003) or not _dry(s.at - Vector2(size * 0.45, 0), 0.003) or not _free(signs, s.at, size * (0.62 if big else 1.15)):
			continue
		var id := str(_biome(s.at).id)
		signs.append({"what": "peak" if big else "hill", "at": s.at, "size": size, "roll": WGHash.unit(_seed, 8813, signs.size()),
			"white": id in ["snowy_peaks", "snowfield"], "fire": big and id == "volcanic_ridge"})


func _place_plants() -> void:
	var hills := signs.duplicate()
	var plants: Array[Dictionary] = []
	const ACROSS := 104
	for k in ACROSS * ACROSS:
		var at := Vector2(k % ACROSS + 0.15 + 0.7 * WGHash.unit(_seed, 8821, k), k / ACROSS + 0.15 + 0.7 * WGHash.unit(_seed, 8822, k)) / ACROSS
		if not _dry(at, 0.007):
			continue
		var props: Dictionary = _biome(at).get("props", {})
		var roll := WGHash.unit(_seed, 8823, k)
		var what := ""
		for id: String in ["conifer", "broadleaf", "jungle", "dead_tree", "acacia", "cactus"]:
			var share := float(props.get(id, 0.0))
			# Woods are close together, and a lone tree stands for a few.
			if share > 0.03 and roll < share * 1.15:
				what = id
				break
			roll -= share * 1.15
		if what == "" and str(_biome(at).id) == "swamp" and WGHash.unit(_seed, 8824, k) < 0.5:
			what = "reeds"
		if what == "" and str(_biome(at).id) in ["desert", "badlands", "beach"] and WGHash.unit(_seed, 8824, k) < 0.45:
			what = "sand"
		if what == "" and str(_biome(at).id) in ["grassland", "meadow", "steppe", "savanna"] and WGHash.unit(_seed, 8824, k) < 0.16:
			what = "grass"
		if what != "" and _clear_of(hills, at):
			plants.append({"what": what, "at": at, "size": 0.0095 + 0.003 * WGHash.unit(_seed, 8825, k), "roll": WGHash.unit(_seed, 8826, k)})
	signs.append_array(plants)


## Off the pictures of hills, which stand above their foot, and off the towns.
func _clear_of(hills: Array[Dictionary], at: Vector2) -> bool:
	for s in hills:
		var off: Vector2 = at - s.at
		if absf(off.x) < s.size * 0.72 and off.y < s.size * 0.16 and off.y > -s.size * 0.95:
			return false
	for s in _w.starts:
		if (at - Vector2(s.pos) / _w.size).length() < 0.022:
			return false
	return true


func _place_doors() -> void:
	for e in _w.entrances:
		signs.append({"what": "whirl" if e.home == "sea" else "cave", "at": (Vector2(e.pos) + Vector2(0.5, 0.5)) / _w.size,
			"size": {"small": 0.010, "medium": 0.013, "huge": 0.019}[e.size], "roll": 0.0})


# --- Names ---------------------------------------------------------------------------------

func _name_places() -> void:
	title = [_pick(LANDS, 1), _pick(ISLANDS, 2)]
	note = _pick(NOTES, 3)
	sea_name = _pick(SEAS, 4)
	var peak := {}
	for s in signs:
		if s.what == "peak" and (peak.is_empty() or s.size > peak.size) and _room_for_name(s.at + Vector2(0, 0.022)):
			peak = s
	if peak:
		_name(_pick(PEAKS, 5), peak.at + Vector2(0, 0.022), 0.0225, "peak")
	_name_ground(["pine_forest", "oak_forest", "jungle"], WOODS, 6, "wood")
	_name_ground(["desert", "badlands", "tundra", "snowfield"], WASTES, 7, "waste")
	_name_ground(["swamp", "blighted_land"], MARSHES, 8, "marsh")
	var deepest := 0.012
	var at := Vector2.INF
	for i in _n * _n:
		if _lake[i] > deepest and _coast[i] > 0.0:
			deepest = _lake[i]
			at = Vector2(i % _n, i / _n) / _n
	if at != Vector2.INF:
		_name(_pick(LAKES, 9), at, 0.0205, "lake")


## Names the place with the most of some kinds of ground around it.
func _name_ground(ids: Array, from: PackedStringArray, salt: int, kind: String) -> void:
	const ACROSS := 40
	var here := PackedByteArray()
	here.resize(ACROSS * ACROSS)
	for i in here.size():
		var at := Vector2(i % ACROSS + 0.5, i / ACROSS + 0.5) / ACROSS
		here[i] = int(_dry(at, 0.005) and str(_biome(at).id) in ids)
	var best := 13
	var spot := Vector2.INF
	for y in range(3, ACROSS - 3):
		for x in range(3, ACROSS - 3):
			var some := 0
			for dy in range(-2, 3):
				for dx in range(-3, 4):
					some += here[(y + dy) * ACROSS + x + dx]
			var at := Vector2(x + 0.5, y + 0.5) / ACROSS
			if some > best and _room_for_name(at):
				best = some
				spot = at
	if spot != Vector2.INF:
		_name(_pick(from, salt), spot, 0.0205, kind)


func _room_for_name(at: Vector2) -> bool:
	if _keep_free != Vector2.INF and absf(at.x - _keep_free.x) < 0.17 and absf(at.y - _keep_free.y) < 0.055:
		return false
	for one in names:
		if absf(one.at.x - at.x) < 0.22 and absf(one.at.y - at.y) < 0.045:
			return false
	for s in _w.starts:
		var off := at - Vector2(s.pos) / _w.size
		if absf(off.x) < 0.12 and off.y > -0.045 and off.y < 0.06:
			return false
	return true


func _name(text: String, at: Vector2, size: float, kind: String) -> void:
	if _room_for_name(at):
		names.append({"text": text, "at": at, "size": size, "kind": kind})
