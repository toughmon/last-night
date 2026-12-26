class_name ChoiceCard
extends Control
## One of the three arched level-up cards.

signal chosen

const SIZE := Vector2(230, 520)


static func icon_of(c: Dictionary) -> Texture2D:
	match c.kind:
		"weapon", "evolve":
			return Db.weapon_icon(c.id, c.level)
		"passive":
			return Db.passive_icon(c.id)
	return Art.tex("pickups/" + c.id)


static func name_of(c: Dictionary) -> String:
	match c.kind:
		"weapon", "evolve":
			return Db.weapon_name(c.id, c.level)
		"passive":
			return Db.PASSIVES[c.id].name
		"heal":
			return "따뜻한 식사"
	return "영혼석"


static func text_of(c: Dictionary) -> String:
	match c.kind:
		"weapon", "evolve":
			var w: Dictionary = Db.WEAPONS[c.id]
			return w.desc if c.level == 1 else w.ups[c.level - 1]
		"passive":
			return Db.PASSIVES[c.id].desc
		"heal":
			return "체력을 30% 회복한다"
	return "영혼석 25개를 얻는다"


func build(c: Dictionary, owned: Build) -> void:
	size = SIZE
	custom_minimum_size = SIZE
	var evolve: bool = c.kind == "evolve"
	var frame := Ui.frame("ui/card", Vector4(44, 178, 44, 84), SIZE.x / 266.0)
	Ui.full(frame)
	frame.tint = Color(1.55, 1.12, 0.78) if evolve else (Color(1.15, 1.1, 1.1) if c.kind != "passive" else Color(0.98, 1.08, 1.22))
	add_child(frame)

	var icon := Ui.picture(icon_of(c), Vector2(112, 116))
	icon.position = Vector2(59, 92)
	add_child(icon)
	var tag := "새 무기" if c.kind == "weapon" and c.level == 1 else ("새 유물" if c.kind == "passive" and c.level == 1 else "Lv.%d" % c.level)
	if evolve:
		tag = "최종 진화"
	elif c.level == 0:
		tag = "축복"
	elif c.kind == "weapon" and c.level == 4:
		tag = "Lv.4 · 2단계"
	var tag_label := Ui.label(tag, 20, Ui.GOLD if evolve or c.level == 1 or c.level == 4 else Ui.DIM.lightened(0.15), Ui.HEAVY)
	tag_label.position = Vector2(28, 212)
	tag_label.size = Vector2(174, 28)
	add_child(tag_label)
	var name_label := Ui.label(Ui.keep_words(name_of(c)), 25, Ui.PARCHMENT, Ui.HEAVY)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.position = Vector2(26, 240)
	name_label.size = Vector2(178, 62)
	add_child(name_label)
	var body := Ui.label(Ui.keep_words(text_of(c)), 19, Ui.DIM.lightened(0.28))
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	body.position = Vector2(30, 298)
	body.size = Vector2(170, 62)
	add_child(body)
	_hint(c, owned)

	var hit := Button.new()
	hit.flat = true
	hit.focus_mode = Control.FOCUS_NONE
	for state: String in ["normal", "hover", "pressed", "focus"]:
		hit.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	Ui.full(hit)
	hit.mouse_entered.connect(func() -> void: frame.tint = frame.tint.lightened(0.12))
	hit.pressed.connect(func() -> void:
		Sfx.ui("choose")
		chosen.emit())
	add_child(hit)


## Shows the partner needed for the final evolution.
func _hint(c: Dictionary, owned: Build) -> void:
	var partner := ""
	var tex: Texture2D
	var have := false
	if c.kind == "weapon":
		partner = Db.WEAPONS[c.id].pair
		tex = Db.passive_icon(partner)
		have = owned.passives.has(partner)
	elif c.kind == "passive":
		partner = Db.partner_of(c.id)
		tex = Db.weapon_icon(partner, 1)
		have = owned.weapons.has(partner)
	if partner == "":
		return
	var l := Ui.label("진화 짝", 16, Ui.GOLD if have else Ui.DIM)
	l.position = Vector2(38, 382)
	l.size = Vector2(80, 36)
	add_child(l)
	var p := Ui.picture(tex, Vector2(48, 48))
	p.position = Vector2(126, 376)
	p.modulate = Color.WHITE if have else Color(0.55, 0.52, 0.55)
	add_child(p)
