extends Control
## Логово новой игры: три вкладки. Охота — червяк, город и запуск; Апгрейды — траты руды; Коллекция — всё, что бывает, и как это открыть.
## Слева плитки, справа подробности о выбранном. После захода поверх всего — итоги.

const Kit := preload("res://scripts/hungry/kit.gd")
const Tune := preload("res://scripts/hungry/tune.gd")
const U := preload("res://scripts/hungry/ui/ui.gd")
const TABS := ["Охота", "Апгрейды", "Коллекция"]
# Что даёт апгрейд целиком: строка и во сколько раз умножить прибавку за ранг
const SUMS := {"might": ["+%s%% урона", 100], "haste": ["на %s%% чаще", 100], "area": ["+%s%% к размаху", 100], "long": ["на %s%% дольше", 100], "multi": ["+%s", 1],
	"hp": ["+%s здоровья", 1], "dodge": ["−%s%% урона", 100], "regen": ["+%s в секунду", 1], "pace": ["+%s%% скорости", 100], "segs": ["+%s к длине", 1],
	"xp": ["+%s%% опыта", 100], "greed": ["+%s%% руды", 100], "sate": ["на %s%% быстрее", 100], "swap": ["+%s за заход", 1], "ban": ["+%s за заход", 1], "agony": ["+%s спасение", 1]}

var g
var hud
var tab := 0
var tabs: Array = []
var pages: Array = []
var purse: Label
var tally                     # итоги захода
var due := false              # заход только что кончился: показать их
# охота
var hello: Control            # самый первый раз: выбирать не из чего
var hunt: Control
var who: VBoxContainer        # о червяке
var worm_box: GridContainer
var next: VBoxContainer       # какой червяк откроется следующим
var page := -1                # что показано: 0 — города, 1 — секретные
var page_b: Array = []
var town_box: GridContainer
var place: HBoxContainer      # о городе
var hard_b: Button            # тяжёлый режим для выбранного города
var go: Button
var go_say: Label
# апгрейды
var shop := {}                # плитки
var deal := "might"           # выбранный
var offer: VBoxContainer
var bought_l: Label
var back: Button              # вернуть руду
# коллекция
var shelves: VBoxContainer
var about: VBoxContainer
var seen := ""

func setup(game, h) -> void:
	g = game
	hud = h
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top := U.row(0)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 38
	top.offset_right = -38
	top.offset_top = 18
	top.offset_bottom = 64
	add_child(top)
	var left := U.row()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var home := U.btn("‹ Меню", 18, "ghost")
	home.pressed.connect(func(): hud.menu.open_main())
	left.add_child(home)
	top.add_child(left)
	var mid := U.row(10)
	for i in TABS.size():
		var b := U.btn(TABS[i], 18)
		b.custom_minimum_size = Vector2(172, 46)
		b.pressed.connect(func(): show_tab(i))
		mid.add_child(b)
		tabs.append(b)
	top.add_child(mid)
	var right := U.row(8, BoxContainer.ALIGNMENT_END)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_child(U.pic("ore", 24, 28))
	purse = U.lab("", 26, U.ACC, U.head)
	purse.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right.add_child(purse)
	top.add_child(right)
	for i in TABS.size():
		var c: Control = U.full(CenterContainer.new())
		c.offset_top = 70
		c.offset_bottom = -8
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
		pages.append(c)
		c.add_child([hunt_page, shop_page, museum_page][i].call())
	tally = preload("res://scripts/hungry/ui/tally.gd").new()
	add_child(tally)
	tally.setup(self)

func show_tab(i: int) -> void:
	tab = i
	tally.visible = false
	for k in TABS.size():
		pages[k].visible = k == i
		U.paint(tabs[k], "yes" if k == i else "no")
	refresh()

## Открыть логово после захода или из меню.
func open() -> void:
	page = -1
	show_tab(0)
	if due and g.clock > 0:
		tally.open()
	due = false

