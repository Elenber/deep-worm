extends RefCounted
## Насос: стоит на месте и качает руду тремя трубами.
## Перегрызи все три под землёй — днище откроется, бей снизу. Перерезанная труба чинится через 20 секунд.

const PIPES := [-170.0, 0.0, 170.0]
const TOP := 110.0       # трубу можно грызть ниже этой глубины
const DEEP := 480.0
const PIPE_HP := 2       # укусов: рывок снимает сразу два
const MEND := 20.0
const OPEN := 6.0
const PULSE := 6.5       # между выбросами давления
const WARN := 1.2
const REACH := 46.0      # как близко к трубе достаёт выброс

static func make(g, x: float, hp: float) -> Dictionary:
	var pipes: Array = PIPES.map(func(off): return {"off": off, "hp": PIPE_HP, "cut": 0.0, "cd": 0.0, "side": 0.0, "at": 260.0})
	return g.mk_enemy("boss", x, g.surface_at(x), hp, {"pump": true, "pipes": pipes, "dir": 1.0, "st": "move", "t": 0.0,
		"pulse": PULSE, "cd": 2.0, "spawn": 6.0, "open": false, "ramT": 0.0, "fall": 0.0})

static func alive(e: Dictionary) -> int:
	return e.pipes.filter(func(p): return p.cut <= 0).size()

static func update(g, e: Dictionary, dt: float) -> void:
	var w: Dictionary = g.worm
	e.y = minf(g.surface_at(e.x), minf(g.surface_at(e.x - 30), g.surface_at(e.x + 30)))
	if e.open:
		e.t -= dt
		if e.t <= 0:
			e.open = false
			e.st = "move"
			e.pulse = PULSE
			for p in e.pipes:
				p.cut = 0.0
				p.hp = PIPE_HP
			g.ui.note("Насос починил трубы", g.RED_NOTE)
		return
	for p in e.pipes:
		p.cd -= dt
		if p.cut > 0:
			p.cut -= dt
			if p.cut <= 0:
				p.hp = PIPE_HP
				g.ui.note("Труба починена", g.RED_NOTE)
			continue
		var x: float = e.x + p.off
		var side := signf(w.x - x)
		var crossed: bool = side != p.side or absf(w.x - x) < 10
		p.side = side
		if crossed and p.cd <= 0 and not w.air and absf(w.x - x) < 40 and w.y > e.y + TOP and w.y < e.y + DEEP:
			bite(g, e, p, w.y, 2 if g.was_boost else 1)
		for s in w.segs:
			if s.t == "cutter" and p.cut <= 0 and p.cd <= 0 and absf(s.x - x) < 16 and s.y > e.y + TOP and s.y < e.y + DEEP:
				bite(g, e, p, s.y, 1)
	if alive(e) == 0:
		e.open = true
		e.st = "stuck"
		e.t = OPEN
		g.pack_ground(e)
		g.snd.play("stuck")
		g.ui.flash(Story.STUCK[g.story_id(e)], 2.6)
		return
	e.pulse -= dt
	if e.pulse < WARN and e.st != "drill":
		e.st = "drill"
		g.radio("drill")
		g.guard(e)
	if e.pulse <= 0:
		e.pulse = PULSE
		e.st = "move"
		blow(g, e)

static func bite(g, e: Dictionary, p: Dictionary, y: float, n: int) -> void:
	p.cd = 0.6
	p.hp -= n
	p.at = y - e.y
	g.shake = maxf(g.shake, 7)
	g.burst(e.x + p.off, y, 16, Color("#a6ed91"), 240, 0.6)
	if p.hp > 0:
		g.snd.play("stuck", 300.0, 1.4)
		g.say(e.x + p.off, y - 24, "ещё укус", true, Color("#c7c9e6"), "pipe")
		return
	p.cut = MEND
	g.snd.play("breach", 200.0, 1.3)
	var left := alive(e)
	g.say(e.x + p.off, y - 24, "труба перегрызена", true, null, "pipe")
	if left > 0:
		g.ui.note("Осталось труб: %d" % left)

