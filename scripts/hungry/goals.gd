extends RefCounted
## Цели захода: одна наверху, следующая внизу, и так по кругу. Каждая даёт опыт и здоровье.

const Tune := preload("res://scripts/hungry/tune.gd")

# n — сколько нужно, add — на сколько больше с каждым кругом, most — предел
const LIST := {
	"floors": {"up": true, "t": "Съешь этажи", "n": 60, "add": 40},
	"fell": {"up": true, "t": "Обрушь дома", "n": 4, "add": 2},
	"folk": {"up": true, "t": "Съешь людей и машины", "n": 25, "add": 12},
	"combo": {"up": true, "t": "Набери серию в одном полёте", "n": 15, "add": 5, "most": 36},
	"dash": {"up": true, "t": "Сделай рывки в полёте", "n": 3, "add": 1, "most": 9},
	"gems": {"up": false, "t": "Собери самородки", "n": 4, "add": 1},
	"beasts": {"up": false, "t": "Съешь жителей лакун", "n": 4, "add": 1, "most": 9},
	"nest": {"up": false, "t": "Разори лакуну", "n": 1, "add": 0},
	"cocoon": {"up": false, "t": "Достань кокон из-под сторожа", "n": 1, "add": 0},
}

var g
var key := ""
var have := 0
var want := 0
var done := 0
var last := ""
var before := 0
var bags := {}             # что ещё не выпадало: наверху и внизу по отдельности
var pace := {}             # сколько в секунду игрок ест этажей, домов и людей в последнее время
var seen := {}
var rest := 0.0
var born := -99.0          # когда выдано: панель подсвечивает новое задание

func _init(game) -> void:
	g = game

func reset() -> void:
	key = ""
	done = 0
	last = ""
	rest = 6.0
	bags = {true: [], false: []}
	pace = {}
	seen = {}

func next() -> void:
	var up := done % 2 == 0
	key = draw(up)
	last = key
	have = 0
	want = amount(key)
	before = counter()
	born = g.now
	g.snd.play("click")

## Задание из мешка: одно и то же не выпадет, пока не выпали остальные.
func draw(up: bool) -> String:
	if bags[up].is_empty():
		bags[up] = LIST.keys().filter(func(k): return LIST[k].up == up)
		bags[up].shuffle()
		# первые два всегда одни и те же, а на стыке мешков нет повтора
		var head: String = "floors" if up else "gems"
		if done < 2:
			bags[up].erase(head)
			bags[up].push_front(head)
		elif bags[up][0] == bags.get("was%s" % up, ""):
			bags[up].push_back(bags[up].pop_front())
	var k: String = bags[up].pop_front()
	bags["was%s" % up] = k
	return k

## Сколько просить: растёт с каждым кругом, но не больше, чем игрок успеет за GOAL.sec.
func amount(k: String) -> int:
	var u: Dictionary = LIST[k]
	var most: int = mini(u.n + u.add * (done / 2), u.get("most", 9999))
	return clampi(roundi(pace[k] * Tune.GOAL.sec), ceili(u.n / 2.0), most) if pace.has(k) else most

## Темп за последние полминуты.
func feel(dt: float) -> void:
	for k in ["floors", "fell", "folk"]:
		var n: int = g.tally[k]
		pace[k] = lerpf(pace.get(k, 0.0), maxi(0, n - seen.get(k, n)) / dt, minf(1.0, dt / 30.0))
		seen[k] = n

## Верхние цели считаются по счёту города.
func counter() -> int:
	return int(g.tally[key]) if key in ["floors", "fell", "folk"] else 0

func did(what: String) -> void:
	if what == key:
		have += 1

func step(dt: float) -> void:
	if g.map.has("calm"):
		return
	feel(dt)
	if key == "":
		rest -= dt
		if rest <= 0:
			next()
		return
	if key in ["floors", "fell", "folk"]:
		have = counter() - before
	elif key == "combo":
		have = maxi(have, g.combo)
	if have >= want:
		win()

func win() -> void:
	done += 1
	g.rec.note("goal", {"k": key, "n": want})
	key = ""
	rest = 4.0
	g.learn(g.need() * Tune.GOAL.xp)
	g.mend(Tune.GOAL.heal)
	if done % 4 == 0:
		g.swaps += 1
	g.hud.flash("Задание выполнено! +%d здоровья" % Tune.GOAL.heal, Color("#ffd58a"))
	g.snd.play("unlock")

## Куда показывать стрелкой.
func mark():
	match key:
		"gems": return g.deep.nearest(["ore", "heart", "core", "cocoon"])
		"cocoon": return g.deep.nearest(["cocoon"])
		"beasts", "nest": return g.deep.lair()
	return null
