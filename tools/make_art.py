# Draws Postmann's icon and logo: a sealed letter. Needs Pillow.
#   python tools/make_art.py          (writes Media/*.tga and art/*.png)
import math
import os

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
S = 1024
GOLD, GOLD_LIGHT, GOLD_DARK = (214, 170, 64), (255, 226, 140), (120, 84, 22)


def layer(size=(S, S)):
    return Image.new("RGBA", size, (0, 0, 0, 0))


def vertical(size, stops):
    """A vertical gradient; stops are (place 0-1, color)."""
    w, h = size
    g = Image.new("RGB", (1, h))
    for y in range(h):
        t = y / max(1, h - 1)
        for (a, ca), (b, cb) in zip(stops, stops[1:]):
            if a <= t <= b:
                k = (t - a) / (b - a)
                g.putpixel((0, y), tuple(round(ca[i] + (cb[i] - ca[i]) * k) for i in range(3)))
                break
    return g.resize((w, h)).convert("RGBA")


def clip(img, mask):
    out = img.copy()
    out.putalpha(ImageChops.multiply(img.getchannel("A"), mask))
    return out


def shape(draw):
    m = Image.new("L", (S, S), 0)
    draw(ImageDraw.Draw(m))
    return m


def poly(points):
    return shape(lambda d: d.polygon(points, fill=255))


def shadow(mask, blur, dx, dy, alpha):
    s = layer()
    s.paste((0, 0, 0, alpha), (dx, dy), mask)
    return s.filter(ImageFilter.GaussianBlur(blur))


def font(names, size):
    for n in names:
        try:
            return ImageFont.truetype(os.path.join(os.environ.get("WINDIR", "C:/Windows"), "Fonts", n), size)
        except OSError:
            pass
    raise SystemExit("no font found")


SERIF = ["palab.ttf", "georgiab.ttf", "timesbd.ttf"]


def envelope():
    L, R, T, B, cx = 150, 874, 290, 770, 512
    img = layer()
    body = shape(lambda d: d.rounded_rectangle([L, T, R, B], radius=34, fill=255))
    img.alpha_composite(shadow(body, 26, 0, 26, 190))
    img.alpha_composite(clip(vertical((S, S), [(0, (236, 208, 150)), (0.3, (236, 208, 150)), (0.75, (196, 154, 92)), (1, (196, 154, 92))]), body))

    # the side and bottom folds, then the flap on top
    def fold(points, top, bottom, line):
        m = ImageChops.multiply(poly(points), body)
        img.alpha_composite(clip(shadow(m, 14, 0, 8, 120), body))
        img.alpha_composite(clip(vertical((S, S), [(0, top), (0.28, top), (0.75, bottom), (1, bottom)]), m))
        lines = layer()
        ImageDraw.Draw(lines).line(points + [points[0]], fill=line, width=7, joint="curve")
        img.alpha_composite(clip(lines, body))

    fold([(L, T + 18), (L, B - 18), (470, 545)], (214, 180, 118), (196, 156, 96), (150, 110, 58, 255))
    fold([(R, T + 18), (R, B - 18), (554, 545)], (206, 170, 110), (188, 148, 90), (150, 110, 58, 255))
    fold([(L + 10, B - 8), (cx, 505), (R - 10, B - 8)], (232, 202, 142), (212, 172, 108), (150, 110, 58, 255))
    fold([(L + 6, T + 8), (cx, 598), (R - 6, T + 8)], (255, 238, 196), (232, 200, 138), (150, 110, 58, 255))
    # a light edge along the flap, and the outline
    d = ImageDraw.Draw(img)
    d.line([(L + 40, T + 18), (R - 40, T + 18)], fill=(255, 250, 226, 255), width=8)
    ImageDraw.Draw(img).rounded_rectangle([L, T, R, B], radius=34, outline=(96, 64, 28, 255), width=13)

    # the wax seal
    sx, sy, r = 512, 572, 152
    points = []
    for i in range(180):
        a = math.radians(i * 2)
        w = r + 9 * math.sin(a * 7 + 0.6) + 6 * math.sin(a * 4 + 2)
        points.append((sx + w * math.cos(a), sy + w * math.sin(a)))
    wax = poly(points)
    img.alpha_composite(shadow(wax, 16, 0, 14, 190))
    img.alpha_composite(clip(vertical((S, S), [(0, (226, 54, 44)), (0.42, (226, 54, 44)), (0.72, (116, 14, 18)), (1, (116, 14, 18))]), wax))
    d = ImageDraw.Draw(img)
    d.line(points + [points[0]], fill=(84, 8, 12, 255), width=9, joint="curve")
    ring = 100
    d.ellipse([sx - ring, sy - ring + 4, sx + ring, sy + ring + 4], outline=(240, 104, 84, 255), width=8)
    d.ellipse([sx - ring, sy - ring, sx + ring, sy + ring], outline=(104, 12, 16, 255), width=9)
    f = font(SERIF, 172)
    # centered on the letter's own shape: anchor "mm" goes by the font's line height
    x0, y0, x1, y1 = d.textbbox((0, 0), "P", font=f)
    px, py = sx - (x0 + x1) / 2 + 4, sy - (y0 + y1) / 2 - 3   # the shadow weighs down and right
    d.text((px + 4, py + 7), "P", font=f, fill=(92, 8, 12, 255))
    d.text((px, py), "P", font=f, fill=(255, 214, 120, 255))
    shine = layer()
    ImageDraw.Draw(shine).ellipse([sx - 106, sy - 128, sx + 10, sy - 62], fill=(255, 220, 200, 120))
    img.alpha_composite(clip(shine.filter(ImageFilter.GaussianBlur(16)), wax))
    return img


