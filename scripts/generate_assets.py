"""Generate the original HeZhang mark. Requires Pillow; no external artwork/fonts."""
from pathlib import Path
import json
import math
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "HeZhang" / "Resources" / "Assets.xcassets"


def write_json(path: Path, data: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def mark(size: int = 1024) -> Image.Image:
    scale = 2
    n = size * scale
    image = Image.new("RGB", (n, n))
    pixels = image.load()
    for y in range(n):
        for x in range(n):
            t = (x / n + y / n) / 2
            glow = max(0, 1 - math.hypot(x / n - .25, y / n - .12))
            pixels[x, y] = (int(20 + 10 * (1-t) + 4*glow), int(48 + 21*(1-t) + 8*glow), int(32 + 9*(1-t)))
    def coords(box): return tuple(round(v * n / 1024) for v in box)
    def rounded(draw, box, radius, **kwargs):
        draw.rounded_rectangle(coords(box), radius=radius*n/1024, **kwargs)
    shadow = Image.new("RGBA", (n, n))
    d = ImageDraw.Draw(shadow)
    rounded(d, (300, 254, 803, 826), 112, fill=(0,0,0,65))
    image = Image.alpha_composite(image.convert("RGBA"), shadow.filter(ImageFilter.GaussianBlur(25*n/1024)))
    back = Image.new("RGBA", (n, n))
    d = ImageDraw.Draw(back)
    rounded(d, (220, 204, 708, 766), 108, fill=(139, 191, 115, 255))
    back = back.rotate(12, resample=Image.Resampling.BICUBIC, center=(n*.45,n*.48))
    image = Image.alpha_composite(image, back)
    front = Image.new("RGBA", (n, n))
    d = ImageDraw.Draw(front)
    rounded(d, (325, 245, 797, 809), 106, fill=(218, 250, 178, 255))
    rounded(d, (398, 331, 493, 426), 48, fill=(40, 76, 45, 255))
    rounded(d, (522, 331, 617, 426), 48, fill=(40, 76, 45, 255))
    rounded(d, (398, 484, 718, 533), 25, fill=(33, 70, 42, 255))
    rounded(d, (398, 582, 648, 631), 25, fill=(33, 70, 42, 255))
    rounded(d, (398, 680, 555, 707), 14, fill=(120, 161, 101, 255))
    image = Image.alpha_composite(image, front)
    d = ImageDraw.Draw(image)
    # A small shared-expense check, not a financial logo borrowed from another app.
    d.ellipse(coords((670, 655, 857, 842)), fill=(246, 251, 238, 255))
    d.line([coords((716, 747)), coords((750, 777)), coords((809, 716))], fill=(35, 77, 43, 255), width=22*n//1024, joint="curve")
    return image.convert("RGB").resize((size, size), Image.Resampling.LANCZOS)


def main():
    ASSETS.mkdir(parents=True, exist_ok=True)
    write_json(ASSETS / "Contents.json", {"info": {"author": "xcode", "version": 1}})
    master = mark()
    icon_dir = ASSETS / "AppIcon.appiconset"
    icon_dir.mkdir(parents=True, exist_ok=True)
    icons = []
    slots = {"iphone": [(20,2),(20,3),(29,2),(29,3),(40,2),(40,3),(60,2),(60,3)],
             "ipad": [(20,1),(20,2),(29,1),(29,2),(40,1),(40,2),(76,1),(76,2),(83.5,2)],
             "ios-marketing": [(1024,1)]}
    for idiom, sizes in slots.items():
        for points, scale in sizes:
            name = f"icon-{int(points*scale)}.png"
            master.resize((int(points*scale),int(points*scale)), Image.Resampling.LANCZOS).save(icon_dir/name)
            icons.append({"idiom": idiom,"size": f"{points}x{points}","scale": f"{scale}x","filename": name})
    write_json(icon_dir / "Contents.json", {"images": icons, "info": {"author": "xcode", "version": 1}})
    brand = ASSETS / "BrandMark.imageset"
    brand.mkdir(parents=True, exist_ok=True)
    master.save(brand / "BrandMark.png")
    write_json(brand / "Contents.json", {"images":[{"filename":"BrandMark.png","idiom":"universal"}],"info":{"author":"xcode","version":1}})
    for name, light, dark in [("AccentColor",(40,92,50),(181,242,105)),("LaunchBackground",(246,247,242),(16,21,17))]:
        def color(rgb):
            return {"color-space":"srgb","components":{"alpha":"1.000","red":f"{rgb[0]/255:.6f}","green":f"{rgb[1]/255:.6f}","blue":f"{rgb[2]/255:.6f}"}}
        write_json(ASSETS / f"{name}.colorset" / "Contents.json", {"colors":[{"idiom":"universal","color":color(light)},{"idiom":"universal","appearances":[{"appearance":"luminosity","value":"dark"}],"color":color(dark)}],"info":{"author":"xcode","version":1}})
    print("Generated original app icon, brand mark, accent and launch colors.")

if __name__ == "__main__":
    main()
