extends CanvasLayer
## Полоски захода, выбор способности, логово и пауза.

const Tune := preload("res://scripts/hungry/tune.gd")
const Art := preload("res://scripts/art.gd")
const Kit := preload("res://scripts/hungry/kit.gd")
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
var den_box: HBoxContainer
var worm_box: HBoxContainer      # выбор червяка
var town_box: HBoxContainer      # выбор города
var steps: Array = []            # подписи «1. Кем» и «2. Куда»
var choice: Control
var choice_row: HBoxContainer
var choice_title: Label
var skip: Button
var reroll: Button
var choice_t := 0.0
var go: Button
var menu
var pause: Control
var spent: Label             # время захода: видно только на паузе
var recap
var red := 0.0
var ghost := 0.0             # сколько здоровья было до удара: хвост на полоске
var ghost_t := 0.0
var hits := {}               # край экрана: {left, right, up, down} — сколько ещё краснеет
var msg_t := 0.0
var aims
var cards := {}

func setup(game) -> void:
	g = game
	aims = preload("res://scripts/hungry/aims.gd").new(self)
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
	run.add_child(aims.pane)
	msg = text("", 46, ACC)
	msg.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	place(msg, 0.24)
	run.add_child(msg)
	tip = text("", 20, INK)
	place(tip, 0.82)
	run.add_child(tip)

	den = full(ColorRect.new())
	den.color = Color(0.08, 0.085, 0.17, 0.86)
	root.add_child(den)
	var mid: Control = full(CenterContainer.new())
	den.add_child(mid)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	mid.add_child(col)
	title = text("Прожорливый", 36, INK)
	col.add_child(title)
	result = text("", 18, DIM)
	col.add_child(result)
	how = text("Веди червя мышью: под землёй он плывёт, из-под земли вылетает.\nЛевая кнопка или Shift — разгон. В полёте отпусти и нажми снова: рывок к курсору. Наелся — рывок вернулся.\nСъедобно всё: еда лечит, растит и даёт уровни. Но чем больше съел, тем злее город.", 19, INK)
	col.add_child(how)
	purse = text("", 20, ACC)
	col.add_child(purse)
	den_box = HBoxContainer.new()
	den_box.alignment = BoxContainer.ALIGNMENT_CENTER
	den_box.add_theme_constant_override("separation", 10)
	col.add_child(den_box)
	for k in Tune.DEN:
		den_box.add_child(card(k))
	steps = [text("", 18, INK), text("", 18, INK)]
	col.add_child(steps[0])
	worm_box = HBoxContainer.new()
	worm_box.alignment = BoxContainer.ALIGNMENT_CENTER
	worm_box.add_theme_constant_override("separation", 10)
	col.add_child(worm_box)
	col.add_child(steps[1])
	town_box = HBoxContainer.new()
	town_box.alignment = BoxContainer.ALIGNMENT_CENTER
	town_box.add_theme_constant_override("separation", 8)
	col.add_child(town_box)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	col.add_child(row)
	go = button("На охоту", 26, true)
	go.custom_minimum_size = Vector2(300, 60)
	# дышит, чтобы было видно: дальше жать сюда
	var beat := go.create_tween().set_loops()
	beat.tween_property(go, "self_modulate", Color(1.22, 1.22, 1.22), 0.55).set_trans(Tween.TRANS_SINE)
	beat.tween_property(go, "self_modulate", Color.WHITE, 0.55).set_trans(Tween.TRANS_SINE)
	go.pressed.connect(func(): g.hunt())
	row.add_child(go)
	var home := button("Меню", 17)
	home.pressed.connect(func(): menu.open_main())
	row.add_child(home)

	choice = full(ColorRect.new())
	choice.color = Color(0.08, 0.085, 0.17, 0.7)
	root.add_child(choice)
	var cm: Control = full(CenterContainer.new())
	choice.add_child(cm)
	var cc := VBoxContainer.new()
	cc.add_theme_constant_override("separation", 18)
	cm.add_child(cc)
	choice_title = text("", 34, ACC)
	cc.add_child(choice_title)
	choice_row = HBoxContainer.new()
	choice_row.alignment = BoxContainer.ALIGNMENT_CENTER
	choice_row.add_theme_constant_override("separation", 18)
	cc.add_child(choice_row)
	reroll = button("", 16)
	reroll.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	reroll.pressed.connect(func(): if choice_t <= 0: g.swap())
	cc.add_child(reroll)
	choice.visible = false

	recap = preload("res://scripts/hungry/recap.gd").new()
	recap.setup(g, self)
	root.add_child(recap)

	pause = full(ColorRect.new())
	pause.color = Color(0.08, 0.085, 0.17, 0.75)
	root.add_child(pause)
	var pm: Control = full(CenterContainer.new())
	pause.add_child(pm)
	var pc := VBoxContainer.new()
	pc.add_theme_constant_override("separation", 12)
	pm.add_child(pc)
	pc.add_child(text("Пауза", 40, INK))
	spent = text("", 16, DIM)
	pc.add_child(spent)
	var on := button("Продолжить", 22, true)
	on.custom_minimum_size = Vector2(300, 52)
	on.pressed.connect(func():
		g.paused = false
		show_pause(false))
	pc.add_child(on)
	var again := button("Начать заход заново", 18)
	again.pressed.connect(func():
		g.finish()
		if g.town_from == Tune.VILLAGE:
			g.hunt()
		else:
			g.begin(g.town_from))
	pc.add_child(again)
	skip = button("Пропустить деревни", 18)
	skip.pressed.connect(func():
		g.paused = false
		show_pause(false)
		g.skip_village())
	pc.add_child(skip)
	var set_b := button("Настройки", 18)
	set_b.pressed.connect(func(): menu.open_opts(true))
	pc.add_child(set_b)
	var end := button("Закончить заход", 18)
	end.pressed.connect(func():
		show_pause(false)
		g.paused = false
		g.finish())
	pc.add_child(end)
	var home2 := button("В главное меню", 18)
	home2.pressed.connect(func():
		g.paused = false
		g.finish()
		menu.open_main())
	pc.add_child(home2)
	pc.add_child(text("Заход закончится, корм за него останется" if g.classic else "Заход закончится, руда за него останется", 14, DIM))
	pause.visible = false

	menu = preload("res://scripts/hungry/menu.gd").new()
	root.add_child(menu)
	menu.setup(g, self)
	menu.visible = false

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

