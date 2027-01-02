extends Node2D
## «Прожорливый»: город не кончается, он отстраивается и звереет, пока не задавит червя.
## Дальше пускает только лихое условие города: убить Матку, вырасти, продержаться.
## Самостоятельная пробная версия: от большой игры взяты земля, картинки и звук.

const Tune := preload("res://scripts/hungry/tune.gd")
const Kit := preload("res://scripts/hungry/kit.gd")
const Arms := preload("res://scripts/hungry/arms.gd")
const Agony := preload("res://scripts/hungry/agony.gd")
const Maws := preload("res://scripts/hungry/maws.gd")
const Ore := preload("res://scripts/hungry/ore.gd")
const Lands := preload("res://scripts/hungry/lands.gd")
const Bonus := preload("res://scripts/hungry/bonus.gd")
const Events := preload("res://scripts/hungry/events.gd")
const Form := preload("res://scripts/hungry/form.gd")
const Vents := preload("res://scripts/hungry/vents.gd")
const Boss := preload("res://scripts/hungry/boss.gd")
const BOSSES := {"queen": Boss, "kraken": preload("res://scripts/hungry/bosses/kraken.gd"), "ringer": preload("res://scripts/hungry/bosses/ringer.gd"),
	"crab": preload("res://scripts/hungry/bosses/crab.gd"), "king": preload("res://scripts/hungry/bosses/king.gd"), "toad": preload("res://scripts/hungry/bosses/toad.gd"),
	"mammoth": preload("res://scripts/hungry/bosses/mammoth.gd"), "train": preload("res://scripts/hungry/bosses/train.gd"), "junker": preload("res://scripts/hungry/bosses/junker.gd"), "magma": preload("res://scripts/hungry/bosses/magma.gd")}
const Record := preload("res://scripts/hungry/record.gd")
const Lesson := preload("res://scripts/hungry/lesson.gd")
const Deep := preload("res://scripts/hungry/deep.gd")
const Tide := preload("res://scripts/hungry/tide.gd")
const Goals := preload("res://scripts/hungry/goals.gd")
const Wrath := preload("res://scripts/hungry/wrath.gd")
const Fuse := preload("res://scripts/hungry/fuse.gd")
const City := preload("res://scripts/hungry/city.gd")
const Art := preload("res://scripts/art.gd")
const C := 5
const GH := 380
const WH := GH * C
const SAVE := "user://hungry.json"

var classic := Kit.CLASSIC       # прежняя игра: органы, формы, узкий город. Менять до _ready
var GW := 1440                   # ширина карты в клетках и в пикселях
var WW := GW * C
var grid := PackedByteArray()
var surf := PackedInt32Array()     # исходная поверхность, в клетках
var top := PackedInt32Array()      # первая твёрдая клетка сверху сейчас
var seed_v := 1
var tex: ImageTexture
var dirty := true
var scars: Array = []              # выеденное: {t, at: клетки, m: чем были}
var ground: Node2D
var sky: Node2D
var cam: Camera2D
var snd: Node
var hud
var city
var events
var wrath
var vents: Vents
var fuse: Fuse
var arms: Arms
var agony: Agony
var maws: Maws
var ore: Ore
var lands: Lands
var bonus: Bonus
var rec: Record
var lesson: Lesson
var boss: Boss
var form: Form
var deep: Deep
var tide: Tide
var goals: Goals
var font: Font = preload("res://assets/fonts/RussoOne-Regular.ttf")

var save := {"food": 0, "den": {}, "runs": 0, "bests": {}, "wins": {}, "times": {}, "set": {}}
const OPTS := {"sfx": 0.8, "amb": 0.6, "shake": 1.0, "full": 0.0, "test": 0.0}
var map: Dictionary = Tune.CITIES[0]   # какой город едим

# ---------- вылазка ----------
var running := false
var paused := false
var clock := 0.0          # время захода
var town_from := 0        # с какого города начат заход
var town := 0             # номер города в этом заходе
var town_time := 0.0      # сколько едим этот город
var hp := 100.0
var worm := "gulper"      # каким червяком играем
var perks := {}           # способности захода: имя -> уровень
var roast := 1.0          # во сколько раз опытнее нынешняя добыча: Дыхание дракона
var level := 1
var xp := 0.0
var picks := 0            # сколько выборов ещё не сделано
var prize := 0            # из них добыча вожака: орган растёт сразу на два ранга
var offer: Array = []
var choosing := false
var hard := false         # этот заход — в тяжёлом режиме
var resting := false     # открыт экран итогов между городами
var tally := {}          # счёт по текущему городу для этого экрана
var swaps := 0            # перевыборы
var killed := 0           # съедено охотников
var hurt_by := ""
var passed := false       # условие города выполнено
var heat := 0.0           # жар-камень: сколько ещё греет
var moving := 0.0         # переход в следующий город, секунд до него
var mass := 0.0
var food := 0.0
var stage := 0
var pos := Vector2.ZERO
var vel := Vector2.ZERO
var ang := 0.0
var air := false
var dashes := 0
var combo := 0
var leaps := 0            # рывков в этом полёте
var meals := 0            # съедено с прошлого рывка
var best_combo := 0
var was_boost := false
var trail: Array = []
var segs: Array = []      # точки сегментов
var foes: Array = []
var folk: Array = []
var shots: Array = []
var bits: Array = []
var pops: Array = []
var rings: Array = []
var shake := 0.0
var slow := 0.0
var safe := 0.0           # пауза между попаданиями
var gun_cd := 0.0
var rocket_cd := 0.0
var bomb_cd := 0.0
var quake_cd := 0.0
var rage := 0.0           # сколько ещё злится
var shell := false        # Панцирь цел
var diving := false
var later: Array = []     # отложенные удары: {t, p, r, d}
var spikes_cd := 0.0
var roar_cd := 0.0
var quill_cd := 0.0
var hits := 0
var won_now := false
var news := ""             # какой город открылся за этот заход
var win_t := 0.0           # босс мёртв: сколько секунд до конца захода
var new_best := false
var now := 0.0

var aim_override = null   # для бота и снимков: точка мира
var boost_override = null

func _ready() -> void:
	randomize()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if not classic:
		GW *= Kit.WIDE
		WW = GW * C
	grid.resize(GW * GH)
	surf.resize(GW)
	top.resize(GW)
	load_save()
	var back := CanvasLayer.new()
	back.layer = -10
	add_child(back)
	sky = Node2D.new()
	sky.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	back.add_child(sky)
	sky.draw.connect(draw_sky)
	ground = Node2D.new()
	ground.show_behind_parent = true
	add_child(ground)
	ground.material = ShaderMaterial.new()
	ground.material.shader = preload("res://scripts/ground.gdshader")
	ground.draw.connect(func(): if tex: ground.draw_texture_rect(tex, Rect2(0, 0, WW, WH), false))
	cam = Camera2D.new()
	add_child(cam)
	snd = preload("res://scripts/sound.gd").new()
	add_child(snd)
	apply_opts()
	if opt("full") > 0:
		set_full(true)
	get_window().min_size = Vector2i(960, 540)
	city = City.new(self)
	events = Events.new(self)
	wrath = Wrath.new(self)
	vents = Vents.new(self)
	fuse = Fuse.new(self)
	arms = Arms.new(self)
	agony = Agony.new(self)
	maws = Maws.new(self)
	ore = Ore.new(self)
	lands = Lands.new(self)
	bonus = Bonus.new(self)
	rec = Record.new(self)
	lesson = Lesson.new(self)
	boss = Boss.new(self)
	form = Form.new(self)
	deep = Deep.new(self)
	tide = Tide.new(self)
	goals = Goals.new(self)
	rec.clear()
	hud = preload("res://scripts/hungry/hud.gd").new()
	add_child(hud)
	reset()
	hud.setup(self)
	hud.menu.open_main()

func opt(k: String) -> float:
	return float(save.get("set", {}).get(k, OPTS[k]))

func set_opt(k: String, v: float) -> void:
	save.set[k] = v
	apply_opts()
	if k == "full":
		set_full(v > 0)
	store()

func apply_opts() -> void:
	snd.sfx = opt("sfx")
	snd.amb = opt("amb")

func set_full(on: bool) -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)

func has_progress() -> bool:
	return int(save.runs) > 0

## Всё с нуля, кроме настроек. Прежнее сохранение остаётся рядом, в hungry_old.json.
func new_game() -> void:
	if FileAccess.file_exists(SAVE):
		DirAccess.copy_absolute(ProjectSettings.globalize_path(SAVE), ProjectSettings.globalize_path(SAVE.replace(".json", "_old.json")))
	save = {"food": 0, "den": {}, "runs": 0, "bests": {}, "wins": {}, "times": {}, "set": save.get("set", {})}
	store()
	reset()

func load_save() -> void:
	if FileAccess.file_exists(SAVE):
		var s = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
		if s is Dictionary:
			save.merge(s, true)
			# сохранение первой пробы: один город, рекорд и победы числом
			if s.has("best"):
				save.bests["0"] = float(s.best)
				save.wins["0"] = int(s.get("won", 0))
				save.erase("best")
				save.erase("won")
	# прежние крупные покупки больше не действуют, корм остаётся
	# новые апгрейды и новые деньги: руда прежних сборок стоила вдесятеро дешевле
	if not classic and not save.has("meta"):
		save.meta = {}
		save.food = roundi(int(save.food) * 0.1)
	save.erase("ups")
	save.erase("city")
	if save.has("mute"):
		if int(save.mute):
			save.set = {"sfx": 0.0, "amb": 0.0}
		save.erase("mute")

## Сколько секунд продержался в городе лучший заход.
func best(i: int, tough := false) -> float:
	return float(save.get("hard_times" if tough else "times", {}).get(str(i), 0.0))

## Тяжёлый режим есть у обычных городов, и только после победы.
func can_hard(i: int) -> bool:
	return not classic and Kit.LINE.has(i) and int(save.wins.get(str(i), 0)) > 0

func want_hard(i: int) -> bool:
	return can_hard(i) and bool(save.get("want_hard", false))

func hard_won(i: int) -> bool:
	return save.get("hard", {}).has(str(i))

## Поправка тяжёлого режима, в обычном — единица.
func hard_k(k: String) -> float:
	return Kit.HARD[k] if hard else 1.0

## Город открыт, когда выполнено условие предыдущего.
func open(i: int) -> bool:
	if not classic:
		if Kit.SECRETS.has(i):
			return secret_have(i) >= Kit.TOWNS[i].secret.n
		return i == 0 or int(save.wins.get(str(Kit.before(i)), 0)) > 0
	return i == 0 or int(save.wins.get(str(i - 1), 0)) > 0

## Сколько сделано для секретного уровня.
func secret_have(i: int) -> int:
	match Kit.TOWNS[i].secret.k:
		"slain": return Kit.LINE.filter(func(t): return int(save.wins.get(str(t), 0)) > 0).size()
		"relics": return Kit.RELICS.keys().filter(func(k): return bonus.has(k)).size()
		"hard": return save.get("hard", {}).size()
	return int(save.get("stat", {}).get(Kit.TOWNS[i].secret.k, 0))

## Город, выбранный в логове. Закрытый или забытый — самый дальний открытый.
func goal_town() -> int:
	var i := int(save.get("town", -1))
	if Kit.known(i) and open(i):
		return i
	return Kit.LINE.filter(open)[-1]

func port_open() -> bool:
	return open(1)

func store() -> void:
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(save))

## Уровень способности в этом заходе.
func up(k: String) -> int:
	return int(perks.get(k, 0))

## Уровень мелочи из логова прежней игры.
func den(k: String) -> int:
	return int(save.den.get(k, 0)) if classic else 0

