@tool
class_name WGPropMeshes
extends RefCounted
## Builds low-poly meshes in code. Alpha 0 marks a shadow, which the shader lays on the ground.
## Scenery is about one unit tall and stands on the origin.

var points := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()

static var _chunks := {}


static func scenery(kind: String) -> ArrayMesh:
	var m := WGPropMeshes.new()
	match kind:
		"conifer":
			m.shadow(0.30, 0.75)
			m.cone(Vector3.ZERO, 0.055, 0.045, 0.24, Color("#6e472a"), 5)
			m.cone(Vector3(0, 0.16, 0), 0.30, 0.09, 0.34, Color("#3f6b34"), 7, 0.12)
			m.cone(Vector3(0.01, 0.40, 0), 0.235, 0.06, 0.30, Color("#4c7a39"), 7, 0.12)
			m.cone(Vector3(0, 0.62, 0.01), 0.165, 0.0, 0.40, Color("#5a8a3f"), 6, 0.10)
		"broadleaf":
			m.shadow(0.38, 0.65)
			m.cone(Vector3.ZERO, 0.075, 0.045, 0.42, Color("#7a5030"), 5)
			m.blob(Vector3(0.0, 0.62, 0.0), Vector3(0.32, 0.28, 0.32), Color("#6f9238"), 0.16)
			m.blob(Vector3(-0.17, 0.52, 0.09), Vector3(0.20, 0.17, 0.20), Color("#7d9f3f"), 0.18)
			m.blob(Vector3(0.18, 0.55, -0.06), Vector3(0.19, 0.18, 0.19), Color("#64862f"), 0.18)
			m.blob(Vector3(0.03, 0.80, -0.02), Vector3(0.20, 0.17, 0.20), Color("#8fae4a"), 0.16)
		"jungle":
			m.shadow(0.42, 0.7)
			m.cone(Vector3.ZERO, 0.085, 0.035, 0.75, Color("#7b5a38"), 5)
			for i in 7:
				var turn := TAU * i / 7.0
				var way := Vector3(cos(turn), 0, sin(turn))
				m.leaf(Vector3(0, 0.78, 0), way, 0.46, 0.13, Color("#4f8a35") if i % 2 else Color("#659c3b"))
			m.blob(Vector3(0, 0.76, 0), Vector3(0.09, 0.08, 0.09), Color("#6e472a"), 0.1)
		"acacia":
			m.shadow(0.46, 0.55)
			m.cone(Vector3.ZERO, 0.05, 0.04, 0.50, Color("#80573a"), 5)
			m.blob(Vector3(0.05, 0.56, 0), Vector3(0.42, 0.10, 0.38), Color("#93a045"), 0.16)
			m.blob(Vector3(-0.08, 0.64, 0.05), Vector3(0.26, 0.09, 0.26), Color("#a5b04e"), 0.16)
		"dead_tree":
			m.shadow(0.22, 0.6)
			m.cone(Vector3.ZERO, 0.075, 0.03, 0.62, Color("#6a5a4e"), 5)
			m.limb(Vector3(0, 0.36, 0), Vector3(0.27, 0.66, 0.08), 0.035, Color("#6a5a4e"))
			m.limb(Vector3(0, 0.46, 0), Vector3(-0.24, 0.80, 0.05), 0.03, Color("#756457"))
			m.limb(Vector3(0, 0.58, 0), Vector3(0.05, 0.92, -0.14), 0.03, Color("#756457"))
			m.limb(Vector3(-0.13, 0.64, 0.03), Vector3(-0.30, 0.68, -0.09), 0.02, Color("#756457"))
		"cactus":
			m.shadow(0.16, 0.6)
			m.cone(Vector3.ZERO, 0.075, 0.07, 0.62, Color("#6a8a45"), 6)
			m.blob(Vector3(0, 0.62, 0), Vector3(0.07, 0.07, 0.07), Color("#6a8a45"), 0.0)
			m.limb(Vector3(0, 0.28, 0), Vector3(0.19, 0.34, 0), 0.045, Color("#6a8a45"))
			m.limb(Vector3(0.18, 0.31, 0), Vector3(0.19, 0.54, 0), 0.045, Color("#789a4c"))
			m.limb(Vector3(0, 0.38, 0), Vector3(-0.17, 0.42, 0), 0.04, Color("#6a8a45"))
			m.limb(Vector3(-0.16, 0.40, 0), Vector3(-0.17, 0.58, 0), 0.04, Color("#789a4c"))
		"stump":
			m.shadow(0.42, 0.25)
			m.cone(Vector3.ZERO, 0.46, 0.30, 0.42, Color("#6e472a"), 7, 0.06)
			m.cone(Vector3(0, 0.40, 0), 0.30, 0.28, 0.04, Color("#dcb47c"), 7)
			m.limb(Vector3(0.2, 0.12, 0.1), Vector3(0.62, 0.0, 0.3), 0.09, Color("#6e472a"))
			m.limb(Vector3(-0.2, 0.12, 0.05), Vector3(-0.60, 0.0, -0.16), 0.08, Color("#7a5030"))
			m.limb(Vector3(0.75, 0.10, -0.5), Vector3(-0.35, 0.10, -0.72), 0.10, Color("#7a5030"))
		"rock":
			m.shadow(0.42, 0.2)
			m.blob(Vector3(0, 0.14, 0), Vector3(0.40, 0.30, 0.32), Color("#8a8276"), 0.34)
			m.blob(Vector3(0.30, 0.06, 0.18), Vector3(0.18, 0.15, 0.17), Color("#7a7268"), 0.34)
		"spire":
			m.shadow(0.26, 0.5)
			m.cone(Vector3.ZERO, 0.21, 0.0, 0.95, Color("#7a8178"), 5, 0.2)
			m.cone(Vector3(0.20, 0, 0.08), 0.13, 0.0, 0.48, Color("#6a716a"), 5, 0.2)
			m.cone(Vector3(-0.17, 0, 0.12), 0.11, 0.0, 0.36, Color("#6a716a"), 5, 0.2)
		"mushroom":
			m.shadow(0.36, 0.45)
			m.cone(Vector3.ZERO, 0.10, 0.07, 0.56, Color("#d9c9a4"), 6)
			m.cone(Vector3(0, 0.50, 0), 0.40, 0.30, 0.10, Color("#8e4f86"), 8, 0.08)
			m.cone(Vector3(0, 0.60, 0), 0.30, 0.0, 0.20, Color("#a45f98"), 8, 0.08)
			m.cone(Vector3(0.30, 0, 0.16), 0.045, 0.035, 0.24, Color("#d9c9a4"), 5)
			m.cone(Vector3(0.30, 0.22, 0.16), 0.17, 0.0, 0.14, Color("#96568c"), 7, 0.08)
		"kelp":
			for i in 5:
				var turn := i * 2.4
				var foot := Vector3(cos(turn), 0, sin(turn)) * 0.14
				m.leaf(foot, Vector3(cos(turn + 1.0) * 0.25, 1.4, sin(turn + 1.0) * 0.25), 0.62 + 0.08 * i, 0.055, Color("#6b7a35") if i % 2 else Color("#7f8c3f"))
		"coral":
			m.shadow(0.30, 0.2)
			m.limb(Vector3.ZERO, Vector3(0, 0.34, 0), 0.08, Color("#c9665a"))
			for i in 5:
				var turn := i * TAU / 5.0
				m.limb(Vector3(0, 0.20 + 0.03 * i, 0), Vector3(cos(turn) * 0.27, 0.46 + 0.06 * (i % 3), sin(turn) * 0.27), 0.05, Color("#d67a63"))
		"tuft":
			for i in 5:
				var turn := i * 2.51
				m.leaf(Vector3(cos(turn), 0, sin(turn)) * 0.07, Vector3(cos(turn) * 0.45, 1.0, sin(turn) * 0.45), 0.5 + 0.09 * (i % 3), 0.05, Color("#b9c36a") if i % 2 else Color("#93a94c"))
	return m.mesh()


