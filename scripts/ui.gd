extends CanvasLayer
## HUD, меню, линька и экран поражения. Всё собирается кодом.

const BG := Color("#191b32")
const INK := Color("#f1f0e8")
const DIM := Color("#a7aecf")
const ACC := Color("#a6ed91")
const RED := Color("#ed629f")
const GOLD := Color("#a6ed91")
const PANEL := Color("#20233f")
const PANEL_EDGE := Color("#39466b")

var game
const Art := preload("res://scripts/art.gd")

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
var card_title: Label
var card_text: Label
var card_icon: Control
var card_dots: Control
var card_kind := ""
var card_n := 0
var card_of := 0
var hl: Panel            # рамка вокруг полосы, о которой идёт речь
var hl_bar := ""
var about: Array = []    # правила в меню: новичку их покажет обучение
var heads_head: Label
var teach_btn: Button
var opt_btn: Button
var skip_btn: Button
var guide_box: PanelContainer
var guide_lbl: Label
var molt_goal: Label
var heads_of: Array = [] # заголовки трёх шагов линьки
var bossbar: VBoxContainer
var boss_fill: ColorRect
var boss_lbl: Label

var hud: Control
var menu_bg: TextureRect   # картинка под всеми экранами меню
var ov_title: Control      # главное меню
var ov_start: Control      # подготовка к забегу: ствол, голова, облик
var home: Control          # откуда ушли в подвиги, память или настройки
var title_box: VBoxContainer
var title_info: Label
var play_btn: Button
var core_btn: Button
var quit_btn: Button
var ov_molt: Control
var ov_over: Control
var ov_pause: Control
var ov_mods: Control
var mods_btn: Button
var start_btn: Button
var again_btn: Button
var resume_btn: Button
var molt_warn: Label
var skip_ok := false    # игрок уже предупреждён, что уходит без модуля
var val_hp: Label
var val_ore: Label
var val_heat: Label
var heads_box: GridContainer
var unlocks_box: GridContainer
var picks_box: GridContainer
var body_box: HFlowContainer
var synergy_lbl: Label
var weld_lbl: Label
var routes_box: GridContainer
var over_title: Label
var over_text: Label
var over_goal: Label
var over_track: HBoxContainer
var over_tiles: HBoxContainer
var ov_set: Control
var set_box: VBoxContainer
var set_back: Button
var set_from: Control
var note_lbl: Label
var note_t := 0.0
var radio_lbl: RichTextLabel   # переговоры людей, одна строка слева внизу
var radio_t := 0.0
var story_lbl: Label           # история в меню
var molt_story: Label
var over_story: Label
var shaft_head: Label
var ov_feats: ColorRect
var feats_box: GridContainer
var feats_lbl: Label
var feats_btn: Button
var wake_row: VBoxContainer
var over_feats: Label
var forms_head: Label
var forms_box: GridContainer
var ov_fin: ColorRect
var fin_lbl: Label
var fin_btn: Button
var fin_step := 0
var fin_done := Callable()
var shaft_box: GridContainer
var alloys_box: GridContainer
var alloys_head: Label
var shards_box: GridContainer
var feats_back: Button
var smelt_box: HFlowContainer  # кнопки сплавов на линьке
var ov_shard: Control
var shard_title: Label
var shard_box: GridContainer
var shard_quit: Button
var pause_shards: Label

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
	# при дробном масштабе грубый фильтр срезает у букв целые строки точек
	root.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(root)

	# всё, что видно только в забеге; в меню этого слоя нет
	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hud)

	# ---- верхняя панель ----
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", box(PANEL, PANEL_EDGE, 0, [0, 0, 0, 2], 8, 14))
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(top)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 16)
	top.add_child(hb)
	var title := label("Глубинный змей", 20, ACC, true)
	hb.add_child(title)
	lbl_layer = stat(hb, "Слой")
	bar_hp = stat_bar(hb, "Голова", INK)
	bar_ore = stat_bar(hb, "Руда", GOLD)
	bar_heat = stat_bar(hb, "Жар", Color("#ed629f"))
	lbl_targets = stat(hb, "Цели")
	lbl_tokens = stat(hb, "Жетоны ядра")
	val_hp = bar_value(bar_hp)
	val_ore = bar_value(bar_ore)
	val_heat = bar_value(bar_heat)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(gap)
	hb.add_child(label("Esc — пауза", 13, DIM))

	# ---- нижняя полоса сегментов ----
	var bottom := PanelContainer.new()
	bottom.add_theme_stylebox_override("panel", box(PANEL, PANEL_EDGE, 0, [0, 2, 0, 0], 6, 10))
	bottom.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(bottom)
	seg_strip = Control.new()
	seg_strip.custom_minimum_size = Vector2(0, 38)
	seg_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seg_strip.draw.connect(_draw_strip)
	bottom.add_child(seg_strip)

	# ---- сообщение, подсказка, босс ----
	msg = label("", 22, GOLD, true)
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.add_theme_color_override("font_outline_color", BG)
	msg.add_theme_constant_override("outline_size", 10)
	msg.set_anchors_preset(Control.PRESET_TOP_WIDE)
	msg.anchor_top = 0.09
	msg.anchor_bottom = 0.09
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.modulate.a = 0
	hud.add_child(msg)

	# мелкие события — строкой над полосой сегментов, а не по центру боя
	note_lbl = label("", 15, ACC, true)
	note_lbl.add_theme_color_override("font_outline_color", BG)
	note_lbl.add_theme_constant_override("outline_size", 8)
	note_lbl.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	note_lbl.grow_vertical = Control.GROW_DIRECTION_BEGIN
	note_lbl.offset_left = 14
	note_lbl.offset_top = -62
	note_lbl.offset_bottom = -62
	note_lbl.modulate.a = 0
	hud.add_child(note_lbl)

	radio_lbl = para("")
	radio_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	radio_lbl.add_theme_color_override("font_outline_color", BG)
	radio_lbl.add_theme_constant_override("outline_size", 8)
	radio_lbl.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	radio_lbl.grow_vertical = Control.GROW_DIRECTION_BEGIN
	radio_lbl.offset_left = 14
	radio_lbl.offset_right = 620
	radio_lbl.offset_top = -104
	radio_lbl.offset_bottom = -104
	radio_lbl.modulate.a = 0
	hud.add_child(radio_lbl)

	tip_panel = PanelContainer.new()
	tip_panel.add_theme_stylebox_override("panel", box(Color(0.1, 0.105, 0.2, 0.92), ACC, 10, [1, 1, 1, 1], 8, 14))
	# внизу, чтобы не спорить с сообщениями и не закрывать цель на поверхности
	tip_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	tip_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	tip_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	tip_panel.offset_top = -62
	tip_panel.offset_bottom = -62
	tip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_panel.visible = false
	hud.add_child(tip_panel)
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 16)
	ch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_panel.add_child(ch)
	card_icon = Control.new()
	card_icon.custom_minimum_size = Vector2(52, 58)
	card_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_icon.draw.connect(_draw_card_icon)
	ch.add_child(card_icon)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 3)
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ch.add_child(cv)
	card_title = label("", 18, ACC, true)
	cv.add_child(card_title)
	card_text = label("", 15, INK, false, true)
	card_text.custom_minimum_size.x = 540
	cv.add_child(card_text)
	card_dots = Control.new()
	card_dots.custom_minimum_size = Vector2(0, 12)
	card_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_dots.draw.connect(_draw_card_dots)
	cv.add_child(card_dots)

	hl = Panel.new()
	hl.add_theme_stylebox_override("panel", box(Color(0, 0, 0, 0), ACC, 6, [3, 3, 3, 3], 0, 0))
	hl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hl.visible = false
	hud.add_child(hl)

	bossbar = VBoxContainer.new()
	bossbar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bossbar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bossbar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bossbar.offset_bottom = -66
	bossbar.custom_minimum_size = Vector2(520, 0)
	bossbar.offset_left = -260
	bossbar.offset_right = 260
	bossbar.visible = false
	hud.add_child(bossbar)
	boss_lbl = label("БУР-КОМБАЙН", 13, INK, true)
	boss_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_lbl.add_theme_color_override("font_shadow_color", Color.BLACK)
	bossbar.add_child(boss_lbl)
	var bb := make_bar(RED, Vector2(520, 12))
	bossbar.add_child(bb[0])
	boss_fill = bb[1]

	# ---- оверлеи ----
	menu_bg = TextureRect.new()
	menu_bg.texture = Art.tex("menu")
	menu_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	menu_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	menu_bg.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	menu_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_bg.visible = false
	root.add_child(menu_bg)
	make_title(root)

	var sc := overlay(root)
	ov_start = sc[0]
	ov_start.color.a = 0.45
	var v: VBoxContainer = sc[1]
	v.add_child(label("Перед забегом", 28, ACC, true))
	about.append(para("[color=#ed629f]Цель:[/color] пройди два слоя и уничтожь [color=#ed629f]Бур-комбайн[/color] на третьем. Его днище открывается, когда бур застревает, — бей точно снизу."))
	about.append(para("[color=#a6ed91]Мышь[/color] — куда плыть, [color=#a6ed91]ЛКМ или Shift[/color] — рывок, [color=#a6ed91]Esc[/color] — пауза."))
	about.append(para("[color=#a6ed91]Под землёй[/color] остываешь и неуязвим для пуль. [color=#a6ed91]На поверхности[/color] турели стреляют, но червь греется. [color=#a6ed91]Базы[/color] бей снизу, под меткой."))
	for p in about:
		v.add_child(p)
	shaft_head = label("Ствол", 16, INK, true)
	v.add_child(shaft_head)
	shaft_box = picks_grid()
	v.add_child(shaft_box)
	wake_row = VBoxContainer.new()
	wake_row.add_theme_constant_override("separation", 2)
	v.add_child(wake_row)
	heads_head = label("Голова", 16, INK, true)
	v.add_child(heads_head)
	heads_box = picks_grid()
	v.add_child(heads_box)
	forms_head = label("", 16, INK, true)
	v.add_child(forms_head)
	forms_box = picks_grid()
	v.add_child(forms_box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)
	v.add_child(row)
	start_btn = main_button("Начать забег")
	start_btn.pressed.connect(start_run)
	row.add_child(start_btn)
	mods_btn = side_button("Память ядра")
	mods_btn.pressed.connect(show_mods)
	row.add_child(mods_btn)
	var to_title := side_button("Назад")
	to_title.pressed.connect(show_menu)
	row.add_child(to_title)
	pin_row(v, row)

	var sf := overlay(root, 640)
	ov_fin = sf[0]
	ov_fin.color = Color(0.04, 0.04, 0.1, 0.97)
	fin_lbl = label("", 24, ACC, true, true)
	fin_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fin_lbl.custom_minimum_size.y = 110
	fin_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sf[1].add_child(fin_lbl)
	fin_btn = main_button("Дальше")
	fin_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	fin_btn.pressed.connect(func(): finale_step(fin_step + 1))
	sf[1].add_child(fin_btn)

	var su := overlay(root)
	ov_mods = su[0]
	v = su[1]
	v.add_child(label("Память ядра", 28, ACC, true))
	v.add_child(label("Здесь за жетоны ядра открываются новые варианты сборки. Жетоны даются за зачищенные слои, элиту и босса, открытое сохраняется.", 14, DIM, false, true))
	v.add_child(label("Модули: попадаются на линьке", 16, INK, true))
	unlocks_box = picks_grid()
	v.add_child(unlocks_box)
	v.add_child(label("Осколки руин: один на выбор в начале забега и ещё один за элитную базу", 16, INK, true))
	shards_box = picks_grid()
	v.add_child(shards_box)
	alloys_head = label("", 16, INK, true)
	v.add_child(alloys_head)
	alloys_box = picks_grid()
	v.add_child(alloys_box)
	var back := main_button("Назад")
	back.pressed.connect(go_home)
	v.add_child(back)

	var sfe := overlay(root)
	ov_feats = sfe[0]
	v = sfe[1]
	v.add_child(label("Подвиги", 28, ACC, true))
	feats_lbl = label("", 14, DIM, false, true)
	v.add_child(feats_lbl)
	feats_box = picks_grid()
	v.add_child(feats_box)
	feats_back = main_button("Назад")
	feats_back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	feats_back.pressed.connect(go_home)
	v.add_child(feats_back)
	pin_row(v, feats_back)

	var sm := overlay(root)
	ov_molt = sm[0]
	v = sm[1]
	v.add_child(label("Линька", 28, ACC, true))
	molt_story = label("", 15, ACC, false, true)
	v.add_child(molt_story)
	guide_box = PanelContainer.new()
	guide_box.add_theme_stylebox_override("panel", box(Color("#2b3152"), ACC, 10, [2, 2, 2, 2], 8, 14))
	guide_lbl = label("", 15, INK, false, true)
	guide_box.add_child(guide_lbl)
	v.add_child(guide_box)
	heads_of = [label("1. Выбери модуль", 16, INK, true), label("2. Поставь его в тело", 16, INK, true), label("3. Куда дальше", 16, INK, true)]
	v.add_child(heads_of[0])
	picks_box = picks_grid()
	v.add_child(picks_box)
	v.add_child(heads_of[1])
	v.add_child(label("«+» наращивает тело, клик по сегменту заменяет его. Без выбранного модуля два клика меняют сегменты местами.", 13, DIM, false, true))
	body_box = HFlowContainer.new()
	body_box.add_theme_constant_override("h_separation", 6)
	body_box.add_theme_constant_override("v_separation", 6)
	v.add_child(body_box)
	weld_lbl = label("", 13, GOLD, false, true)
	v.add_child(weld_lbl)
	smelt_box = HFlowContainer.new()
	smelt_box.add_theme_constant_override("h_separation", 6)
	smelt_box.add_theme_constant_override("v_separation", 6)
	v.add_child(smelt_box)
	synergy_lbl = label("", 13, DIM, false, true)
	# место под подсказку занято заранее, чтобы окно не прыгало под курсором
	synergy_lbl.custom_minimum_size.y = 54
	v.add_child(synergy_lbl)
	v.add_child(heads_of[2])
	molt_goal = label("", 14, ACC, false, true)
	v.add_child(molt_goal)
	molt_warn = label("", 14, RED, false, true)
	molt_warn.visible = false
	v.add_child(molt_warn)
	routes_box = picks_grid()
	v.add_child(routes_box)

	var so := overlay(root)
	ov_over = so[0]
	v = so[1]
	over_title = label("Червь уничтожен", 28, ACC, true)
	v.add_child(over_title)
	over_story = label("", 17, INK, false, true)
	v.add_child(over_story)
	over_track = HBoxContainer.new()
	over_track.add_theme_constant_override("separation", 8)
	v.add_child(over_track)
	over_tiles = HBoxContainer.new()
	over_tiles.add_theme_constant_override("separation", 8)
	v.add_child(over_tiles)
	over_text = label("", 15, INK, false, true)
	v.add_child(over_text)
	over_feats = label("", 15, GOLD, false, true)
	v.add_child(over_feats)
	over_goal = label("", 14, ACC, false, true)
	v.add_child(over_goal)
	row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	again_btn = main_button("Ещё забег")
	again_btn.pressed.connect(start_run)
	row.add_child(again_btn)
	var prep := side_button("Подготовка")
	prep.pressed.connect(show_prep)
	row.add_child(prep)
	var to_menu := side_button("В меню")
	to_menu.pressed.connect(show_menu)
	row.add_child(to_menu)

	var sp := overlay(root, 420)
	ov_pause = sp[0]
	v = sp[1]
	v.add_child(label("Пауза", 28, ACC, true))
	resume_btn = main_button("Продолжить")
	resume_btn.pressed.connect(func(): game.set_paused(false))
	v.add_child(resume_btn)
	var opt2 := side_button("Настройки")
	opt2.pressed.connect(open_settings)
	v.add_child(opt2)
	skip_btn = side_button("Пропустить обучение")
	skip_btn.pressed.connect(func(): game.skip_tutorial())
	v.add_child(skip_btn)
	var anew := side_button("Начать забег заново")
	anew.pressed.connect(start_run)
	v.add_child(anew)
	var quit_run := side_button("Выйти в меню")
	quit_run.pressed.connect(func(): game.leave_run())
	v.add_child(quit_run)
	pause_shards = label("", 14, ACC, false, true)
	v.add_child(pause_shards)
	v.add_child(label("Жетоны за зачищенные слои уже сохранены. Сам забег при выходе не сохраняется. F11 — полный экран.", 13, DIM, false, true))

	var se := overlay(root, 620)
	ov_set = se[0]
	v = se[1]
	v.add_child(label("Настройки", 28, ACC, true))
	set_box = VBoxContainer.new()
	set_box.add_theme_constant_override("separation", 8)
	v.add_child(set_box)
	set_back = main_button("Готово")
	set_back.pressed.connect(close_settings)
	v.add_child(set_back)

	var sh := overlay(root)
	ov_shard = sh[0]
	v = sh[1]
	shard_title = label("", 28, ACC, true)
	v.add_child(shard_title)
	v.add_child(label("Осколок даёт особое правило до конца забега. Выбери один.", 15, DIM, false, true))
	shard_box = picks_grid()
	shard_box.columns = 2
	v.add_child(shard_box)
	shard_quit = side_button("Назад")
	shard_quit.pressed.connect(shard_back)
	v.add_child(shard_quit)

	set_tokens(int(game.meta.tokens))
	set_layer_text("1")
	set_targets(0)


