class_name Weather
extends CanvasLayer
## Chapter mood on top of the world: drifting particles, fog and vignette.

const KINDS := {
	ember = {n = 26, color = Color(1.0, 0.55, 0.25, 0.8), size = [1.5, 3.5], dir = Vector2(0.25, -1), speed = [20, 70], fog = 0.0},
	ash = {n = 70, color = Color(0.32, 0.31, 0.33, 0.85), size = [2.0, 5.5], dir = Vector2(-0.5, 1), speed = [35, 95], fog = 0.24, fog_color = Color(0.86, 0.86, 0.88)},
	mist = {n = 30, color = Color(0.6, 0.95, 0.95, 0.5), size = [1.5, 3.0], dir = Vector2(0, -1), speed = [10, 30], fog = 0.17, fog_color = Color(0.35, 0.68, 0.68)},
	petal = {n = 34, color = Color(0.78, 0.13, 0.16, 0.95), size = [4.0, 8.0], dir = Vector2(-0.8, 1), speed = [45, 110], fog = 0.0},
	snow = {n = 95, color = Color(0.96, 0.97, 1.0, 0.9), size = [2.0, 5.5], dir = Vector2(-0.35, 1), speed = [50, 130], fog = 0.10, fog_color = Color(0.95, 0.85, 0.92)},
}

var game: Game
var _flakes: Array = []
var _kind: Dictionary = {}
var _petal := false
var _last_cam := Vector2.ZERO

@onready var _canvas: Node2D = $Flakes
@onready var _veil: ColorRect = $Veil


func _ready() -> void:
	_canvas.draw.connect(_draw_flakes)


func set_chapter(n: int) -> void:
	var info: Dictionary = Db.CHAPTERS[n]
	_kind = KINDS[info.weather]
	_petal = info.weather == "petal"
	var mat: ShaderMaterial = _veil.material
	mat.set_shader_parameter(&"tint", info.vignette)
	mat.set_shader_parameter(&"fog", _kind.fog)
	mat.set_shader_parameter(&"fog_color", _kind.get("fog_color", Color.WHITE))
	_flakes.clear()
	var size := _veil.get_viewport_rect().size
	for i in _kind.n:
		var depth := randf()
		_flakes.append({p = Vector2(randf() * size.x, randf() * size.y), v = _kind.dir.rotated(randf_range(-0.4, 0.4)).normalized() * lerpf(_kind.speed[0], _kind.speed[1], depth),
			s = lerpf(_kind.size[0], _kind.size[1], depth), d = depth, t = randf() * TAU})
	_last_cam = game.camera.position


func tick(dt: float, hurt: float) -> void:
	var size := _veil.get_viewport_rect().size
	var cam := game.camera.position
	var shift := cam - _last_cam
	_last_cam = cam
	for f: Dictionary in _flakes:
		f.t += dt * 2.0
		f.p += (f.v + Vector2(sin(f.t) * 22.0, 0)) * dt - shift * (0.6 + f.d * 0.7)
		f.p = Vector2(fposmod(f.p.x, size.x), fposmod(f.p.y, size.y))
	_canvas.queue_redraw()
	var mat: ShaderMaterial = _veil.material
	mat.set_shader_parameter(&"hurt", clampf(hurt, 0.0, 1.0))
	mat.set_shader_parameter(&"scroll", cam / size)


func _draw_flakes() -> void:
	for f: Dictionary in _flakes:
		var c: Color = _kind.color
		c.a *= 0.45 + f.d * 0.55
		if _petal:
			var a: Vector2 = Vector2.from_angle(f.t) * f.s
			var b: Vector2 = a.orthogonal() * (0.25 + 0.45 * absf(sin(f.t * 1.3)))
			_canvas.draw_colored_polygon(PackedVector2Array([f.p + a, f.p + b, f.p - a, f.p - b]), c.darkened(0.3 * (1.0 - f.d)))
		else:
			_canvas.draw_circle(f.p, f.s * 0.6, c)
