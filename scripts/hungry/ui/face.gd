extends RefCounted
## Экран захода. Сверху опыт, здоровье, обжорство и злость; слева уровень, пасть, оружие и хлам; справа босс, задания и руда.

const Tune := preload("res://scripts/hungry/tune.gd")
const Kit := preload("res://scripts/hungry/kit.gd")
const Art := preload("res://scripts/art.gd")
const U := preload("res://scripts/hungry/ui/ui.gd")
const DARK := Color("#14162b", 0.85)
const TOP := 24.0            # верхний ряд
const SIDE := 19.0           # поля слева и справа

var hud
var g
var bar: Control
var boxes := {}              # готовые плашки: рисуем каждый кадр, собираем один раз

func _init(h) -> void:
	hud = h
	g = h.g
	bar = h.bar

func box(c: CanvasItem, r: Rect2, bg := DARK, edge := U.EDGE, rad := 11) -> void:
	var k := [bg, edge, rad]
	if not boxes.has(k):
		if boxes.size() > 300:
			boxes.clear()
		boxes[k] = U.plate(bg, edge, 0, rad)
	c.draw_style_box(boxes[k], r)

func say(c: CanvasItem, t: String, x: float, y: float, w: float, sz: int, col := U.INK, f: Font = null, al := U.LEFT, rim := 0) -> void:
	if rim > 0:
		c.draw_string_outline(f if f else U.body, Vector2(x, y), t, al, w, sz, rim, U.BG)
	c.draw_string(f if f else U.body, Vector2(x, y), t, al, w, sz, col)

func art(c: CanvasItem, name: String, at: Vector2, w: float, h: float, tint := Color.WHITE) -> void:
	var t := Art.tex(name)
	if t:
		var s: Vector2 = t.get_size() * minf(w / t.get_width(), h / t.get_height())
		c.draw_texture_rect(t, Rect2(at - s / 2, s), false, tint)

func draw() -> void:
	var W: float = bar.size.x
	var wd := minf(500, W * 0.4)
	var x := (W - wd) / 2
	danger()
	bar.draw_rect(Rect2(0, 0, W, 10), U.BG)
	bar.draw_rect(Rect2(0, 0, W, 8), Color("#333d63"))
	bar.draw_rect(Rect2(0, 0, W * clampf(g.xp / g.need(), 0, 1), 8), U.ACC)
	box(bar, Rect2(SIDE, TOP, 66, 53))
	say(bar, str(g.level), SIDE, TOP + 29, 66, 24, U.INK, U.head, U.MID)
	say(bar, "уровень", SIDE, TOP + 45, 66, 13, U.DIM, null, U.MID)
	maws(SIDE + 75, TOP)
	kit(SIDE, TOP + 66)
	health(x, TOP, wd)
	glut(x, TOP + 36, wd)
	hud.aims.intro()
	var y := TOP + 66
	if g.boss.on:
		y = foe(x, y, wd) + 6
	if not g.lesson.on:
		y = wrath(W / 2, y)
	var storm: String = g.tide.label()
	if storm != "":
		say(bar, storm, x - 60, y + 22, wd + 120, 19, g.tide.color(), U.head, U.MID, 8)
		y += 28
		if g.tide.phase in ["raid", "quake"]:
			hud.edges(0.12 + 0.06 * sin(g.now * 5))
	if g.combo >= 5:
		say(bar, "×%d" % g.combo, x, y + 28, wd, 26, U.GOLD, U.head, U.MID, 9)
	marks()
	hud.draw_map(W)
	hud.draw_grown()
	if g.rec.on():
		bar.draw_circle(Vector2(30, bar.size.y - 24), 5, U.HOT)
		say(bar, "запись плейтеста · B — скучно", 42, bar.size.y - 18, 330, 15, U.DIM, null, U.LEFT, 6)

