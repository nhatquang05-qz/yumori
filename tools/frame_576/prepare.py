"""Prepare the D5.7.6 diagnostic variants in a fresh external copy of Profile 575."""

import difflib
import re
import sys
from pathlib import Path

if len(sys.argv) != 2:
    raise SystemExit("Usage: py prepare.py <external copy of profiling>")
k = Path(__file__).resolve().parent
s = Path(sys.argv[1]).resolve()
d = s.parent
if not (s / ".yumori-measure-stage").is_file() or any(
    (p / ".git").exists() for p in (s, *s.parents)
):
    raise SystemExit("Require a marked staging directory outside Git")
if s.name != "stage" or not (d / "out").is_dir():
    raise SystemExit("Expected <work>/stage and <work>/out")
if (s / "shaders/master_world/bench576_A.gdshader").exists():
    raise SystemExit("Already prepared")
if not all((s / f).is_file() for f in ("scripts/measure575.gd", "export_presets.cfg")):
    raise SystemExit("Missing D5.7.5 fixture")
src = s


def orig(f):
    return (src / f).read_text(encoding="utf8")


def put(f, x):
    (s / f).write_text(x, encoding="utf8")


if (
    "measure575profile" not in orig("export_presets.cfg")
    or orig("scripts/a2/garden_layout.gd").count("region_set_use_async_iterations(")
    != 2
):
    raise SystemExit("Wrong Profile 575 staging or Garden diff")
put(
    "export_presets.cfg",
    orig("export_presets.cfg")
    .replace("measure575profile", "measure576")
    .replace("Yumori Profile", "Yumori Frame 576"),
)


def patch(f, x, key):
    (d / "out" / ("opt" + key + ".patch")).write_text(
        "".join(
            difflib.unified_diff(
                orig(f).splitlines(True), x.splitlines(True), "a/" + f, "b/" + f
            )
        ),
        encoding="utf8",
        newline="\n",
    )


g = "shaders/master_world/concept_ground.gdshader"
r = g.replace("ground", "stream")
a = orig(g)
b = orig(r)
# Same row-major order and strict tie break. Unroll for mobile drivers.
z = a[a.index("vec3 paving") : a.index("float gap =")]
new = (
    """void visit_stone(vec2 cell, vec2 base, vec2 offset, inout vec2 nearest, inout float age) {
	vec2 seed = stone_seed(base + cell);
	vec2 delta = cell + 0.18 + seed * 0.64 - offset;
	float d = dot(delta, delta);
	age = d < nearest.x ? seed.x : age;
	nearest.y = min(nearest.y, max(nearest.x, d));
	nearest.x = min(nearest.x, d);
}

"""
    + z[: z.index("for (int")]
    + """vec2 base = floor(grid);
	vec2 offset = fract(grid);
"""
    + "".join(
        f"\tvisit_stone(vec2({x}.0, {y}.0), base, offset, nearest, age);\n"
        for y in range(-1, 2)
        for x in range(-1, 2)
    )
    + "\t"
)
opt = a.replace(z, new)
patch(g, opt, "A")
w = (
    b.replace(
        "float radius = min(distance(world_xz,impacts.xy),distance(world_xz,impacts.zw));",
        """// Outside the impact radius both smoothstep factors contribute zero together.
	vec2 da = world_xz - impacts.xy;
	vec2 db = world_xz - impacts.zw;
	float r2 = min(dot(da, da), dot(db, db));
	if (r2 < 1.961) {
		float radius = sqrt(r2);""",
    )
    .replace("\n\tfloat ring", "\n\t\tfloat ring")
    .replace("\n\tfroth += (1.0-smoothstep(0.3", "\n\t\tfroth += (1.0-smoothstep(0.3")
    .replace("*0.78;\n", "*0.78;\n\t}\n")
)
i = w.index("\t\tfloat whirl")
j = w.index("\n\t}", i)
w = (
    w[:i]
    + """		// Ring radius 0.34, width 0.045, perturbation at most 0.045.
		if (dot(eddy, eddy) < 0.186 && speed < 1.0) {
"""
    + "".join("\t" + x + "\n" for x in w[i:j].splitlines())
    + "\t\t}"
    + w[j:]
)
patch(r, w, "E")
v = "shaders/living_artwork/living_vegetation_25d.gdshader"
flags = {
    "F": a.split("void fragment()")[0] + "void fragment(){ALBEDO=vec3(0.4,0.7,0.3);}\n",
    "P": a.replace("paving(village, sand)", "sand"),
    "L": a.replace("if (canopy > 0.002)", "if (false)"),
    "H": a.replace("if (detail_level == 2)", "if (false)"),
    "M": a.replace("texture(light_mask,village/light_extent+0.5)", "vec4(0.0)"),
    "K": a.replace("if (village.x > ledge.x", "if (false && village.x > ledge.x"),
    "C": a[: a.index("vec3 grass =")]
    + "vec3 grass = vec3(0.65);\n\t"
    + a[a.index("vec3 sand =") :],
    "A": opt,
    "E": w,
    "W": b.split("void fragment()")[0]
    + """void fragment(){
	ALBEDO = shallow;
	ALPHA = smoothstep(0.0,0.085,min(UV.x,1.0-UV.x))*0.93;
}
""",
    "V": orig(v)
    .replace("render_mode ", "render_mode unshaded, ")
    .replace("tex.rgb * tint_color", "vec3(0.3,0.6,0.2)"),
}
variants = {}
for m, code in flags.items():
    f = "shaders/master_world/bench576_" + m + ".gdshader"
    put(f, code)
    variants[m] = 'preload("res://' + f + '")'
