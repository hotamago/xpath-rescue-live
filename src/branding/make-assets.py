#!/usr/bin/env python3
"""Sinh toàn bộ asset nhận diện XPath Rescue từ assets/ (logo + hình nền).

Đầu ra (--out):
  wallpaper/xpath-peak.jpg            hình nền desktop
  logo/xpath-logo-{dark,light}.png    logo chữ (nền sáng / nền tối), nét cao
  logo/xpath-mark-{dark,light}.png    biểu tượng chữ X + nét lượn
  icon/xpath-app-<N>.png, xpath.ico   icon ứng dụng (squircle tím)
  icon/xpath-avatar.png               ảnh đại diện người dùng
  plymouth/watermark.png              logo màn hình khởi động
  grub/xpath/*                        theme GRUB (+ font .pf2 do build.sh tạo trước)
  fastfetch/logo.txt                  logo ASCII cho terminal
  preview/grub-preview.png            ảnh mô phỏng menu GRUB để xem nhanh
"""
import argparse
import math
import struct
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

BRAND_PURPLE = (97, 51, 186)      # tím gốc trong logo
LAVENDER = (196, 167, 255)        # tím sáng cho nền tối
PINK = (247, 168, 214)
INK = (37, 37, 37)
WHITE = (255, 255, 255)
SS = 4                            # supersampling khi vẽ


# ----------------------------------------------------------------------------
#  Logo: tách lớp màu rồi phóng to giữ cạnh sắc
# ----------------------------------------------------------------------------
def split_logo(path):
    im = Image.open(path).convert("RGBA")
    w, h = im.size
    dark, purple = Image.new("L", (w, h), 0), Image.new("L", (w, h), 0)
    src, dp, pp = im.load(), dark.load(), purple.load()
    for y in range(h):
        for x in range(w):
            r, g, b, a = src[x, y]
            if a:
                (pp if b - r > 40 else dp)[x, y] = a
    return dark, purple


def smooth_upscale(mask, scale):
    """Phóng to mask đơn sắc: bicubic -> làm mượt -> ngưỡng 50% -> khử răng cưa.
    Kết quả gần như vector hoá với logo phẳng 2 màu."""
    w, h = mask.size
    big = mask.resize((w * scale * SS, h * scale * SS), Image.BICUBIC)
    big = big.filter(ImageFilter.GaussianBlur(radius=scale * SS * 0.4))
    big = big.point(lambda v: 255 if v >= 128 else 0)
    return big.resize((w * scale, h * scale), Image.LANCZOS)


def colorize(masks_colors, size):
    out = Image.new("RGBA", size, (0, 0, 0, 0))
    for mask, color in masks_colors:
        layer = Image.new("RGBA", size, color + (255,))
        layer.putalpha(mask)
        out.alpha_composite(layer)
    return out


def fit(im, box_w, box_h):
    """Co/giãn giữ tỉ lệ để vừa khung."""
    r = min(box_w / im.width, box_h / im.height)
    return im.resize((max(1, round(im.width * r)), max(1, round(im.height * r))), Image.LANCZOS)


def pad_square(im, size, scale=0.9):
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    m = fit(im, int(size * scale), int(size * scale))
    canvas.alpha_composite(m, ((size - m.width) // 2, (size - m.height) // 2))
    return canvas


# ----------------------------------------------------------------------------
#  Hình học
# ----------------------------------------------------------------------------
def squircle_mask(size, margin=0.0, n=5.0):
    S = size * SS
    m = Image.new("L", (S, S), 0)
    r = S / 2 * (1 - margin)
    c = S / 2
    pts = []
    for i in range(1440):
        t = 2 * math.pi * i / 1440
        ct, st = math.cos(t), math.sin(t)
        x = c + r * math.copysign(abs(ct) ** (2 / n), ct)
        y = c + r * math.copysign(abs(st) ** (2 / n), st)
        pts.append((x, y))
    ImageDraw.Draw(m).polygon(pts, fill=255)
    return m.resize((size, size), Image.LANCZOS)


def rounded_rect(size, radius, fill, outline=None, width=1):
    w, h = size
    im = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((0, 0, w * SS - 1, h * SS - 1), radius=radius * SS, fill=fill,
                        outline=outline, width=width * SS if outline else 0)
    return im.resize((w, h), Image.LANCZOS)


def gradient(size, top, bottom, angle_mix=0.35):
    """Gradient chéo nhẹ từ top -> bottom."""
    w, h = size
    g = Image.new("RGB", (w, h))
    px = g.load()
    for y in range(h):
        for x in range(w):
            t = (y / max(h - 1, 1)) * (1 - angle_mix) + (x / max(w - 1, 1)) * angle_mix
            px[x, y] = tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3))
    return g


