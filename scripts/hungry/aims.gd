extends RefCounted
## Панель целей справа: главная цель города, текущее задание и то, что происходит прямо сейчас.

const Tune := preload("res://scripts/hungry/tune.gd")
const Art := preload("res://scripts/art.gd")
const BG := Color("#191b32")
const INK := Color("#f1f0e8")
const DIM := Color("#a7aecf")
const ACC := Color("#a6ed91")
const RED := Color("#ed629f")
const GOLD := Color("#ffd58a")
const EDGE := Color("#39466b")
const NEW := 3.0             # сколько секунд новое задание подсвечено
const PICS := {"floors": "head_maw", "fell": "seg_slam", "folk": "folk_0", "combo": "seg_wings", "dash": "seg_rail",
	"gems": "ore", "beasts": "grub", "nest": "beetle", "cocoon": "cocoon"}

var hud
var g
var pane: Control            # отдельный слой: панель бледнеет, когда червь под ней
var low := 0.0               # нижний край панели: стрелки у правого края держатся под ним

func _init(h) -> void:
	hud = h
	g = h.g
	pane = hud.full(Control.new())
	pane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pane.draw.connect(paint)

## Что показать: h — заголовок, t — что делать, sub — подробность, k — доля, pic — картинка, c — цвет.
func cards() -> Array:
	var out: Array = [main()]
	if g.lesson.on:
		return out
	var q = g.goals
	if q.key != "":
		var info: Dictionary = q.LIST[q.key]
		out.append({"h": "ЗАДАНИЕ · " + ("НАВЕРХУ" if info.up else "ПОД ЗЕМЛЁЙ"), "t": info.t, "n": "%d / %d" % [mini(q.have, q.want), q.want],
			"sub": "Награда: опыт и +%d здоровья" % Tune.GOAL.heal, "k": float(q.have) / q.want, "pic": PICS[q.key], "c": ACC, "new": clampf(1.0 - (g.now - q.born) / NEW, 0, 1)})
	elif q.done > 0 and q.last != "":
		out.append({"h": "ЗАДАНИЕ ВЫПОЛНЕНО", "t": q.LIST[q.last].t, "n": "", "sub": "Сейчас будет новое", "k": 1.0, "pic": PICS[q.last], "c": GOLD})
	var big: Dictionary = g.wrath.champ()
	if not big.is_empty():
		out.append({"h": "ВОЖАК", "t": Tune.CHAMPS[big.champ].n, "n": "уйдёт через %d" % ceili(maxf(0, big.leave - g.clock)), "sub": champ_gift(), "k": maxf(0, big.hp) / big.max, "pic": Tune.CHAMPS[big.champ].art, "c": RED})
	var pack: int = g.wrath.hunters.filter(func(h): return h.pack).size()
	if pack > 0:
		out.append({"h": "СТАЯ ОХОТНИКОВ", "t": "Съешь всю стаю", "n": "ещё %d" % pack, "sub": "Награда: опыт и +%d здоровья" % Tune.PACK.heal, "k": -1.0, "pic": "hunter", "c": RED})
	if not g.events.cur.is_empty():
		var e: Dictionary = g.events.cur
		out.append({"h": "СОБЫТИЕ", "t": Tune.EVENTS[e.k].n + ": съешь целиком", "n": "%d / %d" % [e.eaten, e.total], "sub": "", "k": float(e.eaten) / maxi(1, e.total), "pic": {"convoy": "truck", "train": "loco", "fair": "tent", "ship": "ship_bow"}[e.k], "c": Color("#ffb347")})
	return out

## За вожака растёт сразу на два ранга, а в большом городе ещё и эволюция, если есть чему созреть.
func champ_gift() -> String:
	if g.classic:
		return "Награда: +%d ранга органу" % Tune.CHAMP.ranks
	var ripe: Array = g.arms.ready()
	return "Награда: %s!" % g.Kit.WEAPONS[ripe[0]].evo.n if not ripe.is_empty() else "Награда: +%d ранга, эволюция зрелому оружию" % Tune.CHAMP.ranks

