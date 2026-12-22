import ast
import re
import sys
from pathlib import Path

from PIL import Image

log = Path(sys.argv[1]).read_text(encoding="utf8")
layers = [0] * (216 * 480)
allarea = inside = transparent = 0
n = shown = casts = 0
for f, pts, cast in re.findall(r"Y576 veg res://(.+?) (\[.+?\]) (\d+)", log):
    xy = ast.literal_eval(pts)
    x1, y1, x2, y2 = (
        round(min(xy[::2]) * 216),
        round(min(xy[1::2]) * 480),
        round(max(xy[::2]) * 216),
        round(max(xy[1::2]) * 480),
    )
    n += 1
    allarea += max(0, x2 - x1) * max(0, y2 - y1)
    if x1 >= 216 or x2 <= 0 or y1 >= 480 or y2 <= 0 or x2 <= x1 or y2 <= y1:
        continue
    shown += 1
    casts += int(cast != "0")
    with Image.open(f) as im:
        a = (
            im.convert("RGBA")
            .getchannel("A")
            .resize((x2 - x1, y2 - y1), Image.Resampling.BILINEAR)
        )
    for y in range(max(0, y1), min(y2, 480)):
        for x in range(max(0, x1), min(x2, 216)):
            inside += 1
            if a.getpixel((x - x1, y - y1)) < 89:
                transparent += 1
            elif cast != "0":
                layers[y * 216 + x] += 1
print(
    n,
    shown,
    casts,
    allarea,
    inside,
    transparent,
    round(1 - inside / allarea, 4),
    round(transparent / inside, 4),
    max(layers),
    sum(i >= 2 for i in layers),
)