func _process(delta: float) -> void:
	if tip_panel.visible:
		card_icon.queue_redraw()
		card_dots.queue_redraw()
	hl.visible = hl_bar != "" and game.running
	if hl.visible:
		var bar: Control = {"ore": bar_ore, "heat": bar_heat, "hp": bar_hp}[hl_bar]
		var r: Rect2 = bar.get_parent().get_global_rect().grow(5 + 2 * sin(game.now * 6))
		hl.position = r.position
		hl.size = r.size
	if note_t > 0:
		note_t -= delta
		note_lbl.modulate.a = clampf(note_t * 3, 0, 1)
	if radio_t > 0:
		radio_t -= delta
		# карточка урока и подсказки важнее болтовни
		radio_lbl.modulate.a = 0.0 if tip_panel.visible or not game.running else clampf(radio_t * 2, 0, 1)
	if msg_t > 0:
		msg_t -= delta
		if msg_t <= 0:
			create_tween().tween_property(msg, "modulate:a", 0.0, 0.3)


# ---------- вызовы из игры ----------
func flash(t: String, sec := 2.0) -> void:
	msg.text = t
	msg.modulate.a = 1.0
	msg_t = sec

func note(t: String, col := ACC) -> void:
	note_lbl.text = t
	note_lbl.add_theme_color_override("font_color", col)
	note_t = 2.2

