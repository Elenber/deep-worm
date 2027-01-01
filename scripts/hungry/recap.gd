extends ColorRect
## Экран между городами: что съедено, что изменилось у червя и куда ползём дальше.

const Tune := preload("res://scripts/hungry/tune.gd")
const GOLD := Color("#ffd58a")

var g
var hud
var body: VBoxContainer
var wait := 0.0          # сколько ещё кнопка не нажимается: игрок только что жал рывок

func setup(game, h) -> void:
	g = game
	hud = h
	hud.full(self)
	color = Color(0.08, 0.085, 0.17, 0.86)
	visible = false
	var mid: Control = hud.full(CenterContainer.new())
	add_child(mid)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	mid.add_child(body)

func open() -> void:
	for c in body.get_children():
		body.remove_child(c)
		c.queue_free()
	visible = true
	wait = 0.7
	var t: Dictionary = g.tally
	body.add_child(hud.text(g.map.done, 46, hud.ACC))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	body.add_child(row)
	var shown: Array = []

	var a := panel(row, "Съедено", 350)
	shown.append(line(a, "Время", "%d:%02d" % [int(g.town_time) / 60, int(g.town_time) % 60]))
	shown.append(line(a, "Этажей", str(t.floors)))
	if t.fell > 0:
		shown.append(line(a, "Домов рухнуло", str(t.fell)))
	shown.append(line(a, "Людей и машин", str(t.folk)))
	if t.combo >= 5:
		shown.append(line(a, "Лучший полёт", "×%d" % t.combo))
	if g.events.done > t.events:
		shown.append(line(a, "Событий собрано", str(g.events.done - t.events)))

	var b := panel(row, "Червь", 350)
	shown.append(line(b, "Уровень", "%d → %d" % [t.level, g.level] if g.level > t.level else str(g.level)))
	shown.append(line(b, "Размер", Tune.NAMES[g.stage]))
	var worst := ""
	for k in t.hurt:
		if worst == "" or t.hurt[k] > t.hurt[worst]:
			worst = k
	if worst != "":
		shown.append(line(b, "Больнее всего", worst))
	var fresh: Array = g.perks.keys().filter(func(k): return g.up(k) > t.perks.get(k, 0))
	if not fresh.is_empty():
		var l: Label = hud.text("Новое в теле", 16, hud.DIM)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_child(l)
		var pics := HFlowContainer.new()
		pics.add_theme_constant_override("h_separation", 6)
		for k in fresh:
			var what: Dictionary = Tune.organ(k) if g.classic else g.arms.look(k)
			var pic: TextureRect = hud.picture(what.art, 34)
			pic.custom_minimum_size.x = 44
			pic.mouse_filter = Control.MOUSE_FILTER_PASS
			pic.tooltip_text = what.n
			pics.add_child(pic)
		b.add_child(pics)
		shown.append(pics)

	var c := panel(row, "Дальше", 350)
	var to: int = g.next_id()
	c.add_child(hud.postcard(to))
	c.add_child(hud.text(Tune.CITIES[to].n, 22, hud.INK))
	c.add_child(note(Tune.CITIES[to].rule))
	if Tune.CITIES[to].has("gate"):
		c.add_child(hud.text("Вырасти до %d уровня" % g.gate_level(to, g.level) if Tune.CITIES[to].gate.k == "level" else Tune.CITIES[to].gate.t, 16, GOLD))
	if g.town != Tune.VILLAGE:
		c.add_child(note("Червь сбросит шкуру: станет меньше, но уровень и %s останутся. Здоровье +%d." % ["органы" if g.classic else "оружие", roundi(minf(g.hp_max() * 0.5, g.hp_max() - g.hp))]))

	var go: Button = hud.button("Дальше (Enter)", 24, true)
	go.custom_minimum_size = Vector2(320, 58)
	go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	go.focus_mode = Control.FOCUS_NONE
	go.pressed.connect(press)
	body.add_child(go)
	if g.town != Tune.VILLAGE:
		var here: Button = hud.button("Остаться здесь", 17)
		here.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		here.focus_mode = Control.FOCUS_NONE
		here.pressed.connect(func(): if wait <= 0: g.stay())
		body.add_child(here)
	# строки появляются по одной
	for i in shown.size():
		var s: Control = shown[i]
		s.modulate.a = 0.0
		var tw := s.create_tween()
		tw.tween_interval(0.12 * i)
		tw.tween_property(s, "modulate:a", 1.0, 0.15)

func press() -> void:
	if wait <= 0:
		g.go_on()

func panel(row: Control, head: String, w: float) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", hud.style(hud.PANEL, hud.EDGE, 16))
	p.custom_minimum_size = Vector2(w, 330)
	row.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	p.add_child(v)
	v.add_child(hud.text(head, 22, GOLD))
	return v

func line(v: Control, name_: String, value: String) -> Control:
	var h := HBoxContainer.new()
	var l: Label = hud.text(name_, 18, hud.DIM)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	h.add_child(l)
	h.add_child(hud.text(value, 20, hud.INK))
	v.add_child(h)
	return h

func note(t: String) -> Label:
	var l: Label = hud.plain(t, 17)
	l.size_flags_vertical = Control.SIZE_FILL
	return l
