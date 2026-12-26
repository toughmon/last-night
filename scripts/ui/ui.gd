class_name Ui
extends RefCounted
## Shared look of all menus: fonts, colours and ornate frames cut from the UI sheet.

const PARCHMENT := Color(0.93, 0.88, 0.79)
const DIM := Color(0.66, 0.60, 0.53)
const GOLD := Color(0.90, 0.72, 0.40)
const CRIMSON := Color(0.80, 0.22, 0.19)
const VIOLET := Color(0.72, 0.58, 0.95)
const BODY := preload("res://assets/fonts/NanumMyeongjo-Bold.ttf")
const HEAVY := preload("res://assets/fonts/NanumMyeongjo-ExtraBold.ttf")
const TITLE := preload("res://assets/fonts/SongMyung-Regular.ttf")


## Korean may break between any two syllables; joiners keep whole words together.
static func keep_words(text: String) -> String:
	var out := ""
	for i in text.length():
		out += text[i]
		if i + 1 < text.length() and text.unicode_at(i) >= 0xAC00 and not text[i + 1] in [" ", "\n"]:
			out += "\u2060"
	return out


static func label(text: String, size := 24, color := PARCHMENT, font: Font = BODY) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.035, 0.05, 0.9))
	l.add_theme_constant_override("outline_size", maxi(4, size / 6))
	l.add_theme_constant_override("line_spacing", 2)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func picture(tex: Texture2D, size: Vector2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = size
	t.size = size
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return t


## Ornate frame: `margins` are left, top, right, bottom in texture pixels;
## `scale` shrinks the ornament without shrinking the box.
static func frame(key: String, margins: Vector4, scale := 1.0) -> NineFrame:
	var f := NineFrame.new()
	f.setup(Art.tex(key), margins, scale)
	return f


static func panel(scale := 0.8) -> NineFrame:
	return frame("ui/slot", Vector4(30, 30, 30, 30), scale)


static func button(text: String, size := Vector2(380, 84), font_size := 30, primary := false) -> OrnateButton:
	var b := OrnateButton.new()
	b.build(text, size, font_size, primary)
	return b


## Button to the upgrades, with the number of those the player can pay for.
static func upgrade_button(size: Vector2, font_size: int) -> OrnateButton:
	var b := button("능력 강화", size, font_size)
	var n := Save.upgrades_in_reach()
	if n > 0:
		var seal := picture(Art.tex("ui/badge"), Vector2(50, 53))
		seal.position = Vector2(size.x - 42, -16)
		b.add_child(seal)
		var count := label(str(n), 21, GOLD, HEAVY)
		count.position = seal.position
		count.size = Vector2(50, 53)
		b.add_child(count)
	return b


static func full(c: Control) -> Control:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c


static func clock(seconds: float) -> String:
	return "%02d:%02d" % [int(seconds) / 60, int(seconds) % 60]


static func commas(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if n < 0 else "") + s + out


## Chapter painting behind a menu, darkened, drifting slowly.
static func backdrop(chapter: int, dim: float) -> Control:
	var holder := Control.new()
	full(holder)
	holder.clip_contents = true
	holder.mouse_filter = Control.MOUSE_FILTER_STOP
	var img := TextureRect.new()
	img.texture = load("res://assets/backgrounds/ch%d.webp" % chapter)
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	full(img)
	img.offset_left = -60
	img.offset_right = 60
	holder.add_child(img)
	var t := img.create_tween().set_loops()
	t.tween_property(img, "position:x", 0.0, 14.0).set_trans(Tween.TRANS_SINE)
	t.tween_property(img, "position:x", -120.0, 14.0).set_trans(Tween.TRANS_SINE)
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.022, 0.035, dim)
	full(shade)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(shade)
	return holder


static func pop_in(c: Control, delay := 0.0) -> void:
	c.pivot_offset = c.size * 0.5
	var target := c.scale
	c.scale = target * 0.85
	c.modulate.a = 0.0
	var t := c.create_tween().set_parallel()
	t.tween_property(c, "scale", target, 0.24).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "modulate:a", 1.0, 0.16).set_delay(delay)