func radio(t: String) -> void:
	var cut := t.find(":")
	radio_lbl.text = "[color=#ed629f]%s[/color]%s" % [t.left(cut + 1), t.substr(cut + 1)]
	radio_t = 5.0

## Карточка урока внизу экрана. icon: move, hold — мышь; ok — галочка; warn — опасность.
func show_card(title: String, t: String, icon: String, n := 0, of := 0, bar := "") -> void:
	card_title.text = title
	card_title.add_theme_color_override("font_color", RED if icon == "warn" else ACC)
	card_text.text = t
	card_kind = icon
	card_n = n
	card_of = of
	card_dots.visible = of > 0
	hl_bar = bar
	var low := -112.0 if bossbar.visible else -62.0
	tip_panel.offset_top = low
	tip_panel.offset_bottom = low
	tip_panel.visible = true
	tip_panel.reset_size()

func hide_card() -> void:
	tip_panel.visible = false
	hl_bar = ""

func _draw_card_icon() -> void:
	var c := Vector2(26, 29)
	var beat := 0.5 + 0.5 * sin(game.now * 5)
	if card_kind == "ok":
		card_icon.draw_circle(c, 22, ACC)
		card_icon.draw_polyline(PackedVector2Array([c + Vector2(-10, 0), c + Vector2(-3, 8), c + Vector2(11, -8)]), BG, 5)
		return
	if card_kind == "warn":
		card_icon.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -22), c + Vector2(24, 18), c + Vector2(-24, 18)]), RED)
		card_icon.draw_rect(Rect2(c.x - 2.5, c.y - 9, 5, 14), BG)
		card_icon.draw_rect(Rect2(c.x - 2.5, c.y + 8, 5, 5), BG)
		return
	# мышь: у «move» покачивается, у «hold» светится левая кнопка
	if card_kind == "move":
		c.x += 9 * sin(game.now * 3)
	var r := Rect2(c.x - 15, c.y - 23, 30, 46)
	card_icon.draw_style_box(box(Color("#2b3152"), INK, 15, [2, 2, 2, 2], 0, 0), r)
	if card_kind == "hold":
		var b := box(Color(ACC, 0.45 + 0.55 * beat), ACC, 0, [0, 0, 0, 0], 0, 0)
		b.corner_radius_top_left = 13
		card_icon.draw_style_box(b, Rect2(r.position + Vector2(2, 2), Vector2(12, 17)))
	card_icon.draw_line(Vector2(c.x, r.position.y + 2), Vector2(c.x, r.position.y + 19), INK, 2)
	card_icon.draw_line(Vector2(r.position.x + 1, r.position.y + 19), Vector2(r.end.x - 1, r.position.y + 19), INK, 2)

func _draw_card_dots() -> void:
	for i in card_of:
		var x := 5.0 + i * 16
		var ready: bool = i < card_n - 1 or (i == card_n - 1 and card_kind == "ok")
		card_dots.draw_circle(Vector2(x, 7), 4.5, ACC if ready else PANEL_EDGE)
		if i == card_n - 1:
			card_dots.draw_arc(Vector2(x, 7), 5.5, 0, TAU, 20, ACC, 1.5)

func set_layer_text(t: String) -> void:
	lbl_layer.text = t

func set_targets(n: int) -> void:
	lbl_targets.text = str(n)

func set_tokens(n: int) -> void:
	lbl_tokens.text = str(n)

func show_bossbar(on: bool) -> void:
	bossbar.visible = on

func update_boss(frac: float, hint: String, name: String) -> void:
	boss_fill.size.x = 520 * frac
	boss_lbl.text = name.to_upper() + " " + hint

