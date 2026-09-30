"""Builds the mod's icon, poster and Workshop preview from the game's own UI images.

    python3 scripts/make_art.py

Needs Pillow. Reads from the local Project Zomboid install, writes:
  Contents/mods/TienGiveItemMP/42/icon.png    128x128
  Contents/mods/TienGiveItemMP/42/poster.png  512x512
  preview.png                                  512x512
"""

import os

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
MOD = os.path.join(REPO, "Contents", "mods", "TienGiveItemMP", "42")
UI = os.path.expanduser(
    "~/Library/Application Support/Steam/steamapps/common/ProjectZomboid/"
    "Project Zomboid.app/Contents/Java/media/ui"
)

GIFT = os.path.join(UI, "emotes", "thankyou.png")
PLAYERS = os.path.join(UI, "MP", "mp_ui_playerCount.png")

BG_TOP = (44, 36, 58)
BG_BOTTOM = (16, 13, 22)
GLOW = (255, 214, 140)
BADGE = (76, 170, 72)
BADGE_RIM = (236, 246, 232)

def load(path):
    if not os.path.exists(path):
        raise SystemExit("Missing game image: " + path)
    return Image.open(path).convert("RGBA")


def trim(img):
    box = img.getchannel("A").point(lambda a: 255 if a > 8 else 0).getbbox()
    return img.crop(box) if box else img


def scaled(img, height):
    w, h = img.size
    factor = height // h
    if factor >= 2:
        return img.resize((w * factor, h * factor), Image.NEAREST)
    return img.resize((max(1, round(w * height / h)), height), Image.LANCZOS)


def backdrop(size):
    img = Image.new("RGBA", (size, size))
    d = ImageDraw.Draw(img)
    for y in range(size):
        t = y / (size - 1)
        d.line([(0, y), (size, y)], fill=tuple(round(a + (b - a) * t) for a, b in zip(BG_TOP, BG_BOTTOM)) + (255,))
    return img


def glow(size, cx, cy, radius, alpha):
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(layer).ellipse([cx - radius, cy - radius, cx + radius, cy + radius], fill=GLOW + (alpha,))
    return layer.filter(ImageFilter.GaussianBlur(radius * 0.45))


def shadow(img, blur, alpha):
    mask = img.getchannel("A").point(lambda a: a * alpha // 255)
    black = Image.new("RGBA", img.size, (0, 0, 0, 0))
    black.putalpha(mask)
    pad = blur * 3
    out = Image.new("RGBA", (img.width + pad * 2, img.height + pad * 2), (0, 0, 0, 0))
    out.alpha_composite(black, (pad, pad))
    return out.filter(ImageFilter.GaussianBlur(blur)), pad


def badge(diameter):
    img = Image.new("RGBA", (diameter, diameter), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    rim = max(2, diameter // 16)
    d.ellipse([0, 0, diameter - 1, diameter - 1], fill=BADGE_RIM + (255,))
    d.ellipse([rim, rim, diameter - 1 - rim, diameter - 1 - rim], fill=BADGE + (255,))
    people = scaled(trim(load(PLAYERS)), round(diameter * 0.42))
    img.alpha_composite(people, ((diameter - people.width) // 2, (diameter - people.height) // 2 + diameter // 40))
    return img


def art(size, gift_frac, centre_y):
    img = backdrop(size)
    gift = scaled(trim(load(GIFT)), round(size * gift_frac))
    gx = (size - gift.width) // 2
    gy = round(centre_y - gift.height / 2)
    img.alpha_composite(glow(size, size // 2, round(centre_y), round(gift.width * 0.62), 110))
    sh, pad = shadow(gift, max(2, size // 64), 150)
    img.alpha_composite(sh, (gx - pad + size // 80, gy - pad + size // 50))
    img.alpha_composite(gift, (gx, gy))
    b = badge(round(gift.width * 0.46))
    img.alpha_composite(b, (gx + gift.width - round(b.width * 0.72), gy + gift.height - round(b.height * 0.78)))
    return img


def main():
    os.makedirs(MOD, exist_ok=True)
    art(128, 0.62, 128 * 0.47).convert("RGB").save(os.path.join(MOD, "icon.png"))
    poster = art(512, 0.62, 512 * 0.47).convert("RGB")
    poster.save(os.path.join(MOD, "poster.png"))
    poster.save(os.path.join(REPO, "preview.png"))
    print("Wrote icon.png, poster.png and preview.png")


if __name__ == "__main__":
    main()
