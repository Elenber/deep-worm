extends CanvasLayer
## HUD, меню, линька и экран поражения. Всё собирается кодом.

const BG := Color("#120d0a")
const INK := Color("#f3e6d2")
const DIM := Color("#a8957c")
const ACC := Color("#3fd6c0")
const RED := Color("#ff5a3c")
const GOLD := Color("#ffc94a")
const PANEL := Color("#1e1612")
const PANEL_EDGE := Color("#2d221b")

var game
var font_title: Font = preload("res://assets/fonts/RussoOne-Regular.ttf")

var lbl_layer: Label
var lbl_targets: Label
var lbl_tokens: Label
var bar_hp: ColorRect
var bar_ore: ColorRect
var bar_heat: ColorRect
var seg_strip: Control
var msg: Label
var msg_t := 0.0
var tip_panel: PanelContainer
var tip: Label
var bossbar: VBoxContainer
var boss_fill: ColorRect
var boss_lbl: Label

var ov_start: Control
var ov_molt: Control
var ov_over: Control
var heads_box: GridContainer
var unlocks_box: GridContainer
var picks_box: GridContainer
var body_box: HFlowContainer
var synergy_lbl: Label
var routes_box: GridContainer
var over_title: Label
var over_text: Label

var strip_segs: Array = []
var strip_tri: Array = []
var pick_sel = null
var swap_sel = null
var picked := false


func setup(g) -> void:
	game = g
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# ---- верхняя панель ----
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", box(PANEL, PANEL_EDGE, 0, [0, 0, 0, 2], 8, 14))
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 16)
	top.add_child(hb)
	var title := label("Глубинный змей", 20, ACC, true)
	hb.add_child(title)
	lbl_layer = stat(hb, "Слой")
	bar_hp = stat_bar(hb, "Голова", RED)
	bar_ore = stat_bar(hb, "Руда", GOLD)
	bar_heat = stat_bar(hb, "Жар", Color("#ff8a3c"))
	lbl_targets = stat(hb, "Цели")
	lbl_tokens = stat(hb, "Жетоны ядра")

	# ---- нижняя полоса сегментов ----
	var bottom := PanelContainer.new()
	bottom.add_theme_stylebox_override("panel", box(PANEL, PANEL_EDGE, 0, [0, 2, 0, 0], 6, 10))
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bottom)
	seg_strip = Control.new()
	seg_strip.custom_minimum_size = Vector2(0, 38)
	seg_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seg_strip.draw.connect(_draw_strip)
	bottom.add_child(seg_strip)

	# ---- сообщение, подсказка, босс ----
	msg = label("", 28, GOLD, true)
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.add_theme_color_override("font_shadow_color", Color.BLACK)
	msg.add_theme_constant_override("shadow_offset_y", 3)
	msg.add_theme_constant_override("shadow_offset_x", 0)
	msg.set_anchors_preset(Control.PRESET_TOP_WIDE)
	msg.anchor_top = 0.16
	msg.anchor_bottom = 0.16
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.modulate.a = 0
	root.add_child(msg)

	tip_panel = PanelContainer.new()
	tip_panel.add_theme_stylebox_override("panel", box(Color(0, 0, 0, 0.7), Color(1, 1, 1, 0.19), 10, [1, 1, 1, 1], 8, 14))
	tip_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	tip_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	tip_panel.offset_top = 56
	tip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_panel.visible = false
	root.add_child(tip_panel)
	tip = label("", 14, INK)
	tip.custom_minimum_size.x = 640
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip_panel.add_child(tip)

	bossbar = VBoxContainer.new()
	bossbar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bossbar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bossbar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bossbar.offset_bottom = -66
	bossbar.custom_minimum_size = Vector2(520, 0)
	bossbar.offset_left = -260
	bossbar.offset_right = 260
	bossbar.visible = false
	root.add_child(bossbar)
	boss_lbl = label("БУР-КОМБАЙН", 13, INK, true)
	boss_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_lbl.add_theme_color_override("font_shadow_color", Color.BLACK)
	bossbar.add_child(boss_lbl)
	var bb := make_bar(RED, Vector2(520, 12))
	bossbar.add_child(bb[0])
	boss_fill = bb[1]

	# ---- оверлеи ----
	var sc := overlay(root)
	ov_start = sc[0]
	var v: VBoxContainer = sc[1]
	v.add_child(label("Глубинный змей", 28, ACC, true))
	v.add_child(para("[color=#ffc94a]Мышь[/color] — куда плывёт голова. [color=#ffc94a]ЛКМ или Shift[/color] — рывок. Под землёй ты неуязвим для пуль и остываешь, на поверхности турели стреляют, но червь нагревается. Перегрелся — оружие и рывок молчат, пока не остынешь."))
	v.add_child(para("[color=#ffc94a]Базы[/color] рушатся от удара снизу: вынырни прямо под меткой. [color=#ffc94a]Руда[/color] отращивает сегменты. Три одинаковых модуля подряд дают бонус."))
	var go := main_button("Начать забег")
	go.pressed.connect(func(): game.begin())
	v.add_child(go)
	v.add_child(label("Голова", 16, INK, true))
	heads_box = picks_grid()
	v.add_child(heads_box)
	v.add_child(label("Модули в пуле", 16, INK, true))
	unlocks_box = picks_grid()
	v.add_child(unlocks_box)
	v.add_child(label("Жетоны ядра даются за зачищенные слои, элиту и босса. Открытое сохраняется на этом компьютере.", 13, DIM, false, true))

	var sm := overlay(root)
	ov_molt = sm[0]
	v = sm[1]
	v.add_child(label("Линька", 28, ACC, true))
	v.add_child(label("Выбери модуль, затем кликни по сегменту, чтобы установить его (или по «+», чтобы нарастить тело). Два клика по сегментам меняют их местами.", 15, INK, false, true))
	picks_box = picks_grid()
	v.add_child(picks_box)
	body_box = HFlowContainer.new()
	body_box.add_theme_constant_override("h_separation", 6)
	body_box.add_theme_constant_override("v_separation", 6)
	v.add_child(body_box)
	synergy_lbl = label("", 13, DIM, false, true)
	v.add_child(synergy_lbl)
	v.add_child(label("Куда дальше", 16, INK, true))
	routes_box = picks_grid()
	v.add_child(routes_box)

	var so := overlay(root)
	ov_over = so[0]
	v = so[1]
	over_title = label("Червь уничтожен", 28, ACC, true)
	v.add_child(over_title)
	over_text = label("", 15, INK, false, true)
	v.add_child(over_text)
	var again := main_button("В меню")
	again.pressed.connect(func(): show_menu())
	v.add_child(again)

	set_tokens(int(game.meta.tokens))
	set_layer_text("1")
	set_targets(0)