func update_hud(w: Dictionary, tri: Array) -> void:
	bar_hp.size.x = 100 * maxf(0, w.hp / w.max)
	bar_ore.size.x = 100 * minf(1, w.ore / w.need)
	bar_heat.size.x = w.heat
	val_hp.text = str(ceili(maxf(0, w.hp)))
	val_ore.text = "%d / %d" % [int(w.ore), int(w.need)]
	val_heat.text = "ПЕРЕГРЕВ" if w.oh else "%d%%" % int(w.heat)
	# ниже трети здоровье краснеет, жар мигает заранее, пока ещё можно нырнуть
	bar_hp.color = RED if w.hp < w.max * 0.3 else Color("#8f97c4")
	var hot: bool = w.oh or (w.heat > 70 and int(game.now * 6) % 2 == 0)
	bar_heat.color = Color("#ffb3d0") if hot else RED
	strip_segs = w.segs
	strip_tri = tri
	seg_strip.queue_redraw()

func hide_overlays() -> void:
	hud.visible = true
	menu_bg.visible = false
	for o in [ov_title, ov_start, ov_molt, ov_over, ov_pause, ov_mods, ov_set, ov_shard, ov_fin, ov_feats]:
		o.visible = false

## Развязка: по одной фразе на экран, потом итоги забега.
func show_finale(done: Callable) -> void:
	bossbar.visible = false
	hide_card()
	fin_done = done
	ov_fin.visible = true
	finale_step(0)

func finale_step(i: int) -> void:
	fin_step = i
	if i >= Story.FINALE.size():
		ov_fin.visible = false
		fin_done.call()
		return
	fin_lbl.text = Story.FINALE[i]
	fin_lbl.modulate.a = 0.0
	create_tween().tween_property(fin_lbl, "modulate:a", 1.0, 0.8)
	fin_btn.grab_focus()

func show_menu() -> void:
	open_home(ov_title)
	play_btn.grab_focus()

## Подготовка: ствол, голова и облик. Новичку выбирать нечего, он сразу попадает в обучение.
func show_prep() -> void:
	open_home(ov_start)
	start_btn.grab_focus()

func open_home(o: Control) -> void:
	hide_overlays()
	hud.visible = false
	menu_bg.visible = true
	bossbar.visible = false
	hide_card()
	render_menu()
	home = o
	o.visible = true

## Назад из памяти ядра и подвигов: туда, откуда пришли.
func go_home() -> void:
	if home == ov_start:
		show_prep()
	else:
		show_menu()

## Главное меню: название и кнопки столбцом слева, справа виден рисунок.
func make_title(root: Control) -> void:
	ov_title = Control.new()
	ov_title.set_anchors_preset(Control.PRESET_FULL_RECT)
	ov_title.visible = false
	root.add_child(ov_title)
	var fade := TextureRect.new()
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0.06, 0.065, 0.14, 0.94), Color(0.06, 0.065, 0.14, 0.8), Color(0.06, 0.065, 0.14, 0.0)])
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	fade.texture = GradientTexture2D.new()
	fade.texture.gradient = g
	fade.texture.width = 512
	fade.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	fade.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	fade.offset_right = 760
	fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov_title.add_child(fade)
	title_box = VBoxContainer.new()
	title_box.add_theme_constant_override("separation", 10)
	title_box.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	title_box.grow_vertical = Control.GROW_DIRECTION_BOTH
	title_box.offset_left = 72
	title_box.offset_right = 552
	ov_title.add_child(title_box)
	title_box.add_child(label("Глубинный змей", 54, ACC, true))
	story_lbl = label("", 17, INK, false, true)
	title_box.add_child(story_lbl)
	title_info = label("", 14, DIM, false, true)
	title_box.add_child(title_info)
	var gap := Control.new()
	gap.custom_minimum_size.y = 8
	title_box.add_child(gap)
	play_btn = main_button("Играть")
	play_btn.pressed.connect(func():
		if game.meta.tut:
			show_prep()
		else:
			start_run())
	core_btn = side_button("Память ядра")
	core_btn.pressed.connect(show_mods)
	feats_btn = side_button("Подвиги")
	feats_btn.pressed.connect(show_feats)
	teach_btn = side_button("Обучение")
	teach_btn.pressed.connect(func():
		if game.meta.tut:
			game.teach()
		else:
			game.skip_tutorial())
	opt_btn = side_button("Настройки")
	opt_btn.pressed.connect(open_settings)
	quit_btn = side_button("Выход")
	quit_btn.pressed.connect(func():
		game.save_meta()
		get_tree().quit())
	# в браузере закрывать нечего
	quit_btn.visible = not OS.has_feature("web")
	for b in [play_btn, core_btn, feats_btn, teach_btn, opt_btn, quit_btn]:
		b.custom_minimum_size = Vector2(300, 46)
		title_box.add_child(b)

func show_mods() -> void:
	home.visible = false
	ov_mods.visible = true

func show_feats() -> void:
	clear(feats_box)
	for k in Data.FEATS:
		var f: Dictionary = Data.FEATS[k]
		var own: bool = game.meta.feats.has(k)
		var b := pick_button(f.n, f.d, "Сделано" if own else "", ACC if own else INK, own)
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		feats_box.add_child(b)
	feats_lbl.text = "Сделано %d из %d. Каждый подвиг один раз даёт %d жетона." % [game.meta.feats.size(), Data.FEATS.size(), Data.FEAT_TOKENS]
	home.visible = false
	ov_feats.visible = true
	feats_back.grab_focus()

func show_pause(on: bool) -> void:
	ov_pause.visible = on
	skip_btn.visible = game.tutor.on
	pause_shards.visible = not game.shards.is_empty()
	pause_shards.text = "\n".join(PackedStringArray(game.shards.map(func(k): return "%s: %s" % [Data.SHARDS[k].n, Data.SHARDS[k].d])))
	if on:
		resume_btn.grab_focus()

## Забег начинается с выбора осколка; в обучении его нет.
func start_run() -> void:
	game.shards = []
	var offer: Array = game.shard_offer() if game.meta.tut else []
	if offer.is_empty():
		game.begin()
		return
	show_shards(offer, "Что вспомнить перед забегом", func(k): game.begin(k), true)

func show_shards(offer: Array, title: String, done: Callable, can_quit := false) -> void:
	shard_title.text = title
	shard_quit.visible = can_quit
	clear(shard_box)
	for k in offer:
		var s: Dictionary = Data.SHARDS[k]
		var b := pick_button(s.n, s.d, "", ACC)
		b.custom_minimum_size.x = 375
		b.pressed.connect(func():
			ov_shard.visible = false
			game.snd.play("install")
			done.call(k))
		shard_box.add_child(b)
	ov_shard.visible = true
	shard_box.get_child(0).grab_focus()

func shard_back() -> void:
	if not shard_quit.visible:
		return
	ov_shard.visible = false
	if not ov_pause.visible:
		show_prep()

const ADVICE := {
	"огонь врагов": "Пули не достают под землёй: ударил — сразу ныряй, а всплывай уже под следующей целью.",
	"взрыв": "Мины и артиллерия бьют по месту, где ты был. После «засёк!» смени направление.",
	"бур": "Не стой под комбайном, пока он бурит. Жди сбоку и бей, когда он застрянет.",
	"насос": "Перед выбросом трубы краснеют. Перегрызай трубу рывком и сразу уходи в сторону.",
	"отросток": "Держи валун между собой и отростком: он влетит в камень и застрянет. Тогда кусай светящуюся шею.",
	"броня": "О борт босса голова бьётся сама. Заходи только снизу, в открытое днище.",
}

