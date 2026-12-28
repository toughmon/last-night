class_name Game
extends Node2D
## One run: five chapters back to back. All game time advances through tick(),
## which is called once per frame (several times when a test speeds things up).

signal run_ended(result: Dictionary)
signal quit_requested

enum State { PLAY, CLEARED, TRANSITION, DEAD, WON }

var state := State.PLAY
var chapter := 1
var time := 0.0            ## seconds into the chapter
var total_time := 0.0
var clock := 0.0           ## never resets, drives cosmetic motion
var frame := 0
var freeze_time := 0.0     ## pocket watch
var kills := 0
var stones := 0.0
var gold := 0.0
var revives := 0
var level := 1
var xp := 0.0
var pending_levels := 0
var damage_by: Dictionary = {}   ## weapon -> damage dealt
var hurt_by: Dictionary = {}     ## cause -> damage taken

var build := Build.new()
var arena := Arena.new()
var spawner := Spawner.new()
var grid := SpatialGrid.new(Db.MAP_SIZE)
var enemies: Array = []
var boss: Enemy = null
var lucky: Enemy = null      ## a lucky monster, while it is about
var lucky_seen := 0
var lucky_caught := 0
var pilot: Autopilot = null
var actor_material := ShaderMaterial.new()      ## creatures only: it reads their self_modulate
var gear_material := ShaderMaterial.new()       ## the crow and the shields

var _dying: Array = []
var _free: Array = []
var _shake := 0.0
var _slowmo := 0.0
var _state_time := 0.0
var _hurt_glow := 0.0
var _paid := false
var _sweep := false          ## clear all hazards once this tick's loops are done

@onready var ground: Sprite2D = $Ground
@onready var decal_layer: Node2D = $Decals
@onready var telegraphs: Telegraphs = $Telegraphs
@onready var floor_fx: Node2D = $FloorFx
@onready var shadows: Node2D = $Shadows
@onready var zones: Zones = $Zones
@onready var pickups: Pickups = $Pickups
@onready var actors: Node2D = $Actors
@onready var eruptions: Eruptions = $Actors/Eruptions
@onready var player: Player = $Actors/Player
@onready var shots: Shots = $Shots
@onready var arsenal: Arsenal = $Arsenal
@onready var fx: Fx = $Fx
@onready var overlay: Node2D = $Overlay
@onready var camera: Camera2D = $Camera
@onready var weather: Weather = $Weather
@onready var hud: Hud = $Hud


func _ready() -> void:
	actor_material.shader = preload("res://shaders/actor.gdshader")
	gear_material.shader = preload("res://shaders/hero.gdshader")
	for part: Node in [telegraphs, eruptions, zones, pickups, shots, arsenal, fx, shadows, overlay, weather, hud]:
		part.game = self
	fx.floor_layer = floor_fx
	spawner.game = self
	build.rng.randomize()
	build.base = Save.upgrade_bonus()
	revives = roundi(build.stat("revive"))
	player.setup(self, Save.skin)
	start_chapter(chapter)


func start_chapter(n: int) -> void:
	chapter = n
	time = 0.0
	boss = null
	lucky = null
	state = State.PLAY
	for e: Enemy in enemies:
		if e.alive:              # the dead are in the other list already
			_recycle(e)
	enemies = []
	for e: Enemy in _dying:
		_recycle(e)
	_dying.clear()
	telegraphs.clear()
	zones.clear()
	shots.clear()
	fx.clear()
	eruptions.clear()
	pickups.clear()
	arsenal.clear_transients()
	arena.build(self, n)
	spawner.begin(n)
	grid.rebuild(enemies)
	player.position = arena.center
	camera.position = arena.center
	camera.reset_smoothing()
	weather.set_chapter(n)
	hud.set_chapter(n)
	Sfx.music("ch%d" % n)
	if n > 1:
		Art.forget("foes/")
		Art.forget("miniboss/")
		Art.forget("lucky/")
		Art.forget("boss/ch%d/" % (n - 1))
	Art.warm(Spawner.pictures(n) + Eruptions.pictures())