## Ранг апгрейда за руду и что он даёт.
func rank(k: String) -> int:
	return den(k) if classic else int(save.get("meta", {}).get(k, 0))

func meta(k: String) -> float:
	return 0.0 if classic else rank(k) * float(Kit.META[k].v)

## Лишняя мина, детёныш, ствол: Матрёшка и апгрейд «Ещё один».
func extra() -> int:
	return up("doll") + int(meta("multi"))

func bought() -> int:
	return save.get("meta", {}).values().reduce(func(s, v): return s + int(v), 0)

func price(k: String) -> int:
	return Tune.cost(k, den(k)) if classic else Kit.cost(k, rank(k), bought())

func can_buy(k: String) -> bool:
	return rank(k) < (Tune.DEN[k] if classic else Kit.META[k]).max and int(save.food) >= price(k)

## Вернуть всю потраченную руду.
func refund() -> void:
	save.food = int(save.food) + int(save.get("spent", 0))
	save.spent = 0
	save.meta = {}
	store()
	snd.play("unlock")

func buy(k: String) -> bool:
	if not can_buy(k):
		return false
	var sum := price(k)
	save.food = int(save.food) - sum
	if classic:
		save.den[k] = den(k) + 1
	else:
		if not save.has("meta"):
			save.meta = {}
		save.spent = int(save.get("spent", 0)) + sum
		save.meta[k] = rank(k) + 1
	store()
	snd.play("install")
	return true

# ---------- уровни ----------
## Число баланса: у большого города своё, у прежней игры — из tune.gd.
func num(k: String, old: float) -> float:
	return old if classic else float(Kit.NUM[k])

func need() -> float:
	var first := num("level", Tune.LEVEL)
	var add := num("level_add", Tune.LEVEL_ADD)
	if level <= Tune.LEVEL_EARLY:
		return first + add * (level - 1)
	var easy: int = clampi(level, Tune.LEVEL_EASY[0], Tune.LEVEL_EASY[1]) - Tune.LEVEL_EASY[0]
	var top: int = maxi(0, level - Tune.LEVEL_TOP)
	var late: int = maxi(0, level - Tune.LEVEL_EASY[1] - top)
	return (first + add * (Tune.LEVEL_EARLY - 1)) * pow(Tune.LEVEL_K, level - Tune.LEVEL_EARLY - easy - late - top) * pow(Tune.LEVEL_EASY_K, easy) * pow(Tune.LEVEL_LATE_K, late) * pow(Tune.LEVEL_TOP_K, top)

func organs() -> Array:
	return perks.keys().filter(func(k): return Tune.UPS.has(k))

## Какую развилку выбрал орган; пусто — ещё никакой.
func fork_of(k: String) -> String:
	for f in Tune.UPS[k].fork:
		if up(f) > 0:
			return f
	return ""

func perk_open(k: String) -> bool:
	return up(k) < Tune.RANKS and (up(k) > 0 or fuse.cells().size() < slots())

## Уровень, за который сейчас выбирают, и сколько мест на нём открыто.
func pick_level() -> int:
	return level - maxi(picks, 1) + 1

func slots() -> int:
	return Tune.slots(pick_level())

func make_offer() -> void:
	if not classic:
		offer = arms.offer()
		return
	offer = form.offer(level - picks + 1)
	if not offer.is_empty():
		return
	# орган дорос до развилки — сперва она
	for k in organs():
		if up(k) >= Tune.FORK_AT and fork_of(k) == "":
			offer = Tune.UPS[k].fork.duplicate()
			return
	var all: Array = Tune.UPS.keys().filter(perk_open)
	all.shuffle()
	if prize > 0:   # сперва то, что уже выращено
		offer = (all.filter(func(k): return up(k) > 0) + all.filter(func(k): return up(k) == 0)).slice(0, 3)
		return
	# пока есть места, всегда можно и вырастить своё, и взять новое
	var own: Array = all.filter(func(k): return up(k) > 0)
	var fresh: Array = all.filter(func(k): return up(k) == 0)
	# чаще показываем тот новый орган, который сольётся с уже взятым
	if randf() < 0.6:
		var mates: Array = fresh.filter(func(k): return not fuse.match_for(k).is_empty())
		if not mates.is_empty():
			fresh.erase(mates[0])
			fresh.push_front(mates[0])
	var n := 1 if randf() < 0.5 else 2
	offer = own.slice(0, n) + fresh.slice(0, 3 - n)
	offer += (own.slice(n) + fresh.slice(3 - n)).slice(0, 3 - offer.size())
	offer.shuffle()
	# готовый гибрид всегда на столе, пока его не возьмут
	var ready: Array = fuse.ready()
	if not ready.is_empty():
		if offer.size() > 2:
			offer.pop_back()
		offer.append(ready.pick_random())

func ask() -> void:
	make_offer()
	if offer.is_empty():
		picks = 0
		prize = 0
		mend(30)
		if not classic:   # собирать больше нечего: уровень идёт рудой
			ore.got += need() * 0.15
		return
	choosing = true
	rec.asking()
	hud.show_choice()

## Пасть набралась опыта. Из одного варианта не выбирают: он вырастает сам.
func ask_maw() -> void:
	var all: Array = maws.options()
	if all.size() == 1:
		maws.grow(all[0])
		return
	offer = all.map(func(k): return "maw_" + k)
	choosing = true
	rec.asking()
	hud.show_choice()

func maw_offer() -> bool:
	return not offer.is_empty() and offer[0].begins_with("maw_")

func take(i: int) -> void:
	if not choosing or i >= offer.size():
		return
	var k: String = offer[i]
	rec.picked(k)
	if city_offer():
		choosing = false
		was_boost = true
		offer = []
		hud.show_choice()
		begin(int(k.trim_prefix("city")))
		return
	if maw_offer():
		choosing = false
		was_boost = true
		offer = []
		hud.show_choice()
		maws.grow(k.trim_prefix("maw_"), true)
		return
	if not classic:
		arms.take(k)
	elif form_offer():
		form.take(k)
	else:
		var more := 1
		if prize > 0 and Tune.UPS.has(k):
			prize -= 1
			more = mini(Tune.CHAMP.ranks, Tune.RANKS - up(k))
		perks[k] = up(k) + more
		if more > 1 and up(k) >= Tune.FORK_AT and fork_of(k) == "":
			picks += 1   # дорос до развилки — выбирай сразу
		if Tune.HYBRIDS.has(k):
			fuse.fused(k)
	match k:
		"belly": mend(20)
		"skin": shell = true
		"leap": dashes = dash_max()
	picks -= 1
	choosing = false
	was_boost = true
	snd.play("install")
	hud.show_choice()

func form_offer() -> bool:
	return not offer.is_empty() and (Tune.FORMS.has(offer[0]) or Tune.PATHS.has(offer[0]))

func fork_offer() -> bool:
	return not offer.is_empty() and Tune.FORKS.has(offer[0])

func city_offer() -> bool:
	return not offer.is_empty() and offer[0].begins_with("city")

## Перевыбрать можно только обычные карточки: не форму, не развилку, не город и не эволюцию.
func can_swap() -> bool:
	return offer.any(func(k): return Tune.UPS.has(k) or Kit.WEAPONS.has(k) or Kit.JUNK.has(k))

func swap() -> void:
	if choosing and can_swap() and swaps > 0:
		swaps -= 1
		rec.note("swap", {"of": offer})
		make_offer()
		hud.show_choice()

## Переплавка: уровень сдаётся за руду, карточку можно не брать.
func can_melt() -> bool:
	return not classic and choosing and running and bonus.has("melt") and prize == 0 and not city_offer() and not maw_offer()

func melt() -> void:
	if not can_melt():
		return
	rec.note("melt", {"of": offer})
	choosing = false
	was_boost = true
	picks -= 1
	ore.got += need() * 0.5
	offer = []
	hud.show_choice()
	snd.play("install")
	say(pos + Vector2(0, -60), "сдал уровень за руду", Color("#a6ed91"), true)

func hp_max() -> float:
	return Tune.HP + 20.0 * up("belly") + 25.0 * up("fridge") + Tune.LEVEL_HP * (level - 1) + Tune.DEN_HP * den("hp") + meta("hp")

func mend(n: float) -> void:
	if hp > 0:   # добитого еда не поднимает
		hp = minf(hp_max(), hp + n)

# ---------- числа червя ----------
func size() -> float:
	return 1.0 + Tune.BIG * (1.0 - exp(-mass / Tune.GROW))

func bite_r() -> float:
	return 24.0 * size() * (1.0 + 0.15 * up("maw")) * form.reach() * arms.reach() * maws.reach()

func power() -> float:
	return Tune.POWER[stage] * (1.0 + 0.5 * up("jaws")) * (1.33 if rage > 0 else 1.0) * (1.5 if heat > 0 else 1.0) * (1.0 + 0.03 * den("bite")) * (1.0 + Tune.LEVEL_BITE * level) * form.strength() * arms.force() * (1.0 if classic else maws.might())

func pace() -> float:
	return 330.0 * pow(size(), 0.45) * (1.0 + 0.07 * (up("speed") + up("turbine"))) * (1.0 + 0.02 * den("pace") + meta("pace")) * (1.33 if rage > 0 else 1.0) * hard_k("worm")

func dash_max() -> int:
	return 1 + int(up("leap") > 0) + int(up("leap") > 3)

func want_segs() -> int:
	if classic:
		return mini(30, 6 + int(mass / 90.0))
	return mini(Kit.NUM.segs_max, 6 + int(sqrt(mass / Kit.NUM.segs))) + 3 * up("hose") + int(meta("segs")) + int(Kit.WORMS[worm].get("segs", 0)) + maws.tail_segs

# ---------- земля ----------
func cell(x: int, y: int) -> int:
	if x < 0 or x >= GW or y >= GH:
		return 5
	return 0 if y < 0 else grid[y * GW + x]

func top_at(px: float) -> float:
	return top[clampi(floori(px / C), 0, GW - 1)] * C

## На чём стоят дома, люди и машины: в глубокую нору они не проваливаются.
func stand_at(px: float) -> float:
	return minf(top_at(px), line_at(px) + Tune.SINK + 70.0 * up("sink"))

## Первая опора на высоте y или ниже.
func base_at(px: float, y: float) -> float:
	var x := clampi(floori(px / C), 0, GW - 1)
	var t := maxi(0, floori(y / C + 0.01))
	while t < GH and grid[t * GW + x] == 0:
		t += 1
	return maxf(y, t * C)

func line_at(px: float) -> float:
	return surf[clampi(floori(px / C), 0, GW - 1)] * C

func solid(p: Vector2) -> bool:
	return cell(floori(p.x / C), floori(p.y / C)) != 0

func gen_ground() -> void:
	seed_v = randi() % 1000000
	for x in GW:
		surf[x] = floori(112 + Data.fbm(x / 90.0, 0, seed_v) * 16 - 8)
		top[x] = surf[x]
	var rows: Array = []
	rows.resize(GH)
	var job := WorkerThreadPool.add_group_task(func(y: int): rows[y] = gen_row(y), GH, -1, true)
	WorkerThreadPool.wait_for_group_task_completion(job)
	grid.clear()
	for r in rows:
		grid.append_array(r)
	var tops := PackedFloat32Array()
	for x in GW:
		tops.append(surf[x])
	ground.material.set_shader_parameter("surface", ImageTexture.create_from_image(Image.create_from_data(GW, 1, false, Image.FORMAT_RF, tops.to_byte_array())))
	ground.material.set_shader_parameter("cols", PackedVector3Array(map.ground.map(func(c): return Vector3(c.r, c.g, c.b))))
	ground.material.set_shader_parameter("grid", Vector2(GW, GH))
	dirty = true

