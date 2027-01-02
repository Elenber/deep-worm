extends Control
## Логово новой игры: три вкладки. Охота — червяк, город и запуск; Апгрейды — траты руды; Коллекция — всё, что бывает, и как это открыть.

const Kit := preload("res://scripts/hungry/kit.gd")
const Tune := preload("res://scripts/hungry/tune.gd")
const Art := preload("res://scripts/art.gd")
const GOLD := Color("#ffd58a")
const PICK := Color("#2d3258")
const TABS := ["Охота", "Апгрейды", "Коллекция"]

var g
var hud
var tab := 0
var tabs: Array = []
var pages: Array = []
var title: Label
var purse: Label
var result: Label
var aim: HBoxContainer        # ближайшее открытие
var fresh: HBoxContainer      # что открылось за заход
var worm_box: HBoxContainer
var worm_say: Label
var town_box: HBoxContainer
var steps: Array = []
var page := -1                # какие города показаны: 0 и 1 — по порядку, 2 — секретные
var page_row: HBoxContainer
var go: Button
var shop := {}                # карточки апгрейдов
var back: Button              # вернуть руду
var shelves: Array = []       # полки коллекции
var about: HBoxContainer      # подробности под ними
var seen := ""

func setup(game, h) -> void:
	g = game
	hud = h
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top := HBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 28
	top.offset_right = -28
	top.offset_top = 14
	top.add_theme_constant_override("separation", 10)
	add_child(top)
	title = hud.text("Логово", 26, hud.INK)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	top.add_child(title)
	for i in TABS.size():
		var b: Button = hud.button(TABS[i], 18)
		b.custom_minimum_size = Vector2(150, 42)
		b.pressed.connect(func(): show_tab(i))
		top.add_child(b)
		tabs.append(b)
	purse = hud.text("", 24, hud.ACC)
	purse.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	purse.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(purse)
	for i in TABS.size():
		var mid: Control = hud.full(CenterContainer.new())
		mid.offset_top = 62
		mid.offset_bottom = -78
		mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(mid)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 8)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		mid.add_child(col)
		pages.append(mid)
		[hunt_page, shop_page, museum_page][i].call(col)
	var foot := HBoxContainer.new()
	foot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	foot.offset_top = -74
	foot.offset_bottom = -14
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 12)
	add_child(foot)
	go = hud.button("Поползли!", 26, true)
	go.custom_minimum_size = Vector2(540, 58)
	go.pressed.connect(func(): g.hunt())
	# дышит, чтобы было видно: дальше жать сюда
	var beat := go.create_tween().set_loops()
	beat.tween_property(go, "self_modulate", Color(1.22, 1.22, 1.22), 0.55).set_trans(Tween.TRANS_SINE)
	beat.tween_property(go, "self_modulate", Color.WHITE, 0.55).set_trans(Tween.TRANS_SINE)
	foot.add_child(go)
	var home: Button = hud.button("Меню", 18)
	home.custom_minimum_size = Vector2(100, 58)
	home.pressed.connect(func(): hud.menu.open_main())
	foot.add_child(home)

func row(col: Control, gap := 8) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	r.add_theme_constant_override("separation", gap)
	col.add_child(r)
	return r

func wipe(box: Control) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()