func mesh() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


## The same mesh with the corners marked that stand out, for the bright edges that prop.gdshader draws. steep is how much
## two sides have to turn away from each other, in degrees.
static func worn(from: ArrayMesh, steep := 34.0) -> ArrayMesh:
	var arrays := from.surface_get_arrays(0)
	var at: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var paint: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	if arrays[Mesh.ARRAY_INDEX]:
		return from
	var least := cos(deg_to_rad(steep))
	var out_way: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	# Corners that lie in the same place get the same number, and an edge is known by the numbers at its ends.
	var spots := {}
	var spot := PackedInt32Array()
	spot.resize(at.size())
	for i in at.size():
		var here := Vector3i((at[i] * 256.0).round())
		spot[i] = spots.get_or_add(here, spots.size())
	var known := {}
	var ways := PackedVector3Array()
	ways.resize(at.size())
	var marks := PackedByteArray()
	marks.resize(at.size() * 4)
	for i in range(0, at.size() - 2, 3):
		if paint[i].a < 0.5:
			continue
		var n := (at[i + 1] - at[i]).cross(at[i + 2] - at[i]).normalized()
		if n.dot(out_way[i] + out_way[i + 1] + out_way[i + 2]) < 0.0:
			n = -n
		ways[i] = n
		for k in 3:
			var a := i + (k + 1) % 3
			var b := i + (k + 2) % 3
			var key := mini(spot[a], spot[b]) * 1048576 + maxi(spot[a], spot[b])
			# The corner across from this edge in the triangle that had it first.
			var other: int = known.get_or_add(key, i + k)
			if other == i + k:
				continue
			var first := other - other % 3
			# Only where the sides turn away from each other. In a fold there is nothing to wear off.
			if n.dot(ways[first]) < least and n.dot(at[other] - at[a]) < -0.0001:
				marks[a * 4 + k] = 255
				marks[b * 4 + k] = 255
				var j := other % 3
				marks[(first + (j + 1) % 3) * 4 + j] = 255
				marks[(first + (j + 2) % 3) * 4 + j] = 255
	arrays[Mesh.ARRAY_CUSTOM0] = marks
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return out