func gen_row(y: int) -> PackedByteArray:
	var row := PackedByteArray()
	row.resize(GW)
	for x in GW:
		var d := y - surf[x]
		var m := 0
		if y >= GH - 3:
			m = 5
		elif d < 0:
			m = 0
		elif d > 8 and Data.fbm(x / 9.0, y / 9.0, seed_v + 9) > 0.7:
			m = 4
		else:
			m = 1 if d < map.crust else 2
		row[x] = m
	return row

## Вынимает руду из круга породы, сама порода остаётся. Возвращает, сколько клеток.
func mine(p: Vector2, r: int) -> int:
	var cx := floori(p.x / C)
	var cy := floori(p.y / C)
	var n := 0
	for y in range(maxi(0, cy - r), mini(GH, cy + r + 1)):
		for x in range(maxi(0, cx - r), mini(GW, cx + r + 1)):
			if grid[y * GW + x] == 4:
				grid[y * GW + x] = 2
				n += 1
	dirty = dirty or n > 0
	return n

## Выедает круг. Возвращает, сколько клеток руды попалось.
func carve(p: Vector2, r: int) -> int:
	var cx := floori(p.x / C)
	var cy := floori(p.y / C)
	var found := 0
	var at := PackedInt32Array()
	var was := PackedByteArray()
	for y in range(maxi(0, cy - r), mini(GH, cy + r + 1)):
		for x in range(maxi(0, cx - r), mini(GW, cx + r + 1)):
			if (x - cx) * (x - cx) + (y - cy) * (y - cy) > r * r:
				continue
			var i := y * GW + x
			var m := grid[i]
			if m == 0 or m == 5:
				continue
			if m == 4:
				found += 1
			grid[i] = 0
			at.append(i)
			was.append(2 if m == 4 else m)
			dirty = true
			if y == top[x]:
				var t := y
				while t < GH and grid[t * GW + x] == 0:
					t += 1
				top[x] = t
	if at.size() > 0:
		scars.append({"t": clock + map.heal + 3.0 * up("sink"), "at": at, "m": was})
		if map.sand:
			city.wake(p.x - r * C - 20, p.x + r * C + 20)
	return found

## Земля затягивает старые ходы: город остаётся на поверхности, а червю всегда есть откуда разогнаться.
func heal() -> void:
	while not scars.is_empty() and scars[0].t <= clock:
		var q: Dictionary = scars.pop_front()
		for k in q.at.size():
			var i: int = q.at[k]
			grid[i] = q.m[k]
			var x := i % GW
			top[x] = mini(top[x], i / GW)
		dirty = true

# ---------- начало и конец ----------
## Новый заход с нуля.
func reset(from := 0) -> void:
	town = from
	hard = want_hard(from)
	clock = 0.0
	heat = 0.0
	wrath.anger = 0.0
	perks = {}
	level = 1
	xp = 0.0
	picks = 0
	prize = 0
	choosing = false
	swaps = 1 + den("swap") + int(meta("swap"))
	killed = 0
	hurt_by = ""
	mass = 0.0
	food = 0.0
	hits = 0
	best_combo = 0
	events.done = 0
	hp = hp_max()
	sore = {}
	dying = false
	roast = 1.0
	form.kids = []
	form.reset()
	fuse.reset()
	if not classic:
		worm = save.get("worm", "gulper")
		if not Kit.WORMS.has(worm) or not arms.unlocked(worm):
			worm = "gulper"
	arms.reset()
	agony.reset()
	maws.reset()
	ore.reset()
	bonus.reset()
	enter_town()

## Новый город: способности и уровень остаются.
func enter_town() -> void:
	resting = false
	new_tally()
	scars = []
	moving = 0.0
	town_time = 0.0
	passed = false
	map = Tune.CITIES[town]
	if not classic and Kit.known(town):   # один заход — один город: цель везде одна, босс
		map = map.duplicate()
		map.merge({"hp": Kit.TOWNS[town].hp, "late": [Kit.TOWNS[town].get("at", Kit.NUM.boss_at) * hard_k("when") + 240.0, 60.0] if not map.has("arena") else [9e9, 60.0], "late_stays": false, "rule": Kit.TOWNS[town].get("rule", map.rule)}, true)
		map.gate = {"k": "boss", "n": 1, "t": ""}
		next_boss()
	gen_ground()
	city.build()
	vents.reset()
	boss.reset()
	lesson.reset()
	events.reset()
	wrath.reset(Tune.ANGER_START[town] if classic or map.has("calm") else Tune.ANGER_START[0], wrath.anger if classic else 0.0)
	deep.reset()
	bonus.place()
	tide.reset()
	lands.reset()
	goals.reset(wrath.chase)
	foes = []; folk = []; shots = []; bits = []; pops = []; rings = []
	stage = stage_of(size())
	# в большом городе начинаем посередине: куда ползти, решает игрок
	var from := 130.0 if classic or map.has("calm") else right() / 2.0
	pos = Vector2(from, line_at(from) + 150)
	ang = -0.35
	vel = Vector2.from_angle(ang) * pace()
	air = false
	dashes = dash_max()
	combo = 0
	leaps = 0
	meals = 0
	trail = [pos]
	for i in 60:
		trail.append(pos - Vector2.from_angle(ang) * (i + 1) * 12.0)
	segs = []
	later = []
	safe = 0.0
	rage = 0.0
	shell = up("skin") > 0
	diving = false
	won_now = false
	win_t = 0.0
	news = ""
	new_best = false
	slow = 0.0
	for i in 50 if map.has("calm") else int(num("folk", 150) * right() / WW):
		var x := randf_range(320, right() - 150)
		add_folk(x, randf() < 0.3)
	for i in 0 if map.has("calm") else int((right() - 950.0) / 760.0):
		var x := 950.0 + i * 760 + randf_range(-60, 60)
		if classic or absf(x - pos.x) > 700:
			add_foe("bunker", x, 0.0)
	place_body()
	cam.zoom = Vector2.ONE * zoom_want()
	cam.position = cam_goal()
	cam.reset_smoothing()
	form.new_town()
	arms.new_town()

func add_folk(x: float, car: bool) -> void:
	folk.append({"x": x, "dir": 1.0 if randf() < 0.5 else -1.0, "v": randf_range(28, 60), "c": [Color("#ed8fb4"), Color("#ffd58a"), Color("#a8e6f0"), Color("#f1f0e8")].pick_random(), "t": randf() * 9, "car": car,
		"n": randi() % 4 if not car else [3, 7].pick_random() if map.has("calm") else randi() % 7})   # трактор и пикап в деревне, остальные в городе

func new_tally() -> void:
	tally = {"floors": 0, "fell": 0, "folk": 0, "combo": 0, "hurt": {}, "level": level, "perks": perks.duplicate(), "events": events.done}

## Правый край города: деревни занимают не всю карту.
func right() -> float:
	if map.has("capital") and not classic:   # Столица одна: второй дворец ей ни к чему
		return float(WW) / Kit.WIDE
	return map.get("width", float(WW))

## Обычное начало захода. Кто ещё не прошёл деревни, начинает с них.
func hunt() -> void:
	if not classic and not Kit.TUTORIAL:   # червяк и город уже выбраны в логове
		begin(goal_town())
		return
	if not port_open():
		begin(Tune.VILLAGE if (classic or Kit.TUTORIAL) and not save.wins.has(str(Tune.VILLAGE)) else 0)
	else:
		ask_city()

## Деревни можно пропустить из паузы.
func skip_village() -> void:
	save.wins[str(Tune.VILLAGE)] = 1
	rec.note("skip")
	store()
	travel(0)

func toppled(p: Vector2, floors: int) -> void:
	tally.fell += 1
	shake = maxf(shake, 5.0 + floors * 0.15)
	rings.append({"p": p, "l": 1.0, "r": 60.0 + floors * 2.0})
	if floors >= 20:
		say(p + Vector2(0, -40), "рухнул!", Color("#ffd58a"), true)
	snd.play("bigboom" if floors >= 30 else "boom", p.distance_to(pos))

## Заход с этого города.
func begin(from := 0) -> void:
	town_from = from
	rec.clear()
	reset(from)
	if classic and Tune.HEAD_START[from] > 0:
		# даём часть уровней, которые набрал бы по дороге
		level += Tune.HEAD_START[from]
		picks = level - 1
		mass = 1500.0 + 100.0 * level
		stage = stage_of(size())
		new_tally()
	running = true
	paused = false
	was_boost = true
	save.runs = int(save.runs) + 1
	rec.start(from)
	lands.start()
	hud.show_run()
	snd.play("breach")

func finish(win := false) -> void:
	running = false
	choosing = false
	resting = false
	won_now = win
	rec.end("win" if win else "death" if hp <= 0 else "stop")
	note_town(win)
	save.food = int(save.food) + pay()
	store()
	snd.play("win" if win else "lose")
	if hud.nest:
		hud.nest.due = true
	hud.show_den()

## Сколько останется в логове после захода.
func pay() -> int:
	if classic:
		return roundi(food * Tune.PAY)
	return roundi(ore.got * Kit.PAY * hard_k("pay") * (1.0 + meta("greed") + 0.1 * meta("fury")))

func boss_at() -> float:
	return Tune.BOSS_AT if classic or map.has("calm") else lands.when

func town_news(i: int) -> void:
	news = Tune.CITIES[i].n
	save.town = i   # в логове он уже выбран
	hud.flash("Открыт город: %s!" % news, Color("#ffd58a"))
	snd.play("unlock")

func note_town(eaten: bool) -> void:
	var id := str(town)
	var book := "hard_times" if hard else "times"
	new_best = town_time > best(town, hard) + 1.0
	if not save.has(book):
		save[book] = {}
	save[book][id] = maxf(best(town, hard), town_time)
	if eaten and hard:
		if not save.has("hard"):
			save.hard = {}
		save.hard[id] = int(save.hard.get(id, 0)) + 1
	if eaten:
		save.wins[id] = int(save.wins.get(id, 0)) + 1

## Условие города выполнено: можно ползти дальше или остаться и доедать.
func town_done() -> void:
	if agony.on:
		agony.win()
	passed = true
	note_town(true)
	store()
	rec.snap()
	rec.note("eaten", {"town": town})
	moving = 2.0
	foes = []
	shots = []
	wrath.hunters = []
	hud.flash(map.done)
	snd.play("win")

## Город доеден: экран итогов, пока игрок не нажмёт «Дальше».
func rest() -> void:
	resting = true
	rec.asking()
	hud.recap.open()

func go_on() -> void:
	if not resting:
		return
	resting = false
	was_boost = true
	rec.note("recap", {"sec": snappedf((Time.get_ticks_msec() - rec.asked) / 1000.0, 0.1)})
	hud.recap.visible = false
	next_town()

func next_id() -> int:
	return 0 if town == Tune.VILLAGE else mini(Tune.CAPITAL, town + 1)

func next_town() -> void:
	travel(next_id())

## Остаться в пройденном городе: он злится дальше.
func stay() -> void:
	if not resting:
		return
	resting = false
	was_boost = true
	hud.recap.visible = false
	rec.note("stay")
	hud.flash("Остался. Дальше только злее")

## Насколько выполнено условие города.
## Уровень для порта: не меньше записанного и хотя бы на десяток выше того, с каким приполз.
func gate_level(i: int, came: int) -> int:
	return maxi(Tune.CITIES[i].gate.n, came + Tune.CITIES[i].gate.more)

func gate_need() -> int:
	return gate_level(town, tally.level) if map.gate.k == "level" else map.gate.n

func gate_have() -> int:
	match map.get("gate", {}).get("k", ""):
		"boss": return boss.slain
		"level": return level
		"time": return int(town_time)
	return 0