## Главная цель: что открывает дорогу дальше.
func main() -> Dictionary:
	var c := {"h": "ГЛАВНАЯ ЦЕЛЬ", "t": "", "n": "", "sub": "", "k": 0.0, "pic": "queen", "c": GOLD, "main": true}
	if g.lesson.on:
		c.h = "ДЕРЕВНИ"
		c.t = "Научись охотиться"
		c.n = "%d / %d" % [g.lesson.at + 1, g.Lesson.STEPS.size()]
		c.k = float(g.lesson.at) / g.Lesson.STEPS.size()
		c.pic = "head_maw"
		return c
	if not g.classic:
		return foe_card(c)
	if g.map.has("capital"):
		c.pic = "king"
		var left: int = g.city.gens()
		if left > 0:
			c.merge({"t": "Съешь генераторы щита", "n": "%d / 3" % (3 - left), "sub": "Потом откроется дворец" if g.classic else "Царь-червь выйдет через " + mmss(maxf(0, g.boss_at() - g.town_time)), "k": (3 - left) / 3.0}, true)
		elif not g.boss.on:
			c.merge({"t": "Разрушь дворец", "n": "%d%%" % floori(g.city.palace_gone() * 100), "sub": "Нужно 60%", "k": g.city.palace_gone() / 0.6}, true)
		else:
			c.merge({"t": "Убей Царь-червя", "sub": "Бей в хвост!", "k": 1.0 - g.boss.hp / g.boss.top, "c": RED}, true)
		return c
	if g.passed:
		c.merge({"h": "ГОРОД ПРОЙДЕН", "t": "Держись, сколько сможешь", "sub": "Дальше только злее", "k": 1.0}, true)
		return c
	var have: int = g.gate_have()
	var need: int = g.gate_need()
	match g.map.gate.k:
		"boss":
			c.t = g.map.gate.t
			c.n = "%d / %d" % [have, need] if need > 1 else ""
			if g.boss.on:
				c.merge({"sub": "Она здесь! Бей в хвост", "k": 1.0 - g.boss.hp / g.boss.top, "c": RED}, true)
			else:
				var gap: float = g.boss_at() if g.boss.wakes == 0 else Tune.BOSS_EVERY
				var wait: float = maxf(0, g.boss_at() + Tune.BOSS_EVERY * g.boss.wakes - g.town_time)
				c.sub = "Вылезет через " + mmss(wait) + ". Расти!"
				c.k = 1.0 - wait / gap
		"level":
			c.merge({"t": "Вырасти до %d уровня" % need, "n": "%d / %d" % [have, need], "sub": "Ешь дома и бери задания", "k": float(have) / need, "pic": g.form.head()}, true)
		_:
			c.merge({"t": g.map.gate.t, "n": mmss(have), "sub": "Осталось " + mmss(need - have), "k": float(have) / need, "pic": "seg_shield"}, true)
	return c

## Новая игра: цель города всегда одна — его босс.
func foe_card(c: Dictionary) -> Dictionary:
	var b = g.boss
	c.t = "Убей " + b.whom()
	if g.lands.parade():
		c.n = "%d%s" % [g.lands.round + 1, " / 10" if g.lands.on("arena") else ""]
	c.pic = g.Kit.FACES[b.kind]
	if b.on:
		var s: String = b.state()
		return c.merged({"sub": s[0].to_upper() + s.substr(1), "k": 1.0 - b.hp / b.top, "c": RED}, true)
	var wait := maxf(0, g.boss_at() - g.town_time)
	return c.merged({"sub": "Выйдет через " + mmss(wait) + ". Расти!", "k": 1.0 - wait / maxf(1.0, g.boss_at())}, true)

static func mmss(t: float) -> String:
	return "%d:%02d" % [int(t) / 60, int(t) % 60]

## Рисует панель. Ширина такая, чтобы не задеть полоску здоровья.
func paint() -> void:
	if not g.classic:
		low = hud.face.goals(pane)
		return
	var W: float = pane.size.x
	var wd := minf(300, (W - minf(560, W * 0.45)) / 2 - 32)
	var y := 16.0
	for c in cards():
		y += card(c, Rect2(W - wd - 16, y, wd, 0)) + 8
	low = y

