class_name Hud
extends CanvasLayer
## Everything on top of the fight: bars, slots, joystick, banners, level-up
## cards, chest contents and the pause menu.

const TOP := 14.0

var game: Game

var _root: Control
var _bar_hp: OrnateBar
var _bar_xp: OrnateBar
var _bar_boss: OrnateBar
var _boss_box: Control
var _boss_name: Label
var _level: Label
var _hp_text: Label
var _timer: Label
var _kills: Label
var _stones: Label
var _gold: Label
var _slots_w: Array = []
var _slots_p: Array = []
var _stick: Joystick
var _curtain: ColorRect
var _curtain_text: VBoxContainer
var _banner: Control
var _modal: Control
var _queue: Array = []         ## modal screens waiting for their turn
var _slot_state := ""
var _boss: Enemy


func _ready() -> void:
	_root = Control.new()
	Ui.full(_root)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_stick = Joystick.new()
	Ui.full(_stick)
	_root.add_child(_stick)
	_build_top()
	_curtain = ColorRect.new()
	_curtain.color = Color(0.02, 0.015, 0.025)
	_curtain.modulate.a = 0.0
	_curtain.visible = false
	Ui.full(_curtain)
	add_child(_curtain)
	_curtain_text = VBoxContainer.new()
	_curtain_text.alignment = BoxContainer.ALIGNMENT_CENTER
	Ui.full(_curtain_text)
	_curtain.add_child(_curtain_text)


func _build_top() -> void:
	# a 720-wide strip, centred so that wide desktop windows look right too
	var top := Control.new()
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	top.offset_left = -360
	top.offset_right = 360
	top.offset_top = TOP + _safe_top()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(top)
	var scrim := TextureRect.new()       # keeps the bars readable on snow and ash
	var dark := Gradient.new()
	dark.offsets = [0.0, 0.62, 1.0]
	dark.colors = [Color(0.03, 0.02, 0.03, 0.78), Color(0.03, 0.02, 0.03, 0.48), Color(0.03, 0.02, 0.03, 0.0)]
	var shade := GradientTexture2D.new()
	shade.gradient = dark
	shade.fill_to = Vector2(0, 1)
	scrim.texture = shade
	scrim.set_anchors_preset(Control.PRESET_TOP_WIDE)
	scrim.offset_bottom = 190 + _safe_top()
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(scrim)
	_root.move_child(scrim, 0)

	_bar_xp = OrnateBar.new()
	_bar_xp.setup("xp", 560)
	_bar_xp.position = Vector2(66, -4)
	top.add_child(_bar_xp)
	_bar_hp = OrnateBar.new()
	_bar_hp.setup("hp", 420)
	_bar_hp.position = Vector2(62, 38)
	top.add_child(_bar_hp)
	_hp_text = Ui.label("", 19, Ui.PARCHMENT, Ui.HEAVY)
	_hp_text.position = Vector2(62, 52)
	_hp_text.size = Vector2(420, 26)
	top.add_child(_hp_text)

	var badge := Ui.picture(Art.tex("ui/badge"), Vector2(96, 102))
	badge.position = Vector2(8, -4)
	top.add_child(badge)
	_level = Ui.label("1", 34, Ui.GOLD, Ui.HEAVY)
	_level.position = Vector2(8, -4)
	_level.size = Vector2(96, 100)
	top.add_child(_level)

	var pause := TextureButton.new()
	pause.texture_normal = Art.tex("ui/pause")
	pause.ignore_texture_size = true
	pause.stretch_mode = TextureButton.STRETCH_SCALE
	pause.position = Vector2(640, -2)
	pause.size = Vector2(72, 72)
	pause.focus_mode = Control.FOCUS_NONE
	pause.pressed.connect(_on_pause)
	top.add_child(pause)

	var plate := Ui.frame("ui/panel", Vector4(72, 34, 72, 34), 0.42)
	plate.position = Vector2(284, 96)
	plate.size = Vector2(152, 54)
	top.add_child(plate)
	_timer = Ui.label("02:30", 28, Ui.PARCHMENT, Ui.HEAVY)
	_timer.position = plate.position
	_timer.size = plate.size
	top.add_child(_timer)

	var skull := Ui.label("처치", 18, Ui.DIM)
	skull.position = Vector2(484, 34)
	skull.size = Vector2(56, 24)
	top.add_child(skull)
	_kills = Ui.label("0", 22, Ui.PARCHMENT, Ui.HEAVY)
	_kills.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_kills.position = Vector2(544, 34)
	_kills.size = Vector2(90, 24)
	top.add_child(_kills)
	var soul := Ui.label("영혼석", 18, Ui.DIM)
	soul.position = Vector2(480, 57)
	soul.size = Vector2(60, 24)
	top.add_child(soul)
	_stones = Ui.label("0", 22, Ui.VIOLET, Ui.HEAVY)
	_stones.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_stones.position = Vector2(544, 57)
	_stones.size = Vector2(120, 24)
	top.add_child(_stones)
	var coin := Ui.label("금화", 18, Ui.DIM)
	coin.position = Vector2(484, 80)
	coin.size = Vector2(56, 24)
	top.add_child(coin)
	_gold = Ui.label("0", 22, Ui.GOLD, Ui.HEAVY)
	_gold.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_gold.position = Vector2(544, 80)
	_gold.size = Vector2(120, 24)
	top.add_child(_gold)

	for i in Db.MAX_WEAPONS:
		_slots_w.append(_slot(top, Vector2(12 + i * 50, 104), 46))
	for i in Db.MAX_PASSIVES:
		_slots_p.append(_slot(top, Vector2(488 + i * 44, 108), 40))

	_boss_box = Control.new()
	_boss_box.position = Vector2(70, 160)
	_boss_box.size = Vector2(580, 110)
	_boss_box.visible = false
	_boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_boss_box)
	_bar_boss = OrnateBar.new()
	_bar_boss.setup("boss", 580)
	_bar_boss.position = Vector2(0, 20)
	_boss_box.add_child(_bar_boss)
	_boss_name = Ui.label("", 25, Color(0.93, 0.76, 0.66), Ui.HEAVY)
	_boss_name.size = Vector2(580, 30)
	_boss_box.add_child(_boss_name)


