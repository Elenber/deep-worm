extends Control
## Главное меню, настройки и вопрос перед новой игрой. Настройки открываются и из паузы.

const U := preload("res://scripts/hungry/ui/ui.gd")

var g
var hud
var main: Control
var opts: Control
var sure: Control
var play: Button
var fresh: Button
var score: Label
var sfx: HSlider
var amb: HSlider
var shake: Button
var wide: Button
var warn: Label
var test: Button
var folder: Button
var from_pause := false
var den_b: Button            # только в новой игре
var play_pic: TextureRect
var play_say: Label

func setup(game, h) -> void:
	g = game
	hud = h
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	if g.classic:
		old_main()
	else:
		new_main()

	opts = page(0.88)
	var col := column(opts)
	col.add_child(hud.text("Настройки", 40, hud.INK))
	sfx = slider(col, "Звуки", "sfx")
	amb = slider(col, "Фон: земля и ветер", "amb")
	shake = toggle(col, "Тряска экрана", "shake")
	wide = toggle(col, "Полный экран (F11)", "full")
	test = toggle(col, "Плейтест: запись заходов", "test")
	folder = add(col, "Открыть папку записей", 17, false, func(): g.rec.folder())
	col.add_child(gap(6))
	add(col, "Готово", 22, true, back)

	sure = page(0.88)
	col = column(sure)
	col.add_child(hud.text("Новая игра", 40, hud.INK))
	warn = hud.text(("Корм, покупки логова, рекорды и открытые города сбросятся." if g.classic else "Руда, апгрейды, коллекция и открытые города сбросятся.") + "\nНастройки останутся.", 19, hud.RED)
	col.add_child(warn)
	col.add_child(hud.text("В режиме плейтеста игра записывает, как идёт заход: темп, урон, выбор способностей.\nЗапись остаётся на этом компьютере. Стало скучно — нажми B, момент отметится.", 19, hud.DIM))
	col.add_child(gap(6))
	add(col, "Плейтест", 24, true, func(): start_new(true))
	add(col, "Обычная игра", 20, false, func(): start_new(false))
	add(col, "Назад", 20, false, back)

func old_main() -> void:
	main = page(0.45)
	var col := column(main)
	col.add_child(hud.text("Прожорливый", 72, hud.INK))
	col.add_child(hud.text("Съешь город, пока он не разозлился", 20, hud.ACC))
	score = hud.text("", 17, hud.DIM)
	col.add_child(score)
	col.add_child(gap(14))
	play = add(col, "Продолжить", 26, true, func():
		visible = false
		hud.show_den())
	fresh = add(col, "Новая игра", 20, false, ask_new)
	add(col, "Настройки", 20, false, func(): open_opts(false))
	if not OS.has_feature("web"):
		add(col, "Выход", 20, false, func(): get_tree().quit())

## Меню новой игры: картина во весь экран, слева кнопки.
func new_main() -> void:
	main = page(1.0)
	var art := TextureRect.new()
	art.texture = preload("res://assets/art/menu.png")
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	hud.full(art)
	main.add_child(art)
	var shade := TextureRect.new()   # слева темнее, чтобы читались буквы
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	fade.colors = PackedColorArray([Color(U.BG, 0.94), Color(U.BG, 0.8), Color(U.BG, 0.0)])
	var ramp := GradientTexture2D.new()
	ramp.gradient = fade
	shade.texture = ramp
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	shade.offset_right = 720
	main.add_child(shade)
	var col := U.col(11, BoxContainer.ALIGNMENT_CENTER)
	col.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	col.offset_left = 76
	col.offset_right = 76 + 560
	main.add_child(col)
	col.add_child(U.lab("Прожорливый", 80, U.INK, U.head))
	col.add_child(U.lab("Съешь город, пока он не разозлился", 21, U.ACC))
	col.add_child(U.space(0, 34))
	play = U.btn("", 26, "yes")
	play.custom_minimum_size = Vector2(424, 86)
	play.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	play.pressed.connect(func():
		visible = false
		g.hunt())
	var line := U.row(16)
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 16)
	play_pic = U.pic("head_maw", 68, 50)
	line.add_child(play_pic)
	var words := U.col(1, BoxContainer.ALIGNMENT_CENTER)
	words.add_child(U.lab("Ползти дальше", 25, U.BG, U.head))
	play_say = U.lab("", 15, U.BG, U.bold)
	words.add_child(play_say)
	line.add_child(words)
	play.add_child(line)
	col.add_child(play)
	den_b = item(col, "Логово", func():
		visible = false
		hud.show_den())
	fresh = item(col, "Новая игра", ask_new)
	item(col, "Настройки", func(): open_opts(false))
	if not OS.has_feature("web"):
		item(col, "Выход", func(): get_tree().quit())
	col.add_child(U.space(0, 20))
	score = U.lab("", 16, U.DIM)
	col.add_child(score)
	var ver := U.lab("сборка %d" % hud.Tune.BUILD, 14, U.DIM, null, U.RIGHT)
	ver.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	ver.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	ver.grow_vertical = Control.GROW_DIRECTION_BEGIN
	ver.offset_right = -26
	ver.offset_bottom = -20
	main.add_child(ver)