func _process(delta: float) -> void:
	var dt := minf(delta, 1.0 / 20.0)
	if pilot != null:
		for i in pilot.steps:
			if get_tree().paused or not is_inside_tree():
				break
			var started := Time.get_ticks_usec()
			tick(1.0 / 60.0)
			pilot.tick_usec += Time.get_ticks_usec() - started
			pilot.tick_count += 1
			pilot.after_tick()
		pilot.on_frame()
	else:
		tick(dt)
	Art.collect()
	hud.refresh(dt)
	shadows.queue_redraw()
	overlay.queue_redraw()


func tick(dt: float) -> void:
	frame += 1
	if _slowmo > 0.0:
		_slowmo -= dt
		dt *= 0.3
	clock += dt
	_state_time += dt
	if state == State.PLAY:
		time += dt
		total_time += dt
		spawner.tick(dt)
	freeze_time = maxf(0.0, freeze_time - dt)
	var input := pilot.steer() if pilot != null else hud.move_input()
	player.tick(dt, input if state in [State.PLAY, State.CLEARED] else Vector2.ZERO)
	grid.rebuild(enemies)
	for e: Enemy in enemies:
		if e.alive:
			e.tick(dt, self)
	if state in [State.PLAY, State.CLEARED]:
		arsenal.tick(dt)
	shots.tick(dt)
	zones.tick(dt)
	telegraphs.tick(dt)
	eruptions.tick(dt)
	pickups.tick(dt)
	fx.tick(dt)
	arena.tick(dt)
	shadows.tick(dt)
	if _sweep:
		_sweep = false
		telegraphs.clear()
		zones.clear()
		shots.clear_hostile()
	_bury(dt)
	_move_camera(dt)
	_hurt_glow = maxf(0.0, _hurt_glow - dt * 1.8)
	weather.tick(dt, _hurt_glow + (0.35 + 0.15 * sin(clock * 5.0) if player.hp < player.max_hp * 0.25 and not player.dead else 0.0))
	match state:
		State.CLEARED:
			# no time limit: nobody is dragged off while something still lies about
			if _state_time > 2.6 and pickups.count() == 0 and pending_levels == 0:
				_leave_chapter()
		State.DEAD:
			if _state_time > 2.2:
				_finish(false)
	if pending_levels > 0 and state in [State.PLAY, State.CLEARED]:
		pending_levels -= 1
		_offer_level_up()


func _bury(dt: float) -> void:
	var gone := false
	for e: Enemy in enemies:
		if not e.alive:
			gone = true
			break
	if lucky != null and not lucky.alive:
		lucky = null
	if gone:
		enemies = enemies.filter(func(e: Enemy) -> bool: return e.alive)
	for i in range(_dying.size() - 1, -1, -1):
		if not _dying[i].tick_dying(dt):
			_recycle(_dying[i])
			_dying.remove_at(i)


# ---------------------------------------------------------------------- camera
func view_rect(grow := 0.0) -> Rect2:
	var size := get_viewport_rect().size / camera.zoom
	return Rect2(camera.position - size * 0.5, size).grow(grow)


func _move_camera(dt: float) -> void:
	var half := get_viewport_rect().size / camera.zoom * 0.5
	var want := player.position - Vector2(0, 46) + player.velocity * 0.12
	for axis in 2:
		if half[axis] * 2.0 >= Db.MAP_SIZE[axis]:
			want[axis] = Db.MAP_SIZE[axis] * 0.5
		else:
			want[axis] = clampf(want[axis], half[axis], Db.MAP_SIZE[axis] - half[axis])
	camera.position = camera.position.lerp(want, 1.0 - exp(-dt * 7.0))
	_shake = maxf(0.0, _shake - dt * 26.0)
	camera.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake if Save.options.shake else Vector2.ZERO


func shake(amount: float) -> void:
	_shake = minf(16.0, maxf(_shake, amount))