## A stone with flat, uneven sides. Any two numbers give another one.
func chunk(middle: Vector3, half: Vector3, color: Color, number: int, turn := 0.0) -> void:
	var kind := posmod(number, 6)
	if not _chunks.has(kind):
		var all := PackedVector4Array()
		for i in 13:
			# Six rough sides, and cuts across the corners between them.
			var n := Vector3.ZERO
			if i < 6:
				n[i / 2] = 1.0 if i % 2 else -1.0
			else:
				var a := TAU * (i - 6) / 7.0 + kind
				n = Vector3(cos(a), 0.75 if i % 2 else -0.4, sin(a)).normalized()
			n = (n + (Vector3(WGHash.unit(71, kind, i), WGHash.unit(72, kind, i), WGHash.unit(73, kind, i)) - Vector3.ONE * 0.5) * 0.35).normalized()
			all.append(Vector4(n.x, n.y, n.z, (0.88 if i < 6 else 1.02) + 0.14 * WGHash.unit(74, kind, i)))
		var made := WGPropMeshes.new()
		for i in all.size():
			var n := Vector3(all[i].x, all[i].y, all[i].z)
			var face := WGCrystalMeshes._cut(all, i)
			for k in range(1, face.size() - 1):
				made.triangle(face[0], face[k], face[k + 1], n, n, n, Color.WHITE)
		_chunks[kind] = made
	var from: WGPropMeshes = _chunks[kind]
	var put := Basis(Vector3.UP, turn).scaled_local(half)
	var straight := put.inverse().transposed()
	for i in from.points.size():
		points.append(middle + put * from.points[i])
		normals.append((straight * from.normals[i]).normalized())
		colors.append(color)


## A squared beam with cut corners and pale ends.
func beam(from: Vector3, to: Vector3, half: float, color: Color, end := Color.TRANSPARENT, flat := 1.0) -> void:
	var along := (to - from).normalized()
	var side := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
	var up := side.cross(along)
	var rim := PackedVector3Array()
	for c: Vector2 in [Vector2(1, -0.68), Vector2(1, 0.68), Vector2(0.68, 1), Vector2(-0.68, 1), Vector2(-1, 0.68), Vector2(-1, -0.68), Vector2(-0.68, -1), Vector2(0.68, -1)]:
		rim.append(side * c.x * half + up * c.y * half * flat)
	var tip := color.lightened(0.28) if end.a == 0.0 else end
	for i in 8:
		var a := rim[i]
		var b := rim[(i + 1) % 8]
		quad(from + a, to + a, to + b, from + b, color.darkened(0.07 * (i % 3)), (a + b).normalized())
		triangle(from, from + a, from + b, -along, -along, -along, tip)
		triangle(to, to + a, to + b, along, along, along, tip)