func label(t: String, sz: int, col: Color, al := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l: Label = hud.text(t, sz, col)
	l.horizontal_alignment = al
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

func show_tab(i: int) -> void:
	tab = i
	for k in TABS.size():
		pages[k].visible = k == i
		hud.paint(tabs[k], k == i)
	refresh()

## Открыть логово после захода или из меню.
func open() -> void:
	title.text = "Логово"
	result.text = ""
	if g.clock > 0:
		title.text = g.map.done if g.won_now else "Тебя добили %s" % g.hurt_by if g.hurt_by != "" and g.hp <= 0 else "Заход окончен"
		var bits: Array = [g.map.n, "%d:%02d" % [int(g.clock) / 60, int(g.clock) % 60], "уровень %d" % g.level, "руда +%d" % g.pay()]
		if g.new_best:
			bits.append("рекорд!")
		result.text = "   ·   ".join(bits)
		if g.news != "":
			result.text += "\nОткрыт город: %s!" % g.news
		if g.won_now and g.map.has("capital"):
			result.text += "\nЦарь-червь мёртв. Впервые за всю жизнь ты уснул сытым."
	elif int(g.save.runs) == 0:
		result.text = "Веди червя мышью: под землёй он плывёт, из-под земли вылетает. Левая кнопка или Shift — разгон.\nВ полёте отпусти и нажми снова: рывок к курсору. Наелся — рывок вернулся.\nСъедобно всё. Подбирай руду: это и опыт, и деньги. Но чем больше съел, тем злее город."
	page = -1
	show_tab(0)

func refresh() -> void:
	purse.text = "Руда: %d" % int(g.save.food)
	var can: int = Kit.META.keys().filter(func(k): return g.can_buy(k)).size()
	tabs[1].text = "Апгрейды" + (" · %d" % can if can > 0 else "")
	match tab:
		0: fill_hunt()
		1: fill_shop()
		2: fill_museum()

# ---------- охота ----------
func hunt_page(col: Control) -> void:
	result = hud.text("", 17, hud.DIM)
	col.add_child(result)
	fresh = row(col)
	aim = row(col, 12)
	steps = [hud.text("1. Кем охотиться", 18, hud.INK), hud.text("2. Какой город есть", 18, hud.INK)]
	col.add_child(steps[0])
	worm_box = row(col)
	worm_say = hud.text("", 15, hud.DIM)
	col.add_child(worm_say)
	page_row = row(col, 10)
	page_row.add_child(steps[1])
	for i in 3:
		var b: Button = hud.button(["Города 1–5", "Города 6–10", "Секретные"][i], 14)
		b.pressed.connect(func():
			page = i
			fill_hunt())
		page_row.add_child(b)
	town_box = row(col)

func fill_hunt() -> void:
	var on := int(g.save.runs) > 0   # в самый первый раз выбирать не из чего
	for q in [steps[0], page_row, worm_box, worm_say, town_box, aim]:
		q.visible = on
	wipe(fresh)
	fresh.visible = not g.arms.found.is_empty()
	if fresh.visible:
		fresh.add_child(hud.text("Открыто:", 17, GOLD))
		for k in g.arms.found.slice(0, 6):
			fresh.add_child(icon(k, 34))
			fresh.add_child(hud.text(Kit.item(k).n, 16, hud.INK))
	fill_aim()
	var now: String = g.save.get("worm", "gulper")
	if not Kit.WORMS.has(now) or not g.arms.unlocked(now):
		now = "gulper"
	wipe(worm_box)
	for w in Kit.WORMS:
		worm_box.add_child(worm_card(w, w == now))
	var u: Dictionary = Kit.WORMS[now]
	worm_say.text = "%s: %s Начинает с оружия «%s»." % [u.n, u.d, Kit.WEAPONS[u.start].n]
	wipe(town_box)
	if page < 0:
		page = page_of(g.goal_town())
	for i in 3:
		hud.paint(page_row.get_child(i + 1), i == page)
	for i in [Kit.LINE.slice(0, 5), Kit.LINE.slice(5), Kit.SECRETS][page]:
		town_box.add_child(secret_card(i, i == g.goal_town()) if page == 2 else town_card(i, i == g.goal_town()))
	go.text = "Поползли!  %s → %s" % [u.n, Tune.CITIES[g.goal_town()].n] if on else "На охоту"

## Одно ближайшее открытие: что, как и сколько осталось.
func fill_aim() -> void:
	wipe(aim)
	var k: String = g.arms.next_lock()
	if k == "":
		aim.visible = false
		return
	aim.add_child(hud.text("Следующее:", 17, GOLD))
	aim.add_child(icon(k, 40, true))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	var l: Dictionary = Kit.item(k).lock
	var t: Label = hud.text("%s — %s · %s" % [Kit.item(k).n, l.t, score(k)], 16, hud.INK)
	v.add_child(t)
	v.add_child(meter(float(g.arms.have(k)) / l.n, 420))
	aim.add_child(v)

## Счёт условия: секунды показываем минутами.
func score(k: String) -> String:
	var l: Dictionary = Kit.item(k).lock
	var have: int = mini(g.arms.have(k), l.n)
	if l.k in ["with", "clock"]:
		return "%d:%02d из %d:%02d" % [have / 60, have % 60, l.n / 60, l.n % 60]
	return "%d из %d" % [have, l.n]

func meter(k: float, w: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, 8)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		c.draw_rect(Rect2(0, 0, c.size.x, 8), hud.EDGE)
		c.draw_rect(Rect2(0, 0, c.size.x * clampf(k, 0, 1), 8), GOLD))
	return c

