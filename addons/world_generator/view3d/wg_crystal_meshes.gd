@tool
class_name WGCrystalMeshes
extends RefCounted
## Wild bogarite as it grows out of the ground: sharp six-sided spires, and the light that falls through them.
## A spire is cut out of flat sides. The shader gets the same sides, so it can look through to the back of the spire.
## It stands on the origin, is one unit tall and about one unit from the middle to its sides.

## Six sides, six cuts that meet in the tip, and the foot. See crystal.gdshader.
const SIDES := 13
const TIP := Vector3(0.10, 1.0, -0.06)
## Every side of a grown crystal is a little different: turn in degrees, distance from the middle, and slope of its cut.
const GROWN: Array[Vector3] = [Vector3(4, 0.92, 2.3), Vector3(-5, 0.84, 2.9), Vector3(6, 0.95, 2.1), Vector3(-3, 0.88, 2.6),
	Vector3(7, 0.80, 3.1), Vector3(-6, 0.93, 2.4)]
## How much narrower a spire is at the top.
const TAPER := 0.14

## Spires of a cluster, against the size of the cluster: foot, thickness, height, and how far and which way they lean in
## degrees. Home crystals have the first three.
const CLUSTER: Array[Dictionary] = [
	{"foot": Vector2(0, -0.1), "wide": 1.25, "tall": 5.3, "lean": 2.0, "way": 20.0},
	{"foot": Vector2(-1.35, 0.35), "wide": 0.46, "tall": 2.5, "lean": 36.0, "way": 172.0},
	{"foot": Vector2(1.45, 0.45), "wide": 0.56, "tall": 2.7, "lean": 10.0, "way": 20.0},
	{"foot": Vector2(-0.95, -1.15), "wide": 0.52, "tall": 3.3, "lean": 17.0, "way": 235.0},
	{"foot": Vector2(0.45, 1.45), "wide": 0.40, "tall": 1.7, "lean": 27.0, "way": 75.0},
	{"foot": Vector2(1.15, -1.2), "wide": 0.46, "tall": 2.9, "lean": 24.0, "way": 310.0},
	{"foot": Vector2(-0.75, 1.35), "wide": 0.34, "tall": 1.5, "lean": 31.0, "way": 120.0},
]
## Under a tower they are mined down to this height, so they fit below its pipe.
const MINED := 2.3

## The way sunlight travels, which comes from the upper left everywhere in the game.
const SUNWAY := Vector3(1.0, -1.25, 1.0)
const GOLD := Color("#ffd27a")
const VIOLET := Color("#9a55ff")
const ROSE := Color("#ff5fae")


## The sides as (x, y, z, d). A place p is inside where dot(side.xyz, p) <= d for all of them.
static func sides() -> PackedVector4Array:
	var out := PackedVector4Array()
	for i in 6:
		var turn := deg_to_rad(i * 60.0 + GROWN[i].x)
		out.append(Vector4(cos(turn), TAPER, sin(turn), GROWN[i].y))
	for i in 6:
		var turn := deg_to_rad(i * 60.0 + GROWN[i].x)
		var n := Vector3(cos(turn), GROWN[i].z, sin(turn))
		out.append(Vector4(n.x, n.y, n.z, n.dot(TIP)))
	out.append(Vector4(0, -1, 0, 0))
	return out


## The spire itself, without its foot, which is in the ground.
static func spire() -> ArrayMesh:
	var m := WGPropMeshes.new()
	var all := sides()
	for i in SIDES - 1:
		var n := Vector3(all[i].x, all[i].y, all[i].z)
		var face := _cut(all, i)
		for k in range(1, face.size() - 1):
			var a := face[0]
			var b := face[k]
			var c := face[k + 1]
			if (c - a).cross(b - a).length() < 0.00001:
				continue
			if (c - a).cross(b - a).dot(n) < 0.0:
				var swap := b
				b = c
				c = swap
			m.triangle(a, b, c, n.normalized(), n.normalized(), n.normalized(), Color.WHITE)
	return m.mesh()


