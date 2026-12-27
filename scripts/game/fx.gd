class_name Fx
extends Node2D
## Short-lived pictures: hits, bursts, trails and floating numbers. Sprites are
## pooled; the cap keeps heavy fights readable as well as cheap.

const CAP := 170
## Head and foot of the painted bolts, in pixels.
const BOLTS := {storm_bolt = [Vector2(221, 18), Vector2(94, 380)], lightning = [Vector2(155, 16), Vector2(53, 306)]}
const ARC := 0.24                ## seconds a chain of lightning is seen

var game: Game
var floor_layer: Node2D          ## below the actors, set by Game
var _pool: Array = []
var _live: Array = []
var _add := CanvasItemMaterial.new()
var _numbers: Array = []
var _arcs: Array = []
var _font: Font = preload("res://assets/fonts/NanumMyeongjo-ExtraBold.ttf")


func _ready() -> void:
	_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD


## opts: add, floor, grow, vel, spin, rot, drag, hold, squash, key (full sprite key),
## frames (play that many pictures; the key is how their names begin)
func burst(id: String, at: Vector2, size: float, color := Color.WHITE, life := 0.35, opts := {}) -> void:
	if _live.size() >= CAP and not opts.get("must", false):
		return
	var s: Sprite2D = _pool.pop_back() if not _pool.is_empty() else Sprite2D.new()
	var parent: Node2D = floor_layer if opts.get("floor", false) else self
	if s.get_parent() != parent:
		if s.get_parent() != null:
			s.get_parent().remove_child(s)
		parent.add_child(s)
	var key: String = opts.get("key", "effects/" + id)
	s.texture = Art.tex(key + "0" if opts.has("frames") else key)
	s.material = _add if opts.get("add", false) else null
	s.position = at
	s.rotation = opts.get("rot", 0.0)
	s.flip_v = opts.get("flip", false)
	s.modulate = color
	s.scale = Vector2(size, size * float(opts.get("squash", 1.0)))
	s.visible = true
	_live.append({node = s, t = 0.0, life = life, size = s.scale, color = color, grow = opts.get("grow", 0.35),
		vel = opts.get("vel", Vector2.ZERO), spin = opts.get("spin", 0.0), hold = opts.get("hold", 0.25), follow = opts.get("follow", null),
		base = at, key = key, frames = opts.get("frames", 0)})


func lightning(at: Vector2, size: float, color: Color) -> void:
	var tex := "storm_bolt" if randf() < 0.5 else "lightning"
	burst(tex, at - Vector2(-26, 125) * size / 0.62, size, color, 0.26, {grow = 0.0, rot = -0.35, must = true})
	burst("holy_light", at, size * 0.42, Color(0.72, 0.55, 1.0, 0.6), 0.22, {add = true, floor = true, squash = 0.6})
	Sfx.play("thunder", at)


## A painted bolt laid flat from one point to another.
func bolt(from: Vector2, to: Vector2, life: float) -> void:
	var way := to - from
	# stretched over a long way, the thick one would spill over its mark
	var id := "storm_bolt" if way.length() < 430.0 and randf() < 0.5 else "lightning"
	var ends: Array = BOLTS[id]
	var drawn: Vector2 = ends[1] - ends[0]
	var size := way.length() / drawn.length()
	var turn := way.angle() - drawn.angle()
	var middle: Vector2 = (ends[0] + ends[1]) * 0.5 - Vector2(Art.tex("effects/" + id).get_size()) * 0.5
	burst(id, (from + to) * 0.5 - middle.rotated(turn) * size, size, Color(1.15, 1.1, 1.2), life, {grow = 0.0, rot = turn, must = true, hold = 0.45})


## Lightning that leaps from one point to another.
func arc(from: Vector2, to: Vector2, strength := 1.0, hue := Color(0.36, 0.60, 0.95), life := ARC) -> void:
	if _arcs.size() < 110:
		_arcs.append({from = from, to = to, t = 0.0, k = strength, seed = randi(), hue = hue, life = life})
	burst("holy_light", to, 0.17 * strength, Color(hue.lightened(0.25), 0.75), 0.2, {add = true, grow = 0.3})


func number(at: Vector2, amount: float, crit: bool, color := Color(0.96, 0.92, 0.84)) -> void:
	if not Save.options.numbers or _numbers.size() > 46:
		return
	_numbers.append({pos = at + Vector2(randf_range(-14, 14), 0), t = 0.0, text = str(maxi(1, roundi(amount))), crit = crit, color = color})