func ask_city() -> void:
	offer = range(Tune.VILLAGE).filter(open).map(func(i): return "city%d" % i)
	choosing = true
	rec.asking()
	hud.show_choice()

func travel(to: int) -> void:
	var small := town == Tune.VILLAGE
	wrath.leave()
	town = to
	if clock > 0 and not small:
		mass *= Tune.MOLT
		mend(hp_max() * 0.5)
	enter_town()
	rec.town()
	hud.flash(map.n)

## Звенящий этаж съеден: дом рассыплется сам.
func rang(p: Vector2) -> void:
	tally.fell += 1
	for i in 3:
		rings.append({"p": p, "l": 1.0 + 0.25 * i, "r": 130.0 + 60 * i})
	shake = maxf(shake, 8)
	snd.play("win", p.distance_to(pos), 1.6)
	arms.count("bell")
	boss.heard(p)

func shield_down() -> void:
	hud.flash("Щит упал! Дворец открыт!")
	shake = 16
	snd.play("bigboom")

func shield_hit(p: Vector2) -> void:
	if boss.shield_say < clock:
		boss.shield_say = clock + 1.2
		say(p + Vector2(0, -30), "щит", Color("#a8e6f0"), true)
		rings.append({"p": p, "l": 1.0, "r": 60.0})

## Строка цели в углу экрана.
func palace_house() -> int:
	for c in city.cols:
		if c.was == 5:
			return c.house
	return 0

func goal_text() -> String:
	if lesson.on:
		return "Деревни: урок %d из %d" % [lesson.at + 1, Lesson.STEPS.size()]
	if not map.has("capital"):
		if passed:
			return "Город пройден: держись, сколько сможешь"
		var have := gate_have()
		match map.gate.k:
			"boss":
				var wait: float = boss_at() + Tune.BOSS_EVERY * boss.wakes - town_time
				return map.gate.t + (": %d из %d" % [have, map.gate.n] if map.gate.n > 1 else "") + ("" if boss.on else " · %d:%02d" % [int(maxf(0, wait)) / 60, int(maxf(0, wait)) % 60])
			"level":
				return "Вырасти до %d уровня: сейчас %d" % [gate_need(), have]
			_:
				return "%s: %d:%02d" % [map.gate.t, have / 60, have % 60]
	var n: int = city.gens()
	if n > 0:
		return "Столица: генераторы %d из 3" % (3 - n)
	if not boss.on:
		return "Столица: дворец %d%% из 60%%" % floori(city.palace_gone() * 100)
	return "Столица: Царь-червь"

func stage_of(s: float) -> int:
	var n := 0
	for i in Tune.STAGES.size():
		if s >= Tune.STAGES[i]:
			n = i
	return n

# ---------- кадр ----------
func _process(dt: float) -> void:
	now += dt
	rec.frame(dt)
	dt = minf(dt, 1.0 / 30.0)
	if running and (picks > 0 or maws.ripe()) and not choosing and not resting and not paused and moving <= 0 and not agony.on and not maws.feasting():
		if picks > 0:
			ask()
		else:
			ask_maw()
	if running and not paused and not choosing and not resting:
		var k := 1.0
		if slow > 0:
			slow -= dt
			k = 0.3
		k = minf(k, lesson.slow())
		step(dt * k)
	var going: bool = running and not paused and not choosing and not resting
	snd.loop("dig", minf(1.0, vel.length() / 600.0) if going and not air else 0.0, dt)
	snd.loop("wind", (0.35 if not air else 1.0) if going else 0.3, dt)
	view(dt)

func view(dt: float) -> void:
	shake = move_toward(shake, 0.0, dt * 30)
	var z := lerpf(cam.zoom.x, zoom_want(), minf(1.0, dt * 1.6))
	cam.zoom = Vector2(z, z)
	cam.position = cam.position.lerp(cam_goal(), minf(1.0, dt * 6))
	cam.offset = Vector2(randf() - 0.5, randf() - 0.5) * shake * opt("shake") / z
	if dirty or tex == null:
		var image := Image.create_from_data(GW, GH, false, Image.FORMAT_R8, grid)
		if tex == null:
			tex = ImageTexture.create_from_image(image)
			ground.material.set_shader_parameter("cells", tex)
			ground.queue_redraw()
		else:
			tex.update(image)
		dirty = false
	sky.queue_redraw()
	queue_redraw()
	hud.tick(dt)

## Куда смотреть: чуть вперёд по ходу, но не за края мира.
func cam_goal() -> Vector2:
	var half := get_viewport_rect().size / cam.zoom.x / 2.0
	var to := pos + vel * 0.22
	to.x = clampf(to.x, half.x, right() - half.x) if half.x * 2 < right() else right() / 2.0
	# под землёй город остаётся в кадре: видно, куда вылетать
	to.y = maxf(minf(to.y, line_at(pos.x) + half.y * 0.3), pos.y - half.y * 0.72)
	# глубоко внизу важнее видеть, что вокруг, а не город
	to.y = lerpf(to.y, pos.y, clampf((pos.y - line_at(pos.x) - 260) / 260.0, 0, 1))
	to.y = minf(to.y, WH - half.y)
	return to

func zoom_want() -> float:
	return 1.15 / pow(size(), 0.85)

func step(dt: float) -> void:
	clock += dt
	town_time += dt
	rec.step(dt)
	lesson.step()
	safe -= dt
	step_sore(dt)
	if moving > 0:
		moving -= dt
		if moving <= 0:
			rest()
			return
	rage -= dt
	heat -= dt
	heal()
	move(dt)
	eat(dt)
	for i in range(later.size() - 1, -1, -1):
		var q: Dictionary = later[i]
		if q.t <= clock:
			later.remove_at(i)
			smash(q.p, q.r, q.d, q.has("quiet"), q.get("foe", -1.0))
	city.step(dt)
	events.step(dt)
	if not map.has("calm"):
		city.rebuild(dt)
	vents.step(dt)
	boss.step(dt)
	deep.step(dt)
	if moving <= 0:
		wrath.step(dt)
		tide.step(dt)
		goals.step(dt)
	step_foes(dt)
	step_folk(dt)
	step_shots(dt)
	step_guns(dt)
	step_roar(dt)
	fuse.step(dt)
	arms.step(dt)
	maws.step(dt)
	lands.step(dt)
	ore.step(dt)
	if hp > 0 and not agony.on:
		hp = minf(hp_max(), hp + meta("regen") * dt)
	bonus.step(dt)
	agony.step(dt)
	for list in [bits, pops, rings]:
		for i in range(list.size() - 1, -1, -1):
			list[i].l -= dt * (2.0 if list == rings else 1.0)
			if list[i].l <= 0:
				list.remove_at(i)
	for b in bits:
		b.v.y += 620 * dt
		if b.pull and b.l < b.full - 0.22:
			b.v = (pos - b.p).normalized() * 900
		b.p += b.v * dt
	if map.has("calm"):
		hp = maxf(hp, 25)   # в деревнях не умирают
	if win_t > 0:   # босс убит: руда слетается, и заход окончен
		safe = 1.0
		win_t -= dt
		if win_t <= 0:
			finish(true)
	elif hp <= 0 and not agony.on:
		finish()
	elif not classic and boss.dead and not map.has("calm"):
		triumph()
	elif not classic and not map.has("calm"):
		summon_boss()
	elif map.has("capital"):
		if boss.dead:
			finish(true)
		elif not boss.on and city.palace_gone() >= 0.6 and city.gens() == 0:
			boss.wake(city.cols.filter(func(c): return c.house == palace_house())[5].x)
	elif map.has("calm"):
		if city.share() >= map.win and moving <= 0 and not choosing and lesson.ready_to_go():
			town_done()
	elif moving <= 0:
		if boss.dead:
			boss.dead = false
			if agony.on:   # убил Матку последним вздохом
				agony.win()
			mend(hp_max() * 0.4)
			level += 1
			picks += 1
			hud.flash("Матка мертва! +уровень")
		var due: float = boss_at() + Tune.BOSS_EVERY * boss.wakes - town_time
		if not boss.on and due < Tune.DUEL.warn and boss.warned == boss.wakes:
			boss.warned += 1
			hud.flash("Земля дрожит: близко Матка! Подлечись", Color("#ed629f"))
			snd.play("alarm")
		if not boss.on and due < 0:
			boss.wake(clampf(pos.x + (700 if pos.x < right() / 2 else -700), 200, right() - 200))
		if not passed and gate_have() >= gate_need():
			town_done()

## Кто выйдет следующим. Обычно это босс города, а на арене и в бесконечном городе они меняются.
func next_boss() -> void:
	var was: float = boss.shield_say if boss else 0.0
	var k: String = lands.boss_kind() if lands.parade() else Kit.TOWNS[town].boss
	boss = BOSSES[k].new(self)
	boss.kind = k
	boss.reset()
	boss.shield_say = was
	map.gate.t = "Убей " + boss.whom()

## Главный босс города: за 15 секунд до выхода видна примета.
func summon_boss() -> void:
	if boss.on or boss.wakes > 0:
		return
	var due := boss_at() - town_time
	if due < Tune.DUEL.warn and boss.warned == 0:
		boss.warned = 1
		hud.flash(boss.omen(), Color("#ed629f"))
		snd.play("alarm")
	if due < 0:
		boss.wake(clampf(pos.x + (700 if pos.x < right() / 2 else -700), 200, right() - 200))

func triumph() -> void:
	if lands.another():
		if agony.on:
			agony.win()
		ore.pull_all(3.0)
		return
	if agony.on:
		agony.win()
	hp = maxf(hp, 1.0)
	win_t = 3.5
	foes = []
	shots = []
	wrath.hunters = []
	for i in 24:
		ore.throw(boss.p, need() * 0.05)
	ore.pull_all(4.0)
	hud.flash(map.done, Color("#ffd58a"))
	snd.play("win")
	var next := Kit.next(town)
	var last: Array = Kit.SECRETS.filter(func(i): return Kit.TOWNS[i].secret.k == "hard" and not open(i) and secret_have(i) + 1 >= Kit.TOWNS[i].secret.n)
	if next > 0 and not open(next):
		town_news(next)
	elif hard and not hard_won(town) and not last.is_empty():
		town_news(last[0])
	elif Kit.SECRETS.has(town) and int(save.wins.get(str(town), 0)) == 0 and Kit.TOWNS[town].prize > 0:
		save.food = int(save.food) + Kit.TOWNS[town].prize
		hud.flash("%s +%d руды" % [map.done, Kit.TOWNS[town].prize], Color("#ffd58a"))

