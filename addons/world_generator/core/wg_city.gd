@tool
class_name WGCity
extends RefCounted
## How a town grows into a city: where the houses, streets, walls and fields around its hearth go. It only
## follows from what the town is already, so nothing here is saved, and the same town gives the same city
## on every computer. Houses are looks. They make room for whatever a player builds, and nobody has to pay.
##
## The habits of a nation's creature decide the layout. All numbers and habits come from "city" and
## "habits" in the roll tables. Measures are in metres from the hearth, places on the map in cells.

const HABITS: PackedStringArray = ["crowd", "herd", "roost", "coil", "canal", "web", "burrow"]
const WALLS: PackedStringArray = ["none", "fence", "palisade", "stone", "star", "great"]
## The wall is moved outwards every time so many houses were added.
const STEP := 24
## Houses are about this wide, and stand at least this far apart.
const HOUSE := 8.5
const APART := 15.0
const SPIRAL := 54.0
const SPOKES := 8
## How wide a street is where a town on land would have a canal.
const SEABED_STREET := 8.0
## Templates place buildings up to this far from the hearth.
const PLOTS_REACH := 300.0
## Directions and metres between the samples of the land, and how far they go. See lay().
const LAY_WAYS := 72
const LAY_STEP := 8.0
const LAY_REACH := 720.0
## See _near_by().
const BLOCK := 60.0
const BLOCK_ROOM := 45.0
## Houses keep off ground steeper than this, and streets and walls off ground steeper than that.
const STEEP := 0.30
const TOO_STEEP := 0.42


## The habit that fits a creature. What its cards did to it counts for more than the body it started with. A
## creature made from a wild animal has the animal's id as its body, and that animal's own body as under.
static func habit_of(body: String, cards: Array, habits: Array, under := "") -> String:
	for h: Dictionary in habits:
		if h.get("cards", []).any(func(c): return cards.has(c)):
			return h.id
	for h: Dictionary in habits:
		if h.get("bodies", []).has(body):
			return h.id
	return habit_of(under, [], habits) if under != "" else "crowd"


## How many houses stand around the hearth, by the most goblins that ever lived there and the age.
static func houses(rules: Dictionary, folk: int, age: int) -> int:
	if rules.is_empty():
		return 0
	var each: Array = rules.houses
	return clampi(roundi((folk - int(rules.from)) * float(each[clampi(age, 0, each.size() - 1)])), 0, int(rules.most))


static func wall_of(rules: Dictionary, folk: int, age: int) -> String:
	if rules.is_empty():
		return "none"
	var i := clampi(age, 0, rules.walls.size() - 1)
	return rules.walls[i] if folk >= int(rules.wall_folk[clampi(age, 0, rules.wall_folk.size() - 1)]) else "none"


## How large the city of a nation is now: { count (houses), most (houses that room is laid out for, so the wall doesn't
## move all the time), wall (what stands around it), fields }.
static func size_of(towns: WGTowns, player: int) -> Dictionary:
	var folk := towns.most_people(player)
	var count := houses(towns.city, folk, towns.age_of(player))
	var fields := 0 if towns.city.is_empty() else ceili(float(folk) / float(towns.city.field_folk)) + towns.age_of(player) * 2
	return {"count": count, "most": 0 if towns.city.is_empty() else mini(ceili(float(count) / STEP) * STEP, int(towns.city.most)),
		"wall": WGDefense.kind_around(towns, player), "fields": fields / 3 * 3}


## About how far the wall of a town is from its hearth, in metres, without laying it all out.
static func wall_reach(towns: WGTowns, player: int) -> float:
	var t := towns.towns[player]
	var m := towns._world.cell_meters()
	var out := 60.0
	for b: Dictionary in t.buildings:
		var far: float = b.at.distance_to(t.buildings[0].at) * m
		if b.get("plot", false) or far < 150.0 and towns.kinds[b.kind].get("plot", "") in ["home", "work"]:
			out = maxf(out, far)
	var some := slots(towns.habit(player), salt_of(towns, player))
	for i in mini(int(size_of(towns, player).most), some.size()):
		out = maxf(out, some[i].at.length())
	return out + 30.0


# --- Layouts -------------------------------------------------------------------------------

## The places thought up so far, by habit and salt. They never change, and thinking them up takes a while.
static var _slots := {}
static var _turn := Mutex.new()


## Places for houses, the best first: { at (metres), turn, size, kind (0 to 2, or 3 for a grand one) }. Only to be read:
## everybody gets the same list.
static func slots(habit: String, salt: int) -> Array[Dictionary]:
	var key := "%s %d" % [habit, salt]
	_turn.lock()
	if not _slots.has(key):
		if _slots.size() > 60:
			_slots.clear()
		var some := _new_slots(habit, salt)
		for s in some:
			s.make_read_only()
		some.make_read_only()
		_slots[key] = some
	var out: Array[Dictionary] = _slots[key]
	_turn.unlock()
	return out


