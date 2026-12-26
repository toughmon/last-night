class_name SpatialGrid
extends RefCounted
## Bucketed positions of all living enemies, rebuilt once per tick.

const CELL := 80.0

var _cols: int
var _rows: int
var _head: PackedInt32Array
var _next: PackedInt32Array
var _items: Array = []


func _init(size: Vector2) -> void:
	_cols = int(ceil(size.x / CELL)) + 1
	_rows = int(ceil(size.y / CELL)) + 1
	_head.resize(_cols * _rows)


func rebuild(enemies: Array) -> void:
	_items = enemies
	_head.fill(-1)
	_next.resize(enemies.size())
	for i in enemies.size():
		var p: Vector2 = enemies[i].position
		var c := clampi(int(p.x / CELL), 0, _cols - 1) + clampi(int(p.y / CELL), 0, _rows - 1) * _cols
		_next[i] = _head[c]
		_head[c] = i


## Every living enemy whose body circle touches the given circle.
func in_circle(at: Vector2, radius: float) -> Array:
	var out: Array = []
	var reach := radius + 70.0
	var x0 := clampi(int((at.x - reach) / CELL), 0, _cols - 1)
	var x1 := clampi(int((at.x + reach) / CELL), 0, _cols - 1)
	var y0 := clampi(int((at.y - reach) / CELL), 0, _rows - 1)
	var y1 := clampi(int((at.y + reach) / CELL), 0, _rows - 1)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var i := _head[x + y * _cols]
			while i >= 0:
				var e: Enemy = _items[i]
				if e.alive:
					var r := radius + e.radius
					if at.distance_squared_to(e.position) < r * r:
						out.append(e)
				i = _next[i]
	return out


func nearest(at: Vector2, max_dist: float, skip: Dictionary = {}) -> Enemy:
	var best: Enemy = null
	var best_d := max_dist * max_dist
	# widen the search ring by ring; most calls end in the first one
	var ring := 0.0
	while best == null and ring < max_dist:
		ring = minf(maxf(160.0, ring * 2.0), max_dist)
		for e: Enemy in in_circle(at, ring):
			var d := at.distance_squared_to(e.position)
			if d < best_d and not skip.has(e.uid):
				best_d = d
				best = e
	return best


## Push direction away from crowding neighbours in the same bucket.
func crowding(e: Enemy) -> Vector2:
	var push := Vector2.ZERO
	var p := e.position
	var cx := int(p.x / CELL)
	var cy := int(p.y / CELL)
	var fx := cx + (1 if fmod(p.x, CELL) > CELL * 0.5 else -1)
	for x: int in [cx, fx]:
		if x < 0 or x >= _cols or cy < 0 or cy >= _rows:
			continue
		var i := _head[x + cy * _cols]
		while i >= 0:
			var o: Enemy = _items[i]
			if o != e and o.alive:
				var d := p - o.position
				var want := (e.radius + o.radius) * 0.86
				var l2 := d.length_squared()
				if l2 < want * want and l2 > 0.01:
					var l := sqrt(l2)
					push += d / l * (1.0 - l / want) * (1.0 if not o.heavy or e.heavy else 1.8)
			i = _next[i]
	return push
