"""生成应用图标（Windows .ico 与 Android mipmap PNG）。

用法：python tool/gen_icons.py
说明：只使用 Pillow 绘制简单几何图形，不依赖网络。修改配色或形状后重新运行即可。
"""
import os
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RED = (229, 72, 63, 255)       # 朱红 #E5483F
CREAM = (255, 249, 242, 255)   # 书页 #FFF9F2


def make_page(w, h, radius, line_alpha=90):
    page = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(page)
    d.rounded_rectangle([0, 0, w - 1, h - 1], radius=radius, fill=CREAM)
    # 书页上的横线（抽象的文字行）
    line_color = (RED[0], RED[1], RED[2], line_alpha)
    y = int(h * 0.32)
    widths = [0.62, 0.72, 0.55, 0.66]
    for idx, ratio in enumerate(widths):
        lw = int(w * ratio)
        lx = (w - lw) // 2
        d.rounded_rectangle([lx, y, lx + lw, y + 12], radius=6, fill=line_color)
        y += 42
    return page


def make_icon(size=1024):
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    radius = int(size * 0.226)
    d.rounded_rectangle([0, 0, size - 1, size - 1], radius=radius, fill=RED)

    # 两页微微倾斜，形成打开的书本
    pw, ph = int(size * 0.285), int(size * 0.43)
    page = make_page(pw, ph, int(size * 0.036))
    left = page.rotate(-7, expand=True, resample=Image.Resampling.BICUBIC)
    right = page.rotate(7, expand=True, resample=Image.Resampling.BICUBIC)

    cy = int(size * 0.51)
    lx = int(size * 0.5 - pw * 0.5 - size * 0.035) - left.width // 2
    rx = int(size * 0.5 + pw * 0.5 + size * 0.035) - right.width // 2
    img.alpha_composite(left, (lx, cy - left.height // 2))
    img.alpha_composite(right, (rx, cy - right.height // 2))
    return img


def main():
    icon = make_icon(1024)

    # 保存源文件，方便以后修改
    icon_dir = os.path.join(ROOT, "assets", "icon")
    os.makedirs(icon_dir, exist_ok=True)
    icon.save(os.path.join(icon_dir, "app_icon.png"))

    # Windows 图标
    win_ico = os.path.join(ROOT, "windows", "runner", "resources", "app_icon.ico")
    icon.save(win_ico, format="ICO", sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
    print("Windows icon ->", win_ico)

    # Android 传统启动图标
    res = os.path.join(ROOT, "android", "app", "src", "main", "res")
    sizes = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
    for density, px in sizes.items():
        out_dir = os.path.join(res, f"mipmap-{density}")
        os.makedirs(out_dir, exist_ok=True)
        resized = icon.resize((px, px), Image.Resampling.LANCZOS)
        out = os.path.join(out_dir, "ic_launcher.png")
        resized.save(out, format="PNG")
        print("Android icon ->", out)


if __name__ == "__main__":
    main()