def nine_slice(img, radius, out_dir, prefix):
    """Cắt ảnh bo góc thành 9 mảnh cho GRUB (prefix_nw.png …)."""
    w, h = img.size
    r = radius
    boxes = {
        "nw": (0, 0, r, r), "n": (r, 0, w - r, r), "ne": (w - r, 0, w, r),
        "w": (0, r, r, h - r), "c": (r, r, w - r, h - r), "e": (w - r, r, w, h - r),
        "sw": (0, h - r, r, h), "s": (r, h - r, w - r, h), "se": (w - r, h - r, w, h),
    }
    for name, box in boxes.items():
        img.crop(box).save(out_dir / f"{prefix}_{name}.png")


# ----------------------------------------------------------------------------
#  Font GRUB (.pf2): đọc tên font thật để ghi vào theme.txt
# ----------------------------------------------------------------------------
def pf2_name(path):
    data = Path(path).read_bytes()
    pos = 0
    while pos + 8 <= len(data):
        tag = data[pos:pos + 4]
        (length,) = struct.unpack(">I", data[pos + 4:pos + 8])
        if tag == b"NAME":
            return data[pos + 8:pos + 8 + length].rstrip(b"\0").decode()
        if tag == b"CHIX":
            break
        pos += 8 + length
    raise ValueError(f"Không đọc được tên font trong {path}")


def glyph_icon(font_path, char, size, color):
    """Vẽ một glyph Nerd Font thành icon vuông; None nếu font không có glyph."""
    font = ImageFont.truetype(str(font_path), int(size * SS * 0.86))
    bbox = font.getbbox(char)
    if not bbox or bbox[2] - bbox[0] <= 0:
        return None
    S = size * SS
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    gw, gh = bbox[2] - bbox[0], bbox[3] - bbox[1]
    d.text(((S - gw) / 2 - bbox[0], (S - gh) / 2 - bbox[1]), char, font=font, fill=color + (255,))
    if im.getbbox() is None:
        return None
    return im.resize((size, size), Image.LANCZOS)