func show_over(win: bool, r: Dictionary) -> void:
	bossbar.visible = false
	hide_card()
	over_title.text = ("Он снова спит" if game.shaft == "deep" else "Победа! %s уничтожен" % game.boss_name()) if win else "Червь уничтожен"
	over_title.add_theme_color_override("font_color", ACC if win else RED)

	over_story.text = r.get("story", "")
	over_story.visible = over_story.text != ""
	clear(over_track)
	for i in range(1, game.run_layers + 1):
		var name: String = ("Дно" if game.shaft == "deep" else "Насос" if game.pump_boss() else "Комбайн") if i == game.run_layers else "Слой %d" % i
		var done: bool = win or i < game.layer
		var here: bool = not win and i == game.layer
		var state := "пройден" if done else ("ты здесь" if here else "впереди")
		if done and i == game.run_layers:
			state = "спит" if game.shaft == "deep" else "повержен"
		over_track.add_child(tile(name, state, ACC if done else (RED if here else DIM), "", ACC if done else (RED if here else PANEL_EDGE)))

	clear(over_tiles)
	var mins := int(r.time) / 60
	over_tiles.add_child(tile("Баз разрушено", str(game.stats.bases), INK, record(r, "bases")))
	over_tiles.add_child(tile("Проглочено", str(game.stats.eaten), INK, record(r, "eaten")))
	over_tiles.add_child(tile("Время", "%d:%02d" % [mins, int(r.time) % 60], INK, "голова «%s»" % Data.HEADS[game.head_kind].n))
	if win:
		over_tiles.add_child(tile("Бой с боссом", "%.1f с" % game.boss_time, INK, "точных ударов %d из %d" % [game.boss_hits, game.boss_strikes] if not (r.new.has("boss") or r.new.has("pump")) or game.shaft == "deep" else "новый рекорд"))
	else:
		over_tiles.add_child(tile("Добил", {"огонь врагов": "Огонь врагов", "взрыв": "Взрыв", "бур": "Бур комбайна", "броня": "Борт босса", "насос": "Выброс насоса", "отросток": "Отросток"}.get(r.by, "—"), RED))
	over_tiles.add_child(tile("Жетоны", "+%d" % game.run_tokens, ACC, "всего %d" % int(game.meta.tokens)))

	over_text.text = "Попробуй пройти другой головой или собрать новую связку." if win else "Совет: " + ADVICE.get(r.by, ADVICE["огонь врагов"])
	over_feats.visible = not game.run_feats.is_empty()
	over_feats.text = "Подвиги: " + ", ".join(PackedStringArray(game.run_feats.map(func(k): return Data.FEATS[k].n)))
	var news: String = r.get("news", "")
	over_goal.text = (news + "\n" if news != "" else "") + next_goal()
	ov_over.visible = true
	again_btn.grab_focus()

func record(r: Dictionary, k: String) -> String:
	return "новый рекорд" if r.new.has(k) else "рекорд %d" % int(r.best.get(k, 0))

## Ближайшая покупка: на что уже хватает или сколько осталось накопить.
func next_goal() -> String:
	var name := ""
	var cost := 999
	for k in Data.HEADS:
		if not game.has_head(k) and Data.HEADS[k].cost < cost:
			cost = Data.HEADS[k].cost
			name = "голова «%s»" % Data.HEADS[k].n
	for k in Data.MODS:
		var mix: bool = Data.MODS[k].has("mix")
		if not game.has_mod(k) and Data.MODS[k].cost < cost and (not mix or int(game.meta.act) >= 2):
			cost = Data.MODS[k].cost
			name = ("сплав «%s»" if mix else "модуль «%s»") % Data.MODS[k].n
	for k in Data.SHARDS:
		if not game.meta.shards.has(k) and Data.SHARDS[k].cost < cost:
			cost = Data.SHARDS[k].cost
			name = "осколок «%s»" % Data.SHARDS[k].n
	if int(game.meta.act) >= 3:
		for k in Data.FORMS:
			if not game.meta.forms.has(k) and game.has_head(Data.FORMS[k].of) and Data.FORMS[k].cost < cost:
				cost = Data.FORMS[k].cost
				name = "облик «%s»" % Data.FORMS[k].n
	if name == "":
		var left: int = Data.FEATS.size() - game.meta.feats.size()
		return "Память ядра открыта целиком. Осталось подвигов: %d." % left if left > 0 else "Память ядра открыта целиком, все подвиги сделаны."
	var lack: int = cost - int(game.meta.tokens)
	return "В меню можно открыть: %s." % name if lack <= 0 else "Следующая цель: %s, не хватает жетонов: %d." % [name, lack]

func tile(head: String, value: String, col: Color, sub := "", edge := PANEL_EDGE) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(Color("#2b3152"), edge, 10, [2, 2, 2, 2], 8, 12))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	p.add_child(v)
	v.add_child(label(head, 12, DIM))
	v.add_child(label(value, 18, col, true))
	if sub != "":
		v.add_child(label(sub, 12, ACC if sub == "новый рекорд" else DIM))
	return p


# ---------- настройки ----------
func open_settings() -> void:
	set_from = ov_pause if ov_pause.visible else home
	set_from.visible = false
	render_settings()
	ov_set.visible = true
	set_back.grab_focus()

func close_settings() -> void:
	ov_set.visible = false
	game.save_meta()
	set_from.visible = true
	(resume_btn if set_from == ov_pause else play_btn).grab_focus()

func render_settings() -> void:
	clear(set_box)
	set_box.add_child(slider("Звуки боя и меню", "sfx", true))
	set_box.add_child(slider("Гул земли и ветер", "amb", false))
	set_box.add_child(slider("Тряска экрана", "shake", false))
	var pop := int(game.meta.opts.pop)
	set_box.add_child(choice("Надписи в бою", ["Выкл", "Главное", "Весь урон"], pop, func(i):
		game.meta.opts.pop = i
		render_settings()))
	set_box.add_child(label(["Без чисел и слов над полем боя.", "Удары снизу, лечение и предупреждения. Урон выстрелов видно по полоскам.",
		"Ещё и урон выстрелов: одно растущее число на врага."][pop], 13, DIM, false, true))
	var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	set_box.add_child(choice("Экран", ["В окне", "Полный (F11)"], int(full), func(i):
		if i != int(DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN):
			game.toggle_full()))