static func _new_slots(habit: String, salt: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	# Always the same list, so a city never moves its houses while it grows.
	var want := 780
	match habit:
		"herd":
			# Farmsteads: five barns around a yard that opens towards the hearth.
			for j in ceili(want / 5.0):
				var yard := yard_at(j, salt)
				var open := (-yard).angle()
				for i in 5:
					var way := Vector2.from_angle(open + PI + (i - 2) * 1.02)
					out.append(_slot(yard + way * 25.0, -way, 1.12, i % 3 if i != 2 else (3 if j % 4 == 0 else 1)))
		"roost":
			# Flocks of towers. The tallest are the oldest and stand in the middle.
			for j in ceili(want / 4.0):
				var flock := Vector2.from_angle(j * 2.39996 + _roll(salt, 1) * TAU) * 24.0 * sqrt(j + 7.0)
				for i in 4:
					var way := Vector2.from_angle(TAU * i / 4.0 + j)
					out.append(_slot(flock + way * 11.5, way, lerpf(1.35, 0.8, minf(flock.length() / 230.0, 1.0)) * (0.9 + 0.2 * _roll(salt, 2, j * 4 + i)), 3 if i == 0 and j % 5 == 0 else i % 3))
		"coil":
			var turn := 0.0
			while out.size() < want:
				var r := 58.0 + SPIRAL * turn / TAU
				var way := Vector2.from_angle(turn + _roll(salt, 1) * TAU)
				for side: float in [-1.0, 1.0]:
					out.append(_slot(way * (r + side * 13.5), way * -side, 1.0, 3 if out.size() % 29 == 7 else out.size() / 2 % 3))
				turn += 17.0 / r
		"canal":
			for k in 9:
				var r := 62.0 + 58.0 * k
				for side: float in [-1.0, 1.0]:
					var n := int(TAU * (r + side * 15.0) / 17.0)
					for i in n:
						var a := TAU * i / n
						if absf(sin(a * 2.0 + _roll(salt, 1) * TAU)) * r * 0.5 < 14.0:
							continue
						var way := Vector2.from_angle(a)
						out.append(_slot(way * (r + side * 15.0), way * -side, 1.0, 3 if i % 23 == 4 else (i + k) % 3))
		"web":
			var wedge := TAU / SPOKES
			for k in 11:
				for row in 2:
					var r := 54.0 + 44.0 * k + (12.0 if row == 0 else 31.0)
					for s in SPOKES:
						var out_way := Vector2.from_angle((s + 0.5) * wedge + _roll(salt, 1) * TAU)
						var along := out_way.orthogonal()
						var half := r * tan(wedge * 0.5) - 13.0
						var n := maxi(int(half * 2.0 / 17.0), 0)
						for i in n + 1:
							var x := lerpf(-half, half, (i + 0.5) / (n + 1.0))
							out.append(_slot(out_way * r + along * x, -out_way if row == 0 else out_way, 1.0, 3 if (i == n / 2 and s % 4 == 0 and row == 0) else (i + s) % 3))
		"burrow":
			for lane in lanes(salt, want * 9.0):
				var gone := 0.0
				for i in lane.size() - 1:
					var way: Vector2 = (lane[i + 1] - lane[i]).normalized()
					for side: float in [-1.0, 1.0]:
						var off := way.orthogonal() * side
						out.append(_slot(lane[i] + off * (13.0 + 3.0 * _roll(salt, 3, out.size())), -off, 0.85 + 0.4 * _roll(salt, 4, out.size()), 3 if out.size() % 27 == 5 else out.size() % 3))
					gone += 17.0
		_:
			# Rings around the square, bent like anything that was never planned.
			for k in 22:
				var base := 57.0 + (k / 2) * 45.0 + (k % 2) * 17.0
				var n := int(TAU * base / 17.0)
				for i in n:
					var a := TAU * (i + 0.5 * (k % 2)) / n
					var r := base * _bend(salt, a)
					var near := INF
					for s in 7:
						near = minf(near, absf(angle_difference(a, _lane_angle(salt, s, r))) * r)
					if near < 12.0:
						continue
					var way := Vector2.from_angle(a)
					out.append(_slot(way * r, -way if k % 2 == 0 else way, 0.92 + 0.16 * _roll(salt, 2, k * 200 + i), 3 if (i + k * 5) % 31 == 9 else int(_roll(salt, 3, k * 200 + i) * 3.0)))
	if habit != "herd":
		for s in out:
			s.far = s.at.length() + 9.0 * _roll(salt, 5, int(s.at.x * 3.0), int(s.at.y * 3.0))
		out.sort_custom(func(a, b): return a.far < b.far)
	return out


static func _slot(at: Vector2, door: Vector2, size: float, kind: int) -> Dictionary:
	return {"at": at, "turn": atan2(-door.x, door.y), "size": size, "kind": kind, "far": at.length()}


## The middle of a farmstead's yard.
static func yard_at(j: int, salt: int) -> Vector2:
	return Vector2.from_angle(j * 2.39996 + _roll(salt, 1) * TAU) * 43.0 * sqrt(j + 4.6)


static func _bend(salt: int, a: float) -> float:
	return 1.0 + 0.07 * sin(a * 2.0 + _roll(salt, 6) * TAU) + 0.045 * sin(a * 3.0 + _roll(salt, 7) * TAU)


static func _lane_angle(salt: int, s: int, r: float) -> float:
	return TAU * (s + 0.35 * _roll(salt, 8, s)) / 7.0 + 0.22 * sin(r / 75.0 + s * 1.7)


## The crooked, forking lanes of a burrow, the first ones first.
static func lanes(salt: int, long: float) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var open: Array = []
	for i in 5:
		var a := TAU * (i + 0.5 * _roll(salt, 9, i)) / 5.0
		open.append([Vector2.from_angle(a) * 40.0, a, 0])
	var made := 0.0
	while not open.is_empty() and made < long:
		var from: Array = open.pop_front()
		var line := PackedVector2Array([from[0]])
		var a: float = from[1]
		for i in 7:
			a += (_roll(salt, 10, out.size(), i) - 0.5) * 0.85
			# They lean away from the hearth, more or less.
			a = lerp_angle(a, line[-1].angle(), 0.16)
			line.append(line[-1] + Vector2.from_angle(a) * 17.0)
			made += 17.0
			if i == 3 or i == 6:
				var side := 1.0 if _roll(salt, 11, out.size(), i) < 0.5 else -1.0
				if from[2] < 7:
					open.append([line[-1], a + side * 1.15, from[2] + 1])
		if from[2] < 7:
			open.append([line[-1], a, from[2] + 1])
		out.append(line)
	return out


## The streets of a city that reaches out so far: { line (metres), wide, kind ("street" or "canal"), gate }.
## Streets with gate leave the city.
static func streets(habit: String, salt: int, reach: float, yards := 0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var spin := _roll(salt, 1) * TAU
	match habit:
		"herd":
			for i in 4:
				out.append(_ray(spin + TAU * i / 4.0, 32.0, reach + 46.0, 11.0, true))
			for j in yards:
				var at := yard_at(j, salt)
				# To the yard before it that lies closest, or to the hearth.
				var to := at.normalized() * 34.0
				for k in j:
					var other := yard_at(k, salt)
					if other.length() < at.length() and at.distance_to(other) < at.distance_to(to):
						to = other
				out.append({"line": _split(at, to), "wide": 8.0, "kind": "street", "gate": false})
		"roost":
			for i in 5:
				var line := PackedVector2Array()
				var r := 32.0
				while r < reach + 46.0:
					line.append(Vector2.from_angle(spin + TAU * i / 5.0 + r / 210.0) * r)
					r += 12.0
				out.append({"line": line, "wide": 5.0, "kind": "street", "gate": true})
		"coil":
			var line := PackedVector2Array([Vector2.from_angle(spin) * 32.0, Vector2.from_angle(spin) * 45.0])
			var turn := 0.0
			while 58.0 + SPIRAL * turn / TAU < reach - 8.0:
				var r := 58.0 + SPIRAL * turn / TAU
				line.append(Vector2.from_angle(spin + turn) * r)
				turn += 12.0 / r
			for i in 5:
				line.append(line[-1] + line[-1].normalized() * 13.0)
			out.append({"line": line, "wide": 9.0, "kind": "street", "gate": true})
		"canal":
			var k := 0
			while 62.0 + 58.0 * k < reach:
				out.append({"line": _ring(62.0 + 58.0 * k, func(_a): return 1.0), "wide": 13.0, "kind": "canal", "gate": false})
				k += 1
			for i in 4:
				out.append(_ray((PI * i - spin) * 0.5, 34.0, reach + 60.0, 13.0, true, "canal"))
		"web":
			for i in SPOKES:
				out.append(_ray(spin + TAU * i / SPOKES, 32.0, reach + (46.0 if i % 2 == 0 else -4.0), 6.5, i % 2 == 0))
			var k := 0
			while 54.0 + 44.0 * k < reach - 14.0:
				for i in SPOKES:
					var r := (54.0 + 44.0 * k) / cos(PI / SPOKES)
					out.append({"line": _split(Vector2.from_angle(spin + TAU * i / SPOKES) * r, Vector2.from_angle(spin + TAU * (i + 1) / SPOKES) * r), "wide": 5.0, "kind": "street", "gate": false})
				k += 1
		"burrow":
			for lane in lanes(salt, 9000.0):
				if lane[0].length() < reach - 10.0:
					var line := PackedVector2Array()
					for p in lane:
						if p.length() < reach:
							line.append(p)
					if line.size() > 1:
						out.append({"line": line, "wide": 5.5, "kind": "street", "gate": false})
			for i in 3:
				var root: Vector2 = lanes(salt, 1.0)[0][0].rotated(TAU * i / 3.0)
				out.append(_ray(root.angle(), 32.0, reach + 46.0, 6.0, true))
		_:
			for s in 7:
				var line := PackedVector2Array()
				var r := 32.0
				var end := reach + (46.0 if s % 2 == 0 else -14.0)
				while r < end:
					line.append(Vector2.from_angle(_lane_angle(salt, s, r)) * r)
					r += 12.0
				out.append({"line": line, "wide": 7.0, "kind": "street", "gate": s % 2 == 0})
			var k := 0
			while 57.0 + 45.0 * k - 14.0 < reach - 16.0:
				out.append({"line": _ring(57.0 + 45.0 * k - 14.0, func(a): return _bend(salt, a)), "wide": 6.0, "kind": "street", "gate": false})
				k += 1
	return out


static func _ray(a: float, from: float, to: float, wide: float, gate: bool, kind := "street") -> Dictionary:
	return {"line": _split(Vector2.from_angle(a) * from, Vector2.from_angle(a) * maxf(to, from + 1.0)), "wide": wide, "kind": kind, "gate": gate}


static func _split(from: Vector2, to: Vector2, long := 12.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := maxi(ceili(from.distance_to(to) / long), 1)
	for i in n + 1:
		out.append(from.lerp(to, float(i) / n))
	return out


static func _ring(r: float, bend: Callable) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := maxi(int(TAU * r / 12.0), 8)
	for i in n + 1:
		var a := TAU * (i % n) / n
		out.append(Vector2.from_angle(a) * r * bend.call(a))
	return out


# --- Templates -----------------------------------------------------------------------------

## Where the buildings of a town belong so that they fit the streets it will have one day, the nearest to the
## hearth first: { at (metres), turn, role }. Homes and work stand along the streets and face them, each habit in
## its own order. The places with the role "edge" lie along the roads out of the town.
static func plots(habit: String, salt: int) -> Array[Dictionary]:
	var some: Array = []
	var spin := _roll(salt, 1) * TAU
	var lines := streets(habit, salt, PLOTS_REACH + 40.0)
	match habit:
		"herd":
			# A building has a farmyard to itself.
			for j in 60:
				some.append([yard_at(j, salt), j % 3 == 1])
		"roost":
			for j in 200:
				some.append([Vector2.from_angle(j * 2.39996 + spin) * 24.0 * sqrt(j + 7.0), j % 4 == 3])
		"coil":
			# Two homes and a workshop, over and over, between the windings of the street.
			var turn := 0.0
			while 58.0 + SPIRAL * (turn / TAU + 0.5) < PLOTS_REACH:
				var r := 58.0 + SPIRAL * (turn / TAU + 0.5)
				some.append([Vector2.from_angle(turn + spin) * r, some.size() % 3 == 2])
				turn += 46.0 / r
		"canal":
			# Work stands beside the crossings, where the boats stop.
			for k in 5:
				var r := 91.0 + 58.0 * k
				for q in 4:
					var from := (PI * q - spin) * 0.5
					var n := int((r * PI * 0.5 - 13.0) / 45.0)
					var edge := 6.5 / r
					for i in n:
						some.append([Vector2.from_angle(from + lerpf(edge, PI * 0.5 - edge, (i + 0.5) / n)) * r, i == 0])
		"web":
			# Homes and work take turns, wedge by wedge.
			for k in 6:
				var r := 76.0 + 44.0 * k
				for s in SPOKES:
					var way := Vector2.from_angle(spin + (s + 0.5) * TAU / SPOKES)
					var half := r * tan(PI / SPOKES) - 24.5
					var n := int(half * 2.0 / 45.0) + 1
					for i in n:
						some.append([way * r + way.orthogonal() * (lerpf(-half, half, float(i) / (n - 1)) if n > 1 else 0.0), k > 0 and (s + k) % 2 == 0])
		"burrow":
			# Homes along the lanes, work where they fork.
			for lane in lanes(salt, 3000.0):
				for i: int in [1, 3, 5]:
					var off := (lane[i + 1] - lane[i - 1]).normalized().orthogonal() * 23.0
					some.append([lane[i] + off, false])
					some.append([lane[i] - off, i == 3])
		_:
			# Homes around the square, work in the ring behind them, then homes again.
			for k in 6:
				var r := 65.5 + 45.0 * k
				for s in 7:
					var from := _lane_angle(salt, s, r)
					var wide := fposmod(_lane_angle(salt, s + 1, r) - from, TAU) if s < 6 else fposmod(_lane_angle(salt, 0, r) - from, TAU)
					var n := int((wide * r - 7.0) / 44.0)
					var edge := 3.5 / r
					for i in n:
						var a := from + lerpf(edge, wide - edge, (i + 0.5) / n)
						some.append([Vector2.from_angle(a) * r * _bend(salt, a), k % 2 == 1])
	some.sort_custom(func(a, b): return a[0].length_squared() < b[0].length_squared())
	var out: Array[Dictionary] = []
	for s: Array in some:
		var at: Vector2 = s[0]
		if at.length() > PLOTS_REACH or at.length() < 56.0:
			continue
		if out.any(func(p): return p.at.distance_to(at) < 44.0):
			continue
		var least := INF
		var door := -at
		for l in lines:
			for i in l.line.size() - 1:
				if absf(l.line[i].length() - at.length()) > 70.0:
					continue
				var near := Geometry2D.get_closest_point_to_segment(at, l.line[i], l.line[i + 1])
				var far: float = near.distance_to(at) - l.wide * 0.5
				if far < least:
					least = far
					door = near - at
		if least < 18.5:
			continue
		if habit == "herd":
			door = -at
		door = door.normalized()
		out.append({"at": at, "turn": atan2(-door.x, door.y), "role": "work" if s[1] else "home"})
	for far: float in [255.0, 480.0]:
		for l in streets(habit, salt, far):
			if l.gate:
				var end: Vector2 = l.line[-1]
				var side: Vector2 = (end - l.line[-2]).normalized().orthogonal()
				out.append({"at": end + side * (l.wide * 0.5 + 14.0), "turn": 0.0, "role": "edge"})
	return out


# --- Bending to the land -------------------------------------------------------------------

## How the ground around a hearth pulls a plan out of shape, or {} where there is nothing to bend to. Every
## layout is thought up on a flat table. On the ground, steep land counts for more metres than it has, so rings draw
## in where a hill begins. Roads lean away from slopes, and the last ring runs along the shore or the foot of a
## cliff: { far, lean } hold the true distance and the turn for each direction and distance, INF where nothing goes.
static func lay(towns: WGTowns, player: int) -> Dictionary:
	var world := towns._world
	var t := towns.towns[player]
	var m := world.cell_meters()
	var home: Vector2 = t.buildings[0].at
	var steps := int(LAY_REACH / LAY_STEP)
	# What lies in every direction.
	var steep := PackedFloat32Array()
	steep.resize(LAY_WAYS * steps)
	var good := PackedByteArray()
	good.resize(LAY_WAYS * steps)
	for a in LAY_WAYS:
		var way := Vector2.from_angle(TAU * a / LAY_WAYS) * LAY_STEP / m
		for k in steps:
			var cell := home + way * k
			good[a * steps + k] = int(towns._stands(t.home, cell))
			steep[a * steps + k] = grade(world, t.home, cell)
	var lean := PackedFloat32Array()
	lean.resize(LAY_WAYS * steps)
	for a in LAY_WAYS:
		var turned := 0.0
		for k in range(4, steps):
			var before := 0.0
			var after := 0.0
			for off in range(1, 5):
				before += _hard(steep, good, posmod(a - off, LAY_WAYS) * steps + k)
				after += _hard(steep, good, (a + off) % LAY_WAYS * steps + k)
			turned = clampf(turned + (before - after) * 0.013, -0.34, 0.34)
			lean[a * steps + k] = turned
	lean = _even(lean, steps)
	var far := PackedFloat32Array()
	far.resize(LAY_WAYS * steps)
	far.fill(INF)
	for a in LAY_WAYS:
		var gone := 0.0
		var next := 0
		var shore := -1.0
		var blocked := 0
		for k in steps:
			var i := a * steps + k
			# A brook is stepped over. A lake, the sea or a wall of rock is the end.
			if good[i]:
				blocked = 0
			else:
				blocked += 1
				if blocked * LAY_STEP > 56.0:
					shore = (k - blocked) * LAY_STEP - 9.0
					break
			while next * LAY_STEP <= gone and next < steps:
				far[a * steps + next] = k * LAY_STEP
				next += 1
			gone += LAY_STEP * (1.0 + 2.2 * clampf(steep[i] - 0.10, 0.0, 0.5))
		if shore >= 0.0:
			for j in steps:
				var now := a * steps + j
				if far[now] > shore:
					# The next street or two that would lie in the water run beside it instead.
					far[now] = shore if j * LAY_STEP < gone + 26.0 and shore > 50.0 else INF
	far = _even(far, steps)
	return {"home": home, "steps": steps, "far": far, "lean": lean, "salt": salt_of(towns, player)}


static func _hard(steep: PackedFloat32Array, good: PackedByteArray, i: int) -> float:
	return minf(steep[i], 0.8) if good[i] else 0.8


## Neighbouring directions agree with each other, so that lines stay lines.
static func _even(values: PackedFloat32Array, steps: int) -> PackedFloat32Array:
	for turn in 3:
		var out := values.duplicate()
		for a in LAY_WAYS:
			for k in steps:
				var i := a * steps + k
				var one := values[posmod(a - 1, LAY_WAYS) * steps + k]
				var two := values[(a + 1) % LAY_WAYS * steps + k]
				if values[i] != INF:
					out[i] = (values[i] * 2.0 + (one if one != INF else values[i]) + (two if two != INF else values[i])) * 0.25
		values = out
	return values


## How steep the ground is, as metres up for each metre along. Caves count as flat.
static func grade(world: WGWorld, home: String, cell: Vector2) -> float:
	if WGWorld.layer_of(home) >= 0:
		return 0.0
	var n := world.size
	var c := Vector2i(cell.floor()).clampi(1, n - 2)
	var i := c.y * n + c.x
	var h := world.height
	return Vector2(h[i + 1] - h[i - 1], h[i + n] - h[i - n]).length() / (2.0 * world.cell_meters())


## Where a place of the plan ends up on the ground, in metres from the hearth, with how far it turned in z. x is INF
## where the plan has no room.
static func bend(land: Dictionary, at: Vector2) -> Vector3:
	if land.is_empty():
		return Vector3(at.x, at.y, 0.0)
	var steps: int = land.steps
	var r := at.length()
	var x := fposmod(at.angle(), TAU) / TAU * LAY_WAYS
	var y := r / LAY_STEP
	if y >= steps - 1.001:
		return Vector3(INF, INF, 0.0)
	var a := int(x) % LAY_WAYS * steps + int(y)
	var b := (int(x) + 1) % LAY_WAYS * steps + int(y)
	var far: PackedFloat32Array = land.far
	var lean: PackedFloat32Array = land.lean
	if far[a] == INF or far[b] == INF or far[a + 1] == INF or far[b + 1] == INF:
		return Vector3(INF, INF, 0.0)
	var fx := x - int(x)
	var fy := y - int(y)
	var long := lerpf(lerpf(far[a], far[a + 1], fy), lerpf(far[b], far[b + 1], fy), fx)
	var turn := lerpf(lerpf(lean[a], lean[a + 1], fy), lerpf(lean[b], lean[b + 1], fy), fx)
	var out := Vector2.from_angle(at.angle() + turn) * long
	# Nobody had a ruler.
	var loose := smoothstep(36.0, 80.0, long) * 4.5
	var s := float(int(land.salt) % 1000)
	out += Vector2(sin(at.y / 31.0 + s) + 0.6 * sin(at.x / 17.0 + s * 1.7), sin(at.x / 29.0 + s * 2.3) + 0.6 * sin(at.y / 19.0 + s * 0.7)) * loose * 0.6
	return Vector3(out.x, out.y, turn)


## Streets bent to the land, in as many pieces as it leaves of them.
static func _bent(land: Dictionary, some: Array[Dictionary]) -> Array[Dictionary]:
	if land.is_empty():
		return some
	var out: Array[Dictionary] = []
	for s in some:
		var line := PackedVector2Array()
		for p: Vector2 in s.line:
			var to := bend(land, p)
			if to.x != INF and (line.is_empty() or line[-1].distance_to(Vector2(to.x, to.y)) < 48.0):
				if line.is_empty() or line[-1].distance_to(Vector2(to.x, to.y)) > 2.0:
					line.append(Vector2(to.x, to.y))
				continue
			if line.size() > 1:
				out.append(s.merged({"line": line}, true))
			line = PackedVector2Array()
		if line.size() > 1:
			out.append(s.merged({"line": line}, true))
	return out


static func salt_of(towns: WGTowns, player: int) -> int:
	return WGHash.combine(player, 9301, towns._world.final_seed)


## The streets a town will have one day, as far as they are on good ground, as lines in cells.
static func sketch(towns: WGTowns, player: int, reach: float) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var habit := towns.habit(player)
	var salt := salt_of(towns, player)
	var yards := 0
	while habit == "herd" and yard_at(yards, salt).length() < reach:
		yards += 1
	for s in _on_ground(towns, player, _bent(towns.lay(player), streets(habit, salt, maxf(reach - 40.0, 40.0), yards))):
		out.append(s.line)
	return out


## Streets in stretches that stand on good ground, with their lines in cells.
static func _on_ground(towns: WGTowns, player: int, some: Array[Dictionary], near_by := {}) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var t := towns.towns[player]
	var home: Vector2 = t.buildings[0].at
	var m := towns._world.cell_meters()
	for s in some:
		var kind: String = s.kind
		var wide: float = s.wide
		if kind == "canal" and t.home == "sea":
			# Nobody digs a canal at the bottom of the sea.
			kind = "street"
			wide = SEABED_STREET
		var line := PackedVector2Array()
		for p: Vector2 in s.line:
			var cell := home + p / m
			if towns._stands(t.home, cell) and grade(towns._world, t.home, cell) < TOO_STEEP and not _in_building(towns, cell, 1.0, near_by):
				line.append(cell)
				continue
			if line.size() > 1:
				out.append({"line": line, "wide": wide, "kind": kind})
			line = PackedVector2Array()
		if line.size() > 1:
			out.append({"line": line, "wide": wide, "kind": kind})
	return out


## The line of the wall around some houses, as a closed ring of corners. With bastions, it pushes out sharp
## points between which nobody can hide, like the walls of Ghent and Nicosia.
static func outline(habit: String, salt: int, houses_at: PackedVector2Array, bastions: bool) -> PackedVector2Array:
	var corners: int = {"web": SPOKES, "herd": 16, "roost": 10, "burrow": 18}.get(habit, 20)
	var spin := _roll(salt, 1) * TAU
	var least := 66.0
	var far := PackedFloat32Array()
	far.resize(corners)
	far.fill(least)
	var most := least
	for at in houses_at:
		most = maxf(most, at.length())
	for at in houses_at:
		for i in corners:
			var off := absf(angle_difference(at.angle(), spin + TAU * i / corners))
			var span := TAU / corners
			if off < span * 1.25:
				# A flat side cuts the corner, so it has to stand further out.
				far[i] = maxf(far[i], (at.length() + 19.0) / cos(span * 0.5))
	# No deep dents.
	for turn in 2:
		var smooth := far.duplicate()
		for i in corners:
			smooth[i] = maxf(far[i], (far[posmod(i - 1, corners)] + far[(i + 1) % corners]) * 0.5 - 6.0)
		far = smooth
	var line := PackedVector2Array()
	for i in corners:
		line.append(Vector2.from_angle(spin + TAU * i / corners) * far[i])
	if not bastions:
		return line
	var out := PackedVector2Array()
	var every := 1 if corners <= 10 else 2
	for i in corners:
		var at := line[i]
		if i % every:
			out.append(at)
			continue
		var before := (line[posmod(i - 1, corners)] - at).normalized()
		var after := (line[(i + 1) % corners] - at).normalized()
		var way := at.normalized()
		out.append(at + before * 22.0)
		out.append(at + before * 19.0 + way * 17.0)
		out.append(at + way * 38.0)
		out.append(at + after * 19.0 + way * 17.0)
		out.append(at + after * 22.0)
	return out


## What a nation that builds by itself thinks of a place, in metres it would walk further for it.
static func likes(habit: String, world: WGWorld, home: Vector2, cell: Vector2) -> float:
	var off := (cell - home) * world.cell_meters()
	var here := Vector2i(cell.floor())
	match habit:
		"herd":
			return minf(off.length(), 170.0) * 1.7
		"roost":
			var i := world.index(here.clampi(0, world.size - 1))
			var j := world.index(Vector2i(home.floor()).clampi(0, world.size - 1))
			return clampf((world.height[i] - world.height[j]) * 3.0, -90.0, 90.0)
		"coil":
			var on := fposmod(off.length() - 58.0 - SPIRAL * off.angle() / TAU, SPIRAL)
			return -minf(on, SPIRAL - on) * 2.0
		"web":
			return 45.0 * cos(off.angle() * SPOKES)
		"canal", "burrow":
			for y in range(-3, 4):
				for x in range(-3, 4):
					var c := here + Vector2i(x, y)
					if c.x < 0 or c.y < 0 or c.x >= world.size or c.y >= world.size:
						continue
					var k := world.index(c)
					if (world.water[k] != WGWorld.Water.NONE) if habit == "canal" else (world.cliff[k] != 0):
						return 80.0
	return 0.0


# --- On the map ----------------------------------------------------------------------------

## The city of a nation as it can stand on the ground, for so many houses at most: { houses, streets, wall,
## gates, fields, ring }. Houses are { at (cell), turn, size, kind }, in the order in which they are put up.
## A street is { line (cells), wide, kind }, wall is a list of [from, to, corner], a gate is { at, turn, wide }, and a
## field is { at, turn, kind, wide, deep }. line is the ring of the wall in metres from the hearth, and ring its
## pieces without gaps as [from, to, gate], for battles.
static func plan(towns: WGTowns, player: int, count: int, wall: String, fields: int) -> Dictionary:
	var t := towns.towns[player]
	var habit := towns.habit(player)
	var world := towns._world
	var m := world.cell_meters()
	var home: Vector2 = t.buildings[0].at
	var salt := salt_of(towns, player)
	var near_by := _near_by(towns)
	var ways: Array[PackedVector2Array] = []
	for line in towns.supply_lines(player):
		ways.append(line.path)
	var out := {"habit": habit, "houses": [], "streets": [], "wall": [], "gates": [], "fields": [], "yards": [], "reach": 0.0, "ring": [], "line": PackedVector2Array()}
	# Buildings that follow the template belong to the city: streets lead to them, and the wall goes around them.
	var at_all := PackedVector2Array()
	for b: Dictionary in t.buildings:
		if b.get("plot", false) and b.done >= 1.0:
			at_all.append((b.at - home) * m)
			out.reach = maxf(out.reach, at_all[-1].length())
	var own := at_all.duplicate()
	if count <= 0 and own.is_empty() and wall == "none":
		return out
	# A wall that somebody paid for goes all the way around.
	var whole: bool = wall != "none" and WGDefense.level_of(towns, player) > 0
	if whole:
		for b: Dictionary in t.buildings:
			if (b.at - home).length() * m < 150.0 and towns.kinds[b.kind].get("plot", "") in ["home", "work"]:
				at_all.append((b.at - home) * m)
	# Houses.
	var taken := {}
	var land := towns.lay(player)
	for s in slots(habit, salt):
		if out.houses.size() >= count:
			break
		var to := bend(land, s.at)
		if to.x == INF:
			continue
		var at := Vector2(to.x, to.y)
		var key := Vector2i((at / APART).floor())
		var near := false
		for y in range(-1, 2):
			for x in range(-1, 2):
				for p: Vector2 in taken.get(key + Vector2i(x, y), []):
					near = near or p.distance_to(at) < APART
		if near:
			continue
		var cell: Vector2 = home + at / m
		if grade(world, t.home, cell) > STEEP or not _free(towns, t, ways, cell, HOUSE * s.size, true, near_by):
			continue
		if not taken.has(key):
			taken[key] = []
		taken[key].append(at)
		at_all.append(at)
		out.houses.append({"at": cell, "turn": s.turn + to.z, "size": s.size, "kind": s.kind})
		out.reach = maxf(out.reach, at.length())
	var reach: float = out.reach + 20.0
	# Streets, in stretches that stand on good ground.
	var yards := 0
	if habit == "herd":
		while yard_at(yards, salt).length() < out.reach:
			var to := bend(land, yard_at(yards, salt))
			var at := Vector2(to.x, to.y)
			if to.x != INF and _free(towns, t, ways, home + at / m, 15.0, false, near_by):
				out.yards.append({"at": home + at / m, "turn": atan2(at.x, -at.y)})
			yards += 1
	var plans := _bent(land, streets(habit, salt, reach, yards))
	if count <= 0 and not whole:
		# No city yet. Only the bits of street that somebody needs.
		var some: Array[Dictionary] = []
		for s in plans:
			var line := PackedVector2Array()
			for p: Vector2 in s.line:
				var used := false
				for at in own:
					used = used or p.distance_to(at) < 42.0 or (s.gate and Geometry2D.get_closest_point_to_segment(p, Vector2.ZERO, at).distance_to(p) < 24.0)
				if used:
					line.append(p)
					continue
				if line.size() > 1:
					some.append({"line": line, "wide": s.wide, "kind": s.kind})
				line = PackedVector2Array()
			if line.size() > 1:
				some.append({"line": line, "wide": s.wide, "kind": s.kind})
		out.streets.assign(_on_ground(towns, player, some, near_by))
		return out
	if count > 0:
		out.streets.assign(_on_ground(towns, player, plans, near_by))
	# The wall, with gates where streets and supply lines pass.
	if wall != "none":
		var corners := outline(habit, salt, at_all, wall == "star")
		var roads: Array = plans.filter(func(s): return s.gate).map(func(s): return [s.line, s.wide])
		for w in ways:
			var line := PackedVector2Array()
			for p in w:
				line.append((p - home) * m)
			roads.append([line, 7.0])
		out.line = corners
		for i in corners.size():
			var a := corners[i]
			var b := corners[(i + 1) % corners.size()]
			var cuts: Array = [[0.0, 0.0], [1.0, 0.0]]
			for r in roads:
				for k in r[0].size() - 1:
					var hit: Variant = Geometry2D.segment_intersects_segment(a, b, r[0][k], r[0][k + 1])
					if hit == null:
						continue
					var half: float = r[1] * 0.5 + 3.5
					var along := (b - a).normalized()
					cuts.append([a.distance_to(hit) / a.distance_to(b), half / a.distance_to(b)])
					if out.gates.all(func(g): return g.off.distance_to(hit) > 24.0) and towns._stands(t.home, home + hit / m):
						out.gates.append({"at": home + hit / m, "off": hit, "turn": atan2(along.y, along.x), "wide": half * 2.0})
						out.ring.append([hit - along * half, hit + along * half, true])
			cuts.sort_custom(func(x, y): return x[0] < y[0])
			for k in cuts.size() - 1:
				var from: float = cuts[k][0] + cuts[k][1]
				var to: float = cuts[k + 1][0] - cuts[k + 1][1]
				if to - from < 0.02:
					continue
				var line := _split(a.lerp(b, from), a.lerp(b, to), 11.0)
				for j in line.size() - 1:
					var middle := home + (line[j] + line[j + 1]) * 0.5 / m
					out.ring.append([line[j], line[j + 1], false])
					if whole and towns._stands(t.home, middle) and not _in_building(towns, middle, 0.0, near_by):
						out.wall.append([home + line[j] / m, home + line[j + 1] / m, j == 0 and k == 0])
						out.reach = maxf(out.reach, line[j].length())
					elif not whole and grade(world, t.home, middle) < TOO_STEEP and towns._stands(t.home, home + line[j] / m) and towns._stands(t.home, home + line[j + 1] / m) and not _in_building(towns, middle, 4.0, near_by) and not _on_node(towns, middle, 9.0):
						out.wall.append([home + line[j] / m, home + line[j + 1] / m, j == 0 and k == 0])
						out.reach = maxf(out.reach, line[j].length())
	# Fields outside, along the roads that lead away.
	var ring := 0
	while out.fields.size() < fields and ring < 3:
		var r: float = maxf(out.reach, 80.0) + 52.0 + ring * 58.0
		var n := int(TAU * r / 66.0)
		for i in n:
			if out.fields.size() >= fields:
				break
			var a := TAU * (i * 5 % n if n % 5 else i) / n + _roll(salt, 12, ring) + 0.1 * _roll(salt, 13, i, ring)
			var way := Vector2.from_angle(a)
			var at := way * (r + 8.0 * _roll(salt, 14, i, ring))
			var wide := 42.0 + 12.0 * _roll(salt, 15, i, ring)
			var side := way.orthogonal()
			var fits := true
			for x: float in [-0.5, 0.0, 0.5]:
				for y: float in [-0.5, 0.0, 0.5]:
					fits = fits and _free(towns, t, ways, home + (at + side * x * wide + way * y * 42.0) / m, 6.0, false, near_by)
			for s in plans:
				if s.gate:
					for p: Vector2 in s.line:
						fits = fits and p.distance_to(at) > 34.0
			if fits:
				out.fields.append({"at": home + at / m, "turn": a, "kind": int(_roll(salt, 16, i, ring) * 4.0), "wide": wide, "deep": 42.0})
		ring += 1
	return out


## True if a house could stand here without being in anybody's way.
static func _free(towns: WGTowns, t: Dictionary, ways: Array[PackedVector2Array], cell: Vector2, r: float, own: bool, near_by := {}) -> bool:
	var m := towns._world.cell_meters()
	if not towns._stands(t.home, cell):
		return false
	for i in 4:
		if not towns._stands(t.home, cell + Vector2.from_angle(i * PI * 0.5) * r * 0.8 / m):
			return false
	var owner := towns.owner_at(cell, t.home)
	if owner != t.player and (own or owner >= 0):
		return false
	if _in_building(towns, cell, r + 3.0, near_by) or _on_node(towns, cell, r + 9.0):
		return false
	for p in towns._blocked:
		if cell.distance_to(Vector2(p.x, p.y)) * m < p.z + r:
			return false
	for w in ways:
		for i in w.size() - 1:
			if Geometry2D.get_closest_point_to_segment(cell, w[i], w[i + 1]).distance_to(cell) * m < r + 5.0:
				return false
	return true


## The buildings around every place, so that nobody has to ask all of them: squares of BLOCK metres with the buildings
## that come within BLOCK_ROOM of them.
static func _near_by(towns: WGTowns) -> Dictionary:
	var out := {}
	var m := towns._world.cell_meters()
	for other in towns.towns:
		for b: Dictionary in other.buildings:
			var r := Vector2.ONE * (float(towns.kinds[b.kind].radius) + BLOCK_ROOM)
			var from := Vector2i(((b.at * m - r) / BLOCK).floor())
			var to := Vector2i(((b.at * m + r) / BLOCK).floor())
			for y in range(from.y, to.y + 1):
				for x in range(from.x, to.x + 1):
					out.get_or_add(Vector2i(x, y), []).append(b)
	return out


## near_by comes from _near_by() and makes this fast.
static func _in_building(towns: WGTowns, cell: Vector2, room: float, near_by := {}) -> bool:
	var m := towns._world.cell_meters()
	if near_by and room < BLOCK_ROOM:
		for b: Dictionary in near_by.get(Vector2i((cell * m / BLOCK).floor()), []):
			if cell.distance_to(b.at) * m < float(towns.kinds[b.kind].radius) + room:
				return true
		return false
	for other in towns.towns:
		for b: Dictionary in other.buildings:
			if cell.distance_to(b.at) * m < float(towns.kinds[b.kind].radius) + room:
				return true
	return false


static func _on_node(towns: WGTowns, cell: Vector2, room: float) -> bool:
	var m := towns._world.cell_meters()
	var reach := ceili(room / m)
	var here := Vector2i(cell.floor())
	for y in range(-reach, reach + 1):
		for x in range(-reach, reach + 1):
			var c := here + Vector2i(x, y)
			if towns._nodes.has(c) and cell.distance_to(Vector2(c) + Vector2(0.5, 0.5)) * m < room and towns.node(c).left > 0:
				return true
	return false


static func _roll(salt: int, a: int, b := 0, c := 0) -> float:
	return WGHash.unit(salt, a, b, c)
