class_name SkinsScreen
extends MenuScreen

signal open_pressed(screen: String)

var _chosen := ""
var _portrait: TextureRect
var _crow: TextureRect
var _name: Label
var _line: Label
var _rarity: Label
var _wear: OrnateButton
var _cells: Dictionary = {}
var _silhouette := ShaderMaterial.new()


func heading() -> String:
	return "스킨"


func compose() -> void:
	_silhouette.shader = preload("res://shaders/silhouette.gdshader")
	_portrait = Ui.picture(null, Vector2(420, 460))
	_portrait.position = Vector2(150, 108)
	stage.add_child(_portrait)
	_crow = Ui.picture(null, Vector2(130, 130))
	_crow.position = Vector2(540, 420)
	stage.add_child(_crow)
	_rarity = text("", Vector2(0, 572), Vector2(720, 30), 22, Ui.GOLD, Ui.HEAVY)
	_name = text("", Vector2(0, 600), Vector2(720, 50), 40, Ui.PARCHMENT, Ui.TITLE)
	_line = text("", Vector2(0, 650), Vector2(720, 32), 23, Ui.DIM.lightened(0.15))
	_wear = Ui.button("", Vector2(330, 82), 28, true)
	_wear.position = Vector2(195, 690)
	_wear.pressed.connect(_on_wear)
	stage.add_child(_wear)
	for i in Db.SKIN_ORDER.size():
		_cell(Db.SKIN_ORDER[i], Vector2(24 + (i % 4) * 170, 790 + (i / 4) * 240))
	_select(Save.skin)


func _cell(id: String, at: Vector2) -> void:
	var c := Control.new()
	c.position = at
	c.size = Vector2(162, 230)
	stage.add_child(c)
	var art: TextureRect
	if id == "default" or (id == "eclipse" and not Save.owns(id)):
		# the base knight has no card, and the legend may only show an outline
		var f := Ui.panel(0.55)
		f.size = Vector2(152, 222)
		f.position = Vector2(5, 4)
		c.add_child(f)
		art = Ui.picture(Art.tex("portrait/" + id), Vector2(132, 196))
		art.position = Vector2(15, 17)
	else:
		art = Ui.picture(Art.tex("cards/" + id), Vector2(162, 230))
		art.stretch_mode = TextureRect.STRETCH_SCALE      # the painted cards differ a little in shape
	c.add_child(art)
	if not Save.owns(id):
		if id == "eclipse":
			art.material = _silhouette
		else:
			art.modulate = Color(0.42, 0.40, 0.44)
		c.add_child(LockIcon.new())
	var ring := ReferenceRect.new()
	ring.border_color = Ui.GOLD
	ring.border_width = 3.0
	ring.editor_only = false
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Ui.full(ring)
	c.add_child(ring)
	var hit := Button.new()
	hit.flat = true
	hit.focus_mode = Control.FOCUS_NONE
	for state: String in ["normal", "hover", "pressed", "focus"]:
		hit.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	Ui.full(hit)
	hit.pressed.connect(func() -> void:
		Sfx.ui("click")
		_select(id))
	c.add_child(hit)
	_cells[id] = ring


func _select(id: String) -> void:
	_chosen = id
	var s: Dictionary = Db.SKINS[id]
	var owned := Save.owns(id)
	var hidden := id == "eclipse" and not owned
	_portrait.texture = Art.tex("portrait/" + id)
	_portrait.material = _silhouette if hidden else null
	_portrait.modulate = Color.WHITE if owned or hidden else Color(0.5, 0.48, 0.52)
	_crow.texture = null if id == "default" else Art.tex("hero/eclipse/crow" if id == "eclipse" else "crow/" + id)
	_crow.material = _silhouette if hidden else null
	_crow.modulate = _portrait.modulate
	_rarity.text = ("★★★★★  전설" if id == "eclipse" else s.rarity)
	_name.text = s.name
	_line.text = "뽑기에서 만날 수 있다" if not owned else s.title
	_wear.text = "착용 중" if Save.skin == id else ("착용하기" if owned else "뽑기로 이동")
	_wear.set_enabled(Save.skin != id)
	for k: String in _cells:
		_cells[k].visible = k == id


func _on_wear() -> void:
	if Save.owns(_chosen):
		Save.select_skin(_chosen)
		Sfx.ui("choose")
		_select(_chosen)
	else:
		open_pressed.emit("gacha")
