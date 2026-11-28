"""Letter a thumbnail: crop to 1920x1080, add SECRET / 1 IN 1M / $650T/s top right in the game's fonts.
Usage: python tools/marketing/thumb_text.py <image> <out.jpg>
"""
import sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter
src, out = sys.argv[1], sys.argv[2]
import glob, os
# the game's UI fonts ship with every Roblox install
F = os.path.dirname(sorted(glob.glob(os.path.expandvars("%LOCALAPPDATA%/Roblox/Versions/*/content/fonts/LuckiestGuy-Regular.ttf")))[-1]) + "/"
LUCK, FRED = F + "LuckiestGuy-Regular.ttf", F + "FredokaOne-Regular.ttf"
W, H = 1920, 1080
im = Image.open(src).convert("RGB")
# cover-crop to 16:9
r = im.width / im.height
if r > W / H:
    nw = int(im.height * W / H); x0 = (im.width - nw) // 2; im = im.crop((x0, 0, x0 + nw, im.height))
else:
    nh = int(im.width * H / W); y0 = (im.height - nh) // 2; im = im.crop((0, y0, im.width, y0 + nh))
im = im.resize((W, H), Image.LANCZOS).convert("RGBA")

def gradient(size, top, bottom):
    g = Image.new("RGBA", size)
    d = ImageDraw.Draw(g)
    for y in range(size[1]):
        t = y / max(1, size[1] - 1)
        d.line([(0, y), (size[0], y)], fill=tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)) + (255,))
    return g

def label(text, font_path, size, cx, top, fill_top, fill_bot, ink=(20, 14, 30), stroke=10):
    f = ImageFont.truetype(font_path, size)
    bb = f.getbbox(text, stroke_width=stroke)
    w, h = bb[2] - bb[0], bb[3] - bb[1]
    pad = stroke * 3
    layer = Image.new("RGBA", (w + pad * 2, h + pad * 2), (0, 0, 0, 0))
    ox, oy = pad - bb[0], pad - bb[1]
    # drop shadow
    sh = Image.new("RGBA", layer.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).text((ox + 6, oy + 9), text, font=f, fill=(0, 0, 0, 150), stroke_width=stroke, stroke_fill=(0, 0, 0, 150))
    layer.alpha_composite(sh.filter(ImageFilter.GaussianBlur(4)))
    ImageDraw.Draw(layer).text((ox, oy), text, font=f, fill=ink, stroke_width=stroke, stroke_fill=ink)
    mask = Image.new("L", layer.size, 0)
    ImageDraw.Draw(mask).text((ox, oy), text, font=f, fill=255)
    tb = mask.getbbox()
    grad = gradient(layer.size, fill_top, fill_bot)
    layer.paste(grad, (0, 0), mask)
    # thin highlight on the upper half of the glyphs
    hl = Image.new("L", layer.size, 0)
    ImageDraw.Draw(hl).rectangle([0, 0, layer.size[0], tb[1] + (tb[3] - tb[1]) * 0.42], fill=60)
    hl = Image.composite(hl, Image.new("L", layer.size, 0), mask)
    layer.alpha_composite(Image.merge("RGBA", (Image.new("L", layer.size, 255),) * 3 + (hl,)))
    im.alpha_composite(layer, (int(cx - layer.size[0] / 2), int(top - pad)))
    return top + h

cx = 1585
y = 34
# SECRET pill
f = ImageFont.truetype(LUCK, 54)
tw = f.getbbox("SECRET")[2]
pill = Image.new("RGBA", (tw + 90, 82), (0, 0, 0, 0))
pd = ImageDraw.Draw(pill)
pd.rounded_rectangle([4, 4, pill.width - 5, pill.height - 5], radius=38, fill=(17, 17, 17, 255), outline=(255, 205, 60, 255), width=6)
pd.text((pill.width / 2, pill.height / 2 + 3), "SECRET", font=f, anchor="mm", fill=(255, 214, 70))
im.alpha_composite(pill, (int(cx - pill.width / 2), y))
y += pill.height + 14
y = label("1 IN 1M", LUCK, 150, cx, y, (255, 246, 150), (255, 168, 20), stroke=12) + 22
label("$650T/s", FRED, 92, cx, y, (190, 255, 120), (40, 200, 70), stroke=10)
im.convert("RGB").save(out, quality=92)
print("saved", out)