func move(dt: float) -> void:
	var aim: Vector2 = aim_override if aim_override != null else get_global_mouse_position()
	var boost: bool = boost_override if boost_override != null else Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_key_pressed(KEY_SHIFT) or Input.is_key_pressed(KEY_SPACE)
	var press := boost and not was_boost
	was_boost = boost
	var s := size()
	var run := pace() * form.speed() * maws.speed() * lands.speed()
	form.step(dt, boost)
	var want := (aim - pos).angle()
	if not air:
		var fast := run * ((2.0 if up("sprint") else 1.6) if boost else 1.0) * (1.12 if up("grip") else 1.0)
		var turn := (3.4 if boost else 4.4) / pow(s, 0.25) * (1.4 if up("grip") else 1.0)
		ang += clampf(wrapf(want - ang, -PI, PI), -turn * dt, turn * dt)
		vel = vel.lerp(Vector2.from_angle(ang) * fast, minf(1.0, (9.0 if classic else lands.grip()) * dt))
		var veins := carve(pos + Vector2.from_angle(ang) * 10 * s, ceili(4.0 * s))
		if veins > 0:
			gain(veins * 0.05 * (1.0 + 0.7 * up("ore")))
			if not classic:
				self.ore.pay(veins * Kit.ORE.vein)
		if randf() < 0.5:
			burst(pos, 1, map.ground[1], 130)
		quake_cd -= dt
		if up("quake") and boost and quake_cd <= 0 and pos.y < line_at(pos.x) + 170 * sqrt(s):
			quake_cd = 0.25
			shake = maxf(shake, 4)
			city.bite(Vector2(pos.x, line_at(pos.x) - 8), (92 if up("wide") else 46) * sqrt(s), power() * (0.4 + 0.12 * up("quake")), 0.7, 0.2)
		if pos.y < line_at(pos.x) - 4:
			leave_ground(boost)
	else:
		vel.y += 780 * dt * form.weight() * (0.4 if boost and up("hover") and vel.y > 0 else 1.0)
		drop_bombs(dt)
		var sp := vel.length()
		var dir := vel.angle()
		dir += clampf(wrapf(want - dir, -PI, PI), -1.5 * dt, 1.5 * dt)
		vel = Vector2.from_angle(dir) * sp
		ang = dir
		if press and dashes > 0:
			if leaps > 0 or not fuse.on("swift"):
				dashes -= 1
			goals.did("dash")
			form.dashed()
			rec.acc.dash += 1
			lesson.did("dash")
			if up("whip") and segs.size() > 0:
				smash(segs[-1], 95 * sqrt(s), power() * 2.0)
			diving = up("dive") > 0 and sin(want) > 0.55
			leaps += 1
			meals = 0
			ang = want
			var tired := maxf(Tune.WEAK.low, 1.0 - Tune.WEAK.step * maxi(0, leaps - Tune.WEAK.from))
			vel = Vector2.from_angle(want) * (maxf(run * 1.75, sp) if tired >= 1.0 else run * 1.75 * tired)
			if leaps == Tune.WEAK.from + 1:
				say(pos + Vector2(0, -50 * s), "устал: нырни", Color("#ffd58a"), true)
			rings.append({"p": pos, "l": 1.0, "r": 70.0 * s})
			burst(pos, 10, Color("#a6ed91"), 260)
			snd.play("dash")
		if pos.y > line_at(pos.x) + 6:
			air = false
			form.landed(vel.y)
			shell = up("skin") > 0
			if diving:
				diving = false
				smash(pos, 125 * sqrt(s), power() * 2.5)
			leaps = 0
			meals = 0
			dashes = dash_max()
			end_combo()
			shake = maxf(shake, 5 * s)
			snd.play("dirt", 0.0, 1.0 / sqrt(s))
			burst(pos, 14, map.ground[1], 260 * sqrt(s))
	pos += vel * dt
	if pos.x < 30 or pos.x > right() - 30:
		pos.x = clampf(pos.x, 30, right() - 30)
		vel.x = -vel.x
		ang = vel.angle()
	if pos.y > WH - 40:
		pos.y = WH - 40
		ang = -absf(ang)
		vel.y = -absf(vel.y)
	place_body()

func leave_ground(boost: bool) -> void:
	air = true
	var s := size()
	shake = maxf(shake, (9 if boost else 6) * s)
	snd.play("breach" if boost else "dirt", 0.0, 1.1 / sqrt(s))
	burst(pos, 22, map.ground[1], 340 * sqrt(s))
	# удар снизу: чем сильнее разгон, тем шире
	var r := (46.0 + 20.0 * up("slam")) * s * (1.35 if boost else 1.0) * form.slam()
	var low: float = r * (46.0 + 8.0 * up("slam")) / (46.0 + 20.0 * up("slam"))   # людей и машины достаёт ближе, чем дома
	var blow: float = power() * form.slam_power()
	vel *= (1.0 + 0.15 * form.charge) * (1.25 if boost and up("spring") else 1.0)
	form.left_ground()
	if boost:
		lands.breach(pos)
	fuse.breached()
	rings.append({"p": pos, "l": 1.0, "r": r})
	city.bite(pos, r, blow * (1.5 if boost else 1.0), 0.6, 0.15)
	if up("fault"):
		for i in [1, 2, 3]:
			for d in [-1, 1]:
				var x: float = pos.x + d * i * r * 1.25
				later.append({"t": clock + i * 0.13, "p": Vector2(x, line_at(x) - 10), "r": r * 0.75, "d": power(), "foe": low * 0.75})
	strike(pos, r, blow * 2)
	for f in foes.duplicate():
		if f.p.distance_to(pos) < low + 20:
			hurt(f, blow * 2)

func place_body() -> void:
	if trail.is_empty() or trail[0].distance_to(pos) > 3:
		trail.push_front(pos)
	var gap := 25.0 * size()
	var n := want_segs() + 1    # последняя точка — хвост
	segs.resize(n)
	var acc := 0.0
	var j := 0
	var p := pos
	for i in n:
		var need := gap * (i + 1.0)
		while j < trail.size():
			var q: Vector2 = trail[j]
			var d := p.distance_to(q)
			if acc + d >= need:
				p = p.lerp(q, (need - acc) / d if d > 0 else 0.0)
				acc = need
				break
			acc += d
			p = q
			j += 1
		segs[i] = p
	if trail.size() > j + 80:
		trail.resize(j + 80)

# ---------- еда ----------
func eat(dt: float) -> void:
	maws.chewing = true   # всё, что ниже, съедено пастью и копит обжорство
	gnaw(dt)
	maws.chewing = false

func gnaw(dt: float) -> void:
	var r := bite_r()
	var jaw := power() * maws.bite_k("head")
	var res: Vector2i = city.bite(pos + Vector2.from_angle(ang) * 8 * size(), r, jaw, 1.0, 0.15)
	if res.y > 0:
		rec.acc.grind += dt
	if res.x > 0:
		# прочный этаж тормозит, мелочь пролетаем насквозь
		vel *= (lerpf(form.drag(), 1.0, 0.5) if up("jaws") else maws.drag(form.drag())) if res.y > 0 else 0.965
		shake = maxf(shake, 3.0 + res.y)
	strike(pos, r, jaw, 1.0 if classic else maws.prey_k("head"))
	for f in foes.duplicate():
		if f.t < clock and f.p.distance_to(pos) < r + 16 * wrath.big(f):
			f.t = clock + 0.12
			hurt(f, jaw * 1.5)
	for i in range(folk.size() - 1, -1, -1):
		var f: Dictionary = folk[i]
		var reach := r * (2.6 if up("gulp") else 1.0 + 0.2 * up("lode"))
		if absf(f.x - pos.x) < reach + 8 and absf(stand_at(f.x) - 8 - pos.y) < reach + 10:
			folk.remove_at(i)
			tally.folk += 1
			maws.ate("folk")
			swallow(Vector2(f.x, stand_at(f.x) - 8), 2.0 if f.car else 1.0, f.c)
	if up("tail") and segs.size() > 0:
		var end: Vector2 = segs[-1]
		var twin: bool = fuse.on("twin")
		if map.sand or twin or end.y < line_at(end.x):
			var wide := r * (1.0 if twin else 0.5 + 0.08 * up("tail"))
			var got: Vector2i = city.bite(end, wide, power() * (1.0 if twin else 0.4 + 0.12 * up("tail")), 0.9, 0.15)
			if up("leech"):
				mend((got.x - got.y) * 0.4)
			strike(end, wide, power())
	spikes_cd -= dt
	if up("spikes") > 0 and spikes_cd <= 0:
		spikes_cd = 0.12
		for i in range(1, segs.size() - 1, 2):
			if map.sand or segs[i].y < line_at(segs[i].x):
				city.bite(segs[i], 15.0 * size(), power() * 0.16 * up("spikes") * (3.0 if was_boost and fuse.on("blade") else 1.0), 0.7, 0.3)
			if up("saw"):
				strike(segs[i], 20.0 * size(), power() * 0.5)
				for f in foes.duplicate():
					if f.p.distance_to(segs[i]) < 20.0 * size() + 12:
						hurt(f, power() * 0.6)

## Бьёт всё подвижное, кроме людей: события и охотников.
## prey — во сколько раз больнее охотникам и жителям глубины.
func strike(p: Vector2, r: float, d: float, prey := 1.0) -> void:
	events.bite(p, r, d)
	boss.bite(p, r, d)
	lands.bite(p, r, d)
	deep.bite(p, r, d * prey)
	wrath.bite(p, r, d * prey * ({"drill": 3.0}.get(form.kind, 1.0)) * (3.0 if form.path == "deep" else 1.0))

## from — где съедено: в новой игре опыт оттуда разлетается рудой.
func gain(n: float, from = null) -> void:
	food += n
	mass += n
	mend(n * num("heal", Tune.HEAL) / (1.0 + level * Tune.HEAL_FADE) * (3.0 if up("feast") and hp < hp_max() * 0.34 else 1.0))
	if classic:
		learn(n)
	elif from == null:
		ore.pay(n)
	else:
		ore.earn(from, n)
	var was := stage
	stage = stage_of(size())
	if stage > was:
		grown()

## Опыт без корма: самородки, жители глубины и цели растят уровень, но не лечат и не толстят.
func learn(n: float) -> void:
	xp += n * (1.0 + 0.03 * den("xp") + 0.08 * up("till") + meta("xp")) * roast / num("slow", 1.0)
	while xp >= need():
		xp -= need()
		level += 1
		picks += 1
		mend(num("level_mend", 6))
		rings.append({"p": pos, "l": 1.0, "r": 120.0 * size()})
		snd.play("grow")
		if classic and level > 1 and Tune.SLOT_AT.has(level):
			hud.flash("Открылось место для органа", Color("#ffd58a"))

## Новый размер.
func grown() -> void:
	slow = 0.5
	shake = 16
	rings.append({"p": pos, "l": 1.0, "r": 300.0})
	rings.append({"p": pos, "l": 1.4, "r": 420.0})
	snd.play("bigboom")
	snd.play("grow")
	hud.flash(Tune.NAMES[stage] + "!")

## Проглотил целое: корм с надбавкой за серию, рывок возвращается.
## meal — за сколько съеденного это идёт в счёт рывка.
func swallow(p: Vector2, n: float, col: Color, meal := 1) -> void:
	if air:
		combo += 1
		best_combo = maxi(best_combo, combo)
		tally.combo = maxi(tally.combo, combo)
		meals += meal
		if meals >= meals_need():
			meals = 0
			dashes = mini(dash_max(), dashes + 1)
	gain(n * combo_k() * tasty(), p)
	fuse.ate()
	agony.ate(1)
	burst(p, 5, col, 220, true)
	snd.play("eat", 0.0, minf(1.7, 0.9 + combo * 0.02) / pow(size(), 0.3))

## Чем дольше летишь, тем труднее вернуть рывок: рано или поздно придётся нырнуть.
func meals_need() -> int:
	return ceili((Tune.MEALS[stage] + Tune.TIRED * leaps) * (1.0 - 0.07 * up("leap")) * (0.5 if form.kind == "gullet" else 1.0))

func combo_k() -> float:
	return minf(1.5 + 0.75 * up("combo"), 1.0 + combo * 0.01 * (1 + 1.5 * up("combo")))

## Насколько сытнее еда: город и Гурман.
func tasty() -> float:
	return map.food * (1.0 + 0.3 * up("taste"))

func end_combo() -> void:
	if combo >= 8:
		say(pos + Vector2(0, -60 * size()), "полёт ×%d" % combo, Color("#a6ed91"), true)
	combo = 0