# ----------------------------------------------------------------------------
def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--logo", required=True)
    ap.add_argument("--wallpaper", required=True)
    ap.add_argument("--font-regular", required=True)
    ap.add_argument("--font-medium", required=True)
    ap.add_argument("--font-bold", required=True)
    ap.add_argument("--symbols", required=True, help="Symbols Nerd Font .ttf")
    ap.add_argument("--grub-fonts", required=True, help="thư mục chứa .pf2 (build.sh tạo)")
    ap.add_argument("--name", default="XPath Rescue")
    ap.add_argument("--tagline", default="Rescue & Recovery Toolkit")
    ap.add_argument("--version", default="")
    ap.add_argument("--base", default="")
    ap.add_argument("--out", required=True)
    a = ap.parse_args()

    out = Path(a.out)
    dirs = {k: out / k for k in ("wallpaper", "logo", "icon", "plymouth", "grub/xpath", "grub/xpath/icons",
                                 "fastfetch", "preview")}
    for d in dirs.values():
        d.mkdir(parents=True, exist_ok=True)
    gdir = dirs["grub/xpath"]

    # --- Logo ---------------------------------------------------------------
    dark, purple = split_logo(a.logo)
    scale = 4
    dk, pu = smooth_upscale(dark, scale), smooth_upscale(purple, scale)
    size = dk.size
    logo_dark = colorize([(dk, INK), (pu, BRAND_PURPLE)], size)
    logo_light = colorize([(dk, WHITE), (pu, LAVENDER)], size)
    logo_dark.save(dirs["logo"] / "xpath-logo-dark.png")
    logo_light.save(dirs["logo"] / "xpath-logo-light.png")

    # Biểu tượng = phần chữ X + nét lượn (cột 0..48 của logo gốc), vẽ ở độ phân giải cao
    mark_scale = 16
    src_box = (0, 0, 49, dark.height)
    mdk = smooth_upscale(dark.crop(src_box), mark_scale)
    mpu = smooth_upscale(purple.crop(src_box), mark_scale)
    mk_dark = colorize([(mdk, INK), (mpu, BRAND_PURPLE)], mdk.size)
    mk_light = colorize([(mdk, WHITE), (mpu, LAVENDER)], mdk.size)
    mk_icon = colorize([(mdk, WHITE), (mpu, PINK)], mdk.size)
    pad_square(mk_dark, 256).save(dirs["logo"] / "xpath-mark-dark.png")
    pad_square(mk_light, 256).save(dirs["logo"] / "xpath-mark-light.png")

    # --- Icon ứng dụng (squircle gradient tím) ------------------------------
    def app_icon(px, squircle=True):
        S = 1024
        bg = gradient((S, S), (139, 92, 246), (59, 17, 112)).convert("RGBA")
        glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        ImageDraw.Draw(glow).ellipse((-S * 0.25, -S * 0.35, S * 0.85, S * 0.6), fill=(255, 255, 255, 46))
        bg.alpha_composite(glow.filter(ImageFilter.GaussianBlur(S * 0.08)))
        mark = fit(mk_icon, int(S * 0.62), int(S * 0.62))
        shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        sx, sy = (S - mark.width) // 2, (S - mark.height) // 2
        sh = Image.new("RGBA", mark.size, (20, 0, 40, 150))
        sh.putalpha(mark.getchannel("A").point(lambda v: v * 150 // 255))
        shadow.alpha_composite(sh, (sx, sy + int(S * 0.02)))
        bg.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(S * 0.02)))
        bg.alpha_composite(mark, (sx, sy))
        if squircle:
            bg.putalpha(squircle_mask(S, margin=0.06))
        return bg.resize((px, px), Image.LANCZOS)

    big_icon = app_icon(1024)
    for px in (16, 24, 32, 48, 64, 128, 256, 512):
        big_icon.resize((px, px), Image.LANCZOS).save(dirs["icon"] / f"xpath-app-{px}.png")
    big_icon.save(dirs["icon"] / "xpath.ico", sizes=[(s, s) for s in (16, 24, 32, 48, 64, 128, 256)])
    app_icon(256, squircle=False).save(dirs["icon"] / "xpath-avatar.png")

    # --- Hình nền desktop ---------------------------------------------------
    wp = Image.open(a.wallpaper).convert("RGB")
    wp.save(dirs["wallpaper"] / "xpath-peak.jpg", quality=92, optimize=True, progressive=True)

    # --- Plymouth -------------------------------------------------------------
    fit(logo_light, 340, 120).save(dirs["plymouth"] / "watermark.png")

    # --- GRUB theme -----------------------------------------------------------
    W, H = 1920, 1080
    src_ratio = wp.width / wp.height
    if src_ratio > W / H:
        nw = int(wp.height * W / H)
        crop = wp.crop(((wp.width - nw) // 2, 0, (wp.width - nw) // 2 + nw, wp.height))
    else:
        nh = int(wp.width * H / W)
        top = int((wp.height - nh) * 0.35)
        crop = wp.crop((0, top, wp.width, top + nh))
    bg = crop.resize((W, H), Image.LANCZOS).convert("RGBA")
    shade = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sp = shade.load()
    for x in range(W):                       # tối dần phía trái (vùng menu)
        t = max(0.0, 1 - x / (W * 0.55))
        a_ = int(150 * t ** 1.4)
        for y in range(H):
            sp[x, y] = (14, 6, 28, a_)
    bg.alpha_composite(shade)
    bottom = Image.new("RGBA", (W, H), (0, 0, 0, 0))   # dải tối dưới đáy cho dòng gợi ý
    bd = ImageDraw.Draw(bottom)
    for y in range(H - 140, H):
        bd.line([(0, y), (W, y)], fill=(10, 4, 20, int(170 * ((y - (H - 140)) / 140) ** 1.5)))
    bg.alpha_composite(bottom)
    bg.convert("RGB").save(gdir / "background.jpg", quality=90, subsampling=2, progressive=False)

    card_w, card_h = int(W * 0.26) + 150, int(H * 0.84)   # khớp "26%+150" trong theme.txt
    card = rounded_rect((card_w, card_h), 30, fill=(16, 8, 32, 168), outline=(255, 255, 255, 26), width=2)
    card.save(gdir / "card.png")
    logo_px = fit(logo_light, 300, 80)
    logo_px.save(gdir / "logo.png")

    # Viền 9-slice của mục đang chọn được vẽ TRÀN ra ngoài ô mục đúng bằng cỡ slice,
    # nên slice (8px) phải <= item_spacing để không đè lên dòng kế bên.
    SEL_B = 8
    sel = rounded_rect((SEL_B * 2 + 1, SEL_B * 2 + 1), SEL_B, fill=BRAND_PURPLE + (235,), outline=LAVENDER + (110,), width=1)
    nine_slice(sel, SEL_B, gdir, "select")
    thumb = rounded_rect((7, 21), 3, fill=LAVENDER + (170,))
    nine_slice(thumb, 3, gdir, "scroll_thumb")
    frame = rounded_rect((7, 21), 3, fill=(255, 255, 255, 18))
    nine_slice(frame, 3, gdir, "scroll_frame")

    # Icon menu (glyph Nerd Font, màu sáng)
    icons = {
        "ram": "\U000F035B", "persist": "\U000F0193", "advanced": "", "safe": "\U000F0379",
        "debug": "", "memtest": "\U000F061A", "windows": "", "disk": "",
        "firmware": "", "reboot": "", "shutdown": "",
        "iso": "\U000F01D8", "linux": "",          # cho menu Ventoy
    }
    icon_color = (226, 216, 255)
    for cls, ch in icons.items():
        ic = glyph_icon(a.symbols, ch, 32, icon_color)
        if ic is None:
            ic = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
            ImageDraw.Draw(ic).ellipse((6, 6, 26, 26), outline=icon_color + (255,), width=3)
            print(f"  ! glyph thiếu cho {cls}, dùng hình tròn")
        ic.save(gdir / "icons" / f"{cls}.png")
    pad_square(mk_icon, 32, scale=1.0).save(gdir / "icons" / "xpath.png")

    # Tên font thật trong .pf2
    fonts = {}
    for f in sorted(Path(a.grub_fonts).glob("*.pf2")):
        fonts[f.stem] = pf2_name(f)
    need = ["inter-regular-14", "inter-regular-16", "inter-regular-18", "inter-regular-20", "inter-semibold-20",
            "inter-semibold-22"]
    for k in need:
        if k not in fonts:
            raise SystemExit(f"Thiếu font GRUB {k}.pf2")

    subtitle = " · ".join(x for x in (a.version, a.base) if x)
    theme = f"""# {a.name} — GRUB theme (sinh tự động bởi make-assets.py)
title-text: ""
desktop-image: "background.jpg"
desktop-image-scale-method: "crop"
desktop-color: "#140a24"
terminal-font: "{fonts['inter-regular-16']}"
terminal-left: "6%"
terminal-top: "8%"
terminal-width: "88%"
terminal-height: "84%"

+ image {{
    left = 4%+54
    top = 8%+54
    width = {logo_px.width}
    height = {logo_px.height}
    file = "logo.png"
}}

+ label {{
    left = 4%+56
    top = 8%+150
    width = 26%+38
    height = 26
    text = "{a.tagline}"
    font = "{fonts['inter-regular-18']}"
    color = "#d6c8f5"
}}

+ label {{
    left = 4%+56
    top = 8%+178
    width = 26%+38
    height = 22
    text = "{subtitle}"
    font = "{fonts['inter-regular-14']}"
    color = "#9d8cc4"
}}

+ boot_menu {{
    left = 4%+34
    top = 8%+226
    width = 26%+82
    height = 84%-300
    item_font = "{fonts['inter-regular-20']}"
    selected_item_font = "{fonts['inter-semibold-20']}"
    item_color = "#e6defa"
    selected_item_color = "#ffffff"
    item_height = 42
    item_padding = 12
    item_spacing = {SEL_B + 4}
    icon_width = 28
    icon_height = 28
    item_icon_space = 16
    selected_item_pixmap_style = "select_*.png"
    scrollbar = true
    scrollbar_width = 7
    scrollbar_thumb = "scroll_thumb_*.png"
    scrollbar_frame = "scroll_frame_*.png"
}}

+ label {{
    id = "__timeout__"
    left = 4%+56
    top = 92%-58
    width = 26%+38
    height = 24
    text = "Tự khởi động sau %d giây"
    font = "{fonts['inter-regular-16']}"
    color = "#bfaee6"
}}

+ label {{
    left = 32%+180
    top = 100%-46
    width = 66%-200
    height = 24
    align = "right"
    text = "↑ ↓  chọn     Enter  khởi động     E  sửa lệnh     C  dòng lệnh"
    font = "{fonts['inter-regular-16']}"
    color = "#d8cff0"
}}

# Card nền đặt CUỐI: canvas của GRUB vẽ component theo thứ tự ngược (cái khai báo
# đầu tiên nằm trên cùng) -> card khai báo cuối sẽ nằm dưới chữ/menu.
+ image {{
    left = 4%
    top = 8%
    width = 26%+150
    height = 84%
    file = "card.png"
}}
"""
    (gdir / "theme.txt").write_text(theme, encoding="utf-8")

    # --- Logo ASCII cho fastfetch ($1 tím = chữ X, $2 trắng = "Path") -------
    (dirs["fastfetch"] / "logo.txt").write_text(
        "$1██╗  ██╗$2██████╗  █████╗ ████████╗██╗  ██╗\n"
        "$1╚██╗██╔╝$2██╔══██╗██╔══██╗╚══██╔══╝██║  ██║\n"
        "$1 ╚███╔╝ $2██████╔╝███████║   ██║   ███████║\n"
        "$1 ██╔██╗ $2██╔═══╝ ██╔══██║   ██║   ██╔══██║\n"
        "$1██╔╝ ██╗$2██║     ██║  ██║   ██║   ██║  ██║\n"
        "$1╚═╝  ╚═╝$2╚═╝     ╚═╝  ╚═╝   ╚═╝   ╚═╝  ╚═╝\n"
        "$1        $2   Rescue & Recovery Toolkit\n",
        encoding="utf-8")

    # --- Ảnh mô phỏng menu GRUB (chỉ để xem nhanh, không dùng khi boot) --------
    prev = Image.open(gdir / "background.jpg").convert("RGBA")
    cx, cy = int(W * 0.04), int(H * 0.08)
    prev.alpha_composite(card, (cx, cy))
    prev.alpha_composite(logo_px, (cx + 54, cy + 54))
    d = ImageDraw.Draw(prev)
    f18 = ImageFont.truetype(a.font_regular, 18)
    f14 = ImageFont.truetype(a.font_regular, 14)
    f20 = ImageFont.truetype(a.font_regular, 20)
    f20b = ImageFont.truetype(a.font_bold, 20)
    f16 = ImageFont.truetype(a.font_regular, 16)
    d.text((cx + 56, cy + 150), a.tagline, font=f18, fill=(214, 200, 245))
    d.text((cx + 56, cy + 178), subtitle, font=f14, fill=(157, 140, 196))
    items = [("xpath", f"{a.name} (Live)"), ("ram", "Chạy từ RAM (rút USB ra được)"),
             ("persist", "Lưu thay đổi (persistent)"), ("advanced", "Tuỳ chọn nâng cao  ›"),
             ("memtest", "Kiểm tra RAM (Memtest86+)"), ("windows", "Khởi động Windows"),
             ("firmware", "Cài đặt UEFI (BIOS)"), ("reboot", "Khởi động lại"), ("shutdown", "Tắt máy")]
    mx, my, mw = cx + 34, cy + 226, card_w - 68
    sel_full = rounded_rect((mw - 10, 46), 8, fill=BRAND_PURPLE + (220,), outline=LAVENDER + (90,), width=1)
    for i, (cls, text) in enumerate(items):
        y = my + i * 52
        if i == 0:
            prev.alpha_composite(sel_full, (mx, y))
        ic = Image.open(gdir / "icons" / f"{cls}.png").resize((28, 28), Image.LANCZOS)
        prev.alpha_composite(ic, (mx + 12, y + 9))
        d.text((mx + 12 + 28 + 16, y + 11), text, font=f20b if i == 0 else f20,
               fill=(255, 255, 255) if i == 0 else (230, 222, 250))
    d.text((cx + 56, int(H * 0.92) - 58), "Tự khởi động sau 10 giây", font=f16, fill=(191, 174, 230))
    hint = "↑ ↓  chọn     Enter  khởi động     E  sửa lệnh     C  dòng lệnh"
    tw = d.textlength(hint, font=f16)
    d.text((int(W * 0.98) - tw, H - 46), hint, font=f16, fill=(216, 207, 240))
    prev.convert("RGB").save(dirs["preview"] / "grub-preview.png")
    big_icon.resize((256, 256), Image.LANCZOS).save(dirs["preview"] / "app-icon.png")
    print("  ✓ branding OK —", ", ".join(sorted(fonts.values())))


if __name__ == "__main__":
    main()