func _slot(parent: Control, at: Vector2, side: float) -> Dictionary:
	var back := Ui.picture(Art.tex("ui/slot"), Vector2(side, side))
	back.position = at
	back.modulate = Color(1, 1, 1, 0.62)
	parent.add_child(back)
	var icon := Ui.picture(null, Vector2(side, side))
	icon.position = at
	parent.add_child(icon)
	var pips := Ui.label("", 15, Ui.GOLD, Ui.HEAVY)
	pips.position = at + Vector2(side * 0.45, side - 19)
	pips.size = Vector2(side * 0.6, 20)
	parent.add_child(pips)
	return {back = back, icon = icon, pips = pips}


func _safe_top() -> float:
	if not OS.has_feature("mobile"):
		return 0.0
	var window := DisplayServer.window_get_size()
	return DisplayServer.get_display_safe_area().position.y * 1280.0 / maxf(window.y, 1.0)


func move_input() -> Vector2:
	var keys := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	return keys if keys != Vector2.ZERO else _stick.value


func refresh(dt: float) -> void:
	var p := game.player
	_bar_hp.value = p.hp / p.max_hp
	_bar_xp.value = game.xp / Db.xp_needed(game.level)
	_bar_hp.advance(dt)
	_bar_xp.advance(dt)
	_hp_text.text = "%d / %d" % [ceili(p.hp), roundi(p.max_hp)]
	_level.text = str(game.level)
	_kills.text = Ui.commas(game.kills)
	_stones.text = Ui.commas(int(game.stones))
	_gold.text = Ui.commas(int(game.gold))
	_timer.text = "보스" if game.time >= Db.BOSS_TIME else Ui.clock(ceilf(Db.BOSS_TIME - game.time))
	if _boss != null:
		_bar_boss.value = _boss.hp / _boss.max_hp
		_bar_boss.advance(dt)
	var now := str(game.build.weapons) + str(game.build.passives)
	if now != _slot_state:
		_slot_state = now
		_fill_slots()


func _fill_slots() -> void:
	var i := 0
	for id: String in game.build.weapons:
		var lv: int = game.build.weapons[id]
		_slots_w[i].icon.texture = Db.weapon_icon(id, lv)
		_slots_w[i].pips.text = "★" if lv >= Db.WEAPON_EVOLVED else str(lv)
		i += 1
	i = 0
	for id: String in game.build.passives:
		_slots_p[i].icon.texture = Db.passive_icon(id)
		_slots_p[i].pips.text = str(game.build.passives[id])
		i += 1


func set_chapter(n: int) -> void:
	hide_boss()
	var info: Dictionary = Db.CHAPTERS[n]
	banner(info.name, info.place, Ui.PARCHMENT)


func show_boss(e: Enemy) -> void:
	_boss = e
	_boss_name.text = e.info.name
	_boss_box.visible = true
	_bar_boss.value = 1.0
	_bar_boss.snap()
	_boss_box.modulate.a = 0.0
	create_tween().tween_property(_boss_box, "modulate:a", 1.0, 0.5)