## Мелочь логова: маленькая кнопка с ценой.
func card(k: String) -> Button:
	var u: Dictionary = Tune.DEN[k]
	var b := button("", 14)
	b.custom_minimum_size = Vector2(176, 128 if g.classic else 112)
	b.pressed.connect(func():
		if g.buy(k):
			refresh())
	var v := column(b)
	v.add_child(picture(u.art, 34))
	v.add_child(text(u.n, 15, INK))
	v.add_child(plain(u.d, 13))
	var foot := text("", 14, ACC)
	v.add_child(foot)
	cards[k] = {"b": b, "foot": foot}
	return b

func column(b: Button) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 4)
	b.add_child(v)
	return v

func picture(art: String, h: float) -> TextureRect:
	var pic := TextureRect.new()
	pic.texture = Art.tex(art)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size = Vector2(0, h)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pic

func plain(t: String, sz: int) -> Label:
	var d := text(t, sz, DIM)
	d.remove_theme_font_override("font")
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return d

## Новый уровень: три карточки, клавиши 1–3. Полсекунды не нажимаются, чтобы рывок не выбрал за игрока.
func show_choice() -> void:
	choice.visible = g.choosing
	for c in choice_row.get_children():
		choice_row.remove_child(c)
		c.queue_free()
	if not g.choosing:
		return
	if not g.classic and not g.city_offer():
		show_kit()
		return
	var fork: bool = g.fork_offer()
	choice_t = 0.9 if g.form_offer() or fork else 0.45
	var trip: bool = g.city_offer()
	var big: bool = g.form_offer() or trip or fork
	var full: int = g.fuse.cells().size()
	var slots: int = g.slots()
	var more: String = " · новое место на %d уровне" % Tune.SLOT_AT[slots] if slots < Tune.SLOT_AT.size() else ""
	choice_title.text = "Куда ползём?" if trip else "%s: одно из двух, навсегда" % Tune.UPS[parent_of(g.offer[0])].n if fork else ("Выбери форму" if g.form.kind == "" else "%s: как расти дальше?" % Tune.FORMS[g.form.kind].n) if big else "Добыча вожака: орган вырастет сразу на %d ранга" % Tune.CHAMP.ranks if g.prize > 0 else "Уровень %d · органы %d из %d%s" % [g.pick_level(), full, slots, more]
	for i in g.offer.size():
		var k: String = g.offer[i]
		var town: int = int(k.trim_prefix("city")) if trip else 0
		var u: Dictionary = Tune.CITIES[town] if trip else Tune.FORKS[k] if fork else g.form.info(k) if big else Tune.organ(k)
		var mix := Tune.HYBRIDS.has(k)
		var b := button("", 16)
		b.custom_minimum_size = Vector2(230 if g.offer.size() > 3 else 300, 340) if big else Vector2(290, 290)
		b.focus_mode = Control.FOCUS_NONE
		var lvl: int = g.up(k)
		var fresh := not big and lvl == 0
		if mix:
			b.add_theme_stylebox_override("normal", style(Color("#4a3a5e"), Color("#ffd58a")))
		elif big or fresh:
			b.add_theme_stylebox_override("normal", style(Color("#2d3258"), Color("#ffd58a")))
		b.pressed.connect(func(): if choice_t <= 0: g.take(i))
		var v := column(b)
		v.add_child(postcard(town) if trip else pair(Tune.HYBRIDS[k].of) if mix else picture(u.art, 120 if big else 84))
		v.add_child(text(u.n, 18 if trip and g.offer.size() > 3 else 24, INK))
		v.add_child(plain(u.rule if trip else u.d if big or fresh else u.r[0].to_upper() + u.r.substr(1) + "." + (" Дальше развилка." if lvl == Tune.FORK_AT - 1 else ""), 17 if trip else 18))
		v.add_child(text(u.gate.t if trip and u.has("gate") else "Убей Царь-червя" if trip else u.where if big else "ГИБРИД · освободит место" if mix else ("новый орган: последнее место" if full == slots - 1 else "новый орган") if fresh else "●".repeat(lvl) + "○".repeat(Tune.RANKS - lvl), 16, Color("#ffd58a") if big or fresh else ACC))
		var tip: String = "" if big or mix else g.fuse.hint(k)
		if tip != "":
			var l := text(tip, 14, Color("#ffb3d1"))
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			v.add_child(l)
		v.add_child(text(str(i + 1), 15, DIM))
		choice_row.add_child(b)
	reroll.visible = g.swaps > 0 and not big
	reroll.text = "Другие три (R): осталось %d" % g.swaps

