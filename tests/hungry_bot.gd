extends SceneTree
## Бот «Прожорливого»: играет заходы целиком, способности берёт наугад, в логове тратит всё.
## Печатает строку на каждую минуту и итог захода.
## godot --headless --path . -s tests/hungry_bot.gd -- <сколько заходов> [номер города, 0 — с начала] [форма] [путь] [den5 — логово 5-й ступени] [late — сразу к Матке] [stay — не уходить из пройденного города] [classic — прежняя игра с органами] [all — всё оружие открыто] [hard — тяжёлый режим]

const Tune := preload("res://scripts/hungry/tune.gd")
var game
var side := 1.0
var jump := 0

func _initialize() -> void:
	game = (load("res://scenes/hungry.tscn") as PackedScene).instantiate()
	game.classic = OS.get_cmdline_user_args().has("classic")
	root.add_child(game)
	run()

func run() -> void:
	await process_frame
	await process_frame
	game.set_process(false)
	var args := OS.get_cmdline_user_args()
	game.save = {"food": 0, "den": {}, "runs": 0, "bests": {}, "wins": {}, "times": {}, "set": {"sfx": 0.0, "amb": 0.0, "test": 1.0}}
	game.apply_opts()
	if args.has("all"):   # всё оружие и хлам открыты
		game.save.kit = {}
		for k in game.Kit.locked(): game.save.kit[k] = 1
	for a in args:
		if a.begins_with("meta"):   # доля апгрейдов: meta30 — куплено 30%
			game.save.meta = {}
			for k in game.Kit.META: game.save.meta[k] = int(game.Kit.META[k].max * int(a.trim_prefix("meta")) / 100.0)
		if a == "hard":   # тяжёлый режим
			game.save.want_hard = true
			for i in game.Kit.LINE: game.save.wins[str(i)] = 1
		if game.Kit.WORMS.has(a):
			game.save.worm = a
		if a.begins_with("den"):   # логово, прокачанное до этой ступени
			for k in Tune.DEN: game.save.den[k] = mini(Tune.DEN[k].max, int(a.trim_prefix("den")))
	var from := int(args[1]) if args.size() > 1 else 0
	for n in int(args[0]) if args.size() > 0 else 1:
		var t0 := Time.get_ticks_msec()
		var worst := 0
		game.aim_override = Vector2.ZERO
		game.begin(from)
		if args.has("late"):   # сразу к приходу Матки
			game.level = 45
			game.picks = 44
			game.mass = 12000.0
			game.town_time = game.boss_at() - 10.0
		var goal = null
		var born := 0.0
		var steps := 0
		var low := 1.0
		var ten := 0.0
		while game.running and steps < 3600 * 45:
			steps += 1
			if game.resting:
				print("  ПРОЙДЕН %s на %d:%02d, ур %d" % [game.map.n, int(game.town_time) / 60, int(game.town_time) % 60, game.level])
				if args.has("stay") and game.town != Tune.VILLAGE:
					game.stay()
				else:
					game.go_on()
			while game.running and (game.choosing or game.picks > 0 and game.moving <= 0 and not game.agony.on):
				if not game.choosing:
					game.ask()
				if game.choosing:
					var want: Array = game.offer.filter(func(k): return args.slice(2).has(k))
					game.take(game.offer.find(want[0]) if not want.is_empty() else randi() % game.offer.size())
			if game.running and not game.choosing and game.maws.ripe() and game.moving <= 0 and not game.agony.on and not game.maws.feasting():
				game.ask_maw()
				if game.choosing:
					game.take(randi() % game.offer.size())
			if args.has("god"):   # меряем, сколько живёт босс
				game.hp = game.hp_max()
				if game.boss.on and born == 0.0: born = game.town_time
				if game.boss.dead and born > 0.0:
					print("БОСС %s: %d с, червяк %s, оружие %s" % [game.boss.title(), game.town_time - born, game.worm, game.perks])
					born = -1.0
			if steps % 12 == 1:
				goal = pick()
			if not dive(steps):
				think(goal, steps)
			if game.lesson.on and game.lesson.key() == "dash":
				game.boost_override = steps % 8 < 4
			var a := Time.get_ticks_usec()
			game.step(1.0 / 60.0)
			worst = maxi(worst, Time.get_ticks_usec() - a)
			if ten == 0 and game.level >= 11:
				ten = game.clock
			low = minf(low, game.hp / game.hp_max())
			if steps % 3600 == 0:
				print("  мин %d: %s, босс %d, ур %d, %s, злость %.1f, здоровье %d/%d (мин %d%%), людей %d, охотников %d, этажей стоит %d%%, самородков %d, жителей %d, целей %d" % [steps / 3600, game.goal_text(), game.boss.hp if game.boss.on else 0, game.level, Tune.NAMES[game.stage], game.wrath.anger, game.hp, game.hp_max(), low * 100, game.foes.size(), game.wrath.hunters.size(), 100 * game.city.left / maxi(1, game.city.full), game.deep.got, game.deep.slain, game.goals.done])
				low = 1.0
		print("ЗАХОД %d: 10 уровней за %d с, %s, всего %d:%02d, %s, %s, ур %d, корм %d, событий %d, попаданий %d, босс %d%%, охотников съедено %d, добили %s, шаг ср %.2f макс %.1f мс, куплено %s, в теле %s, эволюции %s" % [n + 1, ten, game.form.title(), int(game.clock) / 60, int(game.clock) % 60, game.goal_text(), "ПОБЕДА" if game.won_now else "смерть", game.level, game.food, game.events.done, game.hits, 100 * game.boss.hp / maxf(1, game.boss.top), game.killed, game.hurt_by, float(Time.get_ticks_msec() - t0) / steps, worst / 1000.0, shop(), game.perks, game.arms.evo.keys()])
	quit()