def mailbag():
    """A leather bag with letters in it, for the tab with all mailboxes."""
    img = layer()
    dark, bronze = (44, 24, 10, 255), (70, 44, 14, 255)

    def part(mask, stops, line):
        img.alpha_composite(shadow(mask, 18, 0, 14, 170))
        img.alpha_composite(clip(vertical((S, S), stops), mask))
        rim = ImageChops.subtract(mask.filter(ImageFilter.MaxFilter(13)), mask.filter(ImageFilter.MinFilter(9)))
        img.paste(line, (0, 0), rim)

    def letter(size, angle):
        return envelope().rotate(angle, Image.BICUBIC, center=(512, 530)).resize((size, size), Image.LANCZOS)

    # the one behind is a little darker
    r, g, b, a = letter(620, 62).split()
    img.alpha_composite(Image.merge("RGBA", [x.point(lambda v: int(v * 0.86)) for x in (r, g, b)] + [a]), (90, 20))
    img.alpha_composite(letter(640, 104), (300, 0))
    part(shape(lambda d: (d.rounded_rectangle([130, 400, 894, 930], radius=130, fill=255),
                          d.rectangle([130, 400, 894, 600], fill=255))),
         [(0, (150, 92, 46)), (0.4, (150, 92, 46)), (0.92, (84, 46, 20)), (1, (84, 46, 20))], dark)
    part(shape(lambda d: (d.rectangle([110, 390, 914, 560], fill=255), d.pieslice([110, 330, 914, 790], 0, 180, fill=255))),
         [(0, (196, 128, 68)), (0.38, (196, 128, 68)), (0.78, (122, 70, 32)), (1, (122, 70, 32))], dark)
    # the seam and the buckle
    ImageDraw.Draw(img).arc([146, 350, 878, 754], 4, 176, fill=(232, 182, 112, 255), width=12)
    part(shape(lambda d: d.rounded_rectangle([420, 650, 604, 850], radius=34, fill=255)),
         [(0, (236, 196, 120)), (0.63, (226, 180, 100)), (0.84, (150, 104, 46)), (1, (120, 80, 32))], bronze)
    ImageDraw.Draw(img).rounded_rectangle([468, 700, 556, 800], radius=16, fill=(58, 30, 12, 255))
    # square, with the bag in the middle
    img = img.crop(img.getbbox())
    n = max(img.size)
    out = layer((n, n))
    out.alpha_composite(img, ((n - img.width) // 2, (n - img.height) // 2))
    return out


def icon():
    img = layer()
    card = shape(lambda d: d.rounded_rectangle([24, 24, S - 24, S - 24], radius=170, fill=255))
    glow = Image.radial_gradient("L").resize((S, S))          # 0 in the middle, 255 in the corners
    back = Image.composite(Image.new("RGBA", (S, S), (8, 10, 22, 255)), Image.new("RGBA", (S, S), (46, 64, 116, 255)), glow)
    img.alpha_composite(clip(back, card))
    # a warm light behind the letter
    warm = layer()
    ImageDraw.Draw(warm).ellipse([232, 220, 792, 800], fill=(255, 196, 90, 120))
    img.alpha_composite(clip(warm.filter(ImageFilter.GaussianBlur(90)), card))
    letter = envelope().rotate(7, Image.BICUBIC, center=(512, 530)).resize((1130, 1130), Image.LANCZOS)
    img.alpha_composite(clip(letter.crop((53, 73, 53 + S, 73 + S)), card))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([24, 24, S - 24, S - 24], radius=170, outline=GOLD_DARK + (255,), width=44)
    d.rounded_rectangle([30, 30, S - 30, S - 30], radius=164, outline=GOLD + (255,), width=30)
    d.rounded_rectangle([34, 34, S - 34, S - 34], radius=160, outline=GOLD_LIGHT + (255,), width=7)
    return img


def logo(mark):
    W, H = 1600, 500
    img = Image.new("RGBA", (W, H), (14, 18, 36, 255))
    glow = layer((W, H))
    light = ImageChops.invert(Image.radial_gradient("L")).resize((1500, 1100)).point(lambda v: max(0, v - 78) // 2)
    glow.paste((96, 128, 210, 255), (-500, -300), light)
    img.alpha_composite(glow)
    img.alpha_composite(mark.resize((380, 380), Image.LANCZOS), (60, 60))
    f = font(SERIF, 208)
    m = Image.new("L", (W, H), 0)
    ImageDraw.Draw(m).text((500, 214), "Postmann", font=f, anchor="lm", fill=255)
    edge = m.filter(ImageFilter.MaxFilter(9))
    s = layer((W, H))
    s.paste((0, 0, 0, 220), (0, 10), edge)
    img.alpha_composite(s.filter(ImageFilter.GaussianBlur(10)))
    img.paste((70, 44, 10, 255), (0, 0), edge)
    box = m.getbbox()
    g = vertical((W, box[3] - box[1]), [(0, (255, 240, 176)), (0.5, (236, 186, 78)), (1, (176, 116, 36))])
    full = layer((W, H))
    full.paste(g, (0, box[1]))
    img.paste(full, (0, 0), m)
    sub = font(["pala.ttf", "georgia.ttf", "times.ttf"], 62)
    ImageDraw.Draw(img).text((508, 372), "Mail helper for WoW Forever", font=sub, anchor="lm", fill=(206, 200, 184, 255))
    return img


def main():
    for d in ("Media", "art"):
        os.makedirs(os.path.join(ROOT, d), exist_ok=True)
    mark = icon()
    mark.resize((128, 128), Image.LANCZOS).save(os.path.join(ROOT, "Media", "Icon.tga"))   # 32-bit, uncompressed
    # the letter alone, for the tab on the mail window
    alone = envelope().rotate(7, Image.BICUBIC, center=(512, 530)).crop((92, 110, 932, 950))
    alone.resize((128, 128), Image.LANCZOS).save(os.path.join(ROOT, "Media", "Letter.tga"))
    mailbag().resize((128, 128), Image.LANCZOS).save(os.path.join(ROOT, "Media", "Mailbag.tga"))
    mark.resize((512, 512), Image.LANCZOS).save(os.path.join(ROOT, "art", "icon_512.png"))
    mark.resize((400, 400), Image.LANCZOS).save(os.path.join(ROOT, "art", "curseforge_400.png"))
    logo(mark).save(os.path.join(ROOT, "art", "logo.png"))
    # what it looks like at the sizes in the game
    sheet = Image.new("RGBA", (430, 150), (40, 40, 44, 255))
    x = 10
    for n in (128, 64, 32, 20):
        small = mark.resize((128, 128), Image.LANCZOS).resize((n, n), Image.LANCZOS)
        sheet.alpha_composite(small, (x, (150 - n) // 2))
        x += n + 16
    sheet.save(os.path.join(ROOT, "art", "sizes.png"))


if __name__ == "__main__":
    main()