func _process(delta: float) -> void:
	if msg_t > 0:
		msg_t -= delta
		if msg_t <= 0:
			create_tween().tween_property(msg, "modulate:a", 0.0, 0.3)


# ---------- вызовы из игры ----------
func flash(t: String) -> void:
	msg.text = t
	msg.modulate.a = 1.0
	msg_t = 2.0

func set_tip(t: String) -> void:
	tip_panel.visible = t != ""
	if tip.text != t:
		tip.text = t
		tip_panel.reset_size()

func set_layer_text(t: String) -> void:
	lbl_layer.text = t

func set_targets(n: int) -> void:
	lbl_targets.text = str(n)

func set_tokens(n: int) -> void:
	lbl_tokens.text = str(n)

func show_bossbar(on: bool) -> void:
	bossbar.visible = on

func update_boss(frac: float, hint: String) -> void:
	boss_fill.size.x = 520 * frac
	boss_lbl.text = "БУР-КОМБАЙН " + hint

func update_hud(w: Dictionary, tri: Array) -> void:
	bar_hp.size.x = 100 * maxf(0, w.hp / w.max)
	bar_ore.size.x = 100 * minf(1, w.ore / w.need)
	bar_heat.size.x = w.heat
	bar_heat.color = Color.WHITE if w.oh else Color("#ff8a3c")
	strip_segs = w.segs
	strip_tri = tri
	seg_strip.queue_redraw()

func hide_overlays() -> void:
	for o in [ov_start, ov_molt, ov_over]:
		o.visible = false

func show_menu() -> void:
	hide_overlays()
	render_menu()
	ov_start.visible = true

func show_over(title: String, t: String) -> void:
	over_title.text = title
	over_text.text = t
	ov_over.visible = true

func show_molt(opts: Array, routes: Array) -> void:
	picked = false
	pick_sel = null
	swap_sel = null
	clear(picks_box)
	for k in opts:
		var m: Dictionary = Data.MODS[k]
		var b := pick_button(m.n, m.d, "", m.c)
		b.set_meta("k", k)
		b.pressed.connect(_on_pick.bind(b))
		picks_box.add_child(b)
	clear(routes_box)
	for r in routes:
		var b := pick_button(r[1], r[2])
		b.pressed.connect(func(): game.choose_route(r[0]))
		routes_box.add_child(b)
	render_body()
	ov_molt.visible = true