func affordable() -> int:
	return Kit.META.keys().filter(func(k): return g.can_buy(k)).size()

func refresh() -> void:
	purse.text = str(int(g.save.food))
	var can := affordable()
	tabs[1].text = "Апгрейды" + (" · %d" % can if can > 0 else "")
	match tab:
		0: fill_hunt()
		1: fill_shop()
		2: fill_museum()

## Правая панель подробностей.
func side(v: Control) -> PanelContainer:
	var p := U.panel(v, U.PAN, U.EDGE, 14, 14)
	p.custom_minimum_size = Vector2(342, 600)
	return p

# ---------- охота ----------
func hunt_page() -> Control:
	var all := Control.new()
	all.custom_minimum_size = Vector2(1204, 600)
	all.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hunt = U.full(U.row(24))
	all.add_child(hunt)
	var v := U.col(14)
	who = U.col(10)
	who.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(who)
	worm_box = GridContainer.new()
	worm_box.columns = 4
	worm_box.add_theme_constant_override("h_separation", 8)
	worm_box.add_theme_constant_override("v_separation", 8)
	v.add_child(worm_box)
	next = U.col(4)
	next.custom_minimum_size.y = 58
	v.add_child(next)
	hunt.add_child(side(v))
	var r := U.col(13)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hunt.add_child(r)
	var head := U.row(8)
	head.add_child(U.lab("Куда ползём", 23, U.INK, U.head))
	head.add_child(U.space(0, 0, true))
	for i in 2:
		var b := U.btn("", 15)
		b.pressed.connect(func():
			page = i
			fill_hunt())
		head.add_child(b)
		page_b.append(b)
	r.add_child(head)
	town_box = GridContainer.new()
	town_box.add_theme_constant_override("h_separation", 11)
	town_box.add_theme_constant_override("v_separation", 11)
	r.add_child(town_box)
	place = U.row(18)
	var p := U.panel(place, U.PAN, U.EDGE, 15, 14)
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	r.add_child(p)
	hard_b = U.tile(214, 0)
	hard_b.pressed.connect(func():
		g.save.want_hard = not g.save.get("want_hard", false)
		g.store()
		g.snd.play("click")
		fill_hunt()
		nudge())
	go = U.btn("", 29, "yes")
	go.custom_minimum_size.y = 68
	go.pressed.connect(func(): g.hunt())
	var line := U.row(18, BoxContainer.ALIGNMENT_CENTER)
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.add_child(U.lab("Поползли!", 29, U.BG, U.head))
	go_say = U.lab("", 17, Color("#2f4a2b"), U.bold)
	line.add_child(go_say)
	go.add_child(line)
	beat(go)
	r.add_child(go)
	hello = U.full(CenterContainer.new())
	all.add_child(hello)
	var h := U.col(18)
	h.custom_minimum_size.x = 760
	h.add_child(U.stage("head_maw", 210, 170))
	h.add_child(U.lab("Ты голоден. Наверху город", 32, U.INK, U.head, U.MID))
	h.add_child(U.lab("Веди червя мышью: под землёй он плывёт, из-под земли вылетает. Левая кнопка или Shift — разгон. В полёте отпусти и нажми снова: рывок к курсору. Наелся — рывок вернулся.\n\nСъедобно всё. Подбирай руду: это и опыт, и деньги. Но чем больше съел, тем злее город.", 18, U.DIM, null, U.MID, true))
	var start := U.btn("На охоту", 28, "yes")
	start.custom_minimum_size = Vector2(360, 66)
	start.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	start.pressed.connect(func(): g.hunt())
	beat(start)
	h.add_child(start)
	hello.add_child(U.panel(h, U.PAN, U.EDGE, 28, 16))
	return all

