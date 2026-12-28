@tool
class_name WGHash
## Stable integer hashing. The same inputs give the same roll on every machine.


static func mix(v: int) -> int:
	v = (v ^ ((v >> 30) & 0x3FFFFFFFF)) * -4658895280553007687
	v = (v ^ ((v >> 27) & 0x1FFFFFFFFF)) * -7723592293110705685
	return v ^ ((v >> 31) & 0x1FFFFFFFF)


static func combine(a: int, b: int, c: int = 0, d: int = 0) -> int:
	return mix(mix(mix(mix(a) + b * 7919 + 1) + c * 104729 + 2) + d * 1299709 + 3)


## Uniform value in [0, 1).
static func unit(a: int, b: int, c: int = 0, d: int = 0) -> float:
	return float(combine(a, b, c, d) & 0xFFFFFFFFFFFFF) / 4503599627370496.0