## Новый уровень в большом городе: оружие и хлам. На карточке сразу видно, с чем предмет складывается.
func show_kit() -> void:
	var arms = g.arms
	var ripe: bool = g.offer[0].begins_with("evo_")
	choice_t = 0.9 if ripe else 0.45
	choice_title.text = "ЭВОЛЮЦИЯ! Вожак съеден" if ripe else "Добыча вожака: вырастет сразу на %d ранга" % Tune.CHAMP.ranks if g.prize > 0 else "Уровень %d · оружие %d из %d · хлам %d из %d" % [g.pick_level(), arms.weapons().size(), Kit.SLOTS, arms.junk().size(), Kit.SLOTS]
	for i in g.offer.size():
		var k: String = g.offer[i].trim_prefix("evo_")
		var gun := Kit.WEAPONS.has(k)
		var u: Dictionary = Kit.WEAPONS[k].evo if ripe else Kit.item(k)
		var lvl: int = g.up(k)
		var b := button("", 16)
		b.custom_minimum_size = Vector2(300, 340)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_stylebox_override("normal", style(Color("#4a3a5e") if ripe else Color("#2d3258") if lvl == 0 else PANEL, Color("#ffd58a") if ripe or lvl == 0 else EDGE))
		b.pressed.connect(func(): if choice_t <= 0: g.take(i))
		var v := column(b)
		v.add_child(text("эволюция" if ripe else "оружие" if gun else "хлам", 13, Color("#ffb347") if gun else Color("#a8e6f0")))
		v.add_child(picture(u.seg if ripe else u.art, 104 if ripe else 78))
		v.add_child(text(u.n, 24, INK))
		v.add_child(plain(u.d if ripe or lvl == 0 or not gun else capital(u.r[lvl - 1]) + ".", 17))
		if not ripe:
			v.add_child(text("новое оружие" if lvl == 0 and gun else "новый хлам" if lvl == 0 else "●".repeat(lvl) + "○".repeat(Kit.top(k) - lvl), 16, Color("#ffd58a") if lvl == 0 else ACC))
			v.add_child(recipe(k))
		v.add_child(text(str(i + 1), 15, DIM))
		if g.bonus.can_ban():
			var box := VBoxContainer.new()
			box.add_theme_constant_override("separation", 8)
			box.add_child(b)
			var away := button("Изгнать (Shift+%d) · %d" % [i + 1, g.bonus.bans], 13)
			away.focus_mode = Control.FOCUS_NONE
			away.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			away.pressed.connect(func(): if choice_t <= 0: g.bonus.ban(i))
			box.add_child(away)
			choice_row.add_child(box)
		else:
			choice_row.add_child(b)
	reroll.visible = g.swaps > 0 and not ripe
	reroll.text = "Другие три (R): осталось %d" % g.swaps

func capital(t: String) -> String:
	return t[0].to_upper() + t.substr(1)

## Строка рецепта: пара и что из неё выйдет. Золотая, если пара уже есть.
func recipe(k: String) -> Label:
	var gun := Kit.WEAPONS.has(k)
	var all: Array = g.arms.mates(k)
	if all.is_empty():
		return text("", 13, DIM)
	# пар бывает две: показываем ту, что уже взята, иначе открытую
	all.sort_custom(func(a, b): return rate(a) > rate(b))
	var mate: String = all[0]
	var own: bool = g.up(mate) > 0
	var t := "+ %s%s = %s" % [Kit.item(mate).n, " (есть)" if own else "", Kit.WEAPONS[k if gun else mate].evo.n]
	if not g.arms.unlocked(mate):
		t = "+ %s (закрыто: %s)" % [Kit.item(mate).n, Kit.item(mate).lock.t]
	var l := text(t, 14, Color("#ffd58a") if own else DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

func rate(k: String) -> int:
	return 2 if g.up(k) > 0 else int(g.arms.unlocked(k))

## Картинки двух органов рядом: из чего сложен гибрид.
func pair(of: Array) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in 2:
		if i == 1:
			h.add_child(text("+", 30, Color("#ffd58a")))
		var pic := picture(Tune.organ(g.fork_of(of[i])).art, 84)
		pic.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(pic)
	return h

func parent_of(f: String) -> String:
	for k in Tune.UPS:
		if Tune.UPS[k].fork.has(f):
			return k
	return ""

## Открытка города: небо, дома и земля его цветами.
func postcard(i: int, h := 120.0) -> Control:
	var m: Dictionary = Tune.CITIES[i]
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		c.draw_set_transform(Vector2.ZERO, 0, Vector2(1, h / 120.0))
		var w := c.size.x
		var a: Color = m.sky[0]
		var b: Color = m.sky[1]
		c.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, 120), Vector2(0, 120)]), PackedColorArray([a, a, b, b]))
		var hs := [3, 5, 4, 8, 7, 6, 9, 5, 7, 4]
		for n in hs.size():
			var x := 10 + n * (w - 20) / hs.size()
			var wd := (w - 20) / hs.size() - 3
			for f in hs[n]:
				var y: float = 92.0 - f * 9
				var col: Color = m.walls[clampi(hs[n] / 3, 0, 3)]
				if m.has("armor") and f < hs[n] / 2:
					col = Color("#6d7389")
				if m.has("bells") and f == hs[n] - 2 and n % 3 == 0:
					col = Color("#fff3c4")
				if m.sand and n % 2 == 0:
					y += 14
				c.draw_rect(Rect2(x, y - 9, wd, 8), col)
		c.draw_rect(Rect2(0, 92, w, 28), Color(m.ground[2], 0.55) if m.sand else m.ground[2])
		c.draw_rect(Rect2(0, 90, w, 5), m.ground[1])
		if m.has("vents"):
			c.draw_rect(Rect2(w * 0.47, 22, 9, 70), Color("#ff9f43"))
			c.draw_rect(Rect2(w * 0.47 + 3, 30, 3, 62), Color("#ffe2a6")))
	return c