## Дышит, чтобы было видно: дальше жать сюда.
func beat(b: Button) -> void:
	var t := b.create_tween().set_loops()
	t.tween_property(b, "self_modulate", Color(1.16, 1.16, 1.16), 0.6).set_trans(Tween.TRANS_SINE)
	t.tween_property(b, "self_modulate", Color.WHITE, 0.6).set_trans(Tween.TRANS_SINE)

## Выбор сделан: кнопка подпрыгивает.
func nudge() -> void:
	go.pivot_offset = go.size / 2
	var t := go.create_tween()
	t.tween_property(go, "scale", Vector2(1.03, 1.1), 0.09)
	t.tween_property(go, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK)

func worm_now() -> String:
	var w: String = g.save.get("worm", "gulper")
	return w if Kit.WORMS.has(w) and g.arms.unlocked(w) else "gulper"

func fill_hunt() -> void:
	var first := int(g.save.runs) == 0
	hello.visible = first
	hunt.visible = not first
	for b in tabs:
		b.visible = not first
	if first:
		return
	var now := worm_now()
	U.wipe(worm_box)
	for w in Kit.WORMS:
		worm_box.add_child(worm_tile(w, w == now))
	tell_worm(now)
	fill_next()
	var at: int = g.goal_town()
	if page < 0:
		page = 1 if Kit.SECRETS.has(at) else 0
	var open: int = Kit.SECRETS.filter(func(i): return g.open(i)).size()
	page_b[0].text = "Города"
	page_b[1].text = "Секретные: %d из %d" % [open, Kit.SECRETS.size()]
	for i in 2:
		U.paint(page_b[i], "yes" if i == page else "no")
	U.wipe(town_box)
	town_box.columns = 5 if page == 0 else 3
	for i in [Kit.LINE, Kit.SECRETS][page]:
		town_box.add_child(town_tile(i, i == at))
	tell_town(at)
	go_say.text = "%s → %s%s" % [Kit.WORMS[now].n, Tune.CITIES[at].n, ", тяжёлый режим" if g.want_hard(at) else ""]

func worm_tile(w: String, now: bool) -> Button:
	var open: bool = g.arms.unlocked(w)
	var b := U.tile(72, 62, now, not open, U.DEEP)
	var c: Control = U.full(CenterContainer.new())
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(U.pic(Kit.WORMS[w].head, 52, 40, 0 if open else 2 if hidden(w) else 1))
	b.add_child(c)
	b.mouse_entered.connect(func(): tell_worm(w))
	b.mouse_exited.connect(func(): tell_worm(worm_now()))
	b.pressed.connect(func():
		if not open:
			return
		g.save.worm = w
		g.store()
		g.snd.play("click")
		fill_hunt()
		nudge())
	return b

func tell_worm(w: String) -> void:
	U.wipe(who)
	var u: Dictionary = Kit.WORMS[w]
	var open: bool = g.arms.unlocked(w)
	var dark := 0 if open else 2 if hidden(w) else 1
	who.add_child(U.stage(u.head, 186, 156, dark))
	who.add_child(U.lab("???" if dark == 2 else u.n, 29, U.INK, U.head))
	var d := U.lab(u.d if open else why(w) + (" · " + score(w) if reachable(w) else ""), 15, U.DIM if open else U.GOLD, null, U.LEFT, true)
	d.size_flags_vertical = Control.SIZE_EXPAND_FILL
	who.add_child(d)
	if dark == 2:
		return
	var r := U.row(11)
	r.add_child(U.pic(Kit.WEAPONS[u.start].art, 34, 34))
	r.add_child(U.lab("Начинает с оружием: " + Kit.WEAPONS[u.start].n, 15))
	who.add_child(U.panel(r, U.DEEP, U.DEEP, 8, 10))