# --------------------------------------------------------------------- enemies
func take_enemy() -> Enemy:
	var e: Enemy
	if _free.is_empty():
		e = Enemy.new()
		e.material = actor_material
		actors.add_child(e)
	else:
		e = _free.pop_back()
	return e


func enter(e: Enemy) -> void:
	enemies.append(e)


func _recycle(e: Enemy) -> void:
	e.alive = false
	e.visible = false
	e.brain = null
	e.position = Vector2(-9999, -9999)
	_free.append(e)


func strike(e: Enemy, amount: float, weapon: String, from: Vector2, knock: float, quiet := false) -> void:
	if not e.alive:
		return
	var crit := randf() < 0.03 + build.stat("crit")
	if crit:
		amount *= 2.0
	amount *= 1.0 - e.armor
	if not e.affixes.is_empty():
		amount = Affixes.on_hit(e, amount, self)
	amount = maxf(1.0, amount * randf_range(0.92, 1.08))
	damage_by[weapon] = damage_by.get(weapon, 0.0) + minf(amount, e.hp)
	if e == lucky:
		_shed_gold(e, amount)
	e.hp -= amount
	e.hit_flash((0.45 if quiet else 1.0) * (0.35 if e.rank >= Enemy.Rank.MINIBOSS else 1.0))
	if knock != 0.0 and e.rank < Enemy.Rank.MINIBOSS:
		e.knock += (e.position - from).normalized() * knock * (0.35 if e.heavy else 1.0)
	fx.number(Vector2(e.position.x, maxf(e.top_y() + 12.0, e.position.y - 190.0)), minf(amount, e.max_hp), crit)
	if not quiet:
		Sfx.play("hit", e.position)
	if e.hp <= 0.0:
		_kill(e)


func _kill(e: Enemy) -> void:
	kills += 1
	stones += Db.REWARD.kill * (1.0 + build.stat("greed"))
	if e.rank == Enemy.Rank.BOSS:
		_on_boss_dead(e)
		return
	e.start_dying(0.5 if e.rank == Enemy.Rank.NORMAL else 1.0)
	_dying.append(e)
	if e.info.has("death"):
		if e.info.death == "split" and e.rank == Enemy.Rank.NORMAL and e._size > e.info.s * 0.75:
			for i in 2:
				var small := spawner.spawn(e.kind, e.position + Vector2(-24 + 48 * i, 0), 0.62, 0.35)
				small.radius *= 0.65
				small.knock = Vector2(-220 + 440 * i, -60)
		elif e.info.death == "burst":
			telegraphs.add("circle", e.position, 0.0, Vector2(130, 130), 0.7, e.damage * 0.8, {fx = "blast"})
	if not e.affixes.is_empty():
		Affixes.on_death(e, self)
	if randf() < build.stat("leech"):
		player.heal(2.0)
		fx.number(player.position - Vector2(0, 130), 2.0, false, Color(0.5, 0.9, 0.5))
	var spot := e.position
	if e == lucky:
		_on_lucky_caught(e)
		return
	match e.rank:
		Enemy.Rank.NORMAL:
			pickups.gem(spot, e.xp)
			if randf() < Db.GOLD.chance * (1.0 + build.stat("luck")):
				pickups.coin(spot - Vector2(18, 0), coin_worth())
			if randf() < 0.014 * (1.0 + build.stat("luck")):
				pickups.drop(_random_drop(), spot + Vector2(20, 0))
			if randf() < 0.4:
				fx.burst("soul", spot - Vector2(0, 46), 0.26, Color(0.9, 1.0, 1.0, 0.55), 0.5, {vel = Vector2(0, -70), hold = 0.0})
			Sfx.play("die", spot)
		Enemy.Rank.ELITE:
			for i in 6:
				pickups.gem(spot + Vector2.from_angle(TAU * i / 6.0) * 46.0, ceili(e.xp / 6.0))
			pickups.drop("chest_wood", spot)
			_scatter_gold(spot, Db.GOLD.elite)
			fx.burst("bone_shards", spot - Vector2(0, 60), 0.75, Color.WHITE, 0.45)
			shake(6.0)
			Sfx.play("die_big", spot)
		Enemy.Rank.MINIBOSS:
			for i in 10:
				pickups.gem(spot + Vector2.from_angle(TAU * i / 10.0) * 74.0, ceili(e.xp / 10.0))
			pickups.drop("chest_iron", spot)
			_scatter_gold(spot, Db.GOLD.miniboss)
			fx.burst("bone_shards", spot - Vector2(0, 110), 1.3, Color.WHITE, 0.55)
			shake(11.0)
			_slowmo = 0.35
			Sfx.play("die_big", spot)


