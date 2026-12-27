extends Node2D
## World-space markers above the fight: elite health bars with their trait
## icons, a lucky monster's health and time, and arrows towards what is out of view.

var game: Game


func _draw() -> void:
	for e: Enemy in game.enemies:
		if e.rank == Enemy.Rank.ELITE or e.rank == Enemy.Rank.MINIBOSS:
			var w := 78.0 if e.rank == Enemy.Rank.ELITE else 130.0
			var at := Vector2(e.position.x - w * 0.5, e.top_y() - 6.0)
			draw_rect(Rect2(at - Vector2(3, 3), Vector2(w + 6, 13)), Color(0.05, 0.04, 0.05, 0.9))
			draw_rect(Rect2(at - Vector2(2, 2), Vector2(w + 4, 11)), Color(0.52, 0.42, 0.26), false, 1.0)
			draw_rect(Rect2(at, Vector2(w * clampf(e.hp / e.max_hp, 0.0, 1.0), 7)), Color(0.72, 0.13, 0.12))
			var n := e.affixes.size()
			for i in n:
				draw_texture_rect(Art.tex("icons/affix/" + e.affixes[i]), Rect2(e.position.x - n * 17.0 + i * 34.0, at.y - 40.0, 32, 34), false)
	if game.lucky != null and game.lucky.alive:
		_lucky(game.lucky)
	if game.state in [Game.State.PLAY, Game.State.CLEARED]:
		var chest := game.pickups.chest_position()
		if chest != Vector2.INF:
			_arrow(chest, Color(0.95, 0.78, 0.4))
		if game.boss != null:
			_arrow(game.boss.position, Color(0.85, 0.25, 0.2))


## Health above, and below it the time until it is gone.
func _lucky(e: Enemy) -> void:
	var w := 84.0
	var at := Vector2(e.position.x - w * 0.5, e.top_y() - 10.0)
	draw_rect(Rect2(at - Vector2(3, 3), Vector2(w + 6, 18)), Color(0.05, 0.04, 0.05, 0.9))
	draw_rect(Rect2(at - Vector2(2, 2), Vector2(w + 4, 16)), Color(0.78, 0.60, 0.26), false, 1.0)
	draw_rect(Rect2(at, Vector2(w * clampf(e.hp / e.max_hp, 0.0, 1.0), 7)), Color(0.72, 0.13, 0.12))
	draw_rect(Rect2(at + Vector2(0, 9), Vector2(w * clampf(e.left / Db.LUCKY.stay, 0.0, 1.0), 3)), Color(0.96, 0.80, 0.38))
	var charm := Art.tex("lucky/%s/charm" % e.kind)
	var size := charm.get_size() * (34.0 / charm.get_height())
	draw_texture_rect(charm, Rect2(at + Vector2(-size.x - 6.0, 6.0 - size.y * 0.5), size), false)
	_arrow(e.position, Color(1.0, 0.86, 0.34))


func _arrow(target: Vector2, color: Color) -> void:
	var view := game.view_rect(-54.0)
	view.position.y += 190.0
	view.size.y -= 190.0
	if view.has_point(target):
		return
	var c := view.get_center()
	var d := target - c
	var k := minf(view.size.x * 0.5 / maxf(absf(d.x), 0.01), view.size.y * 0.5 / maxf(absf(d.y), 0.01))
	var at := c + d * k
	var f := d.normalized()
	var s := f.orthogonal()
	var bob := f * sin(game.clock * 6.0) * 5.0
	var pts := PackedVector2Array([at + f * 22 + bob, at - f * 12 + s * 17 + bob, at - f * 4 + bob, at - f * 12 - s * 17 + bob])
	draw_colored_polygon(pts, color)
	pts.append(pts[0])
	draw_polyline(pts, Color(0.06, 0.04, 0.05), 3.0)
