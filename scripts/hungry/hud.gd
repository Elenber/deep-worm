extends CanvasLayer
## Полоски вылазки, логово с улучшениями и пауза.

const Tune := preload("res://scripts/hungry/tune.gd")
const Art := preload("res://scripts/art.gd")
const BG := Color("#191b32")
const INK := Color("#f1f0e8")
const DIM := Color("#a7aecf")
const ACC := Color("#a6ed91")
const RED := Color("#ed629f")
const PANEL := Color("#20233f")
const EDGE := Color("#39466b")

var g
var font: Font = preload("res://assets/fonts/RussoOne-Regular.ttf")
var run: Control
var bar: Control
var msg: Label
var tip: Label
var den: Control
var title: Label
var result: Label
var purse: Label
var how: Label
var grid: GridContainer
var go: Button
var mute: Button
var pause: Control
var red := 0.0
var msg_t := 0.0
var cards := {}

func setup(game) -> void:
	g = game
	var root: Control = full(Control.new())
	root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	run = full(Control.new())
	run.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(run)
	bar = full(Control.new())
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.draw.connect(draw_bar)
	run.add_child(bar)
	msg = text("", 46, ACC)
	msg.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	place(msg, 0.24)
	run.add_child(msg)
	tip = text("", 20, INK)
	place(tip, 0.84)
	run.add_child(tip)

	den = full(ColorRect.new())
	den.color = Color(0.08, 0.085, 0.17, 0.86)
	root.add_child(den)
	var mid: Control = full(CenterContainer.new())
	den.add_child(mid)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	mid.add_child(col)
	title = text("Прожорливый", 44, INK)
	col.add_child(title)
	result = text("", 18, DIM)
	col.add_child(result)
	how = text("Веди червя мышью: под землёй он плывёт, из-под земли вылетает.\nЛевая кнопка или Shift — разгон. В полёте это рывок к курсору; наелся — рывок вернулся.\nСъедобно всё. Чем больше съел, тем крупнее вырос. Попадания отнимают время.", 19, INK)
	col.add_child(how)
	grid = GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	col.add_child(grid)
	for k in Tune.UPS:
		grid.add_child(card(k))
	purse = text("", 24, ACC)
	col.add_child(purse)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	col.add_child(row)
	go = button("На охоту", 26, true)
	go.custom_minimum_size = Vector2(300, 58)
	go.pressed.connect(func(): g.begin())
	row.add_child(go)
	mute = button("", 16)
	mute.pressed.connect(flip_mute)
	row.add_child(mute)

	pause = full(ColorRect.new())
	pause.color = Color(0.08, 0.085, 0.17, 0.75)
	root.add_child(pause)
	var pm: Control = full(CenterContainer.new())
	pause.add_child(pm)
	var pc := VBoxContainer.new()
	pc.add_theme_constant_override("separation", 12)
	pm.add_child(pc)
	pc.add_child(text("Пауза", 40, INK))
	var on := button("Продолжить", 22, true)
	on.custom_minimum_size = Vector2(300, 52)
	on.pressed.connect(func():
		g.paused = false
		show_pause(false))
	pc.add_child(on)
	var end := button("Закончить вылазку", 18)
	end.pressed.connect(func():
		show_pause(false)
		g.paused = false
		g.finish())
	pc.add_child(end)
	pause.visible = false

func full(c):
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	return c

func place(l: Label, y: float) -> void:
	l.anchor_left = 0
	l.anchor_right = 1
	l.anchor_top = y
	l.anchor_bottom = y
	l.offset_left = 0
	l.offset_right = 0