## What a single coin is worth in this chapter.
func coin_worth() -> int:
	return Db.GOLD.coin[chapter - 1]


func _scatter_gold(at: Vector2, coins: int) -> void:
	for i in coins:
		pickups.coin(at + Vector2.from_angle(TAU * i / coins + 0.4) * randf_range(50.0, 110.0), coin_worth())


# --------------------------------------------------------- the lucky monsters
## One of their own effects; `up`: how far above the feet.
func _lucky_fx(e: Enemy, part: String, up: float, size: float, alpha: float, life: float, opts := {}) -> void:
	opts.merge({key = "lucky/%s/%s" % [e.kind, part], must = true, grow = 0.0, hold = 0.5})
	fx.burst("", e.position - Vector2(0, up), size, Color(1, 1, 1, alpha), life, opts)


## A circle on the ground: `middle` is where its centre lies within the picture.
func _lucky_floor(e: Enemy, part: String, middle: float, size: float, alpha: float, life: float, opts := {}) -> void:
	opts.merge({floor = true})
	var tall := Art.tex("lucky/%s/%s" % [e.kind, part]).get_height() * size * float(opts.get("squash", 1.0))
	_lucky_fx(e, part, tall * (middle - 0.5) - e.radius * 0.5, size, alpha, life, opts)


func announce_lucky(e: Enemy) -> void:
	lucky = e
	lucky_seen += 1
	_lucky_floor(e, "circle", e.info.disc, 0.85, 0.85, 1.7, {squash = 0.55 if e.kind == "hyena" else 1.0})
	_lucky_fx(e, "pillar", 118.0, 0.85, 0.55, 0.8, {add = true, hold = 0.2})
	hud.banner(e.info.name, e.info.call, Color(0.98, 0.80, 0.36))
	Sfx.ui("lucky")


## A coin falls out for every eighth of its health.
func _shed_gold(e: Enemy, amount: float) -> void:
	var step: float = e.max_hp * Db.LUCKY.shed
	var coins := floori((e.max_hp - maxf(e.hp - amount, 0.0)) / step) - floori((e.max_hp - e.hp) / step)
	for i in coins:
		pickups.coin(e.position + Vector2.from_angle(randf() * TAU) * randf_range(30.0, 60.0), coin_worth(), e.body_center())
	if coins > 0:
		e.startle()
		_lucky_fx(e, "burst", 46.0, 0.34, 0.8, 0.4, {grow = 0.5, hold = 0.2})


func _on_lucky_caught(e: Enemy) -> void:
	lucky = null
	lucky_caught += 1
	var chest := e.body_center()
	for i in Db.LUCKY.coins:
		pickups.coin(e.position + Vector2.from_angle(TAU * i / Db.LUCKY.coins) * (84.0 + 42.0 * (i % 3) + randf() * 18.0), coin_worth(), chest)
	for i in Db.LUCKY.gems:
		pickups.gem(e.position + Vector2.from_angle(TAU * i / Db.LUCKY.gems) * 64.0, 1 + chapter)
	pickups.drop("crystal_" + e.kind, e.position + Vector2(0, 74))
	if randf() < Db.LUCKY.legend:
		pickups.drop("chest_legend", e.position - Vector2(0, 60))
	e.give_up()
	_lucky_floor(e, "remains", 0.5, 0.42, 1.0, 5.0, {hold = 0.8})
	_lucky_floor(e, "ring", e.info.ring, 1.1, 0.85, 0.9, {grow = 0.35, hold = 0.3})
	_lucky_fx(e, "jackpot", 76.0, 0.85, 0.95, 0.8, {grow = 0.45, hold = 0.35})
	_lucky_fx(e, "soul", 96.0, 0.5, 0.6, 1.8, {vel = Vector2(0, -52), hold = 0.35})
	fx.text(chest - Vector2(0, 60), "대박!", Color(1.0, 0.84, 0.4))
	_slowmo = 0.25
	shake(6.0)
	Sfx.ui("jackpot")