func ate_block(x: float, y: float, kind: int, part: float) -> void:
	var info: Dictionary = Tune.BLOCKS[kind]
	form.ate_floor()
	maws.ate("home")
	rec.floor_gone(kind)
	tally.floors += 1
	lesson.did("dive")
	if part >= 1.0:
		swallow(Vector2(x, y), info.food, map.walls[kind])
		if up("chain") and later.size() < 12:
			later.append({"t": clock + 0.08, "p": Vector2(x, y), "r": 24.0, "d": power() * 0.6, "quiet": true})
	else:
		gain(info.food * part * tasty(), Vector2(x, y))
		agony.ate(1)
		burst(Vector2(x, y), 5, map.walls[kind], 240, true)
		snd.play("boom", pos.distance_to(Vector2(x, y)))

## Взрыв червя: дома, события и машины в круге.
## foe — свой радиус для людей и машин; такая волна бьёт их вчетверо слабее.
func smash(p: Vector2, r: float, d: float, quiet := false, foe := -1.0) -> void:
	if not quiet:
		rings.append({"p": p, "l": 1.0, "r": r})
		burst(p, 12, Color("#ffb347"), 320)
		shake = maxf(shake, 6)
		snd.play("boom", p.distance_to(pos))
		strike(p, r, d)
		for f in foes.duplicate():
			if f.p.distance_to(p) < (r if foe < 0 else foe) + 14:
				hurt(f, d if foe < 0 else d * 0.25)
	city.bite(p, r, d, 0.6, 0.1)
	if not quiet and fuse.on("flood"):
		city.douse(p, r, power())

func drop_bombs(dt: float) -> void:
	bomb_cd -= dt
	if up("bombs") == 0 or bomb_cd > 0 or segs.is_empty():
		return
	bomb_cd = 0.25 if up("carpet") else 1.5 if up("huge") else 0.5
	var from: Vector2 = segs[mini(3, segs.size() - 1)]
	if from.y < line_at(from.x) - 20:
		shots.append({"p": from, "v": Vector2(vel.x * 0.3, 60), "l": 4.0, "d": power() * (0.8 + 0.3 * up("bombs")) * (3.5 if up("huge") else 1.0), "mine": true, "boom": (95.0 if up("huge") else 40.0) * sqrt(size()), "g": 700.0})

func chip(x: float, y: float, kind: int) -> void:
	burst(Vector2(x, y), 2, map.walls[kind], 200)
	snd.play("hurt", 200.0, 1.4)

func dust(x: float, y: float) -> void:
	burst(Vector2(x, y), 2, Color("#c7c9e6"), 120)

# ---------- люди и машины ----------
func add_foe(k: String, x: float, y: float) -> void:
	foes.append({"k": k, "p": Vector2(x, y), "hp": Tune.FOES[k].hp * wrath.tough(), "cd": randf_range(1, 2.5), "t": 0.0, "hit": 0.0, "side": 1.0, "v": randf_range(0.8, 1.25) * hard_k("fast"), "c": [Color("#ed8fb4"), Color("#ffd58a"), Color("#d98a6a"), Color("#a7aecf")].pick_random(), "n": randi() % 4})

func hurt(f: Dictionary, d: float) -> void:
	f.hp -= wrath.soak(f, d)
	f.hit = 0.1
	if f.hp <= 0 and foes.has(f):
		foes.erase(f)
		lesson.did(f.k)
		agony.ate(2)
		maws.ate("foe")
		ore.earn(f.p, Tune.FOES[f.k].food * num("kill", 0.0), true)
		if f.has("loot"):   # вор отдаёт награбленное с прибавкой
			ore.earn(f.p, f.loot * 1.1, true)
		if f.has("champ"):
			wrath.champ_done(f)
		elif f.has("fly"):
			learn(need() * Tune.TIDE.bee)
		tally.folk += 1
		# мимолётный рой возвращает рывок сразу, остальные — в общий счёт
		var meal := 1 if f.k == "mob" else meals_need() if f.has("fly") else Tune.FOE_MEAL * (2 if up("hunt") else 1)
		swallow(f.p, Tune.FOES[f.k].food * (2 if up("hunt") else 1), Color("#ed629f"), meal)
		if f.k != "mob":
			say(f.p + Vector2(0, -20), "+%d" % roundi(Tune.FOES[f.k].food * (2 if up("hunt") else 1) * combo_k() * tasty()), Color("#a6ed91"))
		if f.k in ["tank", "bunker"]:
			snd.play("boom")

func step_foes(dt: float) -> void:
	for f in foes:
		f.hit -= dt
		if f.has("drag"):   # висит на языке
			continue
		var d: float = pos.x - f.p.x
		f.side = signf(d) if d != 0 else 1.0
		if f.has("fly"):
			f.side = f.fly
			f.p += Vector2(f.fly * 240, sin(now * 5 + f.v * 30) * 60) * dt
			continue
		if f.k == "drone":
			var to := Vector2(pos.x - f.side * 260, minf(line_at(pos.x) - 200, pos.y - 90))
			if f.has("champ"):
				to.y = line_at(pos.x) - 140
			var quick := 120.0 * hard_k("fast")
			if f.has("sky") and wrath.high > 0:   # перехватчик: держится рядом с летящим червём
				to = pos + vel * 0.35 + f.sky
				quick = Tune.SKY.speed
			if f.get("sort", "") == "gnat":
				var skin = exposed(f.p)
				to = skin if skin != null else Vector2(pos.x + 40 * sin(now + f.v * 9), line_at(pos.x) - 60)
				quick = 250.0
			f.p = f.p.move_toward(to, quick * dt) + Vector2(0, sin(now * 3 + f.p.x * 0.01) * 14 * dt)
		else:
			if f.k == "tank" and absf(d) > 260:
				f.p.x += f.side * 62 * hard_k("fast") * dt
			elif f.k == "mob" and absf(d) > 110 * f.v:
				f.p.x += f.side * 125 * f.v * dt
			f.p.y = move_toward(f.p.y, stand_at(f.p.x), 700 * dt) if f.p.y != 0 else stand_at(f.p.x)
		f.cd -= dt
		if f.cd <= 0:
			var aim = exposed(f.p) if f.get("sort", "") != "mortar" else closest(f.p, 620.0)
			if aim == null:
				f.cd = 0.4
				continue
			if f.has("sort"):
				shoot_sort(f, aim)
				continue
			f.cd = Tune.FOES[f.k].rate * randf_range(0.8, 1.2)
			var from: Vector2 = f.p + Vector2(f.side * 16, -16 if f.k != "drone" else 4) if f.k != "mob" else f.p + Vector2(0, -14)
			var fast := 330.0
			if f.has("sky"):   # бьёт с упреждением
				fast = Tune.SKY.shot
				aim += vel * minf(0.8, from.distance_to(aim) / fast)
			for i in 5 if f.has("champ") else 1:   # вожак бьёт веером
				var fan: float = (i - 2) * 0.24 if f.has("champ") else 0.0
				shots.append({"p": from, "v": (aim - from).normalized().rotated(fan + randf_range(-0.07, 0.07)) * fast, "l": 2.4, "d": Tune.FOES[f.k].bite * f.get("bite", 1.0), "by": Tune.FOES[f.k].by, "mine": false})
			snd.play("gun", from.distance_to(pos) + 250, 0.7)

## Свои враги городов: гарпун тянет наверх, призма бьёт тремя лучами, мортира достаёт под землёй, гвардеец бьёт очередью.
func shoot_sort(f: Dictionary, aim: Vector2) -> void:
	var u: Dictionary = Kit.SORTS[f.sort]
	f.cd = u.rate * randf_range(0.85, 1.15)
	var from: Vector2 = f.p + Vector2(f.side * 16, -18 if f.k != "drone" else 4)
	var dir := (aim - from).normalized()
	var b := {"p": from, "v": dir * 340, "l": 2.4, "d": u.bite * f.get("bite", 1.0), "by": u.by, "mine": false}
	match f.sort:
		"harpoon":
			b.v = dir * 520
			b.merge({"pull": f.p, "king": Color("#ffd58a")})
			shots.append(b)
		"prism":
			for i in [-1, 0, 1]:
				shots.append(b.merged({"v": dir.rotated(i * 0.22) * 360, "king": Color("#a8e6f0")}, true))
		"mortar":
			var far: float = clampf(aim.x - from.x, -700, 700)
			b.merge({"v": Vector2(far / 1.35, -430), "g": 640.0, "l": 3.2, "deep": true, "king": Color("#ff9f43")}, true)
			b.v.y = (aim.y - from.y) / 1.35 - 0.5 * 640.0 * 1.35
			shots.append(b)
		"gnat":   # пьёт, только когда сел
			if f.p.distance_to(aim) < 46:
				wound(u.bite * f.get("bite", 1.0), aim, u.by, f.p)
				f.hp = minf(f.max, f.hp + f.max * 0.5)
			else:
				f.cd = 0.15
			return
		"snow":
			for i in 3:
				shots.append(b.merged({"v": dir.rotated((i - 1) * 0.16) * 330, "chill": true, "king": Color("#e6f4fb")}, true))
		"walker":
			var at := Vector2(aim.x + randf_range(-60, 60) + vel.x * 0.3, 0)
			at.y = maxf(aim.y, line_at(at.x))
			lands.spot(at, 62, 1.0, 3.0, u.bite, u.by)
			lands.spot(Vector2(f.p.x, line_at(f.p.x)), 40, 0.5, 2.4, u.bite, u.by)
		"guard", "thief":
			for i in 3 if f.sort == "guard" else 1:
				shots.append(b.merged({"v": dir.rotated(randf_range(-0.09, 0.09)) * (330 + 45 * i)}, true))
	snd.play("flak" if f.sort == "mortar" else "gun", from.distance_to(pos) + 250, 0.8)

## Ближайшая часть червя, хоть и под землёй.
func closest(from: Vector2, far: float):
	var best = null
	for i in range(-1, segs.size(), 2):
		var p: Vector2 = pos if i < 0 else segs[i]
		if p.distance_to(from) < far:
			far = p.distance_to(from)
			best = p
	return best

## Ближайшая часть червя над землёй, по которой можно стрелять.
func exposed(from: Vector2):
	var best = null
	var bd := 560.0
	for i in range(-1, segs.size(), 2):
		var p: Vector2 = pos if i < 0 else segs[i]
		if p.y > line_at(p.x) - 4:
			continue
		var d := p.distance_to(from)
		if d < bd:
			bd = d
			best = p
	return best

func step_folk(dt: float) -> void:
	for f in folk:
		var scared: bool = absf(f.x - pos.x) < 340 * size() and pos.y < line_at(pos.x) + 160
		if scared:
			f.dir = signf(f.x - pos.x) if f.x != pos.x else 1.0
		f.x += f.dir * f.v * (2.4 if scared else 0.5) * (1.6 if f.car else 1.0) * dt
		f.t += dt * (3.0 if scared else 1.0)
		if f.x < 30 or f.x > right() - 30:
			f.x = clampf(f.x, 30, right() - 30)
			f.dir = -f.dir

