extends SceneTree
## Режет лист с артом на спрайты и кладёт их в assets/art.
## godot --headless --path . -s tools/cut_art.gd -- worm C:/путь/лист.png
## Свой лист: ... -- custom лист.png 4 3 имя1,имя2,-,имя4   («-» пропускает ячейку)

const SHEETS := {
	"worm": [4, 2, "head_drill,head_maw,head_ram,tail,seg_gun,seg_flak,seg_rocket,seg_laser"],
	"modules": [4, 2, "seg_gen,seg_armor,seg_magnet,seg_mines,seg_shield,seg_sonar,seg_cooler,chest"],
	"enemies": [4, 2, "base,base_elite,tank,bunker,sensor,drone,digger,boss"],
	"alloys": [4, 2, "seg_swarm,seg_reactor,seg_rail,seg_living,seg_spikes,seg_mirror,seg_depth,seg_hive"],
	"modules2": [2, 2, "seg_anchor,seg_decoy,seg_cutter,seg_saver"],
	"pump": [2, 1, "pump,pump_open"],
	"tendril": [2, 2, "arm_tip,arm_tip_hot,-,-"],
	"links": [2, 1, "arm_link,arm_link_weak"],
	"deep": [4, 2, "ore,core,heart,cocoon,beetle,grub,grub_seg,lava"],
	"organs": [4, 2, "seg_acid,seg_belly,seg_jaw,seg_wings,seg_horn,seg_slam,seg_ore,seg_quake"],
	"forks": [4, 2, "seg_mill,seg_quill,seg_whip,seg_leech,seg_fear,seg_spring,seg_carpet,seg_huge"],
	"foes": [4, 2, "queen,queen_seg,queen_weak,queen_tail,king,hunter,hunter_seg,hunter_tail"],
	"traffic": [4, 2, "truck,tanker,loco,wagon,ship_bow,ship_hold,ship_stern,tent"],
	"folk": [4, 2, "folk_0,folk_1,folk_2,folk_3,mob_0,mob_1,mob_2,mob_3"],
	"autos": [4, 2, "car_0,car_1,car_2,car_3,car_4,car_5,car_6,car_7"],
}
const PIERCE := ["folk"]   # фон виден и в просветах между рукой и телом
const SCENES := ["backdrop", "backdrop_deep", "menu"]
const OUT := "res://assets/art/"
const NEAR := 26.0   # ближе к цвету фона: фон
const FAR := 60.0    # дальше: предмет, между ними мягкий край
const SPRITE := 256
const SCENE_SIDE := 2048

func _initialize() -> void:
	quit(run(OS.get_cmdline_user_args()))

func fail(t: String) -> int:
	printerr("ОШИБКА: ", t)
	return 1

func run(args: PackedStringArray) -> int:
	if args.size() < 2:
		return fail("нужны вид листа и путь к картинке")
	var image := Image.new()
	if image.load(args[1]) != OK:
		return fail("не открывается " + args[1])
	image.convert(Image.FORMAT_RGBA8)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	if args[0] in SCENES:
		shrink(image, SCENE_SIDE)
		image.save_png(OUT + args[0] + ".png")
		print("готово: ", args[0])
		return 0
	var plan: Array
	if args[0] == "custom" and args.size() == 5:
		plan = [int(args[2]), int(args[3]), args[4]]
	elif SHEETS.has(args[0]):
		plan = SHEETS[args[0]]
	else:
		return fail("неизвестный лист " + args[0])
	return cut(image, plan[0], plan[1], (plan[2] as String).split(","), args[0] in PIERCE)

func shrink(image: Image, side: int) -> void:
	var k := float(side) / maxi(image.get_width(), image.get_height())
	if k < 1.0:
		image.resize(roundi(image.get_width() * k), roundi(image.get_height() * k), Image.INTERPOLATE_LANCZOS)