func set_row(name: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var l := label(name, 15, INK)
	l.custom_minimum_size = Vector2(170, 40)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	h.add_child(l)
	return h

func slider(name: String, key: String, sample: bool) -> HBoxContainer:
	var h := set_row(name)
	var s := HSlider.new()
	s.min_value = 0
	s.max_value = 100
	s.step = 5
	s.value = float(game.meta.opts[key]) * 100
	s.custom_minimum_size = Vector2(240, 24)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.add_theme_stylebox_override("slider", box(Color("#101124"), PANEL_EDGE, 5, [1, 1, 1, 1], 4, 0))
	for k in ["grabber_area", "grabber_area_highlight"]:
		s.add_theme_stylebox_override(k, box(ACC, ACC, 5, [0, 0, 0, 0], 4, 0))
	h.add_child(s)
	var val := label("%d%%" % int(s.value), 15, INK, true)
	val.custom_minimum_size.x = 56
	val.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(val)
	s.value_changed.connect(func(x: float):
		game.meta.opts[key] = x / 100.0
		val.text = "%d%%" % int(x)
		game.apply_opts()
		if sample:
			game.snd.play("install"))
	return h

func choice(name: String, names: Array, now: int, done: Callable) -> HBoxContainer:
	var h := set_row(name)
	for i in names.size():
		var b := side_button(names[i])
		b.add_theme_font_size_override("font_size", 14)
		if i == now:
			b.add_theme_stylebox_override("normal", box(Color("#39466b"), ACC, 10, [2, 2, 2, 2], 10, 14))
		else:
			b.add_theme_stylebox_override("normal", box(Color("#2b3152"), PANEL_EDGE, 10, [2, 2, 2, 2], 10, 14))
		b.pressed.connect(func(): done.call(i))
		h.add_child(b)
	return h

func show_molt(opts: Array, routes: Array) -> void:
	picked = false
	skip_ok = false
	var lines: Array = Story.MOLT["deep" if game.shaft == "deep" else "shaft" if game.shaft != "" else "main"]
	molt_story.text = Story.WAKE_MOLT if game.wake > 0 and game.layer == 1 else lines[clampi(game.layer - 1, 0, lines.size() - 1)]
	molt_warn.visible = false
	molt_goal.visible = game.goal_next != ""
	if molt_goal.visible:
		var gl: Dictionary = Data.GOALS[game.goal_next]
		molt_goal.text = "Цель: «%s» и базы, 2 жетона. %s" % [gl.n, gl.d]
	pick_sel = null
	swap_sel = null
	clear(picks_box)
	for k in opts:
		var m: Dictionary = Data.MODS[k]
		var secret: bool = k == game.hidden_mod
		var b := pick_button("Скрытый модуль", "Узнаешь, что это, когда поставишь.", "", DIM) if secret else pick_button(m.n, m.d, pick_link(k), m.c, false, false, "seg_" + k)
		b.set_meta("k", k)
		b.pressed.connect(_on_pick.bind(b))
		picks_box.add_child(b)
	clear(routes_box)
	for r in routes:
		var b := pick_button(r[1], r[2])
		b.pressed.connect(_on_route.bind(r[0]))
		routes_box.add_child(b)
	render_body()
	ov_molt.visible = true


# ---------- меню ----------
func render_menu() -> void:
	# новичку — завязка и одна кнопка: правила, головы и модули он узнает по ходу
	var novice: bool = not game.meta.tut
	for i in about.size():
		about[i].visible = true
	for c in [title_info, core_btn, feats_btn]:
		c.visible = not novice
	var act := int(game.meta.act)
	story_lbl.text = "Ты — древний червь, сторож глубины. Люди бурят всё ниже. Останови их Бур-комбайн, пока он не разбудил того, кто спит." if novice else Story.MENU[clampi(act, 1, 4)]
	title_info.text = ["Акт 1. Скважина", "Акт 2. Закрыто стволов: %d из %d" % [game.meta.closed.size(), Data.SHAFTS.size()], "Акт 3. Спуск на дно", "Пробуждение: пройдено ступеней %d из %d" % [int(game.meta.wake), Data.WAKE.size()]][clampi(act, 1, 4) - 1] + ". Жетонов ядра: %d." % int(game.meta.tokens)
	# во втором акте правила уже известны, место занимает выбор ствола
	if act >= 2:
		about[0].visible = false
		about[2].visible = false
	if act >= 4:
		about[1].visible = false
	shaft_box.visible = act >= 2 and not novice
	shaft_head.visible = shaft_box.visible and act < 4
	shaft_head.text = "Ствол: закрыто %d из %d" % [game.meta.closed.size(), Data.SHAFTS.size()]
	clear(shaft_box)
	shaft_box.columns = 5 if act >= 3 else 4
	for k in Data.SHAFTS:
		var s: Dictionary = Data.SHAFTS[k]
		var b := pick_button(s.n, s.d, "Закрыт" if game.meta.closed.has(k) else "", INK, game.shaft_choice() == k)
		b.custom_minimum_size.x = 200 if act >= 3 else 244
		b.pressed.connect(func():
			game.pick_shaft = k
			render_menu())
		shaft_box.add_child(b)
	if act >= 3:
		var deep := pick_button(Data.DEEP.n, Data.DEEP.d, "Пройдено" if act >= 4 else "Третий акт", ACC, game.shaft_choice() == "deep")
		deep.custom_minimum_size.x = 200
		deep.pressed.connect(func():
			game.pick_shaft = "deep"
			render_menu())
		shaft_box.add_child(deep)
	render_wake()
	render_forms(act)
	feats_btn.text = "Подвиги: %d/%d" % [game.meta.feats.size(), Data.FEATS.size()]
	play_btn.text = "Начать погружение" if novice else "Играть"
	teach_btn.text = "Я уже умею играть" if novice else "Обучение"
	set_tokens(int(game.meta.tokens))
	clear(heads_box)
	for k in Data.HEADS:
		var h: Dictionary = Data.HEADS[k]
		var own: bool = game.has_head(k)
		var b := pick_button(h.n, h.d, "" if own else price(h.cost), INK, game.head_kind == k, not own, "head_" + k)
		b.pressed.connect(func():
			if not game.has_head(k):
				if int(game.meta.tokens) < h.cost:
					return
				game.meta.tokens = int(game.meta.tokens) - h.cost
				game.meta.heads[k] = 1
				game.snd.play("unlock")
				game.save_meta()
			game.head_kind = k
			render_menu())
		heads_box.add_child(b)
	clear(unlocks_box)
	clear(alloys_box)
	clear(shards_box)
	var opened := 0
	for k in Data.MODS:
		var m: Dictionary = Data.MODS[k]
		var mix: bool = m.has("mix")
		var own: bool = game.has_mod(k)
		opened += int(own)
		var title: String = m.n
		if mix:
			title += " = %s + %s" % [Data.MODS[m.mix[0]].n, Data.MODS[m.mix[1]].n]
		var b := buy_button(title, m.d, own, m.cost, m.c, "seg_" + k, game.meta.mods, k)
		b.disabled = mix and act < 2
		(alloys_box if mix else unlocks_box).add_child(b)
	for k in Data.SHARDS:
		var s: Dictionary = Data.SHARDS[k]
		var own: bool = game.meta.shards.has(k)
		opened += int(own)
		shards_box.add_child(buy_button(s.n, s.d, own, s.cost, ACC, "", game.meta.shards, k))
	alloys_head.text = "Сплавы: выплавляются на линьке из двух разных модулей" if act >= 2 else "Сплавы: откроются после победы над Бур-комбайном"
	mods_btn.text = "Память ядра: %d/%d" % [opened, Data.MODS.size() + Data.SHARDS.size()]
	core_btn.text = mods_btn.text

## Ступени Пробуждения: видны, когда выбрано дно и история пройдена.
func render_wake() -> void:
	clear(wake_row)
	wake_row.visible = game.meta.tut and game.shaft_choice() == "deep" and game.wake_open() > 0
	if not wake_row.visible:
		return
	var now: int = game.wake_choice()
	var h := choice("Пробуждение", ["Нет", "1", "2", "3", "4", "5"], now, func(i):
		game.pick_wake = i
		render_menu())
	h.get_child(0).custom_minimum_size.x = 120
	for i in range(1, h.get_child_count()):
		var b: Button = h.get_child(i)
		b.disabled = i - 1 > game.wake_open()
		b.modulate.a = 0.4 if b.disabled else 1.0
	wake_row.add_child(h)
	var text := "Спуск без особых правил."
	if now > 0:
		text = "«%s». %s%s" % [Data.WAKE[now - 1].n, Data.WAKE[now - 1].d, "" if now == 1 else " Правила прошлых ступеней тоже действуют."]
	wake_row.add_child(label(text, 13, DIM, false, true))

## Облики выбранной головы: обычный и два покупных.
func render_forms(act: int) -> void:
	forms_box.visible = act >= 3 and heads_box.visible and game.has_head(game.head_kind)
	forms_head.visible = forms_box.visible
	clear(forms_box)
	if not forms_box.visible:
		return
	var head: String = game.head_kind
	forms_head.text = "Облик: %s" % Data.HEADS[head].n
	var plain := pick_button("Обычный", "Без особых правил.", "", INK, game.form() == "")
	plain.pressed.connect(func():
		game.meta.form.erase(head)
		game.save_meta()
		render_menu())
	forms_box.add_child(plain)
	for k in Data.FORMS:
		var f: Dictionary = Data.FORMS[k]
		if f.of != head:
			continue
		var own: bool = game.meta.forms.has(k)
		var b := pick_button(f.n, f.d, "" if own else price(f.cost), INK, game.form() == k, not own)
		b.pressed.connect(func():
			if not game.meta.forms.has(k):
				if int(game.meta.tokens) < f.cost:
					return
				game.meta.tokens = int(game.meta.tokens) - f.cost
				game.meta.forms[k] = 1
				game.snd.play("unlock")
			game.meta.form[head] = k
			game.save_meta()
			render_menu())
		forms_box.add_child(b)

func buy_button(title: String, desc: String, own: bool, cost: int, col: Color, icon: String, into: Dictionary, k: String) -> Button:
	var b := pick_button(title, desc, "" if own else price(cost), col, false, not own, icon)
	if own:
		b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func():
		if into.has(k) or int(game.meta.tokens) < cost:
			return
		game.meta.tokens = int(game.meta.tokens) - cost
		into[k] = 1
		game.snd.play("unlock")
		game.save_meta()
		render_menu())
	return b


