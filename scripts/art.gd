extends RefCounted
## Спрайты из assets/art. Нет файла — возвращается null, и игра рисует фигуру кодом, как раньше.
## Файлы готовит tools/cut_art.gd из листов, нарисованных по брифу «Фарфоровые глубины».

const DIR := "res://assets/art/"

## Нет своей картинки: берём основу, а цветное кольцо рисует игра.
const LIKE := {"seg_swarm": "seg_rocket", "seg_reactor": "seg_gen", "seg_rail": "seg_gun", "seg_living": "seg_armor",
	"seg_spikes": "seg_armor", "seg_mirror": "seg_shield", "seg_depth": "seg_mines", "seg_hive": "seg_rocket",
	"seg_anchor": "seg_magnet", "seg_decoy": "seg_sonar", "seg_cutter": "seg_laser", "seg_saver": "seg_gen"}

static var cache := {}

static func tex(name: String) -> CanvasTexture:
	if borrowed(name):
		name = LIKE[name]
	if cache.has(name):
		return cache[name]
	var found: CanvasTexture = null
	if ResourceLoader.exists(DIR + name + ".png"):
		var image: Image = (load(DIR + name + ".png") as Texture2D).get_image()
		if image.is_compressed():
			image.decompress()
		image.generate_mipmaps()
		found = CanvasTexture.new()
		found.diffuse_texture = ImageTexture.create_from_image(image)
		# у земли крупный пиксель, у спрайтов сглаживание: фильтр свой, а не общий для узла
		found.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	cache[name] = found
	return found

## Модуль нарисован чужой картинкой: игра обводит его цветным кольцом.
static func borrowed(name: String) -> bool:
	return LIKE.has(name) and not ResourceLoader.exists(DIR + name + ".png")
