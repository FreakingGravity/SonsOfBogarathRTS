@tool
class_name WGEdits
extends RefCounted
## Everything changed by hand, kept apart from the generated world. Heights are stored as a rise or
## fall in metres, so the same edits still fit after the world is generated again.

var size: int
## By layer, -1 for the surface: { rise, paint, rock }.
## paint is 1 + an index into names. rock is 1 for dug out and 2 for filled in, in caves only.
var layers := {}
## Ids of the painted biomes, so they survive changes to the roll tables.
var names: PackedStringArray = []
## True for the mix of hand edits and cards inside WGEditor. Its layers also hold water (metres up or
## down), ice, and shift, which is the part of rise that comes from cards.
var mixed := false


func _init(grid_size := 0) -> void:
	size = grid_size


func layer(index: int) -> Dictionary:
	if not layers.has(index):
		var rise := PackedFloat32Array()
		rise.resize(size * size)
		var paint := PackedByteArray()
		paint.resize(size * size)
		layers[index] = {"rise": rise, "paint": paint, "rock": paint.duplicate()}
		if mixed:
			layers[index].merge({"shift": rise.duplicate(), "water": rise.duplicate(), "ice": paint.duplicate()})
	return layers[index]


func is_empty() -> bool:
	for index in layers:
		if not _is_blank(layers[index]):
			return false
	return true


func _is_blank(part: Dictionary) -> bool:
	var cells := size * size
	return part.paint.count(0) == cells and part.rock.count(0) == cells \
			and part.rise.count(0.0) == cells


## The smallest area that holds every edit on a layer.
func used_area(index: int) -> Rect2i:
	if not layers.has(index) or _is_blank(layers[index]):
		return Rect2i()
	var part: Dictionary = layers[index]
	var low := Vector2i(size, size)
	var high := Vector2i(-1, -1)
	for i in size * size:
		if part.paint[i] or part.rock[i] or part.rise[i] != 0.0:
			var p := Vector2i(i % size, i / size)
			low = low.min(p)
			high = high.max(p)
	return Rect2i(low, high - low + Vector2i.ONE)


## The paint value for a biome id.
func brush_for(id: String) -> int:
	var at := names.find(id)
	if at < 0:
		names.append(id)
		at = names.size() - 1
	return at + 1


func copy() -> WGEdits:
	var out := WGEdits.new(size)
	out.names = names.duplicate()
	out.mixed = mixed
	for index in layers:
		var made := {}
		for key in layers[index]:
			made[key] = layers[index][key].duplicate()
		out.layers[index] = made
	return out


## The same edits on a grid with more or fewer cells.
func resized(grid_size: int) -> WGEdits:
	if grid_size == size:
		return copy()
	var out := WGEdits.new(grid_size)
	out.names = names.duplicate()
	for index in layers:
		var part: Dictionary = layers[index]
		var heights := Image.create_from_data(size, size, false, Image.FORMAT_RF, part.rise.to_byte_array())
		heights.resize(grid_size, grid_size, Image.INTERPOLATE_BILINEAR)
		var made := {"rise": heights.get_data().to_float32_array()}
		for key in ["paint", "rock"]:
			var picture := Image.create_from_data(size, size, false, Image.FORMAT_R8, part[key])
			picture.resize(grid_size, grid_size, Image.INTERPOLATE_NEAREST)
			made[key] = picture.get_data()
		out.layers[index] = made
	return out


func to_dict() -> Dictionary:
	return {"size": size, "names": names, "layers": layers}


static func from_dict(d: Dictionary) -> WGEdits:
	var out := WGEdits.new(int(d.size))
	out.names = d.names
	out.layers = d.layers
	return out
