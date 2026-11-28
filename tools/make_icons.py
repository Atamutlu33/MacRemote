from PIL import Image, ImageDraw, ImageFilter
import json, os
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
S = 2048  # supersample

def gradient(size, top, bottom):
    img = Image.new("RGB", (size, size))
    d = ImageDraw.Draw(img)
    for y in range(size):
        t = y / (size - 1)
        d.line([(0, y), (size, y)], fill=tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)))
    return img

def artwork(size):
    img = gradient(size, (64, 156, 255), (24, 74, 214)).convert("RGBA")
    d = ImageDraw.Draw(img)
    u = size / 1024
    # remote body
    w, h = 360 * u, 680 * u
    x0, y0 = (size - w) / 2, (size - h) / 2 + 10 * u
    shadow = Image.new("RGBA", img.size, (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle([x0, y0 + 24 * u, x0 + w, y0 + h + 24 * u], radius=150 * u, fill=(0, 0, 40, 90))
    img = Image.alpha_composite(img, shadow.filter(ImageFilter.GaussianBlur(28 * u)))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([x0, y0, x0 + w, y0 + h], radius=150 * u, fill=(250, 251, 255, 255))
    cx = size / 2
    # big round button
    r = 118 * u
    cy = y0 + 210 * u
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(36, 110, 240, 255))
    # play triangle + pause bars inside
    tri = [(cx - 52 * u, cy - 48 * u), (cx - 52 * u, cy + 48 * u), (cx + 4 * u, cy)]
    d.polygon(tri, fill=(255, 255, 255, 255))
    d.rounded_rectangle([cx + 18 * u, cy - 46 * u, cx + 36 * u, cy + 46 * u], radius=6 * u, fill=(255, 255, 255, 255))
    d.rounded_rectangle([cx + 48 * u, cy - 46 * u, cx + 66 * u, cy + 46 * u], radius=6 * u, fill=(255, 255, 255, 255))
    # volume +/- pills
    py = y0 + 430 * u
    for dx in (-70 * u, 70 * u):
        d.ellipse([cx + dx - 46 * u, py - 46 * u, cx + dx + 46 * u, py + 46 * u], fill=(226, 233, 248, 255))
    d.rounded_rectangle([cx - 70 * u - 22 * u, py - 6 * u, cx - 70 * u + 22 * u, py + 6 * u], radius=4 * u, fill=(40, 70, 140, 255))
    d.rounded_rectangle([cx + 70 * u - 22 * u, py - 6 * u, cx + 70 * u + 22 * u, py + 6 * u], radius=4 * u, fill=(40, 70, 140, 255))
    d.rounded_rectangle([cx + 70 * u - 6 * u, py - 22 * u, cx + 70 * u + 6 * u, py + 22 * u], radius=4 * u, fill=(40, 70, 140, 255))
    # power dot
    pr = 30 * u
    pyy = y0 + 570 * u
    d.ellipse([cx - pr, pyy - pr, cx + pr, pyy + pr], fill=(226, 233, 248, 255))
    return img

base = artwork(S).resize((1024, 1024), Image.LANCZOS)

# iOS: single 1024 icon, no alpha
ios_dir = os.path.join(ROOT, "iOS/Assets.xcassets/AppIcon.appiconset")
base.convert("RGB").save(os.path.join(ios_dir, "icon-1024.png"))
json.dump({"images": [{"filename": "icon-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
           "info": {"author": "xcode", "version": 1}}, open(os.path.join(ios_dir, "Contents.json"), "w"), indent=2)

# macOS: squircle on transparent canvas (824px body in 1024)
mac_canvas = Image.new("RGBA", (S, S), (0, 0, 0, 0))
body = artwork(int(S * 824 / 1024))
mask = Image.new("L", body.size, 0)
ImageDraw.Draw(mask).rounded_rectangle([0, 0, body.size[0] - 1, body.size[1] - 1], radius=int(body.size[0] * 0.225), fill=255)
off = (S - body.size[0]) // 2
sh = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ImageDraw.Draw(sh).rounded_rectangle([off, off + 20, off + body.size[0], off + body.size[1] + 20], radius=int(body.size[0] * 0.225), fill=(0, 0, 0, 80))
mac_canvas = Image.alpha_composite(mac_canvas, sh.filter(ImageFilter.GaussianBlur(24)))
mac_canvas.paste(body, (off, off), mask)
mac_dir = os.path.join(ROOT, "Mac/Assets.xcassets/AppIcon.appiconset")
images = []
for pt in (16, 32, 128, 256, 512):
    for scale in (1, 2):
        px = pt * scale
        name = f"icon-{pt}@{scale}x.png"
        mac_canvas.resize((px, px), Image.LANCZOS).save(os.path.join(mac_dir, name))
        images.append({"filename": name, "idiom": "mac", "scale": f"{scale}x", "size": f"{pt}x{pt}"})
json.dump({"images": images, "info": {"author": "xcode", "version": 1}}, open(os.path.join(mac_dir, "Contents.json"), "w"), indent=2)

for target in ("iOS", "Mac"):
    cat = os.path.join(ROOT, target, "Assets.xcassets")
    json.dump({"info": {"author": "xcode", "version": 1}}, open(os.path.join(cat, "Contents.json"), "w"), indent=2)
    json.dump({"colors": [{"color": {"color-space": "srgb", "components": {"alpha": "1.000", "blue": "0.941", "green": "0.431", "red": "0.141"}}, "idiom": "universal"}],
               "info": {"author": "xcode", "version": 1}}, open(os.path.join(cat, "AccentColor.colorset/Contents.json"), "w"), indent=2)
print("ok")