## Одно ближайшее открытие: что, как и сколько осталось.
func fill_next() -> void:
	U.wipe(next)
	var k: String = g.arms.next_lock()
	if k == "":
		return
	var r := U.row()
	r.add_child(U.lab("Дальше: " + Kit.item(k).n, 15, U.GOLD, U.bold))
	r.add_child(U.space(0, 0, true))
	r.add_child(U.lab(score(k), 15, U.DIM))
	next.add_child(r)
	next.add_child(U.meter(float(g.arms.have(k)) / Kit.item(k).lock.n, 0, 7, U.GOLD))
	next.add_child(U.lab(U.cap(Kit.item(k).lock.t), 14, U.DIM, null, U.LEFT, true))

func town_tile(i: int, now: bool) -> Button:
	var open: bool = g.open(i)
	var secret: bool = Kit.SECRETS.has(i)
	var veiled: bool = secret and not open and g.secret_have(i) * 2 < Kit.TOWNS[i].secret.n
	var b := U.tile(270 if secret else 158, 122, now, not open)
	b.clip_contents = true
	var v := U.inside(b, 3, 1)
	var view: Control = hud.postcard(i, 66)
	view.modulate = Color.WHITE if open else Color(0.05, 0.06, 0.12) if veiled else Color(0.3, 0.32, 0.44)
	v.add_child(view)
	var t := U.col(0)
	v.add_child(t)
	var won := int(g.save.wins.get(str(i), 0)) > 0
	var foot := "закрыт" if not open else "съеден и в тяжёлом" if g.hard_won(i) else "пройден" if won and secret else "босс съеден" if won else "босс жив" if g.best(i) > 0 else "ещё не был"
	t.add_child(U.lab("  ???" if veiled else "  " + (Tune.CITIES[i].n if secret else Kit.TOWNS[i].short), 15, U.INK if open else U.DIM, U.bold))
	t.add_child(U.lab("  " + foot, 13, U.DIM if not open else U.GOLD if g.hard_won(i) else U.ACC if won else U.PINK))
	b.mouse_entered.connect(func(): tell_town(i))
	b.mouse_exited.connect(func(): tell_town(g.goal_town()))
	b.pressed.connect(func():
		if not open:
			return
		g.save.town = i
		g.store()
		g.snd.play("click")
		fill_hunt()
		nudge())
	return b

func tell_town(i: int) -> void:
	if hard_b.get_parent():
		hard_b.get_parent().remove_child(hard_b)
	U.wipe(place)
	var open: bool = g.open(i)
	var u: Dictionary = Kit.TOWNS[i]
	var m: Dictionary = Tune.CITIES[i]
	var secret: bool = Kit.SECRETS.has(i)
	var veiled: bool = secret and not open and g.secret_have(i) * 2 < u.secret.n
	var tough: bool = g.want_hard(i)
	place.add_child(U.pic(Kit.FACES[u.boss], 138, 120, 0 if open else 2 if veiled else 1))
	var v := U.col(5, BoxContainer.ALIGNMENT_CENTER)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	place.add_child(v)
	if veiled:
		v.add_child(U.lab("???", 24, U.INK, U.head))
		v.add_child(U.lab("Секретный уровень. Играй дальше, и он выдаст себя.", 16, U.DIM, null, U.LEFT, true))
		hard_b.visible = false
		return
	v.add_child(U.lab(m.n, 24, U.INK, U.head))
	if m.has("arena") or m.has("endless"):
		v.add_child(U.lab(U.cap(m.where), 16, U.PINK))
	else:
		v.add_child(U.lab("Босс: %s. Выходит на %d-й минуте" % [Kit.BOSSES[u.boss], roundi(u.get("at", Kit.NUM.boss_at) * (Kit.HARD.when if tough else 1.0) / 60.0)], 16, U.PINK))
	v.add_child(U.lab(u.get("rule", m.rule), 15, U.DIM, null, U.LEFT, true))
	if not open:
		v.add_child(U.lab("Открыть: " + (u.t if not secret else "%s, %d из %d" % [u.secret.t, g.secret_have(i), u.secret.n]), 15, U.GOLD, U.bold, U.LEFT, true))
	elif secret:
		if u.prize > 0 and int(g.save.wins.get(str(i), 0)) == 0:
			v.add_child(U.lab("За первую победу: %d руды" % u.prize, 15, U.ACC, U.bold))
	else:
		v.add_child(hunted(i))
	hard_b.visible = g.can_hard(i)
	if hard_b.visible:
		place.add_child(hard_b)
		fill_hard(i, tough)
	elif open and g.best(i) > 0:
		v.add_child(U.lab("Лучший заход %s" % U.mmss(g.best(i)), 14, U.DIM))