## Края экрана: при смерти красные, в Бешенстве розовые, от удара — с той стороны, откуда он пришёл.
func danger() -> void:
	if g.hp / g.hp_max() < Kit.LOW:
		hud.frame((0.6 if g.agony.on else 0.36) + 0.1 * sin(g.now * (12 if g.agony.on else 6)))
	if g.maws.feasting():
		for side in ["left", "right", "up", "down"]:
			hud.rim(side, 0.5 + 0.12 * sin(g.now * 9), 90.0, U.GLUT)
	for side in hud.hits:
		hud.rim(side, 0.75 * hud.hits[side], 170.0)

## Стрелки к целям за краем экрана.
func marks() -> void:
	var to = g.goals.mark()
	if to != null:
		hud.arrow(to, U.ACC, true)
	if g.boss.on:
		hud.arrow(g.boss.weak())
	var big: Dictionary = g.wrath.champ()
	if not big.is_empty():
		hud.arrow(big.p, U.HOT)
	var gold = g.tide.goal()
	if gold != null:
		hud.arrow(gold, U.GOLD, true)
	var at = g.events.mark()
	if at != null:
		hud.arrow(at)

func health(x: float, y: float, wd: float) -> void:
	var k: float = clampf(g.hp / g.hp_max(), 0, 1)
	var low: bool = k < Kit.LOW
	box(bar, Rect2(x, y, wd, 30), U.BG, U.BG, 10)
	var r := Rect2(x + 3, y + 3, wd - 6, 24)
	U.gauge(bar, r, hud.ghost / g.hp_max() if hud.ghost > g.hp else 0.0, U.INK)
	if k > 0:
		var s := U.plate((U.HOT if low and int(g.now * 5) % 2 == 0 else U.ACC).lerp(U.HOT, hud.red * 0.5), U.BG, 0, 9, 0)
		bar.draw_style_box(s, Rect2(r.position, Vector2(maxf(18, r.size.x * k), r.size.y)))
	say(bar, "%d / %d" % [ceili(maxf(0, g.hp)), roundi(g.hp_max())], x, y + 22, wd, 18, U.INK, U.head, U.MID, 8)

## Обжорство, а в Бешенстве — сколько его осталось.
func glut(x: float, y: float, wd: float) -> void:
	var m = g.maws
	var mad: bool = m.feasting()
	var hot := U.GLUT.lerp(U.GOLD, 0.5 + 0.5 * sin(g.now * 9))
	box(bar, Rect2(x, y, wd, 24), DARK, hot if mad or m.ready else Color(U.BG, 0), 10)
	var t := "БЕШЕНСТВО" if mad else "Кусай!" if m.ready else "обжорство"
	say(bar, t, x + 12, y + 17, 110, 15 if mad or m.ready else 14, hot if mad or m.ready else U.GLUT, U.head if mad or m.ready else null)
	var left := 118.0 if mad else 98.0
	var tail := 44.0 if mad else 12.0
	U.gauge(bar, Rect2(x + left, y + 8, wd - left - tail, 8), m.left / m.sec() if mad else 1.0 if m.ready else m.full / m.need(), hot if mad or m.ready else U.GLUT)
	if mad:
		say(bar, "%d с" % ceili(m.left), x + wd - 42, y + 17, 34, 15, hot, U.head, U.RIGHT)

func wrath(cx: float, y: float) -> float:
	var a: float = g.wrath.anger
	var t := "злость" if a < 5 else "злость ×%d" % int(a)
	var more := "  тяжёлый режим" if g.hard else ""
	var w1: float = U.body.get_string_size(t, U.LEFT, -1, 14).x
	var w2: float = U.bold.get_string_size(more, U.LEFT, -1, 14).x if more != "" else 0.0
	var wd := w1 + 5 * 16 + w2 + 32
	var x := cx - wd / 2
	box(bar, Rect2(x, y, wd, 25), DARK, Color(U.BG, 0), 10)
	say(bar, t, x + 11, y + 17, 120, 14)
	for i in 5:
		var c := Vector2(x + w1 + 27 + i * 16, y + 12.5)
		bar.draw_circle(c, 6, U.EDGE)
		var k := clampf(a - i, 0, 1)
		if k > 0:
			bar.draw_circle(c, 6 * k, U.HOT.lerp(Color("#ffb347"), 0.35 + 0.35 * sin(g.now * 7 + i)) if a >= 5 else U.HOT)
	if more != "":
		say(bar, more, x + w1 + 97, y + 17, 140, 14, U.GOLD, U.bold)
	return y + 31