func icon(k: String, h: float, dark := false) -> TextureRect:
	var u: Dictionary = Kit.RELICS[k] if Kit.RELICS.has(k) else Kit.item(k)
	var pic: TextureRect = hud.picture(u.get("art", u.get("head", "")), h)
	pic.custom_minimum_size.x = h
	if dark:
		pic.modulate = Color(0.06, 0.07, 0.14) if hidden(k) else Color(0.3, 0.33, 0.52)
	return pic

func picked(b: Button, on: bool) -> void:
	b.add_theme_stylebox_override("normal", hud.style(PICK if on else hud.PANEL, hud.ACC if on else hud.EDGE))

## О секретном не говорим, пока до него не добраться.
func hidden(k: String) -> bool:
	return not Kit.RELICS.has(k) and Kit.item(k).has("secret") and not g.arms.unlocked(k) and not g.open(Kit.town(k))

## Почему закрыто: сначала надо добраться до города.
func why(k: String) -> String:
	if hidden(k):
		return "Секретный червяк"
	var t: int = Kit.town(k)
	if not g.open(t):
		return "Ждёт тебя в городе: " + Kit.TOWNS[t].short
	var l: Dictionary = Kit.item(k).lock
	if l.k == "with" and not g.arms.unlocked(l.of):
		return "Сначала открой червяка: " + Kit.WORMS[l.of].n
	return l.t[0].to_upper() + l.t.substr(1)

func worm_card(w: String, now: bool) -> Button:
	var u: Dictionary = Kit.WORMS[w]
	var open: bool = g.arms.unlocked(w)
	var b: Button = hud.button("", 14)
	b.custom_minimum_size = Vector2(147, 164)
	b.disabled = not open
	picked(b, now)
	b.pressed.connect(func():
		g.save.worm = w
		g.store()
		g.snd.play("click")
		fill_hunt()
		nudge())
	var v: VBoxContainer = hud.column(b)
	v.add_theme_constant_override("separation", 2)
	v.add_child(icon(w, 56, not open))
	v.add_child(hud.text("???" if hidden(w) else u.n, 17, hud.INK if open else hud.DIM))
	if open:
		v.add_child(hud.text("с оружием: " + Kit.WEAPONS[u.start].n, 12, hud.ACC))
	else:
		v.add_child(label(why(w), 12, GOLD))
		if g.open(Kit.town(w)):
			v.add_child(hud.text(score(w), 12, hud.DIM))
	return b

func town_card(i: int, now: bool) -> Button:
	var open: bool = g.open(i)
	var b: Button = hud.button("", 14)
	b.custom_minimum_size = Vector2(236, 128)
	b.disabled = not open
	picked(b, now)
	b.pressed.connect(func():
		g.save.town = i
		g.store()
		g.snd.play("click")
		fill_hunt()
		nudge())
	var v: VBoxContainer = hud.column(b)
	v.add_theme_constant_override("separation", 1)
	var view: Control = hud.postcard(i, 52)
	view.modulate = Color.WHITE if open else Color(0.25, 0.26, 0.36)
	v.add_child(view)
	v.add_child(hud.text(Tune.CITIES[i].n, 15, hud.INK if open else hud.DIM))
	var won := int(g.save.wins.get(str(i), 0)) > 0
	var foot: String = "Открыть: " + Kit.TOWNS[i].get("t", "") if not open else "босс съеден" if won else "лучший заход %d:%02d" % [int(g.best(i)) / 60, int(g.best(i)) % 60] if g.best(i) > 0 else "ещё не был"
	v.add_child(label(foot, 12, GOLD if not open else hud.ACC if won else hud.DIM))
	if open:
		var left: int = things(i).filter(func(k): return not has(k)).size()
		v.add_child(hud.text("ещё не найдено: %d" % left if left > 0 else "всё найдено", 12, hud.DIM))
	return b

func page_of(i: int) -> int:
	return 2 if Kit.SECRETS.has(i) else 0 if Kit.LINE.find(i) < 5 else 1