## Что в городе ещё не найдено: до трёх вещей.
func hunted(i: int) -> Control:
	var left: Array = things(i).filter(func(k): return not has(k))
	if left.is_empty():
		return U.lab("Всё, что тут было, найдено", 15, U.ACC)
	var r := U.row(16)
	for k in left.slice(0, 3):
		var q := U.row(7)
		q.add_child(icon(k, 30))
		var v := U.col(0)
		var relic: bool = Kit.RELICS.has(k)
		v.add_child(U.lab("Реликвия" if relic else "???" if hidden(k) else Kit.item(k).n, 14))
		v.add_child(U.lab("лежит глубоко" if relic else "секрет" if hidden(k) else score(k) if reachable(k) else "нужен другой червяк", 13, U.DIM))
		q.add_child(v)
		r.add_child(q)
	if left.size() > 3:
		r.add_child(U.lab("и ещё %d" % (left.size() - 3), 14, U.DIM))
	return r

func fill_hard(i: int, on: bool) -> void:
	for c in hard_b.get_children():
		hard_b.remove_child(c)
		c.queue_free()
	U.mark(hard_b, false, false, U.WARM if on else U.DEEP, U.GOLD if on else U.EDGE)
	var v := U.inside(hard_b, 12, 6, BoxContainer.ALIGNMENT_CENTER)
	var r := U.row(8)
	r.add_child(U.lab("Тяжёлый\nрежим", 16, U.GOLD if on else U.DIM, U.head))
	r.add_child(U.space(0, 0, true))
	var s := U.space(46, 26)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.draw.connect(func():
		s.draw_style_box(U.plate(U.GOLD if on else U.OFF, U.GOLD if on else U.OFF, 0, 13), Rect2(0, 0, 46, 26))
		s.draw_circle(Vector2(33 if on else 13, 13), 10, U.BG))
	r.add_child(s)
	v.add_child(r)
	v.add_child(U.lab(("Всё быстрее и злее, зато руда ×%.2f" % (Kit.HARD.ore * Kit.HARD.pay)).replace(".", ","), 14, U.INK, null, U.LEFT, true))
	var best: float = g.best(i, on)
	v.add_child(U.lab("Лучший заход %s" % U.mmss(best) if best > 0 else "Ещё не пробовал", 14, U.DIM))

## Счёт условия: секунды показываем минутами.
func score(k: String) -> String:
	var l: Dictionary = Kit.item(k).lock
	var have: int = mini(g.arms.have(k), l.n)
	if l.k in ["with", "clock"]:
		return "%s из %s" % [U.mmss(have), U.mmss(l.n)]
	return "%d из %d" % [have, l.n]

func icon(k: String, s: float) -> TextureRect:
	var u: Dictionary = Kit.RELICS[k] if Kit.RELICS.has(k) else Kit.item(k)
	return U.pic(u.get("art", u.get("head", "")), s, s, 0 if has(k) else 2 if hidden(k) else 1)

## О секретном не говорим, пока до него не добраться.
func hidden(k: String) -> bool:
	return not Kit.RELICS.has(k) and Kit.item(k).has("secret") and not g.arms.unlocked(k) and not g.open(Kit.town(k))