func tick(dt: float) -> void:
	var at: Vector2 = (g.pos - g.cam.position) * g.cam.zoom.x + pane.size / 2
	var under: bool = at.x > pane.size.x - 380 and at.y < low + 50
	pane.modulate.a = move_toward(pane.modulate.a, 0.45 if under else 1.0, dt * 4)
	pane.queue_redraw()

func card(c: Dictionary, r: Rect2) -> float:
	var big: bool = c.has("main")
	var sz := 18 if big else 16
	var tx: float = r.position.x + 62
	var tw: float = r.size.x - 72
	var font: Font = hud.font
	var th: float = font.get_multiline_string_size(c.t, HORIZONTAL_ALIGNMENT_LEFT, tw, sz).y
	var sh: float = font.get_multiline_string_size(c.sub, HORIZONTAL_ALIGNMENT_LEFT, tw, 13).y if c.sub != "" else 0.0
	var h: float = 26 + th + sh + (16 if c.k >= 0 else 6)
	r.size.y = h
	var fresh: float = c.get("new", 0.0)
	var box: StyleBoxFlat = hud.style(Color(BG, 0.82).lerp(Color(c.c, 0.9), fresh * 0.4), Color(c.c, 0.9) if big or fresh > 0 else Color(EDGE, 0.9))
	pane.draw_style_box(box, r.grow(3.0 * fresh))
	var t := Art.tex(c.pic)
	if t:
		var s: Vector2 = t.get_size() * minf(46.0 / t.get_width(), 42.0 / t.get_height())
		pane.draw_texture_rect(t, Rect2(r.position + Vector2(33, h / 2) - s / 2, s), false)
	var y: float = r.position.y
	put(c.h, tx, y + 18, tw, 12, c.c, HORIZONTAL_ALIGNMENT_LEFT)
	if c.n != "":
		put(c.n, tx, y + 19, tw, 16, INK, HORIZONTAL_ALIGNMENT_RIGHT)
	lines(c.t, Vector2(tx, y + 24), tw, sz, INK)
	if c.sub != "":
		lines(c.sub, Vector2(tx, y + 24 + th), tw, 13, DIM)
	if c.k >= 0:
		var b := Rect2(tx, y + h - 13, tw, 6)
		pane.draw_rect(b, EDGE)
		pane.draw_rect(Rect2(b.position, Vector2(tw * clampf(c.k, 0, 1), 6)), c.c)
	return h

func put(t: String, x: float, y: float, wd: float, sz: int, col: Color, al: int) -> void:
	pane.draw_string_outline(hud.font, Vector2(x, y), t, al, wd, sz, 7, BG)
	pane.draw_string(hud.font, Vector2(x, y), t, al, wd, sz, col)

func lines(t: String, at: Vector2, wd: float, sz: int, col: Color) -> void:
	var font: Font = hud.font
	at.y += font.get_ascent(sz)
	pane.draw_multiline_string_outline(font, at, t, HORIZONTAL_ALIGNMENT_LEFT, wd, sz, -1, 6, BG)
	pane.draw_multiline_string(font, at, t, HORIZONTAL_ALIGNMENT_LEFT, wd, sz, -1, col)

## Первые секунды города главная цель крупно по центру.
func intro() -> void:
	if g.lesson.on or g.town_time > 5.0:
		return
	var a := clampf(minf(g.town_time * 3, (5.0 - g.town_time) * 2), 0, 1)
	var c := main()
	var W: float = hud.bar.size.x
	var y: float = hud.bar.size.y * 0.24 + 92
	for q in [[c.h, 18, GOLD, 0], [c.t, 34, INK, 38], [c.sub, 19, DIM, 66]]:
		hud.bar.draw_string_outline(hud.font, Vector2(0, y + q[3]), q[0], HORIZONTAL_ALIGNMENT_CENTER, W, q[1], 9, Color(BG, a))
		hud.bar.draw_string(hud.font, Vector2(0, y + q[3]), q[0], HORIZONTAL_ALIGNMENT_CENTER, W, q[1], Color(q[2], a))
