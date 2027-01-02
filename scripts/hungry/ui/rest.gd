extends Control
## Пауза новой игры: слева что делать, справа собранное и какие эволюции близко.

const Kit := preload("res://scripts/hungry/kit.gd")
const U := preload("res://scripts/hungry/ui/ui.gd")

var hud
var g
var nums: HBoxContainer
var guns: VBoxContainer
var junk: GridContainer
var junk_h: Label

func setup(h) -> void:
	hud = h
	g = h.g
	U.full(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mid: Control = U.full(CenterContainer.new())
	add_child(mid)
	var all := U.row(62, BoxContainer.ALIGNMENT_CENTER)
	mid.add_child(all)
	var left := U.col(10, BoxContainer.ALIGNMENT_CENTER)
	all.add_child(left)
	left.add_child(U.lab("Пауза", 43, U.INK, U.head))
	left.add_child(U.space(0, 4))
	for q in [["Продолжить", "yes", func(): go_on()], ["Настройки", "no", func(): hud.menu.open_opts(true)],
			["Начать заход заново", "no", func(): again()], ["Закончить и забрать руду", "no", func(): stop()],
			["В главное меню", "no", func(): home()]]:
		var b := U.btn(q[0], 23 if q[1] == "yes" else 18, q[1])
		b.custom_minimum_size = Vector2(314, 64 if q[1] == "yes" else 50)
		b.pressed.connect(q[2])
		left.add_child(b)
	var right := U.col(10)
	right.custom_minimum_size.x = 620
	nums = U.row(0)
	right.add_child(nums)
	right.add_child(U.lab("Оружие", 19, U.INK, U.head))
	guns = U.col(6)
	right.add_child(guns)
	junk_h = U.lab("Хлам", 19, U.INK, U.head)
	right.add_child(junk_h)
	junk = GridContainer.new()
	junk.columns = 3
	junk.add_theme_constant_override("h_separation", 8)
	junk.add_theme_constant_override("v_separation", 6)
	right.add_child(junk)
	all.add_child(U.panel(right, U.PAN, U.EDGE, 22, 14))

func go_on() -> void:
	g.paused = false
	hud.show_pause(false)

func again() -> void:
	g.paused = false
	g.finish()
	g.begin(g.town_from)

func stop() -> void:
	hud.show_pause(false)
	g.paused = false
	g.finish()

func home() -> void:
	g.paused = false
	g.finish()
	hud.menu.open_main()

func fill() -> void:
	U.wipe(nums)
	var list := [[U.mmss(g.clock), "идёт заход", U.INK], [str(g.level), "уровень", U.INK], ["%.0f" % floorf(g.wrath.anger), "злость", U.HOT], [str(g.pay()), "руды уйдёт в логово", U.ACC]]
	for i in list.size():
		if i > 0:
			nums.add_child(U.space(0, 0, true))
		var v := U.col(0)
		v.add_child(U.lab(list[i][0], 26, list[i][2], U.head))
		v.add_child(U.lab(list[i][1], 14, U.DIM))
		nums.add_child(v)
	U.wipe(guns)
	for k in g.arms.weapons():
		guns.add_child(gun(k))
	U.wipe(junk)
	var own: Array = g.arms.junk()
	junk_h.visible = not own.is_empty()
	for k in own:
		var r := U.row(8)
		r.add_child(U.pic(Kit.item(k).art, 32, 32))
		var v := U.col(3, BoxContainer.ALIGNMENT_CENTER)
		v.add_child(U.lab(Kit.item(k).n, 15))
		var p := U.pips(g.up(k), Kit.top(k), 8)
		p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		v.add_child(p)
		r.add_child(v)
		var box := U.panel(r, U.DEEP, U.DEEP, 7, 9)
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		junk.add_child(box)

func gun(k: String) -> Control:
	var u: Dictionary = Kit.WEAPONS[k]
	var gold: bool = g.arms.evolved(k)
	var r := U.row(12)
	r.add_child(U.pic(u.art, 36, 36))
	var v := U.col(4, BoxContainer.ALIGNMENT_CENTER)
	v.custom_minimum_size.x = 150
	v.add_child(U.lab(u.evo.n if gold else u.n, 16, U.GOLD if gold else U.INK, U.bold))
	var p := U.pips(g.up(k), Kit.top(k), 9, U.GOLD if gold else U.ACC, 4)
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(p)
	r.add_child(v)
	if gold:
		r.add_child(U.lab("эволюция: сильнее уже не бывает", 15, U.GOLD))
		return U.panel(r, U.WARM, U.WARM, 7, 10)
	var own: bool = g.up(u.key) > 0
	r.add_child(U.lab("+", 19, U.DIM))
	r.add_child(U.pic(Kit.item(u.key).art, 32, 32, 0 if own else 1))
	r.add_child(U.lab("=", 19, U.DIM))
	var e := U.col(0, BoxContainer.ALIGNMENT_CENTER)
	e.add_child(U.lab(u.evo.n, 16, U.GOLD if own else U.DIM, U.bold))
	e.add_child(U.lab("созрело: съешь вожака" if g.arms.ready().has(k) else "%s есть" % Kit.item(u.key).n if own else "не хватает: %s" % Kit.item(u.key).n, 14, U.DIM))
	r.add_child(e)
	return U.panel(r, U.DEEP, U.DEEP, 7, 10)
