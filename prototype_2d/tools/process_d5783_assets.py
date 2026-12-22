"""Process D5.7.8.3 artworks into exact RGBA transparent PNGs with exact pivots and proportions."""

import os
from collections import deque
from PIL import Image


def flood_remove_white_bg(img: Image.Image, thresh: int = 232, soft_band: int = 24) -> Image.Image:
    """Removes exterior white background via border flood-fill while preserving interior whites (towels, fur, waves)."""
    rgba = img.convert("RGBA")
    w, h = rgba.size
    px = rgba.load()

    def is_bg(r: int, g: int, b: int) -> bool:
        return r >= thresh and g >= thresh and b >= thresh and (max(r, g, b) - min(r, g, b)) <= 22

    visited = bytearray(w * h)
    q = deque()
    for x in range(w):
        for y in (0, h - 1):
            r, g, b, _ = px[x, y]
            if is_bg(r, g, b):
                idx = y * w + x
                if not visited[idx]:
                    visited[idx] = 1
                    q.append((x, y))
    for y in range(h):
        for x in (0, w - 1):
            r, g, b, _ = px[x, y]
            if is_bg(r, g, b):
                idx = y * w + x
                if not visited[idx]:
                    visited[idx] = 1
                    q.append((x, y))

    while q:
        cx, cy = q.popleft()
        px[cx, cy] = (0, 0, 0, 0)
        for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
            if 0 <= nx < w and 0 <= ny < h:
                idx = ny * w + nx
                if not visited[idx]:
                    r, g, b, _ = px[nx, ny]
                    if is_bg(r, g, b):
                        visited[idx] = 1
                        q.append((nx, ny))

    # 1-pass soft edge decontamination for crisp anti-aliased outlines (zero white fringe!)
    edge_updates = []
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            if (
                px[x - 1, y][3] == 0
                or px[x + 1, y][3] == 0
                or px[x, y - 1][3] == 0
                or px[x, y + 1][3] == 0
            ):
                lum = (r + g + b) // 3
                if lum >= thresh - soft_band:
                    alpha_new = int(max(0, min(255, (thresh - lum) * 255 / max(1, soft_band))))
                    edge_updates.append((x, y, (int(r * 0.85), int(g * 0.80), int(b * 0.75), alpha_new)))
    for x, y, col in edge_updates:
        px[x, y] = col
    return rgba


def measure_ref_height(ref_path: str) -> int:
    im = Image.open(ref_path).convert("RGBA")
    f0 = im.crop((0, 0, 256, 256))
    bb = f0.getbbox()
    return (bb[3] - bb[1]) if bb else 200


def build_4frame_sheet(raw_path: str, ref_path: str, out_path: str, foot_margin: int = 15) -> None:
    raw = Image.open(raw_path)
    rgba = flood_remove_white_bg(raw, thresh=234, soft_band=26)
    w, h = rgba.size

    # Find horizontal frame columns by non-empty alpha projection
    alpha = rgba.getchannel("A")
    col_has = [any(alpha.getpixel((x, y)) > 20 for y in range(h)) for x in range(w)]
    spans = []
    in_s = False
    s0 = 0
    for x, has in enumerate(col_has):
        if has and not in_s:
            in_s = True
            s0 = x
        elif not has and in_s:
            if x - s0 >= 30:
                spans.append((s0, x))
            in_s = False
    if in_s and w - s0 >= 30:
        spans.append((s0, w))

    # Fallback to equal 4-way split if spans != 4
    if len(spans) != 4:
        step = w / 4.0
        spans = [(int(i * step), int((i + 1) * step)) for i in range(4)]

    target_h = measure_ref_height(ref_path)
    crops = []
    max_ch = 1
    for x0, x1 in spans:
        sub = rgba.crop((x0, 0, x1, h))
        bb = sub.getbbox()
        if bb:
            sub = sub.crop(bb)
        crops.append(sub)
        max_ch = max(max_ch, sub.size[1])

    # Uniform scale across all 4 frames so animation height never jitters!
    scale = min(target_h / float(max_ch), 220.0 / float(max(c.size[0] for c in crops)))
    sheet = Image.new("RGBA", (1024, 256), (0, 0, 0, 0))
    baseline_y = 256 - foot_margin  # 241

    for i, c in enumerate(crops):
        nw = max(1, int(round(c.size[0] * scale)))
        nh = max(1, int(round(c.size[1] * scale)))
        resized = c.resize((nw, nh), Image.Resampling.LANCZOS)
        dx = i * 256 + (256 - nw) // 2
        dy = baseline_y - nh
        sheet.alpha_composite(resized, (dx, max(0, dy)))

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    sheet.save(out_path, "PNG")
    print(f"SAVED {out_path} size={sheet.size} spans={spans} target_h={target_h} scale={scale:.3f}")


