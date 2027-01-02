extends Control
## Итоги захода: чем кончилось, что принёс, что открылось и что вот-вот откроется.

const Tune := preload("res://scripts/hungry/tune.gd")
const Kit := preload("res://scripts/hungry/kit.gd")
const U := preload("res://scripts/hungry/ui/ui.gd")

var nest
var hud
var g
var box: VBoxContainer
var shop_b: Button

func setup(n) -> void:
	nest = n
	hud = n.hud
	g = n.g
	U.full(self)
	var back := ColorRect.new()
	U.full(back)
	back.color = Color(0.078, 0.086, 0.169, 0.92)
	add_child(back)
	var mid: Control = U.full(CenterContainer.new())
	add_child(mid)
	box = U.col(18)
	box.custom_minimum_size.x = 690
	mid.add_child(U.panel(box, U.PAN, U.EDGE, 30, 16))
	visible = false

func open() -> void:
	U.wipe(box)
	var won: bool = g.won_now
	var top := U.col(2)
	top.add_child(U.lab(g.map.done if won else "Тебя добили %s" % g.hurt_by if g.hurt_by != "" and g.hp <= 0 else "Заход окончен", 40, U.GOLD if won else U.INK, U.head, U.LEFT, true))
	top.add_child(U.lab("Царь-червь мёртв. Впервые за всю жизнь ты уснул сытым." if won and g.map.has("capital") else g.map.n + (", тяжёлый режим" if g.hard else ""), 18, U.DIM))
	box.add_child(top)
	# главные числа
	var nums := U.row(40)
	var part: int = clampi(roundi(100.0 * g.ore.took / maxf(1.0, g.ore.fell)), 0, 100)
	for q in [["Продержался", U.mmss(g.clock), 42, U.INK, "рекорд!" if g.new_best else "лучший %s" % U.mmss(g.best(g.town, g.hard))],
			["Вырос до уровня", str(g.level), 42, U.INK, "подобрано %d%% руды" % part],
			["Руда в логово", "+%d" % g.pay(), 54, U.ACC, "всего %d" % int(g.save.food)]]:
		var v := U.col(0)
		v.size_flags_vertical = Control.SIZE_SHRINK_END
		v.custom_minimum_size.x = 170
		v.add_child(U.lab(q[0], 16, U.DIM))
		v.add_child(U.lab(q[1], q[2], q[3], U.head))
		v.add_child(U.lab(q[4], 15, U.GOLD if q[4] == "рекорд!" else U.DIM))
		nums.add_child(v)
	box.add_child(nums)
	for c in news():
		box.add_child(c)
	var k: String = g.arms.next_lock()
	if k != "":
		box.add_child(near(k))
	var row := U.row(12)
	var again := U.btn("Ещё раз", 26, "yes")
	again.custom_minimum_size = Vector2(250, 64)
	again.pressed.connect(func(): g.hunt())
	row.add_child(again)
	var can: int = nest.affordable()
	shop_b = U.btn("Апгрейды" + (": хватает на %d" % can if can > 0 else ""), 18)
	shop_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shop_b.pressed.connect(func():
		visible = false
		nest.show_tab(1))
	row.add_child(shop_b)
	var den := U.btn("Логово", 18)
	den.custom_minimum_size.x = 140
	den.pressed.connect(func(): visible = false)
	row.add_child(den)
	box.add_child(row)
	visible = true

## Открытое за заход: город и до двух вещей подробно, остальное одной строкой.
func news() -> Array:
	var out: Array = []
	if g.news != "":
		var i: int = range(Tune.CITIES.size()).filter(func(q): return Tune.CITIES[q].n == g.news)[0]
		var view: Control = hud.postcard(i, 60)
		view.custom_minimum_size.x = 116
		view.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		out.append(gift(view, "Открыт город: " + g.news, Tune.CITIES[i].rule))
	var all: Array = g.arms.found
	var few: int = 1 if out.size() > 0 else 2
	for k in all.slice(0, few if all.size() > few else all.size()):
		var u: Dictionary = Kit.item(k)
		out.append(gift(U.pic(u.get("art", u.get("head", "")), 64, 60), "Открыто: " + u.n, u.d))
	if all.size() > few:
		var r := U.row(10)
		r.add_child(U.lab("И ещё:", 16, U.GOLD, U.bold))
		for k in all.slice(few, few + 5):
			var u: Dictionary = Kit.item(k)
			r.add_child(U.pic(u.get("art", u.get("head", "")), 30, 28))
			r.add_child(U.lab(u.n, 15))
		out.append(r)
	return out

func gift(view: Control, t: String, d: String) -> Control:
	var r := U.row(16)
	r.add_child(view)
	var v := U.col(3, BoxContainer.ALIGNMENT_CENTER)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(U.lab(t, 21, U.INK, U.head))
	v.add_child(U.lab(d, 15, U.DIM, null, U.LEFT, true))
	r.add_child(v)
	return U.panel(r, U.WARM, U.GOLD, 12)

func near(k: String) -> Control:
	var u: Dictionary = Kit.item(k)
	var r := U.row(16)
	r.add_child(U.pic(u.get("art", u.get("head", "")), 50, 48, 1))
	var v := U.col(5, BoxContainer.ALIGNMENT_CENTER)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var top := U.row()
	top.add_child(U.lab("Ближе всего: " + u.n, 17, U.INK, U.bold))
	top.add_child(U.space(0, 0, true))
	top.add_child(U.lab(nest.score(k), 16, U.GOLD, U.head))
	v.add_child(top)
	v.add_child(U.meter(float(g.arms.have(k)) / u.lock.n, 0, 9, U.GOLD))
	v.add_child(U.lab(U.cap(u.lock.t), 15, U.DIM, null, U.LEFT, true))
	r.add_child(v)
	return U.panel(r, U.DEEP, U.DEEP, 12)