func refresh() -> void:
	for k in cards:
		var lvl: int = g.den(k)
		var mx: int = Tune.DEN[k].max
		var ok: bool = g.can_buy(k)
		cards[k].b.disabled = not ok
		cards[k].foot.text = "●".repeat(lvl) + "○".repeat(mx - lvl) + ("" if lvl >= mx else "  %d" % g.price(k))
		cards[k].foot.add_theme_color_override("font_color", ACC if ok or lvl >= mx else DIM)
	purse.text = ("Корм: %d" if g.classic else "Руда: %d") % int(g.save.food)
	show_worms()

func show_den() -> void:
	run.visible = false
	recap.visible = false
	choice.visible = false
	den.visible = true
	pause.visible = false
	var fresh := int(g.save.runs) == 0
	how.visible = fresh
	den_box.visible = not fresh
	purse.visible = not fresh
	result.visible = not fresh
	title.text = "Логово"
	go.text = "На охоту"
	if not fresh:
		result.text = towns()
		if g.clock > 0:
			title.text = ("Столица съедена!" if g.classic else g.map.done) if g.won_now else ("Тебя добили %s" % g.hurt_by if g.hurt_by != "" and g.hp <= 0 else "Заход окончен")
			var bits: Array = [g.map.n, "целей: %d" % g.goals.done, "время %d:%02d" % [int(g.clock) / 60, int(g.clock) % 60], "уровень %d" % g.level, Tune.NAMES[g.stage]]
			if g.killed > 0:
				bits.append("съедено охотников: %d" % g.killed)
			if g.new_best:
				bits.append("рекорд!")
			if g.won_now:
				bits.pop_front()
			result.text = ("Царь-червь мёртв, защищать город больше некому.\nТы свернулся под руинами и впервые за всю жизнь уснул сытым.\n" if g.won_now and g.map.has("capital") else "") + "   ·   ".join(bits) + ("\nкорм +%d" if g.classic else "\nруда +%d") % g.pay() + ("\nОткрыт город: %s!" % g.news if g.news != "" else "") + teaser()
			go.text = "Ещё раз"
	refresh()

## Что ещё закрыто и сколько осталось: ближайшая причина сыграть снова.
func teaser() -> String:
	if g.classic:
		return ""
	var k: String = g.arms.next_lock()
	if k == "":
		return ""
	var u: Dictionary = Kit.item(k)
	return "\nЗакрыто: %s. Открыть: %s (%d из %d)" % [u.n, u.lock.t, mini(g.arms.have(k), u.lock.n), u.lock.n]

## Червяки: кем охотиться. Закрытый виден тенью, с условием и счётом.
func show_worms() -> void:
	var on: bool = not g.classic and int(g.save.runs) > 0   # в самый первый раз выбирать не из чего
	for q in steps + [worm_box, town_box]:
		q.visible = on
	for c in worm_box.get_children():
		worm_box.remove_child(c)
		c.queue_free()
	if g.classic:
		return
	var now: String = g.save.get("worm", "gulper")
	for w in Kit.WORMS:
		var u: Dictionary = Kit.WORMS[w]
		var open: bool = g.arms.unlocked(w)
		var b := button("", 14)
		b.custom_minimum_size = Vector2(350, 98)
		b.disabled = not open
		b.add_theme_stylebox_override("normal", style(Color("#2d3258") if w == now else PANEL, ACC if w == now else EDGE))
		b.pressed.connect(func():
			g.save.worm = w
			g.store()
			g.snd.play("click")
			show_worms()
			nudge())
		var h := HBoxContainer.new()
		h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 10)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_theme_constant_override("separation", 10)
		b.add_child(h)
		var pic := picture(u.head, 56)
		pic.custom_minimum_size.x = 74
		pic.modulate = Color.WHITE if open else Color(0.12, 0.13, 0.24)
		h.add_child(pic)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_theme_constant_override("separation", 1)
		h.add_child(v)
		for q in [[u.n + (" · выбран" if w == now and open else ""), 17, INK if open else DIM], [u.d if open else "Закрыт: " + u.lock.t, 13, DIM], ["Начинает с оружия: " + Kit.WEAPONS[u.start].n if open else "%d из %d" % [mini(g.arms.have(w), u.lock.n), u.lock.n], 13, ACC if open else Color("#ffd58a")]]:
			var l := text(q[0], q[1], q[2])
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			v.add_child(l)
		worm_box.add_child(b)
	show_towns()
	steps[0].text = "1. Кем охотиться"
	steps[1].text = "2. Какой город есть"
	if on:
		go.text = "Поползли!  %s → %s" % [Kit.WORMS[now if g.arms.unlocked(now) else "gulper"].n, Tune.CITIES[g.goal_town()].n]
		go.custom_minimum_size.x = 520

## Выбор сделан: кнопка подпрыгивает.
func nudge() -> void:
	go.pivot_offset = go.size / 2
	var t := go.create_tween()
	t.tween_property(go, "scale", Vector2(1.08, 1.12), 0.09)
	t.tween_property(go, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK)