## It has had enough: the last moment to stop it.
func on_lucky_leaving(e: Enemy) -> void:
	if e.kind == "hyena":
		_lucky_fx(e, "burst", 30.0, 0.55, 0.9, Db.LUCKY.leave, {grow = 0.3})
	if e.kind != "toad":
		_lucky_floor(e, "vortex", 0.6, 0.62, 0.95, Db.LUCKY.leave + 0.7, {hold = 0.7, squash = 0.6})
	Sfx.play("throw", e.position)


func on_lucky_gone(e: Enemy) -> void:
	lucky = null
	fx.text(e.body_center() - Vector2(0, 40), "달아났다", Color(0.78, 0.74, 0.68))
	if e.kind == "toad":
		_lucky_fx(e, "smoke", 52.0, 0.6, 0.8, 0.8, {grow = 0.4, hold = 0.2})
	for i in 5:
		shadows.puff(e.position + Vector2(randf_range(-24, 24), randf_range(-6, 10)), Vector2(randf_range(-90, 90), 60))
	e.vanish()
	_dying.append(e)
	Sfx.play("throw", e.position)


func gain_gold(amount: float) -> float:
	amount *= 1.0 + build.stat("greed") + build.stat("gold")
	gold += amount
	return amount


func _random_drop() -> String:
	var total := 0
	for d: Array in Db.DROPS:
		total += d[1]
	var at := randi() % total
	for d: Array in Db.DROPS:
		at -= d[1]
		if at < 0:
			return d[0]
	return "coins"


# ---------------------------------------------------------------------- bosses
func announce_miniboss(e: Enemy) -> void:
	hud.banner(e.info.name, "중간보스 출현", Color(0.82, 0.68, 0.42))
	Sfx.play("roar", e.position)
	shake(7.0)


func announce_boss(e: Enemy) -> void:
	boss = e
	hud.banner(e.info.name, "밤의 수호자가 깨어난다", Color(0.85, 0.24, 0.2))
	hud.show_boss(e)
	Sfx.music("boss")
	Sfx.play("roar_boss", e.position)
	shake(13.0)


func on_boss_awaken(e: Enemy) -> void:
	telegraphs.clear()
	shots.clear_hostile()
	hud.banner("각성", e.info.name, Color(0.95, 0.42, 0.25))
	fx.burst("shock_ring", e.position, 1.9, Color(1, 1, 1, 0.9), 0.7, {floor = true, grow = 0.6, must = true})
	_slowmo = 0.5
	shake(15.0)
	Sfx.play("roar_boss", e.position)