## A smooth round bow through a few places: tusks, ribs and bent poles.
func bow(path: Array, thick: Array, color: Color, sides := 8, steps := 3) -> void:
	var line := PackedVector3Array()
	var r := PackedFloat32Array()
	for i in path.size() - 1:
		for k in steps:
			var t := float(k) / steps
			line.append((path[i] as Vector3).cubic_interpolate(path[i + 1], path[maxi(i - 1, 0)], path[mini(i + 2, path.size() - 1)], t))
			r.append(lerpf(thick[i], thick[i + 1], t))
	line.append(path[-1])
	r.append(thick[-1])
	var side := (line[1] - line[0]).cross(Vector3.FORWARD if absf((line[1] - line[0]).normalized().z) < 0.9 else Vector3.UP).normalized()
	var before := PackedVector3Array()
	for i in line.size():
		var along := (line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]).normalized()
		side = (side - along * side.dot(along)).normalized()
		var other := along.cross(side)
		var ring := PackedVector3Array()
		for k in sides:
			ring.append((side * cos(TAU * k / sides) + other * sin(TAU * k / sides)))
		if i > 0:
			for k in sides:
				var n := (k + 1) % sides
				triangle(line[i - 1] + before[k] * r[i - 1], line[i] + ring[k] * r[i], line[i] + ring[n] * r[i], before[k], ring[k], ring[n], color)
				triangle(line[i - 1] + before[k] * r[i - 1], line[i] + ring[n] * r[i], line[i - 1] + before[n] * r[i - 1], before[k], ring[n], before[n], color)
		before = ring
	for k in sides:
		var along := (line[-1] - line[-2]).normalized()
		triangle(line[-1] + before[k] * r[-1], line[-1] + along * r[-1] * 0.7, line[-1] + before[(k + 1) % sides] * r[-1], along, along, along, color)


## Turns of rope around a pole.
func rope(at: Vector3, along: Vector3, r: float, turns: int, color: Color, thick := 0.28) -> void:
	along = along.normalized()
	for i in turns:
		var off := at + along * (i - (turns - 1) * 0.5) * thick * 1.7
		limb(off - along * thick, off + along * thick, r + thick * 0.5, color.darkened(0.12 * (i % 2)), 8)


## Paints the light of a fire onto everything around it that faces it.
func warm(fire: Vector3, reach: float, light: Color, much := 0.55) -> void:
	for i in points.size():
		var way := fire - points[i]
		var near := 1.0 - way.length() / reach
		if near <= 0.0 or colors[i].a < 0.5 or colors[i].is_equal_approx(Color.WHITE):
			continue
		var a := colors[i].a
		colors[i] = colors[i].lerp(light, clampf(way.normalized().dot(normals[i]) + 0.25, 0.0, 1.0) * near * much)
		colors[i].a = a


func triangle(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, color: Color) -> void:
	points.append_array([a, b, c])
	normals.append_array([na, nb, nc])
	colors.append_array([color, color, color])


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, normal := Vector3.ZERO) -> void:
	var n := normal if normal != Vector3.ZERO else (c - a).cross(b - a).normalized()
	triangle(a, b, c, n, n, n, color)
	triangle(a, c, d, n, n, n, color)