# ---------- меню ----------
func render_menu() -> void:
	set_tokens(int(game.meta.tokens))
	clear(heads_box)
	for k in Data.HEADS:
		var h: Dictionary = Data.HEADS[k]
		var own: bool = game.has_head(k)
		var b := pick_button(h.n, h.d, "" if own else "Открыть за %d жет." % h.cost, INK, game.head_kind == k, not own)
		b.pressed.connect(func():
			if not game.has_head(k):
				if int(game.meta.tokens) < h.cost:
					return
				game.meta.tokens = int(game.meta.tokens) - h.cost
				game.meta.heads[k] = 1
				game.save_meta()
			game.head_kind = k
			render_menu())
		heads_box.add_child(b)
	clear(unlocks_box)
	for k in Data.MODS:
		var m: Dictionary = Data.MODS[k]
		var own: bool = game.has_mod(k)
		var b := pick_button(m.n, m.d, "" if own else "Открыть за %d жет." % m.cost, m.c, false, not own)
		if own:
			b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func():
			if game.has_mod(k) or int(game.meta.tokens) < m.cost:
				return
			game.meta.tokens = int(game.meta.tokens) - m.cost
			game.meta.mods[k] = 1
			game.save_meta()
			render_menu())
		unlocks_box.add_child(b)


# ---------- линька ----------
func _on_pick(b: Button) -> void:
	if picked:
		return
	pick_sel = b.get_meta("k")
	for x in picks_box.get_children():
		x.add_theme_stylebox_override("normal", pick_style(x == b))
	render_body()

func render_body() -> void:
	clear(body_box)
	var tri: Array = game.runs()
	var segs: Array = game.worm.segs
	for i in segs.size():
		var s: Dictionary = segs[i]
		var m: Dictionary = Data.MODS[s.t]
		var b := seg_button(m.l, m.c, swap_sel == i, tri[i])
		b.tooltip_text = m.n
		b.pressed.connect(_on_body.bind(i))
		body_box.add_child(b)
	if pick_sel != null and not picked:
		var b := seg_button("+", Color("#2a1f18"), false, false, INK)
		b.pressed.connect(_on_body.bind(-1))
		body_box.add_child(b)
	synergy_lbl.text = game.synergy_text()

func _on_body(i: int) -> void:
	var segs: Array = game.worm.segs
	if pick_sel != null and not picked:
		if i == -1:
			segs.append(game.mk_seg(pick_sel))
		else:
			segs[i] = game.mk_seg(pick_sel)
		picked = true
		pick_sel = null
		for x in picks_box.get_children():
			x.disabled = true
		render_body()
		return
	if i == -1:
		return
	if swap_sel == null:
		swap_sel = i
	else:
		var t = segs[swap_sel]
		segs[swap_sel] = segs[i]
		segs[i] = t
		swap_sel = null
	render_body()


# ---------- полоса сегментов ----------
func _draw_strip() -> void:
	var x := 17.0
	for i in strip_segs.size():
		var s: Dictionary = strip_segs[i]
		var m: Dictionary = Data.MODS[s.t]
		var c := Vector2(x, 19)
		if i < strip_tri.size() and strip_tri[i]:
			seg_strip.draw_circle(c, 19, GOLD)
		seg_strip.draw_circle(c, 17, Color(0, 0, 0, 0.4))
		seg_strip.draw_circle(c, 15, m.c)
		seg_strip.draw_string(font_title, c + Vector2(-15, 4), m.l, HORIZONTAL_ALIGNMENT_CENTER, 30, 12, Color("#111111"))
		seg_strip.draw_rect(Rect2(x - 14, 34, 28, 3), Color.BLACK)
		seg_strip.draw_rect(Rect2(x - 14, 34, 28 * maxf(0, s.hp / s.max), 3), RED)
		x += 38