## Города: открытые, выбранный и закрытые с условием и счётом.
func show_towns() -> void:
	for c in town_box.get_children():
		town_box.remove_child(c)
		c.queue_free()
	if g.classic:
		return
	var now: int = g.goal_town()
	for i in Kit.TOWNS.size():
		var open: bool = g.open(i)
		var b := button("", 14)
		b.custom_minimum_size = Vector2(212, 128)
		b.disabled = not open
		b.add_theme_stylebox_override("normal", style(Color("#2d3258") if i == now else PANEL, ACC if i == now else EDGE))
		b.pressed.connect(func():
			g.save.town = i
			g.store()
			g.snd.play("click")
			show_worms()
			nudge())
		var v := column(b)
		v.add_theme_constant_override("separation", 1)
		var view := postcard(i, 52)
		view.modulate = Color.WHITE if open else Color(0.25, 0.26, 0.36)
		v.add_child(view)
		v.add_child(text(Tune.CITIES[i].n, 15, INK if open else DIM))
		var won := int(g.save.wins.get(str(i), 0)) > 0
		var want: int = Kit.TOWNS[i].open
		var foot: String = "Открыть: " + Kit.TOWNS[i].get("t", "") if not open else "пройден" if won else "лучший заход %d:%02d" % [int(g.best(i)) / 60, int(g.best(i)) % 60] if g.best(i) > 0 else "ещё не был"
		var l := text(foot, 12, Color("#ffd58a") if not open else ACC if won else DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(l)
		if not open and want > 0 and g.open(i - 1):
			v.add_child(text("сейчас %d из %d" % [int(g.save.get("tops", {}).get(str(i - 1), 0)), want], 12, DIM))
		town_box.add_child(b)

## Какие города уже пройдены.
func towns() -> String:
	var bits: Array = []
	for i in Tune.VILLAGE:
		if int(g.save.wins.get(str(i), 0)) > 0:
			bits.append(Tune.CITIES[i].n)
	return "Пройдено: " + ", ".join(bits) if not bits.is_empty() else "Окраина: лучший заход %d:%02d" % [int(g.best(0)) / 60, int(g.best(0)) % 60]

func show_run() -> void:
	recap.visible = false
	choice.visible = false
	menu.visible = false
	den.visible = false
	pause.visible = false
	run.visible = true
	msg.text = ""
	msg_t = 0.0

func show_pause(on: bool) -> void:
	pause.visible = on
	spent.text = "Заход идёт %d:%02d" % [int(g.clock) / 60, int(g.clock) % 60]
	skip.visible = g.lesson.on

func flash(t: String, col := ACC) -> void:
	msg.text = t
	msg.add_theme_color_override("font_color", col)
	msg_t = 1.8

func pulse() -> void:
	red = 1.0

## Удар: part — какую долю здоровья снял, from — с какой стороны от середины экрана пришёл.
func struck(part: float, from: Vector2) -> void:
	var side := ("left" if from.x < 0 else "right") if absf(from.x) > absf(from.y) * 1.2 else "up" if from.y < 0 else "down"
	hits[side] = clampf(0.45 + part * 5.0, hits.get(side, 0.0), 1.0)
	ghost_t = 0.45

func tick(dt: float) -> void:
	red = move_toward(red, 0.0, dt * 2.5)
	for k in hits.keys():
		hits[k] -= dt * 1.6
		if hits[k] <= 0:
			hits.erase(k)
	ghost_t -= dt
	if ghost < g.hp:
		ghost = g.hp
	elif ghost_t <= 0:
		ghost = move_toward(ghost, g.hp, dt * g.hp_max() * 0.6)
	msg_t -= dt
	choice_t -= dt
	recap.wait -= dt
	msg.modulate.a = clampf(msg_t * 2, 0, 1)
	if not run.visible:
		return
	tip.text = ""
	if g.resting:
		pass
	elif g.lesson.on:
		tip.text = g.lesson.text() if g.moving <= 0 else ""
	elif g.maws.hint() != "":
		tip.text = g.maws.hint()
	elif g.bonus.note_t > 0:
		tip.text = g.bonus.note
	elif g.bonus.can_call():
		tip.text = "E — вызвать вожака" + (": оружие созрело!" if not g.arms.ready().is_empty() else "")
	elif g.form.tip_t > 0:
		tip.text = g.form.info(g.form.path if g.form.path != "" else g.form.kind).tip
	elif int(g.save.runs) <= 2:
		if g.clock < 7:
			tip.text = "Разгонись под землёй и вылети под домом: держи левую кнопку мыши"
		elif g.clock < 16:
			tip.text = "В воздухе отпусти кнопку и нажми снова: рывок к курсору. Наелся — рывок вернулся"
		elif not g.classic and g.clock < 26:
			tip.text = "Ешь людей и дома: жёлтая полоса даёт уровень, а с ним оружие или хлам"
		elif not g.classic and g.clock < 36:
			tip.text = "Внизу тоже есть еда: самородки, корни жизни и лакуны с личинками"
		elif not g.classic and g.clock < 48:
			tip.text = "Жёлтые ромбы на карте внизу — узлы: убей сторожа и забери оружие или хлам"
	elif g.town > 0 and g.town_time < 12:
		tip.text = g.map.rule
	bar.queue_redraw()
	aims.tick(dt)

## Сверху здоровье, под ним рост и серия; по бокам город и корм.
func draw_bar() -> void:
	var W: float = bar.size.x
	var wd := minf(560, W * 0.45)
	var x := (W - wd) / 2
	var k: float = clampf(g.hp / g.hp_max(), 0, 1)
	var low := k < Kit.LOW
	var col := RED if low and int(g.now * 5) % 2 == 0 else ACC
	bar.draw_rect(Rect2(x - 4, 14, wd + 8, 30), BG)
	bar.draw_rect(Rect2(x, 18, wd, 22), EDGE)
	if not g.classic and ghost > g.hp:
		bar.draw_rect(Rect2(x, 18, wd * clampf(ghost / g.hp_max(), 0, 1), 22), INK)
	bar.draw_rect(Rect2(x, 18, wd * k, 22), col.lerp(RED, red if g.classic else red * 0.5))
	put("%d / %d" % [ceili(maxf(0, g.hp)), roundi(g.hp_max())], x, 36, wd, 18, INK)
	if low:
		if g.classic:
			edges(0.3 + 0.1 * sin(g.now * 6))
		else:
			frame((0.6 if g.agony.on else 0.36) + 0.1 * sin(g.now * (12 if g.agony.on else 6)))
	for side in hits:
		rim(side, 0.75 * hits[side], 170.0)
	# опыт до следующего уровня
	var n: int = g.stage
	bar.draw_rect(Rect2(x - 4, 48, wd + 8, 14), BG)
	bar.draw_rect(Rect2(x, 51, wd * clampf(g.xp / g.need(), 0, 1), 8), Color("#ffd58a"))
	put("Уровень %d · %s%s" % [g.level, Tune.NAMES[n], " · " + g.form.title() if g.form.kind != "" else "" if g.classic else " · руда %d" % g.pay()], x, 82, wd, 17, INK)
	var y := 106.0
	aims.intro()
	var to = g.goals.mark()
	if to != null:
		arrow(to, ACC, true)
	var storm: String = g.tide.label()
	if storm != "":
		put(storm, x, y, wd, 19, g.tide.color())
		y += 25
		if g.tide.phase in ["raid", "quake"]:
			edges(0.12 + 0.06 * sin(g.now * 5))
	if g.boss.on:
		bar.draw_rect(Rect2(x - 4, y - 12, wd + 8, 20), BG)
		bar.draw_rect(Rect2(x, y - 8, wd * g.boss.hp / g.boss.top, 12), RED)
		put(g.boss.title() + (": выдохся, грызи!" if g.boss.mode == "tired" else ": бей в хвост"), x, y + 26, wd, 17, INK)
		y += 52
		arrow(g.boss.tail())
	if g.combo >= 5:
		put("×%d" % g.combo, x, y + 6, wd, 26, Color("#ffd58a"))
	var big: Dictionary = g.wrath.champ()
	if not big.is_empty():
		arrow(big.p, RED)
	var gold = g.tide.goal()
	if gold != null:
		arrow(gold, Color("#ffd58a"), true)
	var at = g.events.mark()
	if at != null:
		arrow(at)
	draw_map(W)
	if not g.lesson.on:
		draw_anger()
	draw_perks()
	if g.rec.on():
		bar.draw_circle(Vector2(30, bar.size.y - 24), 5, RED)
		put("запись плейтеста · B — скучно", 42, bar.size.y - 18, 330, 15, DIM, HORIZONTAL_ALIGNMENT_LEFT)

## Розовые края экрана, пока воет сирена.
func edges(a: float) -> void:
	var W: float = bar.size.x
	var H: float = bar.size.y
	var on := Color(RED, a)
	var no := Color(RED, 0)
	for q in [[Vector2(0, 0), Vector2(0, H), Vector2(110, H), Vector2(110, 0)], [Vector2(W, 0), Vector2(W, H), Vector2(W - 110, H), Vector2(W - 110, 0)]]:
		bar.draw_polygon(PackedVector2Array(q), PackedColorArray([on, on, no, no]))

## Один край экрана, густой у кромки.
func rim(side: String, a: float, deep: float) -> void:
	var W: float = bar.size.x
	var H: float = bar.size.y
	var on := Color(RED, a)
	var no := Color(RED, 0)
	var q: Array = {
		"left": [Vector2(0, 0), Vector2(0, H), Vector2(deep, H), Vector2(deep, 0)],
		"right": [Vector2(W, 0), Vector2(W, H), Vector2(W - deep, H), Vector2(W - deep, 0)],
		"up": [Vector2(0, 0), Vector2(W, 0), Vector2(W, deep), Vector2(0, deep)],
		"down": [Vector2(0, H), Vector2(W, H), Vector2(W, H - deep), Vector2(0, H - deep)],
	}[side]
	bar.draw_polygon(PackedVector2Array(q), PackedColorArray([on, on, no, no]))

## При смерти: красная рамка со всех сторон.
func frame(a: float) -> void:
	for side in ["left", "right", "up", "down"]:
		rim(side, a, 95.0)

## Событие за краем экрана: стрелка в его сторону. near — отметить цель и когда она на экране.
func arrow(at: Vector2, col := Color("#ffd58a"), near := false) -> void:
	var p: Vector2 = (at - g.cam.position) * g.cam.zoom.x + bar.size / 2
	if p.x > 30 and p.x < bar.size.x - 30:
		if p.y > bar.size.y - 50:
			# цель под нижним краем
			var low := Vector2(p.x, bar.size.y - 74 + 5 * sin(g.now * 9))
			for s in [18.0, 13.0]:
				bar.draw_colored_polygon(PackedVector2Array([low + Vector2(0, s), low + Vector2(-s, -s * 0.7), low + Vector2(s, -s * 0.7)]), BG if s > 14 else col)
		elif near and p.y > 130:
			var top := p + Vector2(0, -46 + 5 * sin(g.now * 9))
			for s in [15.0, 10.0]:
				bar.draw_colored_polygon(PackedVector2Array([top + Vector2(0, s), top + Vector2(-s, -s * 0.7), top + Vector2(s, -s * 0.7)]), BG if s > 12 else col)
		return
	var dir := -1.0 if p.x < 30 else 1.0
	var tip := Vector2(34 if dir < 0 else bar.size.x - 34, clampf(p.y, 130 if dir < 0 else minf(aims.low + 24, bar.size.y - 90), bar.size.y - 80))
	tip.x += dir * 5 * sin(g.now * 9)
	for s in [18.0, 13.0]:
		bar.draw_colored_polygon(PackedVector2Array([tip + Vector2(dir * s, 0), tip + Vector2(-dir * s * 0.7, -s), tip + Vector2(-dir * s * 0.7, s)]), BG if s > 14 else col)

## Злость города: пять огней, дальше число.
func draw_anger() -> void:
	var a: float = g.wrath.anger
	for i in 5:
		var c := Vector2(34 + i * 26, 32)
		bar.draw_circle(c, 11, BG)
		bar.draw_circle(c, 8.5, EDGE)
		var k := clampf(a - i, 0, 1)
		if k > 0:
			var hot := RED.lerp(Color("#ffb347"), 0.35 + 0.35 * sin(g.now * 7 + i)) if a >= 5 else RED
			bar.draw_circle(c, 8.5 * k, hot)
	put("злость" if a < 5 else "злость ×%d" % int(a), 168, 38, 160, 15, RED if a >= 1 else DIM, HORIZONTAL_ALIGNMENT_LEFT)

## Места под органы слева: ранг цифрой, у выбравшего развилку золотая рамка и её картинка.
## У гибрида в месте два органа, у закрытого места — уровень, на котором оно откроется.
func draw_perks() -> void:
	if not g.classic:
		draw_kit()
		return
	var own: Array = g.fuse.cells()
	var open: int = maxi(own.size(), Tune.slots(g.level))
	for i in maxi(own.size(), Tune.SLOT_AT.size()):
		var at := Vector2(22, 58 + i * 34)
		var sz := Vector2(38, 28)
		if i >= open:
			if i == open:   # видно только ближайшее закрытое место
				bar.draw_rect(Rect2(at, sz), Color(BG, 0.4))
				put("ур %d" % Tune.SLOT_AT[i], at.x, at.y + 19, sz.x, 12, DIM)
			break
		bar.draw_rect(Rect2(at, sz), Color(BG, 0.7))
		if i < own.size() and own[i].size() > 1:
			bar.draw_rect(Rect2(at, sz), Color("#4a3a5e"))
			bar.draw_rect(Rect2(at, sz), Color("#ffb3d1"), false, 2.0)
			for n in 2:
				var ht := Art.tex(Tune.organ(g.fork_of(own[i][n])).art)
				if ht:
					var hs: Vector2 = ht.get_size() * minf(17.0 / ht.get_width(), 22.0 / ht.get_height())
					bar.draw_texture_rect(ht, Rect2(at + Vector2(10 + 18 * n, 14) - hs / 2, hs), false)
			continue
		var fork: String = g.fork_of(own[i][0]) if i < own.size() else ""
		bar.draw_rect(Rect2(at, sz), Color("#ffd58a") if fork != "" else Color(EDGE, 0.8), false, 2.0)
		if i >= own.size():
			continue
		var k: String = own[i][0]
		var t := Art.tex(Tune.organ(fork if fork != "" else k).art)
		if t:
			var h: float = minf(24.0, 32.0 * t.get_height() / t.get_width())
			var w: float = h * t.get_width() / t.get_height()
			bar.draw_texture_rect(t, Rect2(at + (sz - Vector2(w, h)) / 2, Vector2(w, h)), false)
		if g.up(k) > 1:
			put(str(g.up(k)), at.x, at.y + 28, sz.x, 12, ACC, HORIZONTAL_ALIGNMENT_RIGHT)

## Слева два столбика по шесть мест: оружие и хлам. Золотая рамка — эволюция, мигает — созрело и ждёт вожака.
func draw_kit() -> void:
	var ripe: Array = g.arms.ready()
	for col in 2:
		var own: Array = g.arms.weapons() if col == 0 else g.arms.junk()
		for i in Kit.SLOTS:
			var at := Vector2(22 + col * 46, 58 + i * 36)
			var sz := Vector2(42, 32)
			bar.draw_rect(Rect2(at, sz), Color(BG, 0.7 if i < own.size() else 0.35))
			if i >= own.size():
				bar.draw_rect(Rect2(at, sz), Color(EDGE, 0.5), false, 1.0)
				continue
			var k: String = own[i]
			var gold: bool = g.arms.evolved(k)
			var edge := Color("#ffd58a") if gold else Color(EDGE, 0.9)
			if ripe.has(k):
				edge = Color("#ffd58a", 0.5 + 0.5 * sin(g.now * 6))
			bar.draw_rect(Rect2(at, sz), edge, false, 2.0)
			var t := Art.tex(g.arms.look(k).art)
			if t:
				var s: Vector2 = t.get_size() * minf(30.0 / t.get_width(), 25.0 / t.get_height())
				bar.draw_texture_rect(t, Rect2(at + Vector2(21, 14) - s / 2, s), false)
			if not gold:
				for n in Kit.top(k):
					bar.draw_rect(Rect2(at + Vector2(4 + n * 7, 27), Vector2(5, 3)), ACC if n < g.up(k) else EDGE)

	draw_maws()

## Под местами — пасти: своя и на хвосте, точки — улучшения. Ниже сытость: полна — начнётся Обжорство.
func draw_maws() -> void:
	if true:
		var at := Vector2(22, 58 + Kit.SLOTS * 36 + 44)
		var k: float = 1.0 if g.maws.ready or g.maws.feasting() else clampf(g.maws.full / g.maws.need(), 0, 1)
		bar.draw_rect(Rect2(at - Vector2(2, 2), Vector2(92, 12)), BG)
		bar.draw_rect(Rect2(at, Vector2(88, 8)), EDGE)
		bar.draw_rect(Rect2(at, Vector2(88 * k, 8)), Color("#ffb3d1").lerp(Color("#ffd58a"), 0.5 + 0.5 * sin(g.now * 8)) if k >= 1.0 else Color("#ffb3d1"))
		put("сытость", at.x, at.y + 23, 88, 12, Color("#ffb3d1"))
	for i in 2:
		var place: String = ["head", "tail"][i]
		var who: String = g.maws.owner(place)
		var at := Vector2(22 + i * 46, 58 + Kit.SLOTS * 36 + 6)
		bar.draw_rect(Rect2(at, Vector2(42, 32)), Color(BG, 0.7 if who != "" else 0.35))
		bar.draw_rect(Rect2(at, Vector2(42, 32)), Color("#ffd58a") if g.maws.fused != "" else Color("#ffb3d1", 0.9 if who != "" else 0.25), false, 1.5)
		if who == "":
			continue
		var t := Art.tex(Kit.WORMS[who].head)
		if t:
			var s: Vector2 = t.get_size() * minf(32.0 / t.get_width(), 23.0 / t.get_height())
			bar.draw_texture_rect(t, Rect2(at + Vector2(21, 13) - s / 2, s), false)
		var n := 0
		for k in Kit.MAWS[who]:
			bar.draw_rect(Rect2(at + Vector2(12 + n * 10, 27), Vector2(8, 3)), Color("#ffb3d1") if g.maws.has(place, k) else EDGE)
			n += 1

## Карта города одной полоской: что осталось, где червь, где событие.
func draw_map(W: float) -> void:
	var wd := minf(620, W * 0.5)
	var x := (W - wd) / 2
	var y: float = bar.size.y - 16
	var k: float = wd / g.right()
	bar.draw_rect(Rect2(x - 6, y - 32, wd + 12, 40), Color(BG, 0.75))
	for c in g.city.cols:
		if not c.list.is_empty():
			var h: float = c.list.size() * 1.6
			bar.draw_rect(Rect2(x + c.x * k - 1.3, y - h, 2.6, h), [DIM, DIM, DIM, DIM, ACC, Color("#ffd58a")][c.was])
	for v in g.vents.list:
		bar.draw_rect(Rect2(x + v.x * k - 1.5, y - 3, 3, 6), Color("#ff9f43"))
	if not g.classic:
		draw_finds(x, y, k)
	if g.boss.on:
		bar.draw_circle(Vector2(x + g.boss.p.x * k, y), 8, RED)
	bar.draw_line(Vector2(x, y + 1), Vector2(x + wd, y + 1), EDGE, 2)
	for c in g.events.cars:
		bar.draw_rect(Rect2(x + clampf(c.p.x, 0, g.right()) * k - 2, y - 5, 4, 5), Color("#ffd58a"))
	for h in g.wrath.hunters:
		bar.draw_circle(Vector2(x + h.p.x * k, y), 4, RED)
	bar.draw_circle(Vector2(x + g.pos.x * k, y), 6, BG)
	bar.draw_circle(Vector2(x + g.pos.x * k, y), 4.5, ACC)

## Находки на карте: узлы видны всем, а что в них, реликвии и коконы — только с Чутьём.
func draw_finds(x: float, y: float, k: float) -> void:
	var sense: bool = g.bonus.has("sense")
	for q in g.deep.gems:
		var at := Vector2(x + q.p.x * k, y - 24)
		if q.k == "node":
			var t: Texture2D = Art.tex(Kit.item(q.item).art) if sense else null
			if t:
				bar.draw_circle(at, 9, BG)
				bar.draw_texture_rect(t, Rect2(at - Vector2(8, 8), Vector2(16, 16)), false)
			else:
				var r := 6.0 + sin(g.now * 4)
				bar.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0)]), Color("#ffd58a"))
		elif sense and q.k == "relic":
			bar.draw_circle(at, 6.0 + sin(g.now * 5), Color("#a8e6f0"))
		elif sense and q.k == "cocoon":
			bar.draw_circle(at + Vector2(0, 20), 2.5, Color("#ffd58a"))
	if g.ore.find != null:
		var at := Vector2(x + g.ore.find.x * k, y - 24)
		bar.draw_circle(at, 11 + sin(g.now * 5) * 1.5, Color("#ffd58a"))
		bar.draw_circle(at, 9, BG)
		bar.draw_texture_rect(Art.tex("junk_magnet"), Rect2(at - Vector2(8, 8), Vector2(16, 16)), false)
	for p in g.bonus.holes:
		bar.draw_arc(Vector2(x + p.x * k, y - 4), 5, 0, TAU, 14, Color("#a8e6f0"), 2)

func put(t: String, x: float, y: float, wd: float, sz: int, col: Color, al := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	bar.draw_string_outline(font, Vector2(x, y), t, al, wd, sz, 7, BG)
	bar.draw_string(font, Vector2(x, y), t, al, wd, sz, col)