## A cone or a cut cone. Uneven moves its points about, so it looks drawn by hand.
func cone(foot: Vector3, low_r: float, high_r: float, height: float, color: Color, sides := 6, uneven := 0.0) -> void:
	var lean := (low_r - high_r) / maxf(height, 0.001)
	var low := PackedVector3Array()
	var high := PackedVector3Array()
	var out := PackedVector3Array()
	for i in sides + 1:
		var turn := TAU * (i % sides) / sides
		var way := Vector3(cos(turn), 0, sin(turn))
		var off := (WGHash.unit(91, i % sides, points.size()) - 0.5) * uneven
		low.append(foot + way * low_r * (1.0 + off) + Vector3(0, -off * low_r, 0))
		high.append(foot + way * high_r + Vector3(0, height, 0))
		out.append(Vector3(way.x, clampf(lean, 0.0, 2.0), way.z).normalized())
	for i in sides:
		triangle(low[i], high[i], low[i + 1], out[i], out[i], out[i + 1], color)
		if high_r > 0.0:
			triangle(high[i], high[i + 1], low[i + 1], out[i], out[i + 1], out[i + 1], color)
			triangle(high[i], foot + Vector3(0, height, 0), high[i + 1], Vector3.UP, Vector3.UP, Vector3.UP, color)


func blob(middle: Vector3, size: Vector3, color: Color, uneven: float, sides := 7, rings := 4) -> void:
	var grid: Array[PackedVector3Array] = []
	var mark := points.size()
	for r in rings + 1:
		var row := PackedVector3Array()
		var up := PI * r / rings
		for i in sides + 1:
			var turn := TAU * ((i % sides) + (0.5 if r % 2 else 0.0)) / sides
			var way := Vector3(sin(up) * cos(turn), cos(up), sin(up) * sin(turn))
			var off := 1.0 + (WGHash.unit(92, i % sides if r in range(1, rings) else 0, r, mark) - 0.5) * uneven
			row.append(way * off)
		grid.append(row)
	for r in rings:
		for i in sides:
			var a := grid[r][i]
			var b := grid[r][i + 1]
			var c := grid[r + 1][i + 1]
			var d := grid[r + 1][i]
			for t: Array in [[a, b, c], [a, c, d]]:
				if t[0].is_equal_approx(t[1]) or t[1].is_equal_approx(t[2]) or t[0].is_equal_approx(t[2]):
					continue
				triangle(middle + t[0] * size, middle + t[1] * size, middle + t[2] * size,
						(t[0] / size).normalized(), (t[1] / size).normalized(), (t[2] / size).normalized(), color)


func limb(from: Vector3, to: Vector3, r: float, color: Color, sides := 5) -> void:
	var along := (to - from).normalized()
	var side := along.cross(Vector3.RIGHT if absf(along.x) < 0.8 else Vector3.UP).normalized()
	var other := along.cross(side)
	for i in sides:
		var a := side * cos(TAU * i / sides) + other * sin(TAU * i / sides)
		var b := side * cos(TAU * (i + 1) / sides) + other * sin(TAU * (i + 1) / sides)
		triangle(from + a * r, to + a * r * 0.7, to + b * r * 0.7, a, a, b, color)
		triangle(from + a * r, to + b * r * 0.7, from + b * r, a, b, b, color)
		triangle(to + a * r * 0.7, to + along * r * 0.6, to + b * r * 0.7, along, along, along, color)


## A bent blade that hangs over at the tip.
func leaf(from: Vector3, way: Vector3, length: float, width: float, color: Color) -> void:
	way = way.normalized()
	var side := way.cross(Vector3.UP)
	side = (side if side.length() > 0.1 else Vector3.RIGHT).normalized() * width
	var middle := from + way * length * 0.55 + Vector3(0, length * 0.10, 0)
	var tip := from + way * length - Vector3(0, length * 0.18, 0)
	var n := (side.cross(way).normalized() + Vector3.UP).normalized()
	quad(from - side * 0.35, middle - side, middle + side, from + side * 0.35, color, n)
	triangle(middle - side, tip, middle + side, n, n, n, color.darkened(0.08))


## A pencil shadow that falls away from the light, which comes from the upper left.
func shadow(r: float, height: float) -> void:
	var fall := Vector3(1, 0, 1).normalized()
	var across := Vector3(-1, 0, 1).normalized()
	var middle := fall * height * 0.42
	var rim := PackedVector3Array()
	for i in 10:
		var turn := TAU * i / 10.0
		rim.append(middle + fall * cos(turn) * (r * 0.8 + height * 0.42) + across * sin(turn) * r)
	for i in 10:
		triangle(middle, rim[i], rim[(i + 1) % 10], Vector3.UP, Vector3.UP, Vector3.UP, Color(0, 0, 0, 0))