## Босс вышел: его здоровье и что с ним делать. Возвращает нижний край.
func foe(x: float, y: float, wd: float) -> float:
	var b = g.boss
	box(bar, Rect2(x, y, wd, 54), DARK, U.HOT)
	art(bar, Kit.FACES[b.kind], Vector2(x + 36, y + 27), 56, 46)
	var tx := x + 70
	var tw := wd - 82
	var nw: float = U.head.get_string_size(b.title(), U.LEFT, -1, 17).x
	say(bar, b.title(), tx, y + 21, nw + 4, 17, U.INK, U.head)
	say(bar, U.cap(b.state()), tx + nw + 12, y + 21, tw - nw - 12, 14, U.GOLD, U.bold, U.RIGHT)
	U.gauge(bar, Rect2(tx, y + 29, tw, 15), b.hp / b.top, U.HOT)
	return y + 54

# ---------- слева ----------
## Пасть: своя и на хвосте, что уже выросло и сколько опыта до следующего улучшения.
func maws(x: float, y: float) -> void:
	var m = g.maws
	var who: Array = ["head", "tail"].filter(func(p): return m.owner(p) != "")
	var done: bool = m.options().is_empty()
	var wd: float = 14.0 + who.size() * 96.0 + (0.0 if done else 76.0)
	box(bar, Rect2(x, y, wd, 53), DARK, U.GOLD if m.fused != "" else U.EDGE)
	var pop: float = 1.0 + (0.5 * maxf(0.0, 1.0 - absf(m.fresh.t - 3.9) * 3.0) if not m.fresh.is_empty() else 0.0)
	for i in who.size():
		var c := Vector2(x + 30 + i * 96, y + 26)
		art(bar, Kit.WORMS[m.owner(who[i])].head, c, 42 * pop, 33 * pop)
		var n := 0
		for k in Kit.MAWS[m.owner(who[i])]:
			var at := c + Vector2(34 + n * 25, 0)
			var has: bool = m.has(who[i], k)
			bar.draw_circle(at, 11.5, U.PINK if has else U.EDGE)
			bar.draw_circle(at, 9.8, Color("#4a3a5e") if has else U.BG)
			if has:
				art(bar, Kit.MAWS[m.owner(who[i])][k].art, at, 16, 15)
			n += 1
	if not done:
		var tx := x + 10 + who.size() * 96.0
		say(bar, "пасть", tx, y + 24, 70, 14, U.ACC)
		U.gauge(bar, Rect2(tx, y + 32, 66, 7), m.lore / m.grow_need(), U.ACC)

## Два столбика по шесть мест: оружие и хлам.
func kit(x: float, y: float) -> void:
	for side in 2:
		var own: Array = g.arms.weapons() if side == 0 else g.arms.junk()
		for i in Kit.SLOTS:
			slot(bar, Rect2(x + side * 43, y + i * 53, 38, 48), own[i] if i < own.size() else "")

## Место под предмет. Золотое — эволюция, мигает — созрело и ждёт вожака, glow — подсветить.
func slot(c: CanvasItem, r: Rect2, k: String, glow := false) -> void:
	if k == "":
		box(c, r, Color(U.BG, 0.35), Color(U.EDGE, 0.45), 8)
		return
	var gold: bool = g.arms.evolved(k)
	var ripe: bool = g.arms.ready().has(k)
	box(c, r, DARK, U.GOLD if gold or glow or ripe and sin(g.now * 6) > 0 else U.EDGE, 8)
	art(c, g.arms.look(k).art, r.position + Vector2(r.size.x / 2, r.size.y * 0.42), r.size.x - 10, r.size.y - 19)
	var n: int = Kit.top(k)
	var s := 4.5
	var from := r.position + Vector2((r.size.x - n * (s + 1.5) + 1.5) / 2, r.size.y - 10)
	for i in n:
		c.draw_rect(Rect2(from + Vector2(i * (s + 1.5), 0), Vector2(s, s)), U.GOLD if gold else U.ACC if i < g.up(k) else U.OFF)

