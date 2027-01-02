extends RefCounted
## Карточки новой игры: что взять на уровне и что отрастит пасть. Внизу — что уже есть или какие шаги впереди.

const Tune := preload("res://scripts/hungry/tune.gd")
const Kit := preload("res://scripts/hungry/kit.gd")
const U := preload("res://scripts/hungry/ui/ui.gd")
const GUN := Color("#ffb347")
const TRASH := Color("#a8e6f0")

var hud
var g
var side: Label              # подпись рядом с заголовком
var below: CenterContainer   # что под карточками

func _init(h, box: VBoxContainer) -> void:
	hud = h
	g = h.g
	# заголовок и подпись в одной строке, кнопки под карточками — тоже
	var top := U.row(16, BoxContainer.ALIGNMENT_CENTER)
	box.add_child(top)
	box.move_child(top, 0)
	hud.choice_title.reparent(top)
	hud.choice_title.add_theme_font_size_override("font_size", 42)
	side = U.lab("", 19, U.DIM)
	side.size_flags_vertical = Control.SIZE_SHRINK_END
	top.add_child(side)
	var keys := U.row(12, BoxContainer.ALIGNMENT_CENTER)
	box.add_child(keys)
	for b in [hud.reroll, hud.melt]:
		b.reparent(keys)
		b.focus_mode = Control.FOCUS_NONE
		U.paint(b, "no")
		b.add_theme_font_size_override("font_size", 16)
		b.custom_minimum_size.y = 42
	below = CenterContainer.new()
	below.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(below)
	box.add_theme_constant_override("separation", 16)

func title(t: String, sub: String, col: Color) -> void:
	hud.choice_title.text = t
	hud.choice_title.add_theme_color_override("font_color", col)
	side.text = sub

func card(i: int, kind: String, tint: Color, w: float, h: float, bg: Color, edge: Color) -> VBoxContainer:
	var b := U.tile(w, h)
	b.add_theme_stylebox_override("normal", U.plate(bg, edge, 0, 14, 3))
	b.add_theme_stylebox_override("hover", U.plate(bg.lightened(0.08), U.ACC, 0, 14, 3))
	b.pressed.connect(func(): if hud.choice_t <= 0: g.take(i))
	var v := U.inside(b, 14, 7)
	var top := U.row()
	top.add_child(U.lab(kind, 15, tint, U.bold))
	top.add_child(U.space(0, 0, true))
	top.add_child(U.key(str(i + 1)))
	v.add_child(top)
	v.set_meta("b", b)
	return v

## Новый уровень, добыча вожака или эволюция.
func kit() -> void:
	var ripe: bool = g.offer[0].begins_with("evo_")
	hud.choice_t = 0.9 if ripe else 0.45
	if ripe:
		title("Эволюция!", "вожак съеден, оружие созрело", U.GOLD)
	elif g.prize > 0:
		title("Добыча вожака", "вырастет сразу на %d ранга" % Tune.CHAMP.ranks, U.GOLD)
	else:
		title("Уровень %d" % g.pick_level(), "выбери одно", U.ACC)
	var n: int = g.offer.size()
	hud.choice_row.add_theme_constant_override("separation", 20 if n < 4 else 14)
	var mates := {}
	for i in n:
		var k: String = g.offer[i].trim_prefix("evo_")
		var gun := Kit.WEAPONS.has(k)
		var lvl: int = g.up(k)
		var u: Dictionary = Kit.WEAPONS[k].evo if ripe else Kit.item(k)
		var mate := "" if ripe else pair(k)
		var own: bool = mate != "" and g.up(mate) > 0
		if own:
			mates[mate] = true
		var v := card(i, "эволюция" if ripe else "оружие" if gun else "хлам", U.GOLD if ripe else GUN if gun else TRASH, 298 if n < 4 else 286, 386, U.SHOW if not ripe else Color("#4a3a5e"), U.GOLD if ripe or own else U.EDGE)
		v.add_child(U.pic(u.seg if ripe else u.art, 180, 104 if ripe else 96))
		v.add_child(U.lab(u.n, 25, U.INK, U.head, U.MID))
		var d := U.lab(u.d if ripe or lvl == 0 or not gun else U.cap(u.r[lvl - 1]) + ".", 16, U.INK, null, U.MID, true)
		d.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(d)
		if not ripe:
			var line := U.row(9, BoxContainer.ALIGNMENT_CENTER)
			if lvl == 0:
				line.add_child(U.lab("новое", 16, U.GOLD, U.bold))
			else:
				line.add_child(U.pips(lvl, Kit.top(k), 11, U.ACC, 5))
				line.add_child(U.lab("станет %d-й ранг" % mini(Kit.top(k), lvl + (Tune.CHAMP.ranks if g.prize > 0 else 1)), 16, U.ACC, U.bold))
			v.add_child(line)
			if mate != "":
				v.add_child(recipe(k, mate, own))
		put(v, i)
	hud.reroll.visible = g.swaps > 0 and not ripe
	hud.reroll.text = "Другие карточки (R), осталось %d" % g.swaps
	U.wipe(below)
	below.add_child(mine(mates))