## Секретный уровень: пока не сделана половина условия, виден только вопрос.
func secret_card(i: int, now: bool) -> Button:
	var open: bool = g.open(i)
	var l: Dictionary = Kit.TOWNS[i].secret
	var have: int = g.secret_have(i)
	var hint: bool = have * 2 >= l.n
	var b: Button = hud.button("", 14)
	b.custom_minimum_size = Vector2(196, 128)
	b.disabled = not open
	picked(b, now)
	b.pressed.connect(func():
		g.save.town = i
		g.store()
		g.snd.play("click")
		fill_hunt()
		nudge())
	var v: VBoxContainer = hud.column(b)
	v.add_theme_constant_override("separation", 1)
	if not open and not hint:
		v.add_child(hud.text("???", 40, hud.EDGE))
		v.add_child(label("Секретный уровень. Играй дальше, и он выдаст себя", 12, hud.DIM))
		return b
	var view: Control = hud.postcard(i, 46)
	view.modulate = Color.WHITE if open else Color(0.25, 0.26, 0.36)
	v.add_child(view)
	v.add_child(hud.text(Tune.CITIES[i].n, 15, hud.INK if open else hud.DIM))
	if open:
		var won := int(g.save.wins.get(str(i), 0)) > 0
		v.add_child(label("пройден" if won else Tune.CITIES[i].where, 12, hud.ACC if won else GOLD))
		if g.best(i) > 0:
			v.add_child(hud.text("лучший заход %d:%02d" % [int(g.best(i)) / 60, int(g.best(i)) % 60], 12, hud.DIM))
	else:
		v.add_child(label("%s: %d из %d" % [l.t[0].to_upper() + l.t.substr(1), have, l.n], 12, GOLD))
	return b

## Что открывается в городе, вместе с реликвиями.
func things(i: int) -> Array:
	return Kit.locked().filter(func(k): return Kit.town(k) == i) + Kit.RELICS.keys().filter(func(k): return int(Kit.RELICS[k].town) == i)

## Можно ли заняться этим прямо сейчас.
func reachable(k: String) -> bool:
	var l: Dictionary = Kit.item(k).lock
	return g.open(Kit.town(k)) and (l.k != "with" or g.arms.unlocked(l.of))

func has(k: String) -> bool:
	return g.bonus.has(k) if Kit.RELICS.has(k) else g.arms.unlocked(k)

## Выбор сделан: кнопка подпрыгивает.
func nudge() -> void:
	go.pivot_offset = go.size / 2
	var t := go.create_tween()
	t.tween_property(go, "scale", Vector2(1.06, 1.1), 0.09)
	t.tween_property(go, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK)

# ---------- апгрейды ----------
func shop_page(col: Control) -> void:
	col.add_child(hud.text("Каждый ранг даёт немного, а любая покупка поднимает цены на остальные. Потраченное можно вернуть целиком.", 15, hud.DIM))
	for part in ["Бой", "Тело", "Добыча", "Особые"]:
		var r := row(col)
		r.alignment = BoxContainer.ALIGNMENT_BEGIN
		var name1: Label = hud.text(part, 17, GOLD)
		name1.custom_minimum_size.x = 88
		name1.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		r.add_child(name1)
		for k in Kit.META:
			if Kit.META[k].g == part:
				r.add_child(shop_card(k))
	back = hud.button("", 16)
	back.custom_minimum_size = Vector2(360, 40)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func():
		g.refund()
		refresh())
	col.add_child(back)

func shop_card(k: String) -> Button:
	var u: Dictionary = Kit.META[k]
	var b: Button = hud.button("", 14)
	b.custom_minimum_size = Vector2(216, 106)
	b.pressed.connect(func():
		if g.buy(k):
			refresh())
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 8)
	b.add_child(h)
	var pic: TextureRect = hud.picture(u.art, 46)
	pic.custom_minimum_size.x = 46
	h.add_child(pic)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 1)
	h.add_child(v)
	v.add_child(label(u.n, 15, hud.INK, HORIZONTAL_ALIGNMENT_LEFT))
	var d: Label = label(u.d, 12, hud.DIM, HORIZONTAL_ALIGNMENT_LEFT)
	v.add_child(d)
	var line := HBoxContainer.new()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", 8)
	v.add_child(line)
	var dots: Label = hud.text("", 11, hud.ACC)
	line.add_child(dots)
	var sum: Label = hud.text("", 15, hud.ACC)
	line.add_child(sum)
	shop[k] = {"b": b, "dots": dots, "sum": sum}
	return b

func fill_shop() -> void:
	for k in shop:
		var n: int = g.rank(k)
		var most: int = Kit.META[k].max
		var ok: bool = g.can_buy(k)
		shop[k].b.disabled = not ok
		picked(shop[k].b, n >= most)
		shop[k].dots.text = "●".repeat(n) + "○".repeat(most - n)
		shop[k].sum.text = "готово" if n >= most else str(g.price(k))
		shop[k].sum.add_theme_color_override("font_color", hud.ACC if ok or n >= most else hud.DIM)
	var spent := int(g.save.get("spent", 0))
	back.visible = spent > 0
	back.text = "Вернуть всю руду: %d" % spent