p = "scripts/measure575.gd"
t = orig(p)
t = (
    t[: t.index("func _touch")]
    + (k / "meter.gd.in")
    .read_text()
    .replace(
        "VARIANTS",
        "{" + ",".join('"' + m + '":' + x for m, x in variants.items()) + "}",
    )
    + "\n"
    + t[t.index("func _process") :]
)
t = (
    t.replace(
        'start=Time.get_ticks_msec()\n\tprint("Y575 water',
        'prepare()\n\tstart=Time.get_ticks_msec()\n\tprint("Y575 water',
    )
    .replace(
        "frames+=1",
        """if zoom_cycle:
		w.camera_rig.zoom_to_size(cam_size*(0.92+0.08*cos(float(Time.get_ticks_msec()-zoom_at)*0.00042)))
	frames+=1""",
    )
    .replace(
        'print("Y575 script',
        """print("Y576 hud ",mode," ",counts," ",times," page=",hud.page," size=",w.camera_rig.camera.size)
		clear_counts()
		print("Y575 script""",
    )
)
put(p, t)
f = "yumori_ui/hud.gd"
h = orig(f)
for i, (fn, args) in enumerate(
    [
        ("schedule_refresh", "structural"),
        ("_flush_refresh", ""),
        ("refresh", "root"),
        ("render", "animate_open"),
        ("_render_canvas", "animate_open"),
    ]
):
    sig = re.search("^func " + fn + r"\(.*$", h, re.MULTILINE)[0]
    guard = "if Probe.freeze_ui: return\n\t" if i == 2 else ""
    h = h.replace(
        sig,
        sig
        + """
	const Probe = preload("res://scripts/measure575.gd")
	"""
        + guard
        + """var tick := Time.get_ticks_usec()
	"""
        + fn
        + "576("
        + args
        + """)
	Probe.counts["""
        + str(i)
        + """] += 1
	Probe.times["""
        + str(i)
        + """] += Time.get_ticks_usec()-tick

"""
        + sig.replace(fn + "(", fn + "576("),
    )
put(f, h)
f = "scripts/managers/scene_manager.gd"
put(
    f,
    orig(f).replace(
        'if OS.has_feature("android") and OS.has_feature("yumori_measure575"):',
        'if (OS.has_feature("android") and OS.has_feature("yumori_measure575")) or OS.get_environment("PC576")=="1":',
    ),
)
