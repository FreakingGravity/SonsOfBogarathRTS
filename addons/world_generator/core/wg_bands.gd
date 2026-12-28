@tool
class_name WGBands
## Splits work on a square grid over all CPU cores.

const BANDS := 32


## Runs work(first_row, end_row) -> Array of packed arrays on every core and joins the bands.
static func run(n: int, work: Callable) -> Array:
	var parts := []
	parts.resize(BANDS)
	var task := WorkerThreadPool.add_group_task(func(i: int) -> void:
		parts[i] = work.call(n * i / BANDS, n * (i + 1) / BANDS), BANDS, -1, true, "World grid")
	WorkerThreadPool.wait_for_group_task_completion(task)
	var out: Array = parts[0]
	for i in range(1, BANDS):
		for k in out.size():
			out[k].append_array(parts[i][k])
	return out
