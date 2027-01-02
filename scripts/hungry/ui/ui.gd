extends RefCounted
## Кирпичики интерфейса новой игры: подписи, плашки, кнопки, шкалы. Размеры в точках окна 1280×720.

const Art := preload("res://scripts/art.gd")
const BG := Color("#14162b")
const PAN := Color("#20233f")
const DEEP := Color("#191c36")
const LIT := Color("#333a68")
const SHOW := Color("#2b3160")
const WARM := Color("#3b3348")
const EDGE := Color("#4b5985")
const OFF := Color("#56639a")
const INK := Color("#f1f0e8")
const DIM := Color("#b9c0de")
const ACC := Color("#a6ed91")
const GOLD := Color("#ffd58a")
const PINK := Color("#ffb3d1")
const HOT := Color("#ed629f")
const GLUT := Color("#ff8fbf")
const LEFT := HORIZONTAL_ALIGNMENT_LEFT
const MID := HORIZONTAL_ALIGNMENT_CENTER
const RIGHT := HORIZONTAL_ALIGNMENT_RIGHT

static var head: Font = preload("res://assets/fonts/RussoOne-Regular.ttf")
static var body: Font = weight(450)
static var bold: Font = weight(600)

static func weight(w: int) -> Font:
	var f := FontVariation.new()
	f.base_font = preload("res://assets/fonts/Rubik.ttf")
	f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): w}
	return f

static func lab(t: String, sz: int, col := INK, f: Font = null, al := LEFT, wrap := false) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", f if f else body)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = al
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

static func full(c: Control) -> Control:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c

static func row(gap := 10, al := BoxContainer.ALIGNMENT_BEGIN) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.alignment = al
	r.add_theme_constant_override("separation", gap)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

static func col(gap := 6, al := BoxContainer.ALIGNMENT_BEGIN) -> VBoxContainer:
	var c := VBoxContainer.new()
	c.alignment = al
	c.add_theme_constant_override("separation", gap)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

static func space(w := 0.0, h := 0.0, grow := false) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if grow:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c

static func plate(bg: Color, edge: Color, pad := 12, rad := 12, wd := 2) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(wd)
	s.set_corner_radius_all(rad)
	s.set_content_margin_all(pad)
	return s

static func panel(inside: Control, bg := PAN, edge := EDGE, pad := 12, rad := 12) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", plate(bg, edge, pad, rad))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(inside)
	return p

static func btn(t: String, sz := 18, kind := "no") -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", head)
	b.add_theme_font_size_override("font_size", sz)
	paint(b, kind)
	return b

## yes — главная, зелёная; no — обычная; ghost — одни слова.
static func paint(b: Button, kind: String) -> void:
	var ink := BG if kind == "yes" else DIM if kind == "ghost" else INK
	var q: Dictionary = {
		"yes": [[ACC, ACC], [ACC.lightened(0.3), INK], [ACC.darkened(0.2), ACC]],
		"no": [[PAN, EDGE], [LIT, ACC], [DEEP, ACC]],
		"ghost": [[Color(PAN, 0), Color(PAN, 0)], [Color(LIT, 0.6), Color(LIT, 0)], [DEEP, DEEP]],
	}
	var names := ["normal", "hover", "pressed"]
	for i in 3:
		b.add_theme_stylebox_override(names[i], plate(q[kind][i][0], q[kind][i][1], 10))
	b.add_theme_stylebox_override("disabled", plate(Color(PAN, 0.6), Color(EDGE, 0.5), 10))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, ink)
	b.add_theme_color_override("font_disabled_color", Color(DIM, 0.6))

## Плитка: кнопка со своим фоном. on — выбрана, dim — закрыта.
static func tile(w: float, h: float, on := false, dim := false, bg := PAN, edge := EDGE) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(w, h)
	mark(b, on, dim, bg, edge)
	return b

static func mark(b: Button, on: bool, dim := false, bg := PAN, edge := EDGE) -> void:
	var rim := ACC if on else Color(edge, 0.45) if dim else edge
	var fill := LIT if on else DEEP if dim else bg
	b.add_theme_stylebox_override("normal", plate(fill, rim, 0, 10))
	b.add_theme_stylebox_override("disabled", plate(fill, rim, 0, 10))
	b.add_theme_stylebox_override("hover", plate(fill.lightened(0.08), ACC, 0, 10))
	b.add_theme_stylebox_override("pressed", plate(DEEP, ACC, 0, 10))

## Столбик внутри кнопки: она сама детей не раскладывает.
static func inside(b: Button, pad := 10, gap := 5, al := BoxContainer.ALIGNMENT_BEGIN) -> VBoxContainer:
	var v := col(gap, al)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, pad)
	b.add_child(v)
	return v

## dark: 0 — как есть, 1 — закрыто, 2 — тайна, один силуэт.
static func pic(art: String, w: float, h: float, dark := 0) -> TextureRect:
	var p := TextureRect.new()
	p.texture = Art.tex(art)
	p.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	p.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	p.custom_minimum_size = Vector2(w, h)
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.modulate = [Color.WHITE, Color(0.3, 0.32, 0.44), Color(0.05, 0.06, 0.12)][dark]
	return p

## Картинка на подложке: витрина сверху подробностей.
static func stage(art: String, h: float, ph: float, dark := 0) -> PanelContainer:
	var p := panel(pic(art, ph * 1.5, ph, dark), SHOW, SHOW, 0, 10)
	p.custom_minimum_size.y = h
	return p

static func pips(n: int, m: int, s := 7.0, col := ACC, gap := 3.0) -> Control:
	var c := space(m * s + (m - 1) * gap, s)
	c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.draw.connect(func():
		for i in m:
			c.draw_rect(Rect2(i * (s + gap), 0, s, s), col if i < n else OFF))
	return c

static func meter(k: float, w: float, h := 8.0, col := ACC) -> Control:
	var c := space(w, h)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if w == 0:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.draw.connect(func(): gauge(c, Rect2(0, 0, c.size.x, h), k, col))
	return c

static func gauge(c: CanvasItem, r: Rect2, k: float, col: Color, back := Color("#333d63")) -> void:
	var s := StyleBoxFlat.new()
	s.set_corner_radius_all(int(r.size.y / 2))
	s.bg_color = back
	c.draw_style_box(s, r)
	k = clampf(k, 0, 1)
	if k > 0:
		s = s.duplicate()
		s.bg_color = col
		c.draw_style_box(s, Rect2(r.position, Vector2(maxf(r.size.y, r.size.x * k), r.size.y)))

## Клавиша.
static func key(t: String) -> PanelContainer:
	var p := panel(lab(t, 15, BG, head, MID), INK, INK, 3, 6)
	p.custom_minimum_size = Vector2(28, 28)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return p

static func wipe(box: Node) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()

static func cap(t: String) -> String:
	return t[0].to_upper() + t.substr(1) if t != "" else ""

static func mmss(t: float) -> String:
	return "%d:%02d" % [int(t) / 60, int(t) % 60]