# ---------- коллекция ----------
func museum_page(col: Control) -> void:
	for i in 4:
		var t: Label = hud.text("", 16, GOLD)
		col.add_child(t)
		shelves.append({"t": t, "row": row(col, 6)})
	about = HBoxContainer.new()
	about.add_theme_constant_override("separation", 16)
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", hud.style(hud.PANEL, hud.EDGE, 12))
	box.custom_minimum_size = Vector2(1130, 122)
	box.add_child(about)
	col.add_child(box)

func fill_museum() -> void:
	var sets := [["Оружие", Kit.WEAPONS.keys()], ["Хлам", Kit.JUNK.keys()], ["Червяки", Kit.WORMS.keys()], ["Реликвии", Kit.RELICS.keys()]]
	for i in 4:
		var all: Array = sets[i][1]
		shelves[i].t.text = "%s: %d из %d" % [sets[i][0], all.filter(has).size(), all.size()]
		wipe(shelves[i].row)
		for k in all:
			shelves[i].row.add_child(tile(k))
	tell(seen if seen != "" else g.arms.next_lock() if g.arms.next_lock() != "" else "thorn")

func tile(k: String) -> Button:
	var open := has(k)
	var b: Button = hud.button("", 12)
	b.custom_minimum_size = Vector2(84, 76)
	picked(b, k == seen)
	var v: VBoxContainer = hud.column(b)
	v.add_child(icon(k, 48, not open))
	if not open and not Kit.RELICS.has(k) and reachable(k):
		v.add_child(meter(float(g.arms.have(k)) / Kit.item(k).lock.n, 60))
	b.mouse_entered.connect(func(): tell(k))
	b.pressed.connect(func():
		seen = k
		fill_museum())
	return b

## Всё о предмете: что делает, с чем складывается и как открыть.
func tell(k: String) -> void:
	wipe(about)
	var open := has(k)
	var relic := Kit.RELICS.has(k)
	var u: Dictionary = Kit.RELICS[k] if relic else Kit.item(k)
	about.add_child(icon(k, 88, not open))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 3)
	about.add_child(v)
	if hidden(k):
		v.add_child(label("???", 20, hud.INK, HORIZONTAL_ALIGNMENT_LEFT))
		v.add_child(label("Секретный червяк. Он живёт там, куда ты ещё не добрался.", 15, GOLD, HORIZONTAL_ALIGNMENT_LEFT))
		return
	v.add_child(label(u.n, 20, hud.INK, HORIZONTAL_ALIGNMENT_LEFT))
	v.add_child(label(u.d[0].to_upper() + u.d.substr(1), 15, hud.DIM, HORIZONTAL_ALIGNMENT_LEFT))
	if Kit.WEAPONS.has(k):
		v.add_child(label("5 рангов + %s = %s: %s" % [Kit.JUNK[u.key].n, u.evo.n, u.evo.d], 15, Color("#ffb3d1"), HORIZONTAL_ALIGNMENT_LEFT))
	elif Kit.JUNK.has(k):
		v.add_child(label("Нужен для эволюции: " + ", ".join(Kit.pairs(k).map(func(w): return Kit.WEAPONS[w].n)) if not Kit.pairs(k).is_empty() else "Ни с чем не складывается", 15, Color("#ffb3d1"), HORIZONTAL_ALIGNMENT_LEFT))
	elif Kit.WORMS.has(k):
		v.add_child(label("Начинает с оружия «%s». На хвосте: %s" % [Kit.WEAPONS[u.start].n, u.tail[0].to_lower() + u.tail.substr(1)], 15, Color("#ffb3d1"), HORIZONTAL_ALIGNMENT_LEFT))
	if open:
		v.add_child(label("Открыто", 15, hud.ACC, HORIZONTAL_ALIGNMENT_LEFT))
	elif relic:
		v.add_child(label("Лежит глубоко под землёй, город: " + Kit.TOWNS[int(u.town)].short, 15, GOLD, HORIZONTAL_ALIGNMENT_LEFT))
	else:
		v.add_child(label(why(k) + (" · " + score(k) if reachable(k) else ""), 15, GOLD, HORIZONTAL_ALIGNMENT_LEFT))