## One side: a large sheet, cut by all the others.
static func _cut(all: PackedVector4Array, side: int) -> PackedVector3Array:
	var n := Vector3(all[side].x, all[side].y, all[side].z)
	var middle := n * all[side].w / n.length_squared()
	var u := n.cross(Vector3.UP).normalized() * 9.0
	var v := n.cross(u).normalized() * 9.0
	var face := PackedVector3Array([middle - u - v, middle + u - v, middle + u + v, middle - u + v])
	for i in all.size():
		if i == side:
			continue
		var by := Vector3(all[i].x, all[i].y, all[i].z)
		var left := PackedVector3Array()
		for k in face.size():
			var a := face[k]
			var b := face[(k + 1) % face.size()]
			var in_a := all[i].w - by.dot(a)
			var in_b := all[i].w - by.dot(b)
			if in_a >= -0.00001:
				left.append(a)
			if (in_a > 0.00001 and in_b < -0.00001) or (in_a < -0.00001 and in_b > 0.00001):
				left.append(a.lerp(b, in_a / (in_a - in_b)))
		face = left
	return face


## Where a spire of a cluster stands and how it leans.
static func placed(which: int, size: float, turn: float, mined: bool) -> Transform3D:
	var s := CLUSTER[which]
	var tall: float = minf(s.tall, MINED) if mined else s.tall
	var wide: float = minf(s.wide, 0.95) if mined else s.wide
	var way := deg_to_rad(s.way)
	var tilt := Basis(Vector3(sin(way), 0, -cos(way)), deg_to_rad(s.lean))
	var basis := Basis(Vector3.UP, turn) * tilt * Basis(Vector3.UP, which * 0.9).scaled_local(Vector3(wide, tall, wide) * size)
	return Transform3D(basis, Vector3(s.foot.x, 0.1, s.foot.y).rotated(Vector3.UP, turn) * size)


## The light: rays that arrive, rays that leave in three colours, the patch they draw on the ground, and a star on the
## tip. Lengths are against the size of the cluster. UV2.x says which of them a point belongs to, see crystal_light.gdshader.
static func light() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var at := PackedVector3Array()
	var along := PackedVector3Array()
	var uv := PackedVector2Array()
	var kind := PackedVector2Array()
	var tint := PackedColorArray()
	var ray := func(from: Vector3, to: Vector3, wide_from: float, wide_to: float, what: float, color: Color) -> void:
		for corner: Vector2 in [Vector2(0, -1), Vector2(1, -1), Vector2(1, 1), Vector2(0, -1), Vector2(1, 1), Vector2(0, 1)]:
			at.append(from.lerp(to, corner.x))
			along.append((to - from).normalized())
			uv.append(corner)
			kind.append(Vector2(what, lerpf(wide_from, wide_to, corner.x)))
			tint.append(color)
	for from: Vector3 in [Vector3(-0.35, 4.35, -0.2), Vector3(-0.8, 2.9, 0.1)]:
		ray.call(from - SUNWAY * 2.6, from, 0.20, 0.30, 0.0, GOLD)
	for i in 3:
		var from: Vector3 = [Vector3(0.45, 4.0, 0.2), Vector3(0.6, 3.3, 0.25), Vector3(0.7, 2.6, 0.3)][i]
		var to := _patch_middle() + SUNWAY.slide(Vector3.UP) * (0.45 - 0.45 * i)
		ray.call(from, to, 0.16, 0.48, 1.0, [ROSE, VIOLET, GOLD][i])
	# The patch, in rings, so it can follow the ground.
	var out := SUNWAY.slide(Vector3.UP).normalized()
	var across := Vector3(-out.z, 0, out.x)
	for r in 3:
		for i in 12:
			for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
				if r == 0 and corner.x == 0.0 and corner.y == 1.0:
					corner.y = 0.0
				var turn := TAU * (i + corner.y) / 12.0
				var p := Vector2(cos(turn), sin(turn)) * (r + corner.x) / 3.0
				at.append(_patch_middle() + out * p.x * 2.3 + across * p.y * 1.35)
				along.append(Vector3.UP)
				uv.append(p)
				kind.append(Vector2(2, 0))
				tint.append(Color.WHITE)
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		at.append(Vector3(0.0, 5.4, 0.0))
		along.append(Vector3.UP)
		uv.append(corner)
		kind.append(Vector2(3, 1.15))
		tint.append(Color("#fff0ff"))
	arrays[Mesh.ARRAY_VERTEX] = at
	arrays[Mesh.ARRAY_NORMAL] = along
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = kind
	arrays[Mesh.ARRAY_COLOR] = tint
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Where the sun throws the light of the upper half of the large spire.
static func _patch_middle() -> Vector3:
	return Vector3(SUNWAY.x, 0, SUNWAY.z) * (3.6 / -SUNWAY.y)
