"""Generates prototype_2d/data/facility_interiors.json for all 17 Yumori facilities."""
import json
import math

m = json.load(open("D:/Project/yumori-2d/prototype_2d/data/world_manifest.json", encoding="utf8"))
ex = json.load(open("D:/Project/yumori-2d/prototype_2d/data/d5781_extras.json", encoding="utf8"))
wl = json.load(open("D:/Project/yumori-2d/data/world_layout_a21.json", encoding="utf8"))
K = 0.7071067811865476


def uv(p):
    return ((p[0] - p[2]) * K, (p[0] + p[2]) * K)


def world_from_uv(u, v, y=0.0):
    return [round((u + v) * K, 3), round(y, 3), round((v - u) * K, 3)]


def find_sprites(prefix):
    return [s for s in m["sprites"] if s.get("path", "").startswith(prefix) and "ExpansionPlot" not in s.get("path", "")]


interiors = {}
for bid, finfo in m["facilities"].items():
    fpos = finfo["pos"]
    soak = finfo.get("soak_pos", fpos)
    ftype = finfo.get("type", bid)
    fy = round(fpos[1], 3)
    site = wl.get("sites", {}).get(bid, {})
    sc = site.get("center", list(uv(fpos)))
    loc = site.get("local", {})
    ent_off = loc.get("entry", [0.0, 2.5])
    ent_w = world_from_uv(sc[0] + ent_off[0], sc[1] + ent_off[1], fy)

    rec = {
        "facility_type": ftype,
        "origin": [round(x, 3) for x in fpos],
        "floor_y": fy,
        "has_seats": False,
        "staff_anchor": [round(x, 3) for x in fpos],
        "seats": [],
    }

    if bid == "tea_house":
        # Center customer chabudai comfortably inside pavilion pillars (zero pillar clip!)
        tc_base_u, tc_base_v = uv([22.571, fy, 0.141])
        tc_u, tc_v = tc_base_u - 0.38, tc_base_v + 0.14
        tc = world_from_uv(tc_u, tc_v, fy)
        rec["has_seats"] = True
        rec["table_center"] = tc
        rec["table_half_uv"] = [0.62, 0.40]
        rec["table_surface_y"] = round(fy + 0.48, 3)
        # Bear Tea Server standing clearly visible between brew counter and customer table!
        rec["staff_anchor"] = world_from_uv(tc_u - 0.25, tc_v - 1.15, fy)
        c1 = world_from_uv(tc_u - 0.84, tc_v + 0.14, fy)
        c2 = world_from_uv(tc_u + 0.84, tc_v + 0.14, fy)
        f1 = world_from_uv(tc_u - 0.22, tc_v - 0.04, fy + 0.48)
        f2 = world_from_uv(tc_u + 0.22, tc_v - 0.04, fy + 0.48)
        rec["seats"] = [
            {"seat_id": "tea_house_seat_1", "seat_idx": 0, "kind": "cushion", "world_pos": c1, "surface_height": 0.06, "face_pos": tc, "anim": "drink", "has_baked_food": True, "food_anchor": f1, "depth_layer": "front", "sort_bias_px": 2.0},
            {"seat_id": "tea_house_seat_2", "seat_idx": 1, "kind": "cushion", "world_pos": c2, "surface_height": 0.06, "face_pos": tc, "anim": "drink", "has_baked_food": True, "food_anchor": f2, "depth_layer": "front", "sort_bias_px": 2.0},
        ]

    elif bid == "tea_house_2":
        sps = find_sprites("Buildings/TeaGazebo2_A2/")
        cush = sorted([s for s in sps if "Cushion" in s["name"]], key=lambda x: x["name"])
        tc = [round(fpos[0] + 0.45, 3), fy, round(fpos[2] - 0.45, 3)]
        if len(cush) >= 2:
            tc = [round((cush[0]["pos"][0] + cush[1]["pos"][0]) * 0.5, 3), fy, round((cush[0]["pos"][2] + cush[1]["pos"][2]) * 0.5, 3)]
        tc_u, tc_v = uv(tc)
        rec["has_seats"] = True
        rec["table_center"] = tc
        rec["table_half_uv"] = [0.68, 0.44]
        rec["table_surface_y"] = round(fy + 0.42, 3)
        c1 = world_from_uv(tc_u - 0.98, tc_v + 0.18, fy)
        c2 = world_from_uv(tc_u + 0.98, tc_v + 0.18, fy)
        f1 = world_from_uv(tc_u - 0.24, tc_v - 0.04, fy + 0.42)
        f2 = world_from_uv(tc_u + 0.24, tc_v - 0.04, fy + 0.42)
        rec["seats"] = [
            {"seat_id": "tea_house_2_seat_1", "seat_idx": 0, "kind": "cushion", "world_pos": c1, "surface_height": 0.06, "face_pos": tc, "anim": "drink", "has_baked_food": True, "food_anchor": f1, "depth_layer": "front", "sort_bias_px": 2.0},
            {"seat_id": "tea_house_2_seat_2", "seat_idx": 1, "kind": "cushion", "world_pos": c2, "surface_height": 0.06, "face_pos": tc, "anim": "drink", "has_baked_food": True, "food_anchor": f2, "depth_layer": "front", "sort_bias_px": 2.0},
        ]

    elif bid == "food_stall":
        fs = ex["seating"]["food_stall"]
        ctr = fs["counter_pos"]
        rec["has_seats"] = True
        rec["table_center"] = ctr
        rec["table_half_uv"] = [1.85, 0.40]
        rec["table_surface_y"] = round(fy + 0.52, 3)
        # Cat Ramen Chef centered in the kitchen aisle between prep table & stove (fully visible!)
        fu, fv = uv(fpos)
        rec["staff_anchor"] = world_from_uv(fu - 0.05, fv - 0.45, fy)
        for sd in fs["seats"]:
            sp = sd["seat_pos"]
            rec["seats"].append({
                "seat_id": sd["point_id"], "seat_idx": sd["seat_idx"], "kind": "stool",
                "world_pos": [sp[0], fy, sp[2]], "surface_height": 0.28,
                "face_pos": rec["staff_anchor"], "anim": "eat", "facing_mode": "back",
                "has_baked_food": True, "food_anchor": sd["bowl_pos"],
                "depth_layer": "front", "sort_bias_px": 4.0,
            })

    elif bid == "food_stall_2":
        sps = find_sprites("Buildings/RamenStall2_A2/")
        stools = [s for s in sps if s["tex"].endswith("ramen_stool.png")]
        ctr_sp = [s for s in sps if "ramen_counter_front" in s["name"]]
        ctr = ctr_sp[0]["pos"] if ctr_sp else fpos
        rec["has_seats"] = True
        rec["table_center"] = [round(ctr[0], 3), fy, round(ctr[2], 3)]
        rec["table_half_uv"] = [1.75, 0.38]
        rec["table_surface_y"] = round(fy + 0.52, 3)
        stools.sort(key=lambda s: uv(s["pos"])[0])
        for idx, st in enumerate(stools[:3]):
            sp = st["pos"]
            rec["seats"].append({
                "seat_id": f"food_stall_2_seat_{idx+1}", "seat_idx": idx, "kind": "stool",
                "world_pos": [round(sp[0], 3), fy, round(sp[2], 3)], "surface_height": 0.28,
                "face_pos": rec["staff_anchor"], "anim": "eat", "facing_mode": "back",
                "has_baked_food": True, "depth_layer": "front", "sort_bias_px": 4.0,
            })

    elif bid.startswith("massage_house"):
        node = "MassageHouse_A2" if bid == "massage_house" else "MassageHouse2_A2"
        sps = find_sprites(f"Buildings/{node}/")
        mats = sorted([s for s in sps if "SpaMat_" in s["name"]], key=lambda s: s["name"])
        rec["has_seats"] = True
        for idx, mt in enumerate(mats):
            sp = mt["pos"]
            rec["seats"].append({
                "seat_id": f"{bid}_mat_{idx+1}", "seat_idx": idx, "kind": "mat",
                "world_pos": [round(sp[0], 3), fy, round(sp[2], 3)], "surface_height": 0.08,
                "face_pos": fpos, "anim": "massage", "has_baked_food": False,
                "depth_layer": "front", "sort_bias_px": 2.0,
            })

    elif bid.startswith("guest_house"):
        node = "RyokanInn_A2" if bid == "guest_house" else "RyokanInn2_A2"
        sps = find_sprites(f"Buildings/{node}/")
        futons = sorted([s for s in sps if "InnFuton_" in s["name"]], key=lambda s: s["name"])
        rec["has_seats"] = True
        for idx, ft in enumerate(futons):
            sp = ft["pos"]
            rec["seats"].append({
                "seat_id": f"{bid}_futon_{idx+1}", "seat_idx": idx, "kind": "futon",
                "world_pos": [round(sp[0], 3), fy, round(sp[2], 3)], "surface_height": 0.08,
                "face_pos": fpos, "anim": "sleep", "has_baked_food": False,
                "depth_layer": "front", "sort_bias_px": 2.0,
            })

    elif bid.startswith("main_onsen"):
        rec["has_seats"] = False
        for idx in range(4):
            ang = idx * math.tau / 4.0 + 0.4
            sp = [round(soak[0] + math.cos(ang) * 1.15, 3), fy, round(soak[2] + math.sin(ang) * 0.85, 3)]
            rec["seats"].append({
                "seat_id": f"{bid}_bath_{idx+1}", "seat_idx": idx, "kind": "bath",
                "world_pos": sp, "surface_height": 0.0, "face_pos": soak,
                "anim": "soak", "has_baked_food": False, "depth_layer": "front", "sort_bias_px": 0.0,
            })

    elif bid.startswith("private_bath"):
        rec["has_seats"] = False
        bp = [round(soak[0], 3), round(fy + 1.05, 3), round(soak[2], 3)]
        rec["seats"].append({
            "seat_id": f"{bid}_tub_1", "seat_idx": 0, "kind": "bath",
            "world_pos": bp, "surface_height": 0.0, "face_pos": fpos,
            "anim": "soak", "has_baked_food": False, "depth_layer": "front", "sort_bias_px": 0.0,
        })

    elif bid.startswith("reception"):
        rec["has_seats"] = False
        eu, ev = uv(ent_w)
        for idx, du in enumerate([-0.65, 0.65]):
            sp = world_from_uv(eu + du, ev - 0.15, fy)
            rec["seats"].append({
                "seat_id": f"{bid}_counter_{idx+1}", "seat_idx": idx, "kind": "standing",
                "world_pos": sp, "surface_height": 0.0, "face_pos": fpos,
                "anim": "receive", "has_baked_food": False, "depth_layer": "front", "sort_bias_px": 0.0,
            })

    else:
        rec["has_seats"] = False
        eu, ev = uv(ent_w)
        for idx, du in enumerate([-0.60, 0.60]):
            sp = world_from_uv(eu + du, ev - 0.15, fy)
            rec["seats"].append({
                "seat_id": f"{bid}_browse_{idx+1}", "seat_idx": idx, "kind": "standing",
                "world_pos": sp, "surface_height": 0.0, "face_pos": fpos,
                "anim": "happy", "has_baked_food": False, "depth_layer": "front", "sort_bias_px": 0.0,
            })

    interiors[bid] = rec

out_path = "D:/Project/yumori-2d/prototype_2d/data/facility_interiors.json"
json.dump({"version": 1, "interiors": interiors}, open(out_path, "w", encoding="utf8"), indent=2)
print("Wrote", out_path, "for", len(interiors), "facilities:")
for k, v in sorted(interiors.items()):
    kind = v["seats"][0]["kind"] if v["seats"] else "-"
    print(f"  {k:16s} has_seats={str(v['has_seats']):5s} seats={len(v['seats'])} kind={kind}")