func _on_boss_dead(e: Enemy) -> void:
	e.brain = null
	e.show_pose("boss/ch%d/defeat" % chapter)
	e.scale = Vector2(e.scale.x, absf(e.scale.x))
	e.rotation = 0.0
	e.start_dying(2.6)
	_dying.append(e)
	boss = null
	_slowmo = 1.1
	shake(16.0)
	_sweep = true
	hud.hide_boss()
	Sfx.play("die_boss", e.position)
	Sfx.music("")
	for i in 7:
		fx.burst("soul", e.position + Vector2(randf_range(-90, 90), randf_range(-190, 0)), 0.55, Color(1, 1, 1, 0.8), 1.3, {vel = Vector2(0, -90), hold = 0.1, must = true})
	for other: Enemy in enemies:
		if other.alive and other != e:
			other.start_dying(0.5)
			_dying.append(other)
			pickups.gem(other.position, other.xp)
	_scatter_gold(e.position, Db.GOLD.boss)
	pickups.vacuum(true)
	_state_time = 0.0
	if chapter >= Db.LAST_CHAPTER:
		state = State.WON
		stones += Db.REWARD.clear
		player.celebrate()
		hud.banner("새벽이 밝았다", "길고 긴 밤이 끝났다", Color(0.95, 0.78, 0.5))
		get_tree().create_timer(4.0, false).timeout.connect(_finish.bind(true))
	else:
		state = State.CLEARED
		pickups.drop("chest_legend", e.position + Vector2(0, 30))
		hud.banner("%s 정화" % Db.CHAPTERS[chapter].name, "전설의 상자를 열고 나아가라", Color(0.92, 0.8, 0.55))


func _leave_chapter() -> void:
	state = State.TRANSITION
	if pilot != null:
		start_chapter(chapter + 1)
		return
	await hud.curtain(true)
	start_chapter(chapter + 1)
	await hud.curtain(false)


# ---------------------------------------------------------------------- player
func on_player_hurt(amount: float) -> void:
	_hurt_glow = clampf(0.45 + amount / player.max_hp * 2.0, 0.0, 1.0)
	shake(5.0)
	Sfx.play("hurt", player.position)
	if Save.options.vibrate and OS.has_feature("mobile"):
		Input.vibrate_handheld(35)


func on_player_revived() -> void:
	fx.burst("holy_light", player.position - Vector2(0, 40), 3.2, Color(1, 0.92, 0.72, 0.75), 0.9, {add = true, must = true})
	for e: Enemy in grid.in_circle(player.position, 260.0):
		if e.rank < Enemy.Rank.MINIBOSS:
			e.knock += (e.position - player.position).normalized() * 620.0
	hud.banner("다시 일어서다", "아직 밤은 끝나지 않았다", Color(0.98, 0.84, 0.5))
	Sfx.play("holy", player.position)
	shake(9.0)


func on_player_dead() -> void:
	state = State.DEAD
	_state_time = 0.0
	stones += Db.REWARD.death
	_slowmo = 0.8
	hud.hide_boss()
	hud.banner("밤에 스러지다", "%s에서 쓰러졌다" % Db.CHAPTERS[chapter].name, Color(0.8, 0.22, 0.2))
	Sfx.music("")
	Sfx.play("death", player.position)


func gain_xp(amount: float) -> void:
	xp += amount * (1.0 + build.stat("growth"))
	Sfx.play("gem", player.position)
	while xp >= Db.xp_needed(level):
		xp -= Db.xp_needed(level)
		level += 1
		pending_levels += 1
		player.heal(player.max_hp * Db.LEVEL_HEAL)


func _offer_level_up() -> void:
	fx.burst("levelup_ring", player.position - Vector2(0, 40), 0.95, Color.WHITE, 0.6, {add = true, must = true})
	Sfx.play("levelup", player.position)
	var choices := build.roll(3)
	if pilot != null:
		take_choice(pilot.choose(choices))
	else:
		hud.show_level_up(choices)


func take_choice(choice: Dictionary) -> void:
	match choice.kind:
		"heal":
			player.heal(player.max_hp * 0.3)
		"gold":
			gain_gold(Db.GOLD.card * coin_worth())
		_:
			build.apply(choice)
			player.refresh_stats()
	if choice.kind == "evolve":
		evolved(choice.id)


func evolved(id: String) -> void:
	fx.burst("holy_light", player.position - Vector2(0, 40), 2.2, Color(1, 0.9, 0.7, 0.8), 0.8, {add = true, must = true})
	Sfx.play("evolve", player.position)
	hud.banner(Db.WEAPONS[id].names[2], "무기 최종 진화", Color(0.98, 0.76, 0.36))


