extends SceneTree
## Связки, надписи в бою, настройки, звук и итоги.
## godot --headless --path . -s tests/ui_test.gd

var game
var frame := 0
var failures := 0

func check(cond: bool, what: String) -> void:
	print(("ok: " if cond else "ОШИБКА: ") + what)
	if not cond:
		failures += 1

func body(types: Array) -> Array:
	return types.map(func(t): return game.mk_seg(t))

func _initialize() -> void:
	game = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(game)

func _process(_dt: float) -> bool:
	frame += 1
	if frame != 3:
		return false
	game.mouse_override = Vector2(640, 500)
	game.meta.tut = 1
	game.meta.opts = {"sfx": 0.8, "amb": 0.6, "shake": 1.0, "pop": 1}
	game.meta.act = 1
	game.begin()
	for k in game.snd.MIX:
		check(not game.snd.takes[k].is_empty(), "есть звук " + k)
	check(game.snd.loops.size() == 3, "есть три фоновые петли")

	# связки
	game.worm.segs = body(["gun", "armor", "gun"])
	check(game.links_of(game.worm.segs).size() == 2, "броня прикрывает двух соседей")
	var c: Dictionary = game.links_change(game.body_with("gen", 1))
	check(c.plus.size() == 1 and c.minus.size() == 1 and c.gain > 0, "генератор между пушками лучше брони")
	check(game.links_change(game.body_with("gun", 1)).plus.any(func(x): return x.begins_with("Тройка")), "видна тройка пушек")
	check(game.worm.segs[1].t == "armor", "примерка не меняет тело")
	game.open_molt()
	game.ui.pick_sel = "gen"
	game.ui.render_body()
	game.ui.preview(1)
	check(game.ui.synergy_lbl.text.contains("Появится") and game.ui.synergy_lbl.text.contains("Пропадёт"), "примерка называет плюсы и минусы")
	game.ui._on_body(1)
	check(game.worm.segs[1].t == "gen", "модуль встал на место")
	game.choose_route("ore")

	# надписи
	var e: Dictionary = game.mk_enemy("base", 500, 500, 9999.0, {"elite": false})
	game.texts = []
	for i in 20:
		game.dmg_enemy(e, 7)
	check(game.texts.is_empty(), "«Главное»: выстрелы без чисел")
	game.strike_fx(e, 60, true)
	game.strike_fx(e, 40, false)
	check(game.texts.size() == 1 and game.texts[0].s == "−40", "удар снизу — одна надпись")
	game.meta.opts.pop = 2
	game.texts = []
	for i in 20:
		game.dmg_enemy(e, 7)
	check(game.texts.size() == 1 and game.texts[0].s == "140", "«Весь урон»: одно растущее число")
	game.meta.opts.pop = 0
	game.texts = []
	game.strike_fx(e, 60, true)
	check(game.texts.is_empty(), "«Выкл»: без надписей")

	# настройки
	game.set_paused(true)
	game.ui.open_settings()
	check(game.ui.ov_set.visible and not game.ui.ov_pause.visible, "настройки открываются из паузы")
	game.meta.opts.sfx = 0.0
	game.apply_opts()
	game.ui.close_settings()
	check(game.ui.ov_pause.visible and game.paused, "и возвращают в паузу")
	var was: int = game.snd.played.get("bigboom", 0)
	game.snd.play("bigboom")
	check(game.snd.played.get("bigboom", 0) == was, "на нуле звук молчит")
	game.meta.opts.sfx = 0.35
	game.save_meta()
	game.meta.opts.sfx = 0.8
	game.load_meta()
	check(is_equal_approx(game.meta.opts.sfx, 0.35), "настройки сохраняются")
	game.meta.opts = {"sfx": 0.8, "amb": 0.6, "shake": 1.0, "pop": 1}
	game.set_paused(false)

	# итоги
	game.meta.erase("best")
	game.stats.bases = 3
	game.hit_head(9999, "бур")
	check(game.ui.ov_over.visible and int(game.meta.best.bases) == 3, "рекорд записан")
	check(game.ui.over_text.text.contains("бурит"), "совет по причине гибели")
	print("ошибок: ", failures)
	quit(1 if failures > 0 else 0)
	return true