def build_tea_brew_counter(raw_path: str, out_path: str) -> None:
    raw = Image.open(raw_path)
    rgba = flood_remove_white_bg(raw, thresh=236, soft_band=24)
    bb = rgba.getbbox()
    cropped = rgba.crop(bb) if bb else rgba
    # Fit nicely into 512x384 with pivot (256, 352) -> bottom rests at y=352
    max_w, max_h = 468, 326
    sc = min(max_w / cropped.size[0], max_h / cropped.size[1])
    nw = int(round(cropped.size[0] * sc))
    nh = int(round(cropped.size[1] * sc))
    resized = cropped.resize((nw, nh), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (512, 384), (0, 0, 0, 0))
    dx = (512 - nw) // 2
    dy = 352 - nh
    canvas.alpha_composite(resized, (dx, max(0, dy)))
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    canvas.save(out_path, "PNG")
    print(f"SAVED {out_path} size={canvas.size} content={resized.size} bottom_y={dy + nh}")


def build_prop_tea_set_served(wagashi_path: str, out_path: str) -> None:
    # Official hand-painted wagashi sweets on ceramic saucer (NO teacup!), 256x256, pivot (128, 224)
    wag = Image.open(wagashi_path).convert("RGBA")
    bb = wag.getbbox()
    cropped = wag.crop(bb) if bb else wag
    max_w, max_h = 204, 172
    sc = min(max_w / cropped.size[0], max_h / cropped.size[1])
    nw = int(round(cropped.size[0] * sc))
    nh = int(round(cropped.size[1] * sc))
    resized = cropped.resize((nw, nh), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    dx = (256 - nw) // 2
    dy = 224 - nh
    canvas.alpha_composite(resized, (dx, max(0, dy)))
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    canvas.save(out_path, "PNG")
    print(f"SAVED {out_path} size={canvas.size} content={resized.size} bottom_y={dy + nh}")


def main() -> None:
    art = r"C:\Users\duong\.gemini\antigravity\brain\9738dbd2-e7f6-49c9-9b52-629a4cb45693"
    repo = r"D:\Project\yumori-2d"
    build_4frame_sheet(
        os.path.join(art, "raw_shiba_eat_back_1797969946115.jpg"),
        os.path.join(repo, r"assets\concept_a\animals\chr_shiba_eat.png"),
        os.path.join(repo, r"assets\concept_a\animals\chr_shiba_eat_back.png"),
        foot_margin=15,
    )
    build_4frame_sheet(
        os.path.join(art, "raw_rabbit_eat_back_1797969955842.jpg"),
        os.path.join(repo, r"assets\concept_a\animals\chr_rabbit_eat.png"),
        os.path.join(repo, r"assets\concept_a\animals\chr_rabbit_eat_back.png"),
        foot_margin=15,
    )
    build_tea_brew_counter(
        os.path.join(art, "raw_tea_brew_counter_1797969941227.jpg"),
        os.path.join(repo, r"assets\concept_a\tea\tea_brew_counter.png"),
    )
    build_prop_tea_set_served(
        os.path.join(repo, r"assets\concept_a\props\prop_tea_wagashi.png"),
        os.path.join(repo, r"assets\concept_a\tea\prop_tea_set_served.png"),
    )


if __name__ == "__main__":
    main()
