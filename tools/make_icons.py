import json, os, sys
from PIL import Image, ImageDraw

root = sys.argv[1]
assets = os.path.join(root, "EchoApp", "Assets.xcassets")

def mark(size, bg=None):
    """ECHO-style mark: white disc with dark 'echo' arcs."""
    S = size * 4
    img = Image.new("RGBA", (S, S), bg or (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    cx = cy = S / 2
    r = S * 0.30
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(255, 255, 255, 255))
    dark = (16, 18, 22, 255)
    w = int(S * 0.034)
    ox = cx - r * 0.55          # arcs radiate from the left side of the disc
    for k, rr in enumerate([0.42, 0.72, 1.02]):
        R = r * rr
        d.arc([ox - R, cy - R, ox + R, cy + R], start=-52, end=52, fill=dark, width=w)
    d.ellipse([ox - w * 0.9, cy - w * 0.9, ox + w * 0.9, cy + w * 0.9], fill=dark)
    # clip arcs to the disc
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).ellipse([cx - r, cy - r, cx + r, cy + r], fill=255)
    disc = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    disc.paste(img, (0, 0), mask)
    if bg:
        base = Image.new("RGBA", (S, S), bg)
        base.alpha_composite(disc)
        disc = base
    return disc.resize((size, size), Image.LANCZOS)

def gradient(size):
    top, bottom = (24, 44, 46), (12, 14, 18)
    img = Image.new("RGBA", (size, size))
    px = img.load()
    for y in range(size):
        t = y / (size - 1)
        c = tuple(int(top[i] * (1 - t) + bottom[i] * t) for i in range(3)) + (255,)
        for x in range(size):
            px[x, y] = c
    return img

def write(path, obj):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        json.dump(obj, f, indent=2)

write(os.path.join(assets, "Contents.json"), {"info": {"author": "xcode", "version": 1}})

# App icon (single 1024 size, Xcode 14+)
icon_dir = os.path.join(assets, "AppIcon.appiconset")
icon = gradient(1024)
icon.alpha_composite(mark(1024).resize((1024, 1024)))
os.makedirs(icon_dir, exist_ok=True)
icon.convert("RGB").save(os.path.join(icon_dir, "icon-1024.png"))
write(os.path.join(icon_dir, "Contents.json"), {
    "images": [{"filename": "icon-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
    "info": {"author": "xcode", "version": 1}})

# Launch / lock-screen logo
logo_dir = os.path.join(assets, "LaunchLogo.imageset")
os.makedirs(logo_dir, exist_ok=True)
for scale in (1, 2, 3):
    mark(120 * scale).save(os.path.join(logo_dir, f"logo@{scale}x.png"))
write(os.path.join(logo_dir, "Contents.json"), {
    "images": [{"filename": f"logo@{s}x.png", "idiom": "universal", "scale": f"{s}x"} for s in (1, 2, 3)],
    "info": {"author": "xcode", "version": 1}})

# Launch background colour (dark, matches ECHO)
color_dir = os.path.join(assets, "LaunchBackground.colorset")
write(os.path.join(color_dir, "Contents.json"), {
    "colors": [{"idiom": "universal", "color": {"color-space": "srgb", "components": {
        "red": "0.063", "green": "0.071", "blue": "0.086", "alpha": "1.000"}}}],
    "info": {"author": "xcode", "version": 1}})
print("ok")