## Выброс давления бьёт вдоль целых труб: рядом с ними нельзя пережидать.
static func blow(g, e: Dictionary) -> void:
	var w: Dictionary = g.worm
	g.snd.play("steam", g.far(e.x, e.y))
	for p in e.pipes:
		if p.cut > 0:
			continue
		var x: float = e.x + p.off
		for k in 8:
			g.burst(x, e.y + TOP + k * (DEEP - TOP) / 8, 4, Color("#ed629f"), 200, 0.5)
		if near(e, p, w.x, w.y):
			g.hit_head(12, "насос")
		for i in range(w.segs.size() - 1, -1, -1):
			if i < w.segs.size() and near(e, p, w.segs[i].x, w.segs[i].y):
				g.hit_seg(i, 8)

static func near(e: Dictionary, p: Dictionary, x: float, y: float) -> bool:
	return absf(x - e.x - p.off) < REACH and y > e.y + TOP - 60 and y < e.y + DEEP + 30

static func draw(g, e: Dictionary, tint: Color, flash: bool) -> void:
	var ink := Color("#191b32")
	var steel := Color("#8f97c4")
	var hot: bool = e.st == "drill"
	var beat := 0.5 + 0.5 * sin(g.now * 14)
	for p in e.pipes:
		var x: float = e.x + p.off
		var path := PackedVector2Array([Vector2(e.x + p.off * 0.25, e.y - 14), Vector2(x, e.y + 60), Vector2(x, e.y + DEEP)])
		var dead: bool = p.cut > 0
		if hot and not dead:
			g.draw_line(Vector2(x, e.y + TOP - 60), Vector2(x, e.y + DEEP + 30), Color(0.93, 0.38, 0.62, 0.12 + 0.22 * beat), REACH * 2)
		var parts := [path]
		if dead:
			parts = [PackedVector2Array([path[0], path[1], Vector2(x, e.y + p.at - 26)]), PackedVector2Array([Vector2(x, e.y + p.at + 26), path[2]])]
		for q in parts:
			g.draw_polyline(q, ink, 20)
			g.draw_polyline(q, Color("#4a5480") if dead else steel, 13)
			g.draw_polyline(q, ink, 5)
		if dead:
			continue
		# руда ползёт вверх по целой трубе
		var y := DEEP - fmod(g.now * 90, 46)
		while y > 64:
			g.draw_circle(Vector2(x, e.y + y), 4, Color("#ed629f") if hot else Color("#a6ed91"))
			y -= 46
		for y2 in [TOP, DEEP]:
			g.draw_line(Vector2(x - 13, e.y + y2), Vector2(x + 13, e.y + y2), ink, 12)
			g.draw_line(Vector2(x - 11, e.y + y2), Vector2(x + 11, e.y + y2), steel, 7)
		if p.hp < PIPE_HP:
			g.draw_arc(Vector2(x, e.y + p.at), 14, 0, TAU, 20, Color("#a6ed91"), 3)
	if g.sprite("pump_open" if e.open else "pump", Vector2(e.x, e.y + 4), 160, true, 0, tint):
		return
	# нет картинки: башня с поршнем
	var body := Color.WHITE if flash else Color("#39466b")
	var up := 10 * sin(g.now * 4) if not e.open else 0.0
	g.draw_rect(Rect2(e.x - 9, e.y - 128 + up, 18, 50), ink)
	g.draw_rect(Rect2(e.x - 24, e.y - 134 + up, 48, 12), Color("#ed629f"))
	for grow in [4.0, 0.0]:
		var c: Color = ink if grow > 0 else body
		g.draw_colored_polygon(PackedVector2Array([Vector2(e.x - 72 - grow, e.y + grow), Vector2(e.x - 44 - grow, e.y - 84 - grow), Vector2(e.x + 44 + grow, e.y - 84 - grow), Vector2(e.x + 72 + grow, e.y + grow)]), c)
	g.draw_circle(Vector2(e.x, e.y - 44), 26, ink)
	g.draw_circle(Vector2(e.x, e.y - 44), 20, Color("#a6ed91") if not e.open else Color("#4a5480"))
	g.draw_rect(Rect2(e.x - 60, e.y - 12, 120, 8), Color("#ed629f"))