func price(cost: int) -> String:
	var lack: int = cost - int(game.meta.tokens)
	return "Открыть за %d жет." % cost if lack <= 0 else "Цена %d жет., не хватает %d" % [cost, lack]


# ---------- линька ----------
## Модуль даётся один раз за линьку: первый клик по маршруту без него только предупреждает.
func _on_route(r: String) -> void:
	if not picked and not skip_ok:
		skip_ok = true
		molt_warn.text = "Модуль ещё не установлен. Выбери его выше или нажми маршрут ещё раз, чтобы уйти без модуля."
		molt_warn.visible = true
		return
	game.choose_route(r)

func _on_pick(b: Button) -> void:
	if picked:
		return
	pick_sel = b.get_meta("k")
	for x in picks_box.get_children():
		x.add_theme_stylebox_override("normal", pick_style(x == b))
	render_body()

## Лучший прирост связок от модуля по всем местам; -1 — в хвост.
func best_gain(k: String) -> float:
	var best := 0.0
	for i in range(-1, game.worm.segs.size()):
		best = maxf(best, game.links_change(game.body_with(k, i)).gain)
	return best

func pick_link(k: String) -> String:
	var best := best_gain(k)
	if best <= 0:
		return ""
	for i in range(-1, game.worm.segs.size()):
		var c: Dictionary = game.links_change(game.body_with(k, i))
		if c.gain >= best and not c.plus.is_empty():
			return c.plus[0]
	return ""

## Наведение на место в теле: что появится и что пропадёт.
func preview(i: int) -> void:
	if pick_sel != null and pick_sel == game.hidden_mod and not picked:
		synergy_lbl.text = "Связки откроются, когда модуль встанет на место."
		return
	var segs: Array = game.worm.segs
	var head := ""
	var after: Array = []
	if pick_sel != null and not picked:
		after = game.body_with(pick_sel, i)
		head = "Добавить в хвост" if i < 0 else "Заменить «%s»" % Data.MODS[segs[i].t].n
	elif swap_sel != null and i != swap_sel and not game.can_weld(swap_sel, i):
		after = segs.duplicate()
		after[i] = segs[swap_sel]
		after[swap_sel] = segs[i]
		head = "Поменять местами"
	else:
		return
	var c: Dictionary = game.links_change(after)
	var t := head + "."
	if not c.plus.is_empty():
		t += " Появится: " + "; ".join(PackedStringArray(c.plus)) + "."
	if not c.minus.is_empty():
		t += " Пропадёт: " + "; ".join(PackedStringArray(c.minus)) + "."
	if c.plus.is_empty() and c.minus.is_empty():
		t += " Связки не изменятся."
	synergy_lbl.text = t
	synergy_lbl.add_theme_color_override("font_color", ACC if c.gain > 0 else (RED if c.gain < 0 else INK))

func preview_off() -> void:
	synergy_lbl.text = game.synergy_text()
	synergy_lbl.add_theme_color_override("font_color", DIM)

func hint_slot(b: Button, i: int) -> void:
	b.mouse_entered.connect(preview.bind(i))
	b.focus_entered.connect(preview.bind(i))
	b.mouse_exited.connect(preview_off)
	if pick_sel == null or picked or pick_sel == game.hidden_mod:
		return
	var best := best_gain(pick_sel)
	if best > 0 and game.links_change(game.body_with(pick_sel, i)).gain >= best:
		var mark := label("лучше сюда", 10, Color("#191b32"), true)
		mark.add_theme_stylebox_override("normal", box(ACC, ACC, 5, [0, 0, 0, 0], 1, 5))
		mark.position = Vector2(6, -7)
		b.add_child(mark)

## Какой шаг линьки сейчас: он подсвечен всегда, а на первой линьке ещё и объяснён.
func guide() -> void:
	var now := 2 if picked else (1 if pick_sel != null else 0)
	for i in 3:
		heads_of[i].add_theme_color_override("font_color", ACC if i == now else DIM)
	guide_box.visible = game.tutor.molt
	guide_lbl.text = [
		"После каждого слоя червь линяет и получает один модуль. Важно, кто стоит рядом: зелёная строка на карточке говорит, какую связку даст модуль. Выбери любой.",
		"Теперь место в теле. Метка «лучше сюда» показывает, где связка сработает, а «+» просто удлиняет хвост. Наведи на место, чтобы увидеть, что изменится.",
		"Модуль стоит. Остальное тело можно переставить двумя кликами. Готов — выбери, что ждёт на следующем слое.",
	][now]

func render_body() -> void:
	guide()
	clear(body_box)
	var tri: Array = game.runs()
	var segs: Array = game.worm.segs
	for i in segs.size():
		var s: Dictionary = segs[i]
		var m: Dictionary = Data.MODS[s.t]
		var weldable: bool = swap_sel != null and game.can_weld(swap_sel, i)
		var b := seg_button(game.seg_letter(s), m.c, swap_sel == i, tri[i], Color("#111111"), weldable, s.pw > 1.0, "seg_" + s.t, m.n + (" ×1.5" if s.pw > 1.0 else ""))
		b.tooltip_text = m.n + (" (сварен, ×1.5)" if s.pw > 1.0 else "")
		b.pressed.connect(_on_body.bind(i))
		hint_slot(b, i)
		body_box.add_child(b)
	if pick_sel != null and not picked:
		var b := seg_button("+", Color("#2b3152"), false, false, INK)
		b.custom_minimum_size = Vector2(88, 76)
		b.add_theme_font_size_override("font_size", 26)
		b.pressed.connect(_on_body.bind(-1))
		hint_slot(b, -1)
		body_box.add_child(b)
	weld_lbl.text = weld_hint()
	clear(smelt_box)
	for p in game.alloy_pairs():
		var m: Dictionary = Data.MODS[p[0]]
		var b := side_button("Сплавить «%s»: %s + %s" % [m.n, Data.MODS[segs[p[1]].t].n, Data.MODS[segs[p[2]].t].n])
		b.add_theme_font_size_override("font_size", 13)
		b.add_theme_color_override("font_color", m.c)
		var tell := func(): synergy_lbl.text = "%s Два модуля станут одним, это сварка этой линьки. Отменить нельзя." % m.d
		b.mouse_entered.connect(tell)
		b.focus_entered.connect(tell)
		b.mouse_exited.connect(preview_off)
		b.pressed.connect(func():
			if game.smelt(p[0], p[1], p[2]):
				game.snd.play("weld")
				swap_sel = null
				render_body())
		smelt_box.add_child(b)
	preview_off()