func collect(id: String, at: Vector2) -> void:
	var above := at - Vector2(0, 150)
	match id:
		"chest_wood", "chest_iron", "chest_legend":
			var rolls: int = {chest_wood = 1, chest_iron = 2, chest_legend = 3}[id]
			var gained := build.open_chest(rolls)
			gain_gold(Db.GOLD[id] * coin_worth())
			player.refresh_stats()
			Sfx.play("chest", at)
			for g: Dictionary in gained:
				if g.kind == "evolve":
					evolved(g.id)
				elif g.kind == "gold":
					gain_gold(Db.GOLD.card * coin_worth())
			if pilot == null:
				hud.show_chest(id, gained)
		"coins":
			fx.text(above, "금화 +%d" % roundi(gain_gold(Db.GOLD.pile * coin_worth())), Color(1.0, 0.82, 0.42))
			Sfx.play("coin", at)
		"chicken", "potion":
			var amount := player.max_hp * (0.35 if id == "chicken" else 0.18)
			player.heal(amount)
			fx.burst("heal", at - Vector2(0, 50), 0.62, Color.WHITE, 0.7, {vel = Vector2(0, -30)})
			fx.text(above, "+%d" % roundi(amount), Color(0.55, 0.92, 0.55))
			Sfx.play("heal", at)
		"crystal_toad", "crystal_hyena", "crystal_weasel":
			gain_xp(Db.xp_needed(level))
			fx.text(above, Db.PICKUPS[id].name + ": 레벨 상승", Color(0.95, 0.86, 0.55))
		"magnet":
			pickups.vacuum()
			fx.text(above, "경험과 금화를 끌어모은다", Color(0.6, 0.75, 1.0))
			Sfx.play("magnet", at)
		"bomb":
			fx.burst("shock_ring", at, 2.6, Color(1.0, 0.82, 0.7, 0.85), 0.55, {floor = true, grow = 0.8, must = true})
			for i in 9:
				fx.burst("bone_burst", at + Vector2.from_angle(TAU * i / 9.0) * randf_range(120, 330), 0.6, Color(1.0, 0.72, 0.5, 0.9), 0.4, {rot = randf() * TAU})
			shake(14.0)
			Sfx.play("explode", at)
			for e: Enemy in enemies.duplicate():
				if view_rect(30.0).has_point(e.position):
					strike(e, (70.0 + level * 9.0) * Db.CHAPTERS[chapter].hp * 0.6, "bomb", at, 380.0)
		"watch":
			freeze_time = 5.0
			fx.text(above, "시간이 멈췄다", Color(0.75, 0.85, 1.0))
			Sfx.play("watch", at)
		"rosary":
			fx.burst("holy_light", at - Vector2(0, 40), 4.4, Color(1, 0.95, 0.8, 0.5), 0.7, {add = true, grow = 0.4, must = true})
			Sfx.play("holy", at)
			for e: Enemy in enemies.duplicate():
				if view_rect(30.0).has_point(e.position):
					strike(e, 999999.0 if e.rank == Enemy.Rank.NORMAL else e.max_hp * 0.08, "rosary", at, 0.0)


# ------------------------------------------------------------------------- end
func _finish(cleared: bool) -> void:
	if _paid:
		return
	set_process(false)
	if cleared:
		gain_gold(pickups.loose_gold())
	_pay(cleared)
	if pilot != null:
		pilot.end("cleared" if cleared else "dead")
	run_ended.emit({cleared = cleared, chapter = chapter, time = total_time, kills = kills, level = level, stones = roundi(stones), gold = roundi(gold),
		damage = damage_by, weapons = build.weapons, passives = build.passives})


## Leaving through the pause menu still pays for the enemies already slain.
func abandon() -> void:
	if not _paid:
		_pay(false)
	quit_requested.emit()


func _pay(cleared: bool) -> void:
	_paid = true
	Save.stones += roundi(stones)
	Save.gold += roundi(gold)
	Save.record_run(chapter, total_time, kills, cleared)     # writes the profile