func step_shots(dt: float) -> void:
	for i in range(shots.size() - 1, -1, -1):
		var b: Dictionary = shots[i]
		if b.has("g"):
			b.v.y += b.g * dt
		b.p += b.v * dt
		b.l -= dt
		if b.has("arm"):   # пуля Турели: земля ей не помеха, прохожие не цель
			arms.steer(b)
			if b.l <= 0 or arms.struck(b.p, b.d):
				shots.remove_at(i)
			continue
		if b.has("boom"):
			if b.l <= 0 or solid(b.p) or city.inside(b.p):
				shots.remove_at(i)
				smash(b.p, b.boom, b.d)
			continue
		var dead: bool = b.l <= 0 or solid(b.p) and not b.has("deep") and not b.has("king")
		if not dead and b.mine:
			for f in foes:
				if f.p.distance_to(b.p + Vector2(0, 10)) < 26:
					hurt(f, power() * 0.5)
					dead = true
					break
			if not dead:
				for k in folk.size():
					if absf(folk[k].x - b.p.x) < 10 and absf(stand_at(folk[k].x) - 8 - b.p.y) < 14:
						swallow(b.p, 1.0, folk[k].c)
						folk.remove_at(k)
						tally.folk += 1
						dead = true
						break
		elif not dead:
			var r := 15.0 * size()
			for k in range(-1, segs.size()):
				var p: Vector2 = pos if k < 0 else segs[k]
				if absf(p.x - b.p.x) < r and p.distance_to(b.p) < r:
					wound(b.d, b.p, b.by, b.p - b.v)
					if b.has("chill") and not maws.feasting():
						lands.chill = 2.4
					if b.has("pull"):   # гарпун выдёргивает к стрелку
						vel += (b.pull - pos).normalized() * 520
					dead = true
					break
		if dead:
			shots.remove_at(i)

## from — откуда пришёл удар: с той стороны краснеет край экрана.
func wound(d: float, p: Vector2, by := "", from = null) -> void:
	if form.dash_t > 0:   # Таран в рывке неуязвим
		return
	if maws.feasting():   # в Бешенстве не ранить
		burst(p, 2, Color("#ffd58a"), 200)
		return
	burst(p, 5, Color("#ed629f"), 200)
	if safe > 0:
		return
	safe = num("safe", 0.3)
	if agony.on:
		agony.hit()
		mark_hit(0.0, p, from)
		return
	if shell:
		shell = false
		rings.append({"p": p, "l": 1.0, "r": 60.0 * size()})
		say(p + Vector2(0, -24), "панцирь", Color("#a8e6f0"))
		return
	if fuse.blocked(p):
		return
	if up("rage"):
		rage = 3.0
	if up("quill") and quill_cd <= 0:
		quill_cd = 1.0
		later.append({"t": clock + 0.05, "p": pos, "r": 130.0 * sqrt(size()), "d": power() * 1.8})
	if form.kind == "drill" and not air:
		d *= Tune.SKIN
	if not classic:
		d *= lerpf(Kit.GRACE.from, 1.0, minf(1.0, town_time / Kit.GRACE.time)) * (float(Kit.TOWNS[town].get("cruel", 1.0)) if Kit.known(town) else 1.0)
	d *= num("hurt", 1.0) * hard_k("hurt") * (boss.hard() if by == boss.title() else wrath.hard()) * (1.0 - Tune.ARMOR_RANK * up("armor")) * (1.0 - 0.02 * den("dodge") - meta("dodge")) * (1.0 + 0.05 * meta("fury")) * (1.0 - 0.08 * up("rail"))
	hp -= d
	if not classic:
		maws.struck()
	arms.count("hurt", d)
	safe = maxf(num("safe", Tune.SAFE.from), clampf(Tune.SAFE.from + Tune.SAFE.k * d / hp_max(), Tune.SAFE.from, Tune.SAFE.most))
	hurt_by = by
	rec.hurt(by, d)
	tally.hurt[by] = tally.hurt.get(by, 0.0) + d
	hits += 1
	shake = maxf(shake, 6)
	say(p + Vector2(0, -24), "−%d" % maxi(1, roundi(d)), Color("#ed629f"))
	hud.pulse()
	if classic:
		snd.play("hurt")
	else:
		mark_hit(d, p, from)
	if hp <= 0 and not fuse.saved():
		agony.begin()

## Удар видно там, где он пришёлся: вспыхивают раненые сегменты и край экрана.
var sore := {}            # номер сегмента (−1 — голова): сколько ещё светится
var dying := false        # здоровья меньше трети, сигнал уже прозвучал

func mark_hit(d: float, p: Vector2, from) -> void:
	var near := 34.0 * size()
	for i in range(-1, segs.size()):
		if (pos if i < 0 else segs[i]).distance_to(p) < near:
			sore[i] = 0.35
	if sore.is_empty():
		sore[-1] = 0.35
	hud.struck(d / hp_max(), (from if from != null else p) - cam.position)
	# тяжёлый удар звучит ниже
	snd.play("hurt", 0.0, clampf(1.15 - 2.5 * d / hp_max(), 0.6, 1.15))

func low() -> bool:
	return hp < hp_max() * Kit.LOW

func step_sore(dt: float) -> void:
	for i in sore.keys():
		sore[i] -= dt
		if sore[i] <= 0:
			sore.erase(i)
	if low() and not dying:
		dying = true
		if not classic:
			snd.play("lost", 0.0, 0.8)
	elif hp > hp_max() * (Kit.LOW + 0.1):
		dying = false

func heat_of(i: int, tint: Color) -> Color:
	if maws.feasting() and (maws.left > 1.2 or fmod(now, 0.3) < 0.18):   # беснуется: по телу бегут волны, к концу мигает
		tint = tint.lerp(Color(1.9, 1.25, 0.75), 0.55 + 0.45 * sin(now * 12 - i * 0.7))
	return tint if not sore.has(i) else tint.lerp(Color(2.6, 0.7, 0.9), minf(1.0, sore[i] * 4.0))

## Рёв: раз в несколько секунд волна вокруг головы.
func step_roar(dt: float) -> void:
	quill_cd -= dt
	roar_cd -= dt
	if up("roar") == 0 or roar_cd > 0:
		return
	roar_cd = 9.0 - up("roar")
	var r: float = (110.0 + 18.0 * up("roar")) * sqrt(size())
	smash(pos, r, power() * 1.5)
	fuse.roared(r)
	if up("echo"):
		for i in [1, 2]:
			later.append({"t": clock + 0.25 * i, "p": pos, "r": r * (1.0 + 0.4 * i), "d": power()})
	if up("fear"):
		rings.append({"p": pos, "l": 1.4, "r": r * 2.0})
		shots = shots.filter(func(b): return b.mine or b.p.distance_to(pos) > r * 2.0)
		for f in foes:
			if f.p.distance_to(pos) < r * 2.0:
				f.cd = maxf(f.cd, 3.0)

func step_guns(dt: float) -> void:
	gun_cd -= dt
	if up("guns") == 0 or gun_cd > 0:
		return
	gun_cd = 0.6 * pow(0.9, up("guns"))
	rocket_cd -= gun_cd
	if up("rockets") and rocket_cd <= 0:
		rocket_cd = 1.5
		for i in range(0, mini(segs.size() - 1, up("guns") * 4), 4):
			var at = city.near(segs[i], 420.0 * sqrt(size())) if segs[i].y < line_at(segs[i].x) else null
			if at != null:
				shots.append({"p": segs[i], "v": (at - segs[i]).normalized() * 460, "l": 1.4, "d": power() * 1.5, "mine": true, "boom": 38.0 * sqrt(size())})
				snd.play("rocket")
	for i in range(0, mini(segs.size() - 1, up("guns") * 4), 2):
		var from: Vector2 = segs[i]
		if from.y > line_at(from.x):
			continue
		var best = null
		var bd := 420.0 * sqrt(size())
		for f in foes:
			var d: float = f.p.distance_to(from)
			if d < bd:
				bd = d
				best = f.p + Vector2(0, -8)
		if best == null:
			for f in folk:
				if absf(f.x - from.x) < bd:
					bd = absf(f.x - from.x)
					best = Vector2(f.x, stand_at(f.x) - 8)
		if best != null:
			shots.append({"p": from, "v": (best - from).normalized() * 620, "l": 0.9, "d": 0.0, "mine": true})
			snd.play("gun", from.distance_to(pos))

# ---------- эффекты ----------
func burst(p: Vector2, n: int, col: Color, sp: float, pull := false) -> void:
	if bits.size() > 420:
		return
	for i in n:
		var l := randf_range(0.35, 0.75)
		bits.append({"p": p, "v": Vector2.from_angle(randf() * TAU) * randf() * sp + Vector2(0, -60), "l": l, "full": l, "c": col, "pull": pull})

func say(p: Vector2, t: String, col: Color, big := false) -> void:
	if pops.size() > 10:
		pops.pop_front()
	pops.append({"p": p, "s": t, "c": col, "l": 1.0, "big": big})

func _unhandled_key_input(e: InputEvent) -> void:
	if not e.pressed or e.echo:
		return
	if e.keycode == KEY_F11:
		set_opt("full", 0 if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN else 1)
		hud.menu.marks()
	elif hud.menu.visible:
		if e.keycode == KEY_ESCAPE and not hud.menu.main.visible:
			hud.menu.back()
	elif e.keycode in [KEY_ENTER, KEY_KP_ENTER] and hud.den.visible:
		hunt()
	elif e.keycode == KEY_ESCAPE and hud.den.visible and hud.nest and hud.nest.tally.visible:
		hud.nest.tally.visible = false
	elif e.keycode == KEY_ESCAPE and hud.den.visible:
		hud.menu.open_main()
	elif resting:
		if e.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			hud.recap.press()
	elif choosing and not running and e.keycode == KEY_ESCAPE:
		choosing = false
		offer = []
		hud.show_choice()
	elif choosing and e.shift_pressed and e.physical_keycode in [KEY_1, KEY_2, KEY_3, KEY_4]:
		bonus.ban(e.physical_keycode - KEY_1)
	elif choosing and e.keycode in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5]:
		take(e.keycode - KEY_1)
	elif choosing and running and e.keycode == KEY_F:
		melt()
	elif choosing and e.keycode == KEY_R:
		swap()
	elif e.physical_keycode == KEY_Q and running and not choosing and not paused:
		maws.call_feast()
	elif e.physical_keycode == KEY_E and running and not choosing and not paused:
		bonus.summon()
	elif e.physical_keycode == KEY_B and running and rec.on():
		rec.note("mark", {"town": town, "share": snappedf(city.share(), 0.001), "lvl": level})
		hud.flash("Отмечено: скучно")
	elif e.keycode == KEY_ESCAPE and running and not choosing:
		paused = not paused
		hud.show_pause(paused)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and running and rec:
		rec.end("closed")
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and running and not choosing and not resting and aim_override == null and hud:
		paused = true
		hud.show_pause(true)

# ---------- отрисовка ----------
func draw_sky() -> void:
	var vs := get_viewport_rect().size
	var a: Color = map.sky[0]
	var b: Color = map.sky[1]
	sky.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(vs.x, 0), vs, Vector2(0, vs.y)]), PackedColorArray([a, a, b, b]))
	var t := Art.tex("backdrop")
	if t == null or cam == null or map.has("metro"):
		return
	var k := 0.7 + 0.3 * cam.zoom.x
	var wd: float = vs.y * k * t.get_width() / t.get_height()
	var y := (line_at(cam.position.x) - cam.position.y) * cam.zoom.y + vs.y / 2 - vs.y * k * 0.86
	var x := cam.position.x * 0.1
	var i := floori(x / wd)
	while i * wd - x < vs.x:
		sky.draw_texture_rect(t, Rect2(i * wd - x, y, -wd if posmod(i, 2) == 1 else wd, vs.y * k), false, map.tint)
		i += 1

func part(name: String, p: Vector2, wd: float, rot := 0.0, foot := false, tint := Color.WHITE, flip := Vector2.ONE, body := 0.0) -> void:
	var t := Art.tex(name)
	if t == null:
		draw_circle(p, wd / 3, Color("#d9e3e0"))
		return
	var sz := Vector2(wd, wd * t.get_height() / t.get_width())
	if body > 0:
		p += Vector2(0, -flip.y * maxf(0.0, sz.y - body) / 2).rotated(rot)
	draw_set_transform_matrix(Transform2D(rot, flip, 0, p))
	draw_texture_rect(t, Rect2(Vector2(-sz.x / 2, -sz.y if foot else -sz.y / 2), sz), false, tint)
	draw_set_transform_matrix(Transform2D.IDENTITY)