## Карточка и под ней «Изгнать», если есть чем.
func put(v: VBoxContainer, i: int) -> void:
	var b: Button = v.get_meta("b")
	if not g.bonus.can_ban():
		hud.choice_row.add_child(b)
		return
	var box := U.col(6)
	box.add_child(b)
	var away := U.btn("Изгнать (Shift+%d), осталось %d" % [i + 1, g.bonus.bans], 14, "ghost")
	away.add_theme_font_override("font", U.body)
	away.custom_minimum_size.y = 32
	away.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	away.pressed.connect(func(): if hud.choice_t <= 0: g.bonus.ban(i))
	box.add_child(away)
	hud.choice_row.add_child(box)

## Пар бывает две: показываем ту, что уже взята, иначе открытую.
func pair(k: String) -> String:
	var all: Array = g.arms.mates(k)
	if all.is_empty():
		return ""
	all.sort_custom(func(a, b): return hud.rate(a) > hud.rate(b))
	return all[0]

func recipe(k: String, mate: String, own: bool) -> PanelContainer:
	var open: bool = g.arms.unlocked(mate)
	var r := U.row(10)
	r.add_child(U.pic(Kit.item(mate).art, 34, 34, 0 if own else 1))
	var v := U.col(0, BoxContainer.ALIGNMENT_CENTER)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(U.lab(Kit.WEAPONS[k if Kit.WEAPONS.has(k) else mate].evo.n, 15, U.INK if own else U.DIM, U.bold))
	v.add_child(U.lab("%s у тебя уже есть" % Kit.item(mate).n if own else "не хватает: %s" % Kit.item(mate).n if open else "пока закрыто: %s" % Kit.item(mate).n, 14, U.GOLD if own else U.DIM))
	r.add_child(v)
	var p := U.panel(r, U.WARM if own else U.DEEP, U.GOLD if own else U.DEEP, 7, 10)
	p.custom_minimum_size.y = 52
	return p

## Что уже собрано; золотом — то, что складывается с предложенным.
func mine(mates: Dictionary) -> Control:
	var r := U.row(14)
	r.add_child(U.lab("У тебя", 16, U.DIM))
	var c := U.space(2 * (6 * 45) + 20, 50)
	c.draw.connect(func():
		for s in 2:
			var own: Array = g.arms.weapons() if s == 0 else g.arms.junk()
			for i in Kit.SLOTS:
				var k: String = own[i] if i < own.size() else ""
				hud.face.slot(c, Rect2(s * 290 + i * 45, 0, 40, 50), k, mates.has(k))
		c.draw_rect(Rect2(277, 6, 2, 38), U.EDGE))
	r.add_child(c)
	return r

## Пасть набралась опыта.
func maw() -> void:
	hud.choice_t = 0.45
	var tail: bool = g.offer[0].begins_with("maw_tail_")
	var late: bool = g.maws.tail != ""
	title("Кто вырастет на хвосте?" if tail else "Что отрастит хвост?" if late else "Что отрастит пасть?", "", U.PINK)
	hud.choice_row.add_theme_constant_override("separation", 22)
	if not tail:
		var who := U.pic(Kit.WORMS[g.maws.owner("tail" if late else "head")].head, 300, 220)
		hud.choice_row.add_child(who)
	for i in g.offer.size():
		var u: Dictionary = g.maws.card(g.offer[i].trim_prefix("maw_"))
		var v := card(i, "хвост" if tail or late else "пасть", U.PINK, 310, 330, Color("#4a3350"), U.PINK)
		v.add_child(U.pic(u.art, 200, 120))
		v.add_child(U.lab(u.n.replace(" на хвосте", ""), 27, U.INK, U.head, U.MID))
		var d := U.lab(u.d, 17, U.INK, null, U.MID, true)
		d.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(d)
		hud.choice_row.add_child(v.get_meta("b"))
	hud.reroll.visible = false
	U.wipe(below)
	below.add_child(steps())

## Четыре шага роста; пока червяк один — только два.
func steps() -> Control:
	var m = g.maws
	var all: Array = [["своя пасть", "одно из двух"], ["вторая пасть", "вырастет на хвосте"], ["улучшение хвоста", "одно из двух"], ["срастание", "две пасти вместе"]]
	if m.tail == "" and m.worms().size() < 2:
		all = [["своя пасть", "одно из двух"], ["второе улучшение", "вырастет само"]]
	var now: int = mini(m.grew, all.size() - 1)
	var r := U.row(34)
	for i in all.size():
		var on: bool = i == now
		var q := U.row(10)
		var n := U.panel(U.lab(str(i + 1), 17, U.BG if on else U.DIM, U.head, U.MID), U.PINK if on else Color("#333d63"), U.PINK if on else Color("#333d63"), 0, 18)
		n.custom_minimum_size = Vector2(36, 36)
		n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		q.add_child(n)
		var v := U.col(0)
		v.add_child(U.lab(all[i][0], 16, U.INK if on else U.DIM, U.bold))
		v.add_child(U.lab("выбираешь сейчас" if on else "уже есть" if i < now else all[i][1], 14, U.PINK if on else U.DIM))
		q.add_child(v)
		r.add_child(q)
	return r