## Почему закрыто: сначала надо добраться до города.
func why(k: String) -> String:
	if hidden(k):
		return "Секретный червяк. Он живёт там, куда ты ещё не добрался"
	var t: int = Kit.town(k)
	if not g.open(t):
		return "Ждёт тебя в городе: " + Tune.CITIES[t].n
	var l: Dictionary = Kit.item(k).lock
	if l.k == "with" and not g.arms.unlocked(l.of):
		return "Сначала открой червяка: " + Kit.WORMS[l.of].n
	return U.cap(l.t)

## Что открывается в городе, вместе с реликвиями.
func things(i: int) -> Array:
	return Kit.locked().filter(func(k): return Kit.town(k) == i) + Kit.RELICS.keys().filter(func(k): return int(Kit.RELICS[k].town) == i)

## Можно ли заняться этим прямо сейчас.
func reachable(k: String) -> bool:
	if Kit.RELICS.has(k) or not Kit.item(k).has("lock"):
		return false
	var l: Dictionary = Kit.item(k).lock
	return g.open(Kit.town(k)) and (l.k != "with" or g.arms.unlocked(l.of))

func has(k: String) -> bool:
	return g.bonus.has(k) if Kit.RELICS.has(k) else g.arms.unlocked(k)

# ---------- апгрейды ----------
func shop_page() -> Control:
	var all := U.row(24)
	all.custom_minimum_size = Vector2(1204, 600)
	var left := U.col(10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	all.add_child(left)
	for part in ["Бой", "Тело", "Добыча", "Особые"]:
		var r := U.row(10)
		var t := U.lab(part, 19, U.GOLD, U.head)
		t.custom_minimum_size.x = 92
		t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(t)
		for k in Kit.META:
			if Kit.META[k].g == part:
				var b := U.tile(138, 122)
				b.pressed.connect(func():
					deal = k
					g.snd.play("click")
					fill_shop())
				shop[k] = b
				r.add_child(b)
		left.add_child(r)
	left.add_child(U.space(0, 0, true))
	var foot := U.row()
	bought_l = U.lab("", 15, U.DIM)
	bought_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(bought_l)
	foot.add_child(U.space(0, 0, true))
	back = U.btn("", 15)
	back.pressed.connect(func():
		g.refund()
		refresh())
	foot.add_child(back)
	left.add_child(foot)
	offer = U.col(12)
	all.add_child(side(offer))
	return all

func fill_shop() -> void:
	for k in shop:
		var u: Dictionary = Kit.META[k]
		var n: int = g.rank(k)
		var ok: bool = g.can_buy(k)
		var full: bool = n >= u.max
		U.mark(shop[k], k == deal)
		for c in shop[k].get_children():
			shop[k].remove_child(c)
			c.queue_free()
		var v := U.inside(shop[k], 8, 5, BoxContainer.ALIGNMENT_CENTER)
		var p := U.pic(u.art, 42, 40)
		p.modulate.a = 1.0 if ok or full else 0.5
		v.add_child(p)
		v.add_child(U.lab(u.n, 15, U.INK, U.bold, U.MID))
		v.add_child(U.pips(n, u.max, 7))
		v.add_child(U.lab("готово" if full else str(g.price(k)), 16, U.GOLD if full else U.ACC if ok else U.DIM, U.head, U.MID))
	var total := 0
	for k in Kit.META:
		total += Kit.META[k].max
	bought_l.text = "Куплено рангов: %d из %d" % [g.bought(), total]
	var spent := int(g.save.get("spent", 0))
	back.visible = spent > 0
	back.text = "Вернуть всю руду: %d" % spent
	fill_deal()

## Сколько апгрейд даёт всего на этом ранге.
func gives(k: String, n: int) -> String:
	if n == 0:
		return "ничего"
	var v: float = Kit.META[k].v * n
	if k == "magnet":
		return ("тянет в %.1f раза дальше" % ((Kit.ORE.near + v) / Kit.ORE.near)).replace(".", ",")
	if k == "fury":
		return "враги +%d%%, руда +%d%%" % [n * 5, n * 10]
	var q: Array = SUMS[k]
	return q[0] % String.num(v * q[1], 1).trim_suffix(".0").replace(".", ",")

func fill_deal() -> void:
	U.wipe(offer)
	var u: Dictionary = Kit.META[deal]
	var n: int = g.rank(deal)
	var full: bool = n >= u.max
	offer.add_child(U.stage(u.art, 148, 104))
	offer.add_child(U.lab(u.n, 28, U.INK, U.head))
	offer.add_child(U.lab(U.cap(u.d) + (" за каждый ранг." if u.max > 1 and deal != "magnet" else "."), 16, U.INK, null, U.LEFT, true))
	var v := U.col(9)
	for q in [["Сейчас", gives(deal, n), U.INK]] + ([] if full else [["После покупки", gives(deal, n + 1), U.ACC]]):
		var r := U.row()
		r.add_child(U.lab(q[0], 15, U.DIM))
		r.add_child(U.space(0, 0, true))
		r.add_child(U.lab(q[1], 15, q[2], U.bold))
		v.add_child(r)
	var r2 := U.row()
	r2.add_child(U.lab("Ранг", 15, U.DIM))
	r2.add_child(U.space(0, 0, true))
	r2.add_child(U.pips(n, u.max, 11, U.ACC, 5))
	v.add_child(r2)
	offer.add_child(U.panel(v, U.DEEP, U.DEEP, 13, 10))
	offer.add_child(U.space(0, 0, true))
	if full:
		offer.add_child(U.lab("Куплено целиком", 18, U.GOLD, U.head, U.MID))
		return
	offer.add_child(U.lab("Любая покупка поднимает остальные цены на %d%%" % roundi(Kit.META_UP * 100), 14, U.DIM, null, U.LEFT, true))
	var ok: bool = g.can_buy(deal)
	var buy := U.btn("Купить за %d" % g.price(deal) if ok else "Не хватает %d" % (g.price(deal) - int(g.save.food)), 22, "yes" if ok else "no")
	buy.custom_minimum_size.y = 60
	buy.disabled = not ok
	buy.pressed.connect(func():
		if g.buy(deal):
			refresh())
	offer.add_child(buy)

# ---------- коллекция ----------
func museum_page() -> Control:
	var all := U.row(24)
	all.custom_minimum_size = Vector2(1204, 600)
	shelves = U.col(20, BoxContainer.ALIGNMENT_CENTER)
	shelves.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	all.add_child(shelves)
	about = U.col(12)
	all.add_child(side(about))
	return all

func fill_museum() -> void:
	U.wipe(shelves)
	if seen == "":
		seen = g.arms.next_lock() if g.arms.next_lock() != "" else "thorn"
	for q in [["Оружие", Kit.WEAPONS.keys()], ["Хлам", Kit.JUNK.keys()], ["Червяки", Kit.WORMS.keys()], ["Реликвии", Kit.RELICS.keys()]]:
		var v := U.col(8)
		var t := U.row(10)
		t.add_child(U.lab(q[0], 19, U.INK, U.head))
		t.add_child(U.lab("%d из %d" % [q[1].filter(has).size(), q[1].size()], 16, U.GOLD, U.bold))
		v.add_child(t)
		var r := U.row(6)
		for k in q[1]:
			r.add_child(tile(k))
		v.add_child(r)
		shelves.add_child(v)
	tell(seen)

func tile(k: String) -> Button:
	var open := has(k)
	var b := U.tile(58, 84, k == seen, not open)
	var v := U.inside(b, 5, 6, BoxContainer.ALIGNMENT_CENTER)
	v.add_child(icon(k, 42))
	if not open and reachable(k):
		var m := U.meter(float(g.arms.have(k)) / Kit.item(k).lock.n, 40, 5, U.GOLD)
		m.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(m)
	b.mouse_entered.connect(func(): tell(k))
	b.mouse_exited.connect(func(): tell(seen))
	b.pressed.connect(func():
		seen = k
		fill_museum())
	return b

## Всё о предмете: что делает, с чем складывается и как открыть.
func tell(k: String) -> void:
	U.wipe(about)
	var open := has(k)
	var relic := Kit.RELICS.has(k)
	var u: Dictionary = Kit.RELICS[k] if relic else Kit.item(k)
	var dark := 0 if open else 2 if hidden(k) else 1
	about.add_child(U.stage(u.get("art", u.get("head", "")), 148, 104, dark))
	var kind := "реликвия" if relic else "оружие" if Kit.WEAPONS.has(k) else "хлам" if Kit.JUNK.has(k) else "червяк"
	var t := U.col(0)
	t.add_child(U.lab(kind, 15, U.GOLD))
	t.add_child(U.lab("???" if dark == 2 else u.n, 28, U.INK, U.head))
	about.add_child(t)
	if dark == 2:
		about.add_child(U.lab(why(k) + ".", 16, U.INK, null, U.LEFT, true))
		return
	about.add_child(U.lab(U.cap(u.d).trim_suffix(".") + ".", 16, U.INK, null, U.LEFT, true))
	if Kit.WEAPONS.has(k):
		about.add_child(sum(k, u))
	elif Kit.JUNK.has(k):
		var of: Array = Kit.pairs(k)
		about.add_child(U.lab("Нужен для эволюции" if not of.is_empty() else "Ни с чем не складывается", 15, U.GOLD))
		for w in of:
			var r := U.row(8)
			r.add_child(icon(w, 34))
			r.add_child(U.lab("%s → %s" % [Kit.WEAPONS[w].n, Kit.WEAPONS[w].evo.n], 15))
			about.add_child(r)
	elif Kit.WORMS.has(k):
		about.add_child(U.lab("Начинает с оружием: " + Kit.WEAPONS[u.start].n, 15, U.DIM, null, U.LEFT, true))
		about.add_child(U.lab("На хвосте: " + u.tail[0].to_lower() + u.tail.substr(1), 15, U.DIM, null, U.LEFT, true))
	about.add_child(U.space(0, 0, true))
	if open:
		about.add_child(U.lab("Открыто", 17, U.ACC, U.head))
		return
	var v := U.col(6)
	v.add_child(U.lab("Как открыть", 15, U.GOLD))
	v.add_child(U.lab("Лежит глубоко под землёй, город: " + Tune.CITIES[int(u.town)].n if relic else why(k), 16, U.INK, null, U.LEFT, true))
	if reachable(k):
		var r := U.row(10)
		r.add_child(U.meter(float(g.arms.have(k)) / u.lock.n, 0, 9, U.GOLD))
		r.add_child(U.lab(score(k), 15, U.DIM))
		v.add_child(r)
	about.add_child(U.panel(v, U.DEEP, U.DEEP, 12, 10))

## Рецепт эволюции картинками.
func sum(k: String, u: Dictionary) -> Control:
	var v := U.col(6)
	v.add_child(U.lab("Эволюция", 15, U.GOLD))
	var r := U.row(7)
	for q in [[k, "5-й ранг"], [u.key, Kit.JUNK[u.key].n]]:
		var c := U.col(3)
		c.custom_minimum_size.x = 92
		var p := U.panel(icon(q[0], 44), U.DEEP, U.DEEP, 6, 9)
		p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		c.add_child(p)
		c.add_child(U.lab(q[1], 13, U.INK, null, U.MID))
		r.add_child(c)
		r.add_child(U.lab("+" if q[0] == k else "=", 24, U.DIM))
	r.add_child(U.lab(u.evo.n, 16, U.GOLD, U.head, U.LEFT, true))
	v.add_child(r)
	v.add_child(U.lab(u.evo.d, 14, U.DIM, null, U.LEFT, true))
	return v