# ---------- конструкторы ----------
func box(bg: Color, edge: Color, radius: int, borders: Array, pad_v: int, pad_h: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.border_width_left = borders[0]
	s.border_width_top = borders[1]
	s.border_width_right = borders[2]
	s.border_width_bottom = borders[3]
	s.set_corner_radius_all(radius)
	s.content_margin_top = pad_v
	s.content_margin_bottom = pad_v
	s.content_margin_left = pad_h
	s.content_margin_right = pad_h
	return s

func label(t: String, size: int, col: Color, title := false, wrap := false) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if title:
		l.add_theme_font_override("font", font_title)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

func para(bb: String) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.text = bb
	r.add_theme_font_size_override("normal_font_size", 15)
	r.add_theme_color_override("default_color", INK)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

func stat(parent: Control, name: String) -> Label:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.add_child(label(name, 13, DIM))
	var v := label("0", 13, INK, true)
	h.add_child(v)
	parent.add_child(h)
	return v

func make_bar(col: Color, sz := Vector2(100, 10)) -> Array:
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.custom_minimum_size = sz
	bg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := ColorRect.new()
	fill.color = col
	fill.size = Vector2(0, sz.y)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.add_child(fill)
	return [bg, fill]

func stat_bar(parent: Control, name: String, col: Color) -> ColorRect:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.add_child(label(name, 13, DIM))
	var b := make_bar(col)
	h.add_child(b[0])
	parent.add_child(h)
	return b[1]

func overlay(root: Control) -> Array:
	var dim := ColorRect.new()
	dim.color = Color(0.04, 0.027, 0.02, 0.88)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.visible = false
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", box(PANEL, Color("#3a2c22"), 14, [2, 2, 2, 2], 20, 24))
	card.custom_minimum_size = Vector2(820, 0)
	center.add_child(card)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(770, 0)
	card.add_child(scroll)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 8)
	scroll.add_child(v)
	# высота карточки подстраивается под окно
	v.resized.connect(func():
		var max_h := root.get_viewport_rect().size.y - 80
		scroll.custom_minimum_size.y = minf(v.size.y, max_h))
	return [dim, v]

func picks_grid() -> GridContainer:
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	return g

func pick_style(sel: bool) -> StyleBoxFlat:
	return box(Color("#2a1f18"), ACC if sel else Color("#3a2c22"), 12, [2, 2, 2, 2], 10, 12)

func pick_button(title: String, desc: String, cost := "", col := INK, sel := false, locked := false) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(180, 44)
	b.size_flags_vertical = Control.SIZE_FILL
	b.text = ""
	b.add_theme_stylebox_override("normal", pick_style(sel))
	b.add_theme_stylebox_override("hover", pick_style(true))
	b.add_theme_stylebox_override("pressed", pick_style(true))
	b.add_theme_stylebox_override("disabled", pick_style(false))
	b.add_theme_stylebox_override("focus", box(Color(0, 0, 0, 0), Color.WHITE, 12, [3, 3, 3, 3], 0, 0))
	if locked:
		b.modulate.a = 0.7
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_font_override("bold_font", font_title)
	r.add_theme_font_size_override("bold_font_size", 15)
	r.add_theme_font_size_override("normal_font_size", 13)
	r.add_theme_color_override("default_color", INK)
	var t := "[b][color=#%s]%s[/color][/b]\n%s" % [col.to_html(false), title, desc]
	if cost != "":
		t += "\n[color=#ffc94a]%s[/color]" % cost
	r.text = t
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.offset_left = 12
	r.offset_top = 10
	r.offset_right = -12
	r.offset_bottom = -10
	b.add_child(r)
	# высота кнопки по содержимому
	r.resized.connect(func():
		b.custom_minimum_size.y = maxf(44, r.get_content_height() + 22))
	return b

func main_button(t: String) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(0, 44)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.add_theme_font_override("font", font_title)
	b.add_theme_font_size_override("font_size", 16)
	var s := box(ACC, ACC, 10, [0, 0, 0, 0], 12, 22)
	b.add_theme_stylebox_override("normal", s)
	b.add_theme_stylebox_override("hover", box(ACC.lightened(0.15), ACC, 10, [0, 0, 0, 0], 12, 22))
	b.add_theme_stylebox_override("pressed", box(ACC.darkened(0.15), ACC, 10, [0, 0, 0, 0], 12, 22))
	b.add_theme_stylebox_override("focus", box(Color(0, 0, 0, 0), Color.WHITE, 10, [3, 3, 3, 3], 0, 0))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, Color("#071311"))
	return b

func seg_button(l: String, col: Color, sel: bool, tri: bool, fc := Color("#111111")) -> Button:
	var b := Button.new()
	b.text = l
	b.custom_minimum_size = Vector2(40, 40)
	b.add_theme_font_override("font", font_title)
	b.add_theme_font_size_override("font_size", 12)
	var edge := Color.WHITE if sel else (GOLD if tri else Color(0, 0, 0, 0.4))
	var s := box(col, edge, 20, [3, 3, 3, 3] if (sel or tri) else [2, 2, 2, 2], 0, 0)
	for k in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(k, s)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, fc)
	return b

func clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()