func shop() -> Array:
	var spent := []
	while true:
		var can: Array = (Tune.DEN if game.classic else game.Kit.META).keys().filter(func(k): return game.can_buy(k))
		if can.is_empty():
			return spent
		can.sort_custom(func(x, y): return game.price(x) < game.price(y))
		game.buy(can[0])
		spent.append(can[0])
	return spent

## Ближайший дом, до которого стоит ползти: чем больше корма, тем лучше.
func pick():
	var best = null
	var bv := 0.0
	# событие рядом важнее домов
	var at = game.events.mark()
	if at != null and at.x > 60 and at.x < game.right() - 60 and absf(at.x - game.pos.x) < 800:
		return {"x": at.x + game.events.cars[0].dir * game.events.cars[0].v * 0.4, "list": [{"y": at.y}]}
	var big: Dictionary = game.wrath.champ()
	if not big.is_empty() and absf(big.p.x - game.pos.x) < 900:
		return {"x": big.p.x, "list": [{"y": big.p.y}]}
	if game.boss.on:
		var w: Vector2 = game.boss.weak()
		return {"x": w.x, "list": [{"y": w.y}], "boss": true}
	# руду рядом собирает, как сделал бы человек: пара секунд на неё, пара на дома
	if not game.classic and int(game.clock / 2.0) % 2 == 0:
		var rich = null
		var rv := 0.0
		for q in game.ore.list:
			var d: float = q.p.distance_to(game.pos)
			if q.t > 0.5 and d < 650 and q.n / (80.0 + d) > rv:
				rv = q.n / (80.0 + d)
				rich = q
		if rich != null:
			return {"x": rich.p.x, "list": [{"y": rich.p.y}], "ore": true}
	var open: bool = game.map.has("capital") and game.city.gens() == 0
	var bells := {}
	if game.lands.on("dump") and int(game.clock / 3.0) % 2 == 0:
		for q in game.lands.heaps:
			if q.hp > 0 and absf(q.x - game.pos.x) < bv_near(bells):
				bells = {"x": q.x, "list": [{"y": game.line_at(q.x) - 20}], "ore": true}
		if not bells.is_empty() and absf(bells.x - game.pos.x) < 900:
			return bells
		bells = {}
	if game.map.has("bells"):
		for h in game.city.houses:
			var b2 = game.city.bell_of(h)
			if b2 != null and absf(b2.x - game.pos.x) < bv_near(bells):
				bells = {"x": b2.x, "list": [{"y": b2.y + 12}]}
		if not bells.is_empty():
			return bells
	if game.lesson.key() == "mob" and not game.foes.is_empty():
		return {"x": game.foes[0].p.x, "list": [{"y": game.foes[0].p.y}]}
	for c in game.city.cols:
		if c.list.is_empty():
			continue
		if game.map.has("capital") and (game.classic or game.level > 24) and c.was != (5 if open else 4):
			continue
		var b: Dictionary = c.list[-1]
		var worth: float = c.list.size() * Tune.BLOCKS[b.k].food / maxf(1.0, b.max / game.power())
		var v: float = worth / (200.0 + absf(c.x - game.pos.x))
		if v > bv:
			bv = v
			best = c
	return best