func hide_boss() -> void:
	_boss = null
	_boss_box.visible = false


## Large words across the upper middle of the screen.
func banner(title: String, sub: String, color: Color) -> void:
	if _banner != null:
		_banner.queue_free()
	_banner = Control.new()
	Ui.full(_banner)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_banner)
	var band := TextureRect.new()
	var g := Gradient.new()
	g.offsets = [0.0, 0.45, 1.0]
	g.colors = [Color(0.02, 0.01, 0.02, 0.82), Color(0.02, 0.01, 0.02, 0.6), Color(0.02, 0.01, 0.02, 0)]
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	band.texture = gt
	band.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	band.set_anchors_preset(Control.PRESET_HCENTER_WIDE)
	band.anchor_top = 0.27
	band.anchor_bottom = 0.27
	band.offset_top = -92
	band.offset_bottom = 92
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_child(band)
	var s := Ui.label(sub, 24, Ui.DIM.lightened(0.15))
	s.set_anchors_preset(Control.PRESET_FULL_RECT)
	s.offset_bottom = -84
	band.add_child(s)
	var t := Ui.label(title, 54, color, Ui.TITLE)
	t.set_anchors_preset(Control.PRESET_FULL_RECT)
	t.offset_top = 30
	band.add_child(t)
	var tw := _banner.create_tween()
	_banner.modulate.a = 0.0
	tw.tween_property(_banner, "modulate:a", 1.0, 0.25)
	tw.tween_interval(1.7)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.5)
	tw.tween_callback(_banner.queue_free)
	tw.tween_callback(func() -> void: _banner = null)


func curtain(closing: bool) -> void:
	if closing:
		for c in _curtain_text.get_children():
			c.queue_free()
		var info: Dictionary = Db.CHAPTERS[game.chapter + 1]
		_curtain_text.add_child(Ui.label(info.place, 28, Ui.DIM))
		_curtain_text.add_child(Ui.label(info.name, 62, Ui.PARCHMENT, Ui.TITLE))
		_curtain.visible = true
		var t := create_tween()
		t.tween_property(_curtain, "modulate:a", 1.0, 0.6)
		t.tween_interval(0.9)
		await t.finished
	else:
		var t := create_tween()
		t.tween_property(_curtain, "modulate:a", 0.0, 0.6)
		await t.finished
		_curtain.visible = false


# ---------------------------------------------------------------------- modals
func _open(build_screen: Callable) -> void:
	_queue.append(build_screen)
	if _modal == null:
		_next_modal()


func _next_modal() -> void:
	if _queue.is_empty():
		return
	get_tree().paused = true
	_stick.release()
	if _banner != null:
		_banner.visible = false
	_modal = Control.new()
	Ui.full(_modal)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.012, 0.025, 0.74)
	Ui.full(shade)
	_modal.add_child(shade)
	add_child(_modal)
	_queue.pop_front().call(_modal)


func close_modal() -> void:
	if _modal != null:
		_modal.queue_free()
		_modal = null
	get_tree().paused = false
	if not _queue.is_empty():
		_next_modal()
	elif _banner != null:
		_banner.visible = true


func _centre(parent: Control, size: Vector2) -> Control:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_CENTER)
	c.offset_left = -size.x * 0.5
	c.offset_right = size.x * 0.5
	c.offset_top = -size.y * 0.5
	c.offset_bottom = size.y * 0.5
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	return c


func show_level_up(choices: Array) -> void:
	_open(func(modal: Control) -> void:
		var box := _centre(modal, Vector2(708, 820))
		var title := Ui.label("레벨 %d" % game.level, 58, Ui.GOLD, Ui.TITLE)
		title.size = Vector2(708, 70)
		box.add_child(title)
		var sub := Ui.label("밤을 견딜 힘을 고르라", 25, Ui.DIM.lightened(0.2))
		sub.position.y = 78
		sub.size = Vector2(708, 34)
		box.add_child(sub)
		var w := 230.0
		var x0 := (708.0 - w * choices.size() - 9.0 * (choices.size() - 1)) * 0.5
		for i in choices.size():
			var card := ChoiceCard.new()
			card.build(choices[i], game.build)
			card.position = Vector2(x0 + i * (w + 9.0), 142)
			card.chosen.connect(func() -> void:
				close_modal()
				game.take_choice(choices[i]))
			box.add_child(card)
			Ui.pop_in(card, i * 0.07))