func text(t: String, sz: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", BG)
	l.add_theme_constant_override("outline_size", 8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func style(bg: Color, edge: Color, pad := 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(2)
	s.set_corner_radius_all(8)
	s.set_content_margin_all(pad)
	return s

func button(t: String, sz: int, main := false) -> Button:
	var b := Button.new()
	b.text = t
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", sz)
	paint(b, main)
	return b

func paint(b: Button, main: bool) -> void:
	b.add_theme_stylebox_override("normal", style(ACC if main else PANEL, ACC if main else EDGE))
	b.add_theme_stylebox_override("hover", style(ACC.lightened(0.3) if main else EDGE, ACC))
	b.add_theme_stylebox_override("pressed", style(ACC.darkened(0.2) if main else BG, ACC))
	b.add_theme_stylebox_override("disabled", style(Color(PANEL, 0.6), EDGE.darkened(0.3)))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, BG if main else INK)
	b.add_theme_color_override("font_disabled_color", DIM.darkened(0.25))

## Карточка улучшения — одна большая кнопка.
func card(k: String) -> Button:
	var u: Dictionary = Tune.UPS[k]
	var b := button("", 16)
	b.custom_minimum_size = Vector2(228, 190)
	b.pressed.connect(func():
		if g.buy(k):
			refresh())
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 4)
	b.add_child(v)
	var pic := TextureRect.new()
	pic.texture = Art.tex(u.art)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size = Vector2(0, 54)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(pic)
	v.add_child(text(u.n, 18, INK))
	var d := text(u.d, 14, DIM)
	d.remove_theme_font_override("font")
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(d)
	var foot := text("", 16, ACC)
	v.add_child(foot)
	cards[k] = {"b": b, "foot": foot}
	return b

func refresh() -> void:
	for k in cards:
		var lvl: int = g.up(k)
		var mx: int = Tune.UPS[k].max
		var done := lvl >= mx
		var ok: bool = g.can_buy(k)
		cards[k].b.disabled = not ok
		cards[k].foot.text = "●".repeat(lvl) + "○".repeat(mx - lvl) + ("   готово" if done else "   %d" % g.price(k))
		cards[k].foot.add_theme_color_override("font_color", ACC if ok or done else DIM)
	purse.text = "Корм: %d" % int(g.save.food)
	mute.text = "Звук: нет" if int(g.save.mute) else "Звук: есть"

func flip_mute() -> void:
	g.save.mute = 1 - int(g.save.mute)
	g.apply_mute()
	g.store()
	refresh()

func show_den() -> void:
	run.visible = false
	den.visible = true
	pause.visible = false
	var fresh := int(g.save.runs) == 0
	how.visible = fresh
	grid.visible = not fresh
	purse.visible = not fresh
	result.visible = not fresh
	title.text = "Прожорливый"
	go.text = "На охоту"
	if not fresh:
		result.text = "Лучшая вылазка: %d%% города" % roundi(float(g.save.best) * 100)
		if g.clock > 0:
			title.text = "Город съеден!" if g.won_now else "Наелся: %d%% города" % floori(g.city.share() * 100)
			var bits: Array = ["корм +%d" % roundi(g.food), "размер: %s" % Tune.NAMES[g.stage]]
			if g.best_combo >= 5:
				bits.append("лучший полёт ×%d" % g.best_combo)
			if g.events.done > 0:
				bits.append("событий собрано %d" % g.events.done)
			if g.hits > 0:
				bits.append("попаданий %d" % g.hits)
			bits.append("новый рекорд!" if g.new_best else "рекорд %d%%" % roundi(float(g.save.best) * 100))
			result.text = "   ·   ".join(bits)
			go.text = "Ещё раз"
	refresh()

func show_run() -> void:
	den.visible = false
	pause.visible = false
	run.visible = true
	msg.text = ""
	msg_t = 0.0

func show_pause(on: bool) -> void:
	pause.visible = on

func flash(t: String) -> void:
	msg.text = t
	msg_t = 1.8

func pulse() -> void:
	red = 1.0

func tick(dt: float) -> void:
	red = move_toward(red, 0.0, dt * 2.5)
	msg_t -= dt
	msg.modulate.a = clampf(msg_t * 2, 0, 1)
	if not run.visible:
		return
	tip.text = ""
	if int(g.save.runs) <= 2:
		if g.clock < 7:
			tip.text = "Разгонись под землёй и вылети под домом: держи левую кнопку мыши"
		elif g.clock < 16:
			tip.text = "В воздухе жми ещё раз: рывок к курсору. Наелся — рывок вернулся"
	bar.queue_redraw()

## Сверху одна полоска времени, под ней рост; по бокам город и корм.
func draw_bar() -> void:
	var W: float = bar.size.x
	var wd := minf(560, W * 0.45)
	var x := (W - wd) / 2
	var k: float = clampf(g.left / g.span, 0, 1)
	var low: bool = g.left < 15
	var col := RED if low and int(g.now * 5) % 2 == 0 else ACC
	bar.draw_rect(Rect2(x - 4, 14, wd + 8, 30), BG)
	bar.draw_rect(Rect2(x, 18, wd, 22), EDGE)
	bar.draw_rect(Rect2(x, 18, wd * k, 22), col.lerp(RED, red))
	put("%d" % ceili(g.left), x, 36, wd, 20, INK)
	# до следующего размера
	var s: float = g.size()
	var n: int = g.stage
	var grow := 1.0
	if n + 1 < Tune.STAGES.size():
		grow = clampf((s - Tune.STAGES[n]) / (Tune.STAGES[n + 1] - Tune.STAGES[n]), 0, 1)
	bar.draw_rect(Rect2(x - 4, 48, wd + 8, 12), BG)
	bar.draw_rect(Rect2(x, 51, wd * grow, 6), Color("#ffd58a"))
	put(Tune.NAMES[n], x, 80, wd, 17, INK)
	var ev: String = g.events.label()
	if ev != "":
		put(ev, x, 106, wd, 18, Color("#ffd58a"))
	if g.events.siren > 0:
		edges(0.24 + 0.1 * sin(g.now * 6))
	var at = g.events.mark()
	if at != null:
		arrow(at)
	put("Город: %d%%" % floori(g.city.share() * 100), 24, 40, 260, 24, INK, HORIZONTAL_ALIGNMENT_LEFT)
	put("Корм: %d" % roundi(g.food), W - 284, 40, 260, 24, ACC, HORIZONTAL_ALIGNMENT_RIGHT)
	if g.combo >= 5:
		put("×%d" % g.combo, W - 284, 72, 260, 26, Color("#ffd58a"), HORIZONTAL_ALIGNMENT_RIGHT)

## Розовые края экрана, пока воет сирена.
func edges(a: float) -> void:
	var W: float = bar.size.x
	var H: float = bar.size.y
	var on := Color(RED, a)
	var no := Color(RED, 0)
	for q in [[Vector2(0, 0), Vector2(0, H), Vector2(110, H), Vector2(110, 0)], [Vector2(W, 0), Vector2(W, H), Vector2(W - 110, H), Vector2(W - 110, 0)]]:
		bar.draw_polygon(PackedVector2Array(q), PackedColorArray([on, on, no, no]))

## Событие за краем экрана: стрелка в его сторону.
func arrow(at: Vector2) -> void:
	var p: Vector2 = (at - g.cam.position) * g.cam.zoom.x + bar.size / 2
	if p.x > 30 and p.x < bar.size.x - 30:
		return
	var dir := -1.0 if p.x < 30 else 1.0
	var tip := Vector2(34 if dir < 0 else bar.size.x - 34, clampf(p.y, 130, bar.size.y - 80))
	tip.x += dir * 5 * sin(g.now * 9)
	for s in [18.0, 13.0]:
		bar.draw_colored_polygon(PackedVector2Array([tip + Vector2(dir * s, 0), tip + Vector2(-dir * s * 0.7, -s), tip + Vector2(-dir * s * 0.7, s)]), BG if s > 14 else Color("#ffd58a"))

func put(t: String, x: float, y: float, wd: float, sz: int, col: Color, al := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	bar.draw_string_outline(font, Vector2(x, y), t, al, wd, sz, 7, BG)
	bar.draw_string(font, Vector2(x, y), t, al, wd, sz, col)