func weld_hint() -> String:
	var segs: Array = game.worm.segs
	if game.welds_left <= 0:
		return "Сварка на этой линьке уже использована."
	if swap_sel != null:
		for i in segs.size():
			if game.can_weld(swap_sel, i):
				return "Кликни по сегменту в красной рамке, чтобы сварить пару в один. Отменить сварку нельзя."
	var names: Array = []
	for i in segs.size():
		for j in range(i + 1, segs.size()):
			var n: String = Data.MODS[segs[i].t].n
			if game.can_weld(i, j) and not names.has(n):
				names.append(n)
	if names.is_empty():
		return "Сварка: нужны два одинаковых несваренных сегмента."
	return "Сварка (одна за линьку): кликни по двум одинаковым — станут одним, сила и прочность ×1.5, для тройки одно звено. Есть пары: %s." % ", ".join(PackedStringArray(names))

func _on_body(i: int) -> void:
	var segs: Array = game.worm.segs
	if pick_sel != null and not picked:
		if i == -1:
			segs.append(game.mk_seg(pick_sel))
		else:
			segs[i] = game.mk_seg(pick_sel)
		picked = true
		game.snd.play("install")
		molt_warn.visible = false
		pick_sel = null
		for x in picks_box.get_children():
			x.disabled = true
		render_body()
		return
	if i == -1:
		return
	if swap_sel == null:
		swap_sel = i
	elif game.weld(swap_sel, i):
		game.snd.play("weld")
		swap_sel = null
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
		var pic := Art.tex("seg_" + s.t)
		if pic == null:
			seg_strip.draw_circle(c, 15, m.c)
		if Art.borrowed("seg_" + s.t):
			seg_strip.draw_arc(c, 16, 0, TAU, 24, m.c, 3)
		if s.pw > 1.0:
			seg_strip.draw_arc(c, 15, 0, TAU, 24, Color.WHITE, 2)
		if pic == null:
			seg_strip.draw_string(font_title, c + Vector2(-15, 4), game.seg_letter(s), HORIZONTAL_ALIGNMENT_CENTER, 30, 12, Color("#111111"))
		else:
			var tall := 32.0 * pic.get_height() / pic.get_width()
			seg_strip.draw_texture_rect(pic, Rect2(c.x - 16, c.y - tall / 2, 32, tall), false)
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

func make_bar(col: Color, sz := Vector2(100, 16)) -> Array:
	var bg := ColorRect.new()
	bg.color = Color("#101124")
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

## Число поверх полосы: видно, сколько осталось, а не только долю.
func bar_value(fill: ColorRect) -> Label:
	var l := label("", 11, Color.WHITE, true)
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", BG)
	l.add_theme_constant_override("outline_size", 5)
	fill.get_parent().add_child(l)
	return l

func overlay(root: Control, width := 820) -> Array:
	var dim := ColorRect.new()
	dim.color = Color(0.06, 0.065, 0.14, 0.88)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.visible = false
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", box(PANEL, Color("#39466b"), 14, [2, 2, 2, 2], 20, 24))
	card.custom_minimum_size = Vector2(width, 0)
	center.add_child(card)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(width - 50, 0)
	card.add_child(scroll)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 8)
	scroll.add_child(v)
	# высота карточки подстраивается под окно
	var fit := func():
		var max_h: float = root.get_viewport_rect().size.y - 80 - scroll.get_meta("foot", 0)
		scroll.custom_minimum_size.y = minf(v.size.y, max_h)
	v.resized.connect(fit)
	root.resized.connect(fit)
	return [dim, v]

## Кнопки остаются на виду, а прокручивается только то, что над ними.
func pin_row(v: VBoxContainer, row: Control) -> void:
	var scroll: ScrollContainer = v.get_parent()
	var card := scroll.get_parent()
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 12)
	card.remove_child(scroll)
	card.add_child(stack)
	stack.add_child(scroll)
	v.remove_child(row)
	stack.add_child(row)
	scroll.set_meta("foot", 60)

func picks_grid() -> GridContainer:
	var g := GridContainer.new()
	g.columns = 3
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	return g

func pick_style(sel: bool) -> StyleBoxFlat:
	return box(Color("#2b3152"), ACC if sel else Color("#39466b"), 12, [2, 2, 2, 2], 10, 12)

func pick_button(title: String, desc: String, cost := "", col := INK, sel := false, locked := false, icon := "") -> Button:
	var b := tap(Button.new())
	b.custom_minimum_size = Vector2(244, 44)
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
		t += "\n[color=#a6ed91]%s[/color]" % cost
	r.text = t
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	var pic := Art.tex(icon) if icon != "" else null
	if pic != null:
		var i := TextureRect.new()
		i.texture = pic
		i.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		i.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		i.mouse_filter = Control.MOUSE_FILTER_IGNORE
		i.position = Vector2(10, 8)
		i.size = Vector2(58, 52)
		b.add_child(i)
	r.offset_left = 12 if pic == null else 78
	r.offset_top = 10
	r.offset_right = -12
	r.offset_bottom = -10
	b.add_child(r)
	# высота кнопки по содержимому
	r.resized.connect(func():
		b.custom_minimum_size.y = maxf(44 if pic == null else 68, r.get_content_height() + 22))
	return b

func tap(b: Button) -> Button:
	b.pressed.connect(func(): game.snd.play("click"))
	return b

func main_button(t: String) -> Button:
	var b := tap(Button.new())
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
		b.add_theme_color_override(k, Color("#191b32"))
	return b

func side_button(t: String) -> Button:
	var b := main_button(t)
	for k in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(k, box(Color("#39466b") if k == "hover" else Color("#2b3152"), ACC if k == "hover" else Color("#39466b"), 10, [2, 2, 2, 2], 10, 20))
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, INK)
	return b

func seg_button(l: String, col: Color, sel: bool, tri: bool, fc := Color("#111111"), weldable := false, welded := false, icon := "", caption := "") -> Button:
	var b := tap(Button.new())
	b.text = l
	b.custom_minimum_size = Vector2(40, 40)
	b.add_theme_font_override("font", font_title)
	b.add_theme_font_size_override("font_size", 12)
	var edge := Color.WHITE if sel else (GOLD if tri else Color(0, 0, 0, 0.4))
	if weldable:
		edge = RED
	var bw := 5 if weldable else (3 if (sel or tri) else 2)
	if welded and not sel and not tri:
		edge = Color("#111111")
		bw = 5
	var pic := Art.tex(icon) if icon != "" else null
	var s := box(col, edge, 20, [bw, bw, bw, bw], 0, 0)
	if pic != null:
		b.text = caption
		b.icon = pic
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.custom_minimum_size = Vector2(88, 76)
		b.add_theme_font_size_override("font_size", 11)
		if edge == Color("#111111") or edge == Color(0, 0, 0, 0.4):
			edge = INK if welded else Color("#39466b")
			bw = 2
		s = box(Color("#2b3152"), edge, 10, [bw, bw, bw, bw], 5, 4)
		fc = INK
	for k in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(k, s)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, fc)
	return b

func clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()