func cut(image: Image, cols: int, rows: int, names: PackedStringArray, pierce := false) -> int:
	var w := image.get_width()
	var h := image.get_height()
	var px := image.get_data()
	# фон: среднее по углам
	var bg := Vector3.ZERO
	for p in [Vector2i(2, 2), Vector2i(w - 3, 2), Vector2i(2, h - 3), Vector2i(w - 3, h - 3)]:
		var c := image.get_pixelv(p)
		bg += Vector3(c.r8, c.g8, c.b8) / 4.0
	# заливка от краёв: светлые места внутри предмета фоном не становятся
	var seen := PackedByteArray()
	seen.resize(w * h)
	var stack := PackedInt32Array()
	for x in w:
		stack.append(x)
		stack.append((h - 1) * w + x)
	for y in h:
		stack.append(y * w)
		stack.append(y * w + w - 1)
	if pierce:
		for i in w * h:
			if Vector3(px[i * 4], px[i * 4 + 1], px[i * 4 + 2]).distance_to(bg) < 9:
				stack.append(i)
	while not stack.is_empty():
		var i := stack[stack.size() - 1]
		stack.resize(stack.size() - 1)
		if seen[i]:
			continue
		var d := Vector3(px[i * 4], px[i * 4 + 1], px[i * 4 + 2]).distance_to(bg)
		if d >= FAR:
			continue
		seen[i] = 1
		px[i * 4 + 3] = 0 if d <= NEAR else int(255.0 * (d - NEAR) / (FAR - NEAR))
		if d > NEAR:
			continue
		var x := i % w
		if x > 0: stack.append(i - 1)
		if x < w - 1: stack.append(i + 1)
		if i >= w: stack.append(i - w)
		if i < w * (h - 1): stack.append(i + w)
	# предметы: связные куски, каждый относится к ячейке своего центра
	var boxes := {}
	var mark := PackedInt32Array()
	mark.resize(w * h)
	var part := 0
	var cell_of := {}
	for start in w * h:
		if mark[start] or px[start * 4 + 3] < 128:
			continue
		part += 1
		mark[start] = part
		var todo := PackedInt32Array([start])
		var lo := Vector2i(w, h)
		var hi := Vector2i.ZERO
		var n := 0
		while not todo.is_empty():
			var i := todo[todo.size() - 1]
			todo.resize(todo.size() - 1)
			n += 1
			var p := Vector2i(i % w, i / w)
			lo = lo.min(p)
			hi = hi.max(p)
			for j in [i - 1 if p.x > 0 else -1, i + 1 if p.x < w - 1 else -1, i - w, i + w]:
				if j >= 0 and j < w * h and not mark[j] and px[j * 4 + 3] >= 128:
					mark[j] = part
					todo.append(j)
		if n < 40:
			continue
		var mid := (lo + hi) / 2
		var cell := mini(rows - 1, mid.y * rows / h) * cols + mini(cols - 1, mid.x * cols / w)
		cell_of[part] = cell
		var box := Rect2i(lo, hi - lo + Vector2i.ONE)
		boxes[cell] = box if not boxes.has(cell) else boxes[cell].merge(box)
	for i in names.size():
		if not boxes.has(i):
			return fail("ячейка %d (%s) пустая: на листе должно быть %d предметов" % [i + 1, names[i], names.size()])
		if boxes[i].size.x > w / cols * 1.5 or boxes[i].size.y > h / rows * 1.5:
			return fail("предметы на листе слиплись рядом с ячейкой %d (%s)" % [i + 1, names[i]])
	for i in names.size():
		if names[i] == "-":
			continue
		var box: Rect2i = boxes[i].grow(2).intersection(Rect2i(0, 0, w, h))
		var one := Image.create(box.size.x, box.size.y, false, Image.FORMAT_RGBA8)
		for y in box.size.y:
			for x in box.size.x:
				var j := (box.position.y + y) * w + box.position.x + x
				# соседний предмет, заглянувший в рамку, не берём
				if mark[j] and cell_of.get(mark[j], i) != i:
					continue
				one.set_pixel(x, y, Color8(px[j * 4], px[j * 4 + 1], px[j * 4 + 2], px[j * 4 + 3]))
		one.fix_alpha_edges()
		shrink(one, SPRITE)
		one.save_png(OUT + names[i] + ".png")
		print("%s %dx%d" % [names[i], one.get_width(), one.get_height()])
	return 0