## Вниз: в налёт, по цели или когда больно. Возвращает, занят ли бот глубиной.
func dive(n: int) -> bool:
	if game.agony.on:   # не прятаться, а есть
		return false
	if game.lands.on("lavatide") and game.pos.y > game.lands.hot_y - 170:
		return false
	if game.map.has("calm"):
		if game.lesson.key() != "gem":
			return false
	elif game.boss.on or game.tide.phase == "quake" or game.air:
		return false
	var node = null   # к узлу неподалёку, если здоровье позволяет
	if not game.classic and game.hp > game.hp_max() * 0.6:
		for q in game.bonus.nodes():
			if q.p.distance_to(game.pos) < 1300:
				node = q.p
	if node == null and not game.classic and game.ore.find != null and game.hp > game.hp_max() * 0.5 and game.ore.find.distance_to(game.pos) < 2600:
		node = game.ore.find
	var down: bool = node != null or game.lesson.key() == "gem" or game.tide.phase in ["raid", "vein"] or game.goals.key in ["gems", "beasts", "nest", "cocoon"] or game.hp < game.hp_max() * 0.4
	if not down or game.tide.under > 13 and game.tide.phase != "raid":
		return false
	var to = null
	if game.goals.key in ["beasts", "nest", "cocoon"] and game.hp > game.hp_max() * 0.5:
		to = game.goals.mark()
	if node != null:
		to = node
	if game.tide.phase == "vein":
		to = game.tide.goal()
	if to == null:
		to = game.deep.nearest(["ore", "heart", "core"])
	if to == null or game.lands.on("lavatide") and to.y > game.lands.hot_y - 130:
		return false
	var p: Vector2 = game.pos
	var want: Vector2 = (to - p).limit_length(400)
	# вулкан обходит, но не идеально
	for v in game.deep.lava:
		var d: Vector2 = p - v.p
		if d.length() < v.r + 170:
			want += d.normalized() * 420
	game.aim_override = p + want
	game.boost_override = n % 60 < 25
	return true

func bv_near(b: Dictionary) -> float:
	return 1e9 if b.is_empty() else absf(b.x - game.pos.x)

func think(c, n: int) -> void:
	if c == null:
		return
	var p: Vector2 = game.pos
	var line: float = game.line_at(c.x)
	if game.lands.on("lavatide") and p.y > game.lands.hot_y - 170:   # от лавы — наверх
		game.aim_override = Vector2(p.x + 300 * side, game.lands.hot_y - 420)
		game.boost_override = true
		return
	# мало здоровья — отсиживается внизу и ест руду, как сделал бы человек
	if not game.agony.on and game.hp < game.hp_max() * 0.35 and n % 900 < 420 and not game.air:
		game.aim_override = Vector2(p.x + (400 if n % 1800 < 900 else -400), minf(line + 420 + 120 * sin(n * 0.03), game.lands.hot_y - 230))
		game.boost_override = false
		return
	if c.has("ore"):
		game.aim_override = Vector2(c.x, c.list[0].y)
		game.boost_override = false
		return
	if c.has("boss"):
		game.aim_override = Vector2(c.x, c.list[0].y)
		game.boost_override = n % 40 < 30
		if not game.classic and game.Kit.TOWNS[game.town].boss == "crab" and game.boss.mode != "tired" and not game.air:
			# к люку на спине — только сверху: разгон сбоку и прыжок через него
			var s := 1.0 if p.x > c.x else -1.0
			if absf(p.x - c.x) < 150 or p.y < line + 60:
				game.aim_override = Vector2(c.x + s * 420, line + 240)
			else:
				game.aim_override = Vector2(c.x + s * 60, line - 420)
				game.boost_override = true
		return
	if (game.map.sand or game.form.kind == "drill" or game.lands.on("abyss")) and c.has("ground"):
		# порт: ходим челноком под домом
		if n % 90 == 0 or absf(p.x - c.x) > 200 * game.size():
			side = signf(c.x - p.x) if absf(p.x - c.x) > 200 * game.size() else -side
		game.aim_override = Vector2(p.x + side * 300, line + ((34 if n % 400 < 260 else 60) * game.size() if game.map.sand else 24.0 if game.lands.on("abyss") else 60.0 * sqrt(game.size())))
		if game.air:
			game.aim_override = p + Vector2(side * 60, 300)
		game.boost_override = false
		return
	if game.air:
		var b: Dictionary = c.list[c.list.size() / 2 if not game.map.has("armor") else c.list.size() - 1] if not c.list.is_empty() else {"y": line}
		game.aim_override = Vector2(c.x, b.y - 12)
		# человек жмёт рывок не каждый кадр
		game.boost_override = n % 24 < 3
	elif jump > 0:
		# разгон начат — не передумываем, пока не вылетим
		jump -= 1
		game.aim_override = Vector2(c.x, line - 400)
		game.boost_override = true
	else:
		game.aim_override = Vector2(c.x, line + 200 * game.size())
		game.boost_override = absf(c.x - p.x) > 900 or game.form.kind == "ram"
		if absf(c.x - p.x) < 80 * game.size() and p.y > line + 110 * game.size() and (game.form.kind != "ram" or game.form.charge > 0.8 or n % 200 < 2) or n % 300 < 2:
			jump = 70