func inset(b: Button) -> void:
	for k in ["normal", "hover", "pressed"]:
		b.get_theme_stylebox(k).content_margin_left = 20

func item(col: Control, t: String, act: Callable) -> Button:
	var b := U.btn(t, 19)
	b.custom_minimum_size = Vector2(424, 52)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	inset(b)
	b.pressed.connect(act)
	col.add_child(b)
	return b

func page(dark: float) -> Control:
	var p: ColorRect = hud.full(ColorRect.new())
	p.color = Color(0.08, 0.085, 0.17, dark)
	p.visible = false
	add_child(p)
	return p

func column(p: Control) -> VBoxContainer:
	var mid: Control = hud.full(CenterContainer.new())
	p.add_child(mid)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	mid.add_child(col)
	return col

func gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	return c

func add(col: Control, t: String, sz: int, big: bool, act: Callable) -> Button:
	var b: Button = hud.button(t, sz, big)
	b.custom_minimum_size = Vector2(320, 52)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(act)
	col.add_child(b)
	return b

func line(col: Control, t: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size = Vector2(520, 44)
	var l: Label = hud.text(t, 19, hud.INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	col.add_child(row)
	return row

func slider(col: Control, t: String, k: String) -> HSlider:
	var s := HSlider.new()
	s.max_value = 1.0
	s.step = 0.05
	s.custom_minimum_size.x = 240
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.add_theme_stylebox_override("slider", hud.style(hud.EDGE, hud.EDGE, 4))
	s.add_theme_stylebox_override("grabber_area", hud.style(hud.ACC, hud.ACC, 4))
	s.add_theme_stylebox_override("grabber_area_highlight", hud.style(hud.ACC, hud.ACC, 4))
	s.value_changed.connect(func(v): g.set_opt(k, v))
	if k == "sfx":
		s.drag_ended.connect(func(_c): g.snd.play("install"))
	line(col, t).add_child(s)
	return s

func toggle(col: Control, t: String, k: String) -> Button:
	var c: Button = hud.button("", 17)
	c.custom_minimum_size = Vector2(110, 40)
	c.pressed.connect(func():
		g.set_opt(k, 0 if g.opt(k) > 0 else 1)
		marks())
	line(col, t).add_child(c)
	return c

func show_page(p: Control) -> void:
	visible = true
	for q in [main, opts, sure]:
		q.visible = q == p

func open_main() -> void:
	if not g.running:
		g.choosing = false
	hud.run.visible = false
	hud.den.visible = false
	hud.pause.visible = false
	hud.choice.visible = false
	from_pause = false
	var begun: bool = g.has_progress()
	play.visible = begun
	score.visible = begun
	if not g.classic:
		den_b.visible = begun
		U.paint(fresh, "no" if begun else "yes")
		inset(fresh)
		var w: String = hud.nest.worm_now()
		play_pic.texture = hud.Art.tex(hud.Kit.WORMS[w].head)
		var at: int = g.goal_town()
		play_say.text = "%s → %s%s" % [hud.Kit.WORMS[w].n, hud.Tune.CITIES[at].n, ", тяжёлый" if g.want_hard(at) else ""]
		var line: Array = hud.Kit.LINE
		score.text = "Руда: %d     Съедено городов: %d из %d" % [int(g.save.food), line.filter(func(i): return int(g.save.wins.get(str(i), 0)) > 0).size(), line.size()]
		show_page(main)
		return
	hud.paint(fresh, not begun)
	score.text = "Корм: %d   ·   %s" % [int(g.save.food), hud.towns()]
	show_page(main)

func open_opts(paused: bool) -> void:
	from_pause = paused
	sfx.set_value_no_signal(g.opt("sfx"))
	amb.set_value_no_signal(g.opt("amb"))
	marks()
	show_page(opts)

func marks() -> void:
	for p in [[shake, "shake"], [wide, "full"], [test, "test"]]:
		p[0].text = "Есть" if g.opt(p[1]) > 0 else "Нет"
		hud.paint(p[0], g.opt(p[1]) > 0)
	folder.visible = g.opt("test") > 0 and not OS.has_feature("web")

func ask_new() -> void:
	warn.visible = g.has_progress()
	show_page(sure)

func start_new(playtest := false) -> void:
	g.new_game()
	g.set_opt("test", 1 if playtest else 0)
	visible = false
	hud.show_den()

## Назад на один экран: из настроек в паузу или меню.
func back() -> void:
	if from_pause:
		from_pause = false
		visible = false
	else:
		open_main()