func text(at: Vector2, message: String, color: Color) -> void:
	_numbers.append({pos = at, t = -0.35, text = message, crit = true, color = color})


func tick(dt: float) -> void:
	for i in range(_live.size() - 1, -1, -1):
		var f: Dictionary = _live[i]
		f.t += dt
		var k: float = f.t / f.life
		var s: Sprite2D = f.node
		if k >= 1.0:
			s.visible = false
			_pool.append(s)
			_live.remove_at(i)
			continue
		f.base += f.vel * dt
		if f.frames > 0:
			s.texture = Art.tex(f.key + str(int(k * f.frames)))
		s.position = f.base if f.follow == null else f.base + f.follow.position
		s.rotation += f.spin * dt
		s.scale = f.size * (1.0 + f.grow * (1.0 - (1.0 - k) * (1.0 - k)))
		s.modulate.a = f.color.a * (1.0 if k < f.hold else 1.0 - (k - f.hold) / (1.0 - f.hold))
	for i in range(_numbers.size() - 1, -1, -1):
		_numbers[i].t += dt
		if _numbers[i].t > 0.6:
			_numbers.remove_at(i)
	for i in range(_arcs.size() - 1, -1, -1):
		_arcs[i].t += dt
		if _arcs[i].t > _arcs[i].life:
			_arcs.remove_at(i)
	queue_redraw()


func _draw() -> void:
	for a: Dictionary in _arcs:
		_draw_arc(a)
	for n: Dictionary in _numbers:
		var k := clampf(n.t / 0.6, 0.0, 1.0)
		var size := 30 if n.crit else 22
		var pop := 1.0 + 0.45 * maxf(0.0, 1.0 - k * 6.0)
		size = int(size * pop)
		var p: Vector2 = n.pos - Vector2(0, 34.0 * (1.0 - (1.0 - k) * (1.0 - k)))
		var c: Color = n.color if not n.crit or n.t < 0 else n.color.lerp(Color(1.0, 0.72, 0.3), 0.8)
		c.a = 1.0 - maxf(0.0, k - 0.6) / 0.4
		var w := _font.get_string_size(n.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		p.x -= w * 0.5
		draw_string_outline(_font, p, n.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, Color(0.06, 0.04, 0.05, c.a * 0.85))
		draw_string(_font, p, n.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, c)


## A jagged stroke in three coats, bent anew a few times while it lasts.
func _draw_arc(a: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = a.seed + int(a.t / 0.06) * 7919
	var fade := 1.0 - smoothstep(0.45, 1.0, a.t / a.life)
	var along: Vector2 = a.to - a.from
	var side := along.normalized().orthogonal()
	var n := clampi(int(along.length() / 24.0), 3, 28)
	var pts := PackedVector2Array([a.from])
	for i in range(1, n):
		pts.append(a.from + along * ((i + rng.randf_range(-0.25, 0.25)) / n) + side * rng.randf_range(-13.0, 13.0))
	pts.append(a.to)
	var twigs := PackedVector2Array()
	for i in range(1, n):
		if rng.randf() < 0.4:
			var out := (along.normalized() * rng.randf_range(0.2, 1.0) + side * rng.randf_range(-1.0, 1.0)).normalized() * rng.randf_range(14.0, 34.0)
			twigs.append_array([pts[i], pts[i] + out])
	var half := pts.slice(0, n / 2 + 1)
	var rest := pts.slice(n / 2)          # thinner, like the end of a branch
	for coat: Array in [[Color(a.hue * 0.32, 0.6), 11.0], [Color(a.hue, 0.9), 5.5], [Color(0.93, 0.97, 1.0, 1.0), 2.2]]:
		var c: Color = coat[0]
		c.a *= fade
		draw_polyline(half, c, coat[1] * a.k, true)
		draw_polyline(rest, c, coat[1] * a.k * 0.62, true)
		if not twigs.is_empty():
			draw_multiline(twigs, c, coat[1] * 0.45 * a.k)


func clear() -> void:
	for f: Dictionary in _live:
		f.node.visible = false
		_pool.append(f.node)
	_live.clear()
	_numbers.clear()
	_arcs.clear()


func _exit_tree() -> void:
	for s: Sprite2D in _pool:
		if is_instance_valid(s) and s.get_parent() == null:
			s.free()