func show_chest(id: String, gained: Array) -> void:
	_open(func(modal: Control) -> void:
		var box := _centre(modal, Vector2(640, 860))
		var title := Ui.label(Db.PICKUPS[id].name, 50, Ui.GOLD, Ui.TITLE)
		title.size = Vector2(640, 64)
		box.add_child(title)
		var chest := Ui.picture(Art.tex("pickups/" + id), Vector2(240, 210))
		chest.position = Vector2(200, 84)
		box.add_child(chest)
		Ui.pop_in(chest)
		for i in gained.size():
			var row := _reward_row(gained[i])
			row.position = Vector2(50, 324 + i * 128)
			box.add_child(row)
			Ui.pop_in(row, 0.25 + i * 0.16)
		var ok := Ui.button("받아들인다", Vector2(340, 84), 30, true)
		ok.position = Vector2(150, 334 + gained.size() * 128)
		ok.pressed.connect(close_modal)
		box.add_child(ok))


func _reward_row(g: Dictionary) -> Control:
	var row := Control.new()
	row.size = Vector2(540, 116)
	var back := Ui.panel(0.7)
	Ui.full(back)
	row.add_child(back)
	var icon := Ui.picture(ChoiceCard.icon_of(g), Vector2(84, 88))
	icon.position = Vector2(20, 14)
	row.add_child(icon)
	var name_label := Ui.label(ChoiceCard.name_of(g), 28, Ui.GOLD if g.kind == "evolve" else Ui.PARCHMENT, Ui.HEAVY)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_label.position = Vector2(120, 16)
	name_label.size = Vector2(400, 38)
	row.add_child(name_label)
	var d := Ui.label(ChoiceCard.text_of(g).replace("\n", " "), 21, Ui.DIM.lightened(0.2))
	d.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	d.position = Vector2(120, 58)
	d.size = Vector2(405, 40)
	row.add_child(d)
	return row


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		_on_pause()


func _notification(what: int) -> void:
	# never let a phone call or alt-tab kill the hero
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_GO_BACK_REQUEST] and is_node_ready():
		_on_pause()


func _on_pause() -> void:
	if _modal != null or game.state in [Game.State.DEAD, Game.State.WON, Game.State.TRANSITION] or game.pilot != null:
		return
	Sfx.ui("click")
	_open(_build_pause)


func _build_pause(modal: Control) -> void:
	var box := _centre(modal, Vector2(620, 1000))
	var title := Ui.label("잠시 멈춤", 58, Ui.PARCHMENT, Ui.TITLE)
	title.size = Vector2(620, 74)
	box.add_child(title)
	var sub := Ui.label("%s · %s · 레벨 %d" % [Db.CHAPTERS[game.chapter].place, Db.CHAPTERS[game.chapter].name, game.level], 24, Ui.DIM)
	sub.position.y = 84
	sub.size = Vector2(620, 34)
	box.add_child(sub)
	var back := Ui.panel()
	back.position = Vector2(10, 136)
	back.size = Vector2(600, 330)
	box.add_child(back)
	var i := 0
	for id: String in game.build.weapons:
		_pause_icon(box, Vector2(44 + i * 108, 160), Db.weapon_icon(id, game.build.weapons[id]), "Lv.%d" % game.build.weapons[id] if game.build.weapons[id] < 7 else "진화", 92)
		i += 1
	i = 0
	for id: String in game.build.passives:
		_pause_icon(box, Vector2(44 + i * 108, 314), Db.passive_icon(id), "Lv.%d" % game.build.passives[id], 84)
		i += 1
	var y := 496.0
	for entry: Array in [["계속하기", close_modal, true], ["진화 도감", _open_over.bind("codex"), false], ["설정", _open_over.bind("settings"), false], ["포기하고 돌아가기", _give_up, false]]:
		var b := Ui.button(entry[0], Vector2(400, 88), 30, entry[2])
		b.position = Vector2(110, y)
		b.pressed.connect(entry[1])
		box.add_child(b)
		y += 104.0


func _pause_icon(box: Control, at: Vector2, tex: Texture2D, text: String, side: float) -> void:
	var p := Ui.picture(tex, Vector2(side, side))
	p.position = at
	box.add_child(p)
	var l := Ui.label(text, 19, Ui.GOLD, Ui.HEAVY)
	l.position = at + Vector2(0, side + 2)
	l.size = Vector2(side, 26)
	box.add_child(l)


func _open_over(which: String) -> void:
	var screen: Control = CodexScreen.new() if which == "codex" else SettingsScreen.new()
	add_child(screen)
	screen.closed.connect(screen.queue_free)


func _give_up() -> void:
	close_modal()
	game.abandon()


func _exit_tree() -> void:
	get_tree().paused = false