# ---------- справа ----------
## Босс, задания, события и руда. Возвращает нижний край.
func goals(pane: Control) -> float:
	var wd := minf(258, pane.size.x * 0.24)
	var x: float = pane.size.x - wd - SIDE
	var y := TOP
	for c in hud.aims.cards():
		if c.has("main"):
			if not g.boss.on:
				y += due(pane, c, x, y, wd) + 8
		else:
			y += task(pane, c, x, y, wd) + 8
	var t := str(g.pay())
	var w: float = U.head.get_string_size(t, U.LEFT, -1, 19).x + 48
	box(pane, Rect2(x + wd - w, y, w, 32))
	art(pane, "ore", Vector2(x + wd - w + 20, y + 16), 20, 22)
	say(pane, t, x + wd - w + 36, y + 23, w, 19, U.ACC, U.head)
	return y + 32

## Сколько осталось до босса.
func due(pane: Control, c: Dictionary, x: float, y: float, wd: float) -> float:
	box(pane, Rect2(x, y, wd, 68))
	art(pane, c.pic, Vector2(x + 34, y + 30), 48, 42)
	var wait: float = maxf(0, g.boss_at() - g.town_time)
	say(pane, g.boss.title() + ("  " + c.n if c.n != "" else ""), x + 66, y + 22, wd - 76, 14, U.DIM)
	say(pane, "через " + U.mmss(wait), x + 66, y + 46, wd - 76, 20, U.INK, U.head)
	U.gauge(pane, Rect2(x + 12, y + 56, wd - 24, 4), c.k, U.GOLD)
	return 68

func task(pane: Control, c: Dictionary, x: float, y: float, wd: float) -> float:
	var tx := x + 62
	var tw := wd - 74
	var th: float = U.bold.get_multiline_string_size(c.t, U.LEFT, tw, 16).y
	var sh: float = U.body.get_multiline_string_size(c.sub, U.LEFT, tw, 13).y if c.sub != "" else 0.0
	var line: bool = c.k >= 0 or c.n != ""
	var h := 18 + th + sh + (18.0 if line else 0.0)
	var fresh: float = c.get("new", 0.0)
	box(pane, Rect2(x, y, wd, h).grow(3.0 * fresh), DARK.lerp(Color(c.c, 0.9), snappedf(fresh * 0.4, 0.02)), c.c if fresh > 0 or c.c == U.HOT else U.EDGE)
	art(pane, c.pic, Vector2(x + 33, y + h / 2), 44, 38)
	pane.draw_multiline_string(U.bold, Vector2(tx, y + 8 + U.bold.get_ascent(16)), c.t, U.LEFT, tw, 16, -1, U.INK)
	var ly := y + 8 + th
	if line:
		var nw: float = U.head.get_string_size(c.n, U.LEFT, -1, 14).x if c.n != "" else 0.0
		if c.k >= 0:
			U.gauge(pane, Rect2(tx, ly + 6, tw - (nw + 8 if nw > 0 else 0.0), 7), c.k, c.c)
		if nw > 0:
			say(pane, c.n, tx, ly + 15, tw, 14, c.c, U.head, U.RIGHT if c.k >= 0 else U.LEFT)
		ly += 19
	if c.sub != "":
		pane.draw_multiline_string(U.body, Vector2(tx, ly + U.body.get_ascent(13)), c.sub, U.LEFT, tw, 13, -1, U.DIM)
	return h