## Взятое видно на теле: сегменты берут картинки способностей по кругу.
func seg_art(i: int) -> String:
	if up("guns") > 0 and i % 2 == 0 and i < up("guns") * 4:
		return "seg_gun"
	var own := ["seg_living"]
	for k in perks:
		var art: String = Tune.organ(k).art if classic else arms.seg(k)
		if art.begins_with("seg_") and not own.has(art) and art != "seg_gun":
			own.append(art)
	return own[i % own.size()]

func _draw() -> void:
	var vs := get_viewport_rect().size / cam.zoom.x
	var x0 := cam.position.x - vs.x / 2
	var x1 := cam.position.x + vs.x / 2
	deep.draw(x0, x1)
	bonus.draw()
	vents.draw(self, x0, x1)
	lands.draw_under(x0, x1)
	city.draw(self, x0, x1)
	draw_shield()
	for f in folk:
		if f.x > x0 and f.x < x1:
			draw_folk(f)
	for f in foes:
		if f.p.x < x0 - 60 or f.p.x > x1 + 60:
			continue
		if f.k == "mob":
			draw_mob(f)
			continue
		var tint := Color(2.4, 2.4, 2.4) if f.hit > 0 else Color.WHITE
		if f.hit <= 0:
			tint = Color(0.7, 1.5, 0.6) if f.has("rot") else Color(1.7, 0.75, 0.75) if f.has("champ") else Color(1.6, 1.3, 0.7) if f.has("fly") else tint
		var b: float = wrath.big(f)
		if f.has("sort") and f.sort == "prism" and f.hit <= 0:
			tint = Color(1.0, 1.6, 1.9)
		part(Kit.SORTS[f.sort].art if f.has("sort") else f.k, f.p + Vector2(0, 2), (Kit.SORTS[f.sort].w if f.has("sort") else Tune.FOES[f.k].w) * b, 0, f.k != "drone", tint, Vector2(f.side, 1))
		if f.has("champ"):
			var top: Vector2 = f.p + Vector2(-40, -34 * b)
			draw_rect(Rect2(top, Vector2(80, 9)), Color("#191b32"))
			draw_rect(Rect2(top + Vector2(2, 2), Vector2(76 * maxf(0.0, f.hp) / f.max, 5)), Color("#ed629f"))
	events.draw()
	wrath.draw()
	boss.draw()
	ore.draw(x0, x1)
	form.draw()
	arms.draw_under(x0, x1)
	draw_worm()
	arms.draw()
	fuse.draw()
	tide.draw()
	lands.draw(x0, x1)
	for b in shots:
		if b.has("boom"):
			draw_circle(b.p, 9, Color("#191b32"))
			draw_circle(b.p, 7, Color("#ff9f43"))
			draw_circle(b.p + Vector2(-2, -2), 2.5, Color("#ffe2a6"))
			continue
		if b.has("art"):
			draw_circle(b.p, 26, Color("#ed629f", 0.3))
			part(b.art, b.p, 54, now * 9)
			continue
		draw_circle(b.p, 5, Color("#191b32"))
		draw_circle(b.p, 3.5, Color("#bffff4") if b.mine else b.get("king", Color("#ed629f")))
	for b in bits:
		var c := Color(b.c, clampf(b.l * 3, 0, 1))
		var k: float = 1.0 + (size() - 1) * 0.6
		var spin: float = b.l * 9
		draw_primitive(PackedVector2Array([b.p + Vector2.from_angle(spin) * 5 * k, b.p + Vector2.from_angle(spin + 2.3) * 3.5 * k, b.p + Vector2.from_angle(spin + 4.2) * 4 * k]), PackedColorArray([c, c, c]), PackedVector2Array())
	for q in rings:
		var l := clampf(q.l, 0, 1)
		draw_arc(q.p, q.r * (1.0 - l * l), 0, TAU, 48, Color(0.65, 0.93, 0.57, l), (2 + 6 * l) / cam.zoom.x)
	var z := 1.0 / cam.zoom.x
	for q in pops:
		draw_set_transform(q.p + Vector2(0, -36 * (1.0 - q.l)), 0, Vector2(z, z))
		var sz := 30 if q.big else 18
		var a := minf(1.0, q.l * 2.5)
		draw_string_outline(font, Vector2(-200, 0), q.s, HORIZONTAL_ALIGNMENT_CENTER, 400, sz, 8, Color(0.1, 0.105, 0.2, a))
		draw_string(font, Vector2(-200, 0), q.s, HORIZONTAL_ALIGNMENT_CENTER, 400, sz, Color(q.c, a))
	draw_set_transform(Vector2.ZERO)
	if running and not choosing and not resting and aim_override == null:
		draw_arc(get_global_mouse_position(), 9 * z, 0, TAU, 24, Color(1, 1, 1, 0.7), 2 * z)

## Купол над дворцом и лучи к генераторам, пока они целы.
	lands.draw_night(vs.x)

func draw_shield() -> void:
	if not map.has("capital") or city.gens() == 0:
		return
	var mine: Array = city.cols.filter(func(c): return c.was == 5)
	var mid := Vector2(mine[5].x, line_at(mine[5].x))
	var on := Color(0.66, 0.9, 0.94, 0.5 + 0.15 * sin(now * 4))
	draw_circle(mid, 470, Color(0.66, 0.9, 0.94, 0.07))
	draw_arc(mid, 470, PI, TAU, 64, on, 6)
	var seen := {}
	for c in city.cols:
		if c.was == 4 and not c.list.is_empty() and not seen.has(c.house):
			seen[c.house] = true
			var from := Vector2(c.x + 42, c.list[-1].y - 40)
			draw_line(from, mid + (from - mid).limit_length(470), Color(on, 0.35), 4)

func draw_worm() -> void:
	var s := size()
	var n := segs.size()
	if n == 0:
		return
	for i in range(n - 1, -1, -1):
		var p: Vector2 = segs[i]
		var a: float = ((pos if i == 0 else segs[i - 1]) - p).angle()
		var flip := Vector2(1, -1.0 if cos(a) < 0 else 1.0)
		if i == n - 1:
			if up("tail") or maws.tail != "":
				part(Kit.WORMS[maws.tail].head if maws.tail != "" else "head_maw", p - Vector2.from_angle(a) * 8 * s, 48 * s, a + PI, false, heat_of(i, Color.WHITE), Vector2(1, -flip.y))
			else:
				part("tail", p - Vector2.from_angle(a) * 4 * s, 40 * s, a, false, heat_of(i, Color.WHITE), flip)
		elif not classic and worm == "pixel":
			var box := Rect2((p / (6 * s)).round() * 6 * s - Vector2(13, 13) * s, Vector2(26, 26) * s)
			draw_rect(box, Color("#191b32"))
			draw_rect(box.grow(-3.5 * s), heat_of(i, Color("#96de78") if i % 2 == 0 else Color("#368e54")))
			draw_rect(Rect2(box.position + Vector2(6, 6) * s, Vector2(6, 6) * s), Color("#cefaaa"))
		else:
			var grown := "" if classic else maws.badge(i, n)
			part(grown if grown.begins_with("seg_") else seg_art(i), p, 43 * s, a, false, heat_of(i, Color.WHITE), flip, 23 * s)
			if grown != "" and not grown.begins_with("seg_"):
				part(grown, p + Vector2(0, -12 * s), 25 * s, 0.0, false, heat_of(i, Color.WHITE))
	var bob := 1.0 + 0.06 * sin(now * 26) if running and combo > 0 else 1.0
	part(form.head() if classic else Kit.WORMS[worm].head, pos + Vector2.from_angle(ang) * 6 * s, 62 * s * bob * maws.swell() * (1.0 if classic else 1.0 + 0.08 * (2 - maws.missing("head").size())), ang, false, heat_of(-1, Color(1.0, 0.7, 0.8) if safe > 0.1 or rage > 0 else Color(1.5, 1.15, 0.7) if heat > 0 else Color.WHITE.lerp(Color(1.7, 1.25, 0.8), maws.ember)), Vector2(1, -1.0 if cos(ang) < 0 else 1.0))
	if running:
		form.draw_marks()
		maws.draw()
		if agony.on:
			agony.draw()
		elif low() and not classic:
			draw_low()
	if shell and running:
		draw_arc(pos, 40 * s, 0, TAU, 40, Color(0.66, 0.9, 0.94, 0.75), 3 * s)
	# заряды рывка видны только в воздухе: под землёй рывок свободный
	if air and running:
		for i in dash_max():
			var p := pos + Vector2((i - (dash_max() - 1) / 2.0) * 16 * s, -46 * s)
			draw_circle(p, 5.5 * s, Color("#191b32"))
			draw_circle(p, 4 * s, Color("#a6ed91") if i < dashes else Color("#4b5178"))
			if i == dashes and meals > 0:
				draw_arc(p, 4.6 * s, -PI / 2, -PI / 2 + TAU * minf(1.0, float(meals) / meals_need()), 20, Color("#ffd58a"), 2 * s)

## При смерти здоровье видно прямо у головы: там, куда смотрит игрок.
func draw_low() -> void:
	var z := 1.0 / cam.zoom.x
	var at := pos + Vector2(0, -46 * size() - 22 * z)
	var k := clampf(hp / (hp_max() * Kit.LOW), 0, 1)
	var c := Color("#ed629f") if int(now * 6) % 2 == 0 else Color("#ffd3e2")
	draw_rect(Rect2(at - Vector2(34, 6) * z, Vector2(68, 12) * z), Color("#191b32"))
	draw_rect(Rect2(at - Vector2(31, 3) * z, Vector2(62 * k, 6) * z), c)
	draw_set_transform(at + Vector2(0, -10) * z, 0, Vector2(z, z))
	draw_string_outline(font, Vector2(-60, 0), str(ceili(maxf(0, hp))), HORIZONTAL_ALIGNMENT_CENTER, 120, 20, 8, Color("#191b32"))
	draw_string(font, Vector2(-60, 0), str(ceili(maxf(0, hp))), HORIZONTAL_ALIGNMENT_CENTER, 120, 20, c)
	draw_set_transform(Vector2.ZERO)

## Разозлённый человек: вилы или факел в руке, розовые глаза.
## Ширина картинок подобрана так, чтобы все были одного роста. Ноги не двигаются: ходьбу показывают прыжки и наклон.
const FOLK_W := [22.0, 21.0, 22.0, 21.0]
const MOB_W := [27.0, 26.0, 30.0, 27.0]
const CAR_W := [32.0, 34.0, 35.0, 36.0, 37.0, 37.0, 37.0, 32.0]

func draw_mob(f: Dictionary) -> void:
	var beat: float = now * 11 * f.v + f.p.x * 0.05
	part("mob_%d" % f.n, f.p + Vector2(0, 2 - 3 * absf(sin(beat))), MOB_W[f.n], 0.09 * sin(beat) * f.side, true, Color(2.4, 2.4, 2.4) if f.hit > 0 else Color(0.7, 1.5, 0.6) if f.has("rot") else Color.WHITE, Vector2(f.side, 1))

func draw_folk(f: Dictionary) -> void:
	var p := Vector2(f.x, stand_at(f.x) + 2)
	if f.car:
		part("car_%d" % f.n, p - Vector2(0, 0.5 * absf(sin(f.t * 12))), CAR_W[f.n], 0, true, Color.WHITE, Vector2(f.dir, 1))
		return
	part("folk_%d" % f.n, p - Vector2(0, 2.5 * absf(sin(f.t * 6))), FOLK_W[f.n], 0.08 * sin(f.t * 6), true, Color.WHITE, Vector2(f.dir, 1))
