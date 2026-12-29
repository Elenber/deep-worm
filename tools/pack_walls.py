"""Собирает стены домов из листа 4x3 в один набор assets/art/walls.png.
python tools/pack_walls.py лист.jpg [куда.png]      (нужен Pillow)

Одна картинка на все этажи: сотни блоков рисуются за один проход.
Ряд 1: стены по видам этажей (0-5), контейнер, кристалл. Стены светлые, цвет даёт игра.
Ряд 2: то, что светится само и краску стены не берёт: стёкла и ядро генератора.
Ряд 3: броня, звенящий этаж, черепица, плоская крыша, две трещины.
Номера ячеек повторены в scripts/hungry/city.gd."""
import sys
from PIL import Image, ImageDraw, ImageFilter, ImageStat

W, H, PAD, INK = 112, 96, 8, (25, 27, 50)
sheet = Image.open(sys.argv[1]).convert("RGB")
out = sys.argv[2] if len(sys.argv) > 2 else "assets/art/walls.png"
back = sheet.getpixel((4, 4))


def box(n):
    """Рамка предмета в ячейке n листа."""
    cw, ch = sheet.width / 4, sheet.height / 3
    x0, y0 = int(n % 4 * cw), int(n // 4 * ch)
    cell = sheet.crop((x0, y0, int(x0 + cw), int(y0 + ch)))
    far = Image.new("L", cell.size)
    far.putdata([255 if sum(abs(a - b) for a, b in zip(p, back)) > 90 else 0 for p in cell.get_flattened_data()])
    b = far.getbbox()
    return b[0] + x0, b[1] + y0, b[2] + x0, b[3] + y0


def bright(im, want=225):
    """Стены приводим к одной яркости, иначе краска города ляжет по-разному."""
    k = want / max(1, ImageStat.Stat(im.convert("L")).median[0])
    return im.point(lambda v: min(255, int(v * k)))


def edge(im, wide=4):
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, W - 1, H - 1), outline=INK, width=wide)
    return im


# У бетона и небоскрёба блики на стёклах путают поиск: окна заданы долями блока (слева, сверху, справа, снизу)
PANES = {2: [(x0, 0.31, x1, 0.67) for x0, x1 in ((0.12, 0.255), (0.295, 0.43), (0.575, 0.71), (0.75, 0.885))],
         3: [(0.22, 0.2, 0.365, 0.81), (0.642, 0.2, 0.78, 0.81)]}


def panes(rects):
    big = Image.new("RGBA", (W * 4, H * 4), (235, 235, 235, 0))
    d = ImageDraw.Draw(big)
    for x0, y0, x1, y1 in rects:
        d.rectangle((x0 * W * 4, y0 * H * 4, x1 * W * 4, y1 * H * 4), fill=(235, 235, 235, 255))
        d.rectangle((x0 * W * 4, y0 * H * 4, x1 * W * 4, (y0 * 0.65 + y1 * 0.35) * H * 4), fill=(255, 255, 255, 255))
    return big.resize((W, H), Image.LANCZOS)


def lit(im, green):
    """Стёкла: синеватые тёмные места. Белим их, цвет света даёт игра. Ядро генератора берём как есть."""
    res = Image.new("RGBA", im.size)
    px = []
    for i, (r, g, b) in enumerate(im.get_flattened_data()):
        x, y = i % im.width / im.width, i // im.width / im.height
        ok = 0.06 < x < 0.94 and 0.17 < y < 0.84
        if green:
            px.append((r, g, b, 255) if ok and g > r + 25 and g > b + 25 else (0, 0, 0, 0))
        else:
            light = (r + g + b) / 3
            v = int(min(255, 205 + light * 0.4))
            px.append((v, v, v, 255) if ok and b - r > 18 and 38 < light < 150 else (0, 0, 0, 0))
    res.putdata(px)
    # тонкие линии рам синеватые по краям: это не стекло
    res.putalpha(res.getchannel("A").filter(ImageFilter.MinFilter(11)).filter(ImageFilter.MaxFilter(11)))
    # прозрачным местам тот же цвет: без тёмной каймы при уменьшении
    small = res.resize((W, H), Image.BOX)
    a = small.getchannel("A")
    flat = Image.new("RGB", (W, H), (170, 240, 150) if green else (235, 235, 235))
    flat.paste(small.convert("RGB"), mask=a.point(lambda v: 255 if v > 250 else 0))
    return Image.merge("RGBA", (*flat.split(), a))


def crack(lines):
    big = Image.new("RGBA", (W * 4, H * 4), INK + (0,))
    d = ImageDraw.Draw(big)
    for line in lines:
        for i in range(len(line) - 1):
            wide = 20 - 5 * i
            d.line([(x * 16, y * 16) for x, y in line[i:i + 2]], fill=INK + (255,), width=wide)
            d.ellipse([line[i + 1][0] * 16 - wide / 2, line[i + 1][1] * 16 - wide / 2, line[i + 1][0] * 16 + wide / 2, line[i + 1][1] * 16 + wide / 2], fill=INK + (255,))
    return big.resize((W, H), Image.LANCZOS)


atlas = Image.new("RGBA", ((W + PAD * 2) * 8, (H + PAD * 2) * 3))


def put(col, row, im):
    im = im.convert("RGBA")
    x, y = col * (W + PAD * 2), row * (H + PAD * 2)
    # края продолжаем в поля: уменьшенные копии не подмешивают соседей
    atlas.paste(im.getpixel((0, 0)), (x, y, x + W + PAD * 2, y + H + PAD * 2))
    for i in range(PAD):
        atlas.paste(im.crop((0, 0, 1, H)), (x + i, y + PAD))
        atlas.paste(im.crop((W - 1, 0, W, H)), (x + PAD + W + i, y + PAD))
        atlas.paste(im.crop((0, 0, W, 1)), (x + PAD, y + i))
        atlas.paste(im.crop((0, H - 1, W, H)), (x + PAD, y + PAD + H + i))
    atlas.paste(im, (x + PAD, y + PAD))


for col, n in enumerate([0, 1, 2, 3, 4, 5, 6, 9]):
    raw = sheet.crop(box(n))
    put(col, 0, edge(bright(raw).resize((W, H), Image.LANCZOS)))
    if n != 6:
        put(col, 1, panes(PANES[n]) if n in PANES else lit(raw, n == 4))
for col, n in enumerate([7, 8]):
    put(col, 2, edge(sheet.crop(box(n)).resize((W, H), Image.LANCZOS)))
for col, n in ((2, 10), (3, 11)):
    x0, y0, x1, y1 = box(n)
    cut = int((x1 - x0) * 0.07)   # скосы по краям срезаем: крыши соседних столбцов смыкаются
    roof = sheet.crop((x0 + cut, y0 + (14 if n == 10 else 6), x1 - cut, y1 - 4)).resize((W, H), Image.LANCZOS)
    put(col, 2, bright(roof) if n == 11 else roof)
put(4, 2, crack([[(3, 0), (12, 8), (8, 14), (13, 19)]]))
put(5, 2, crack([[(3, 0), (12, 8), (8, 14), (13, 19)], [(27, 3), (18, 11), (23, 17), (17, 24)], [(12, 8), (18, 11)]]))
atlas.save(out)
print("готово:", out, atlas.size)
