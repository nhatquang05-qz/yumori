# YUMORI — PHASE A7.1 ASSET INVENTORY

- **Branch:** `dev` (baseline commit `f006b5b`)
- **Asset Directory:** `res://assets/concept_a/animals/`
- **Coverage Matrix:** [COVERAGE.csv](file:///d:/Project/yumori/docs/a7/COVERAGE.csv)
- **Canonical Manifest:** [guest_animation_manifest.json](file:///d:/Project/yumori/data/guest_animation_manifest.json)

## 1. Executive Summary

| Metric | Target | Verified | Status |
|---|---:|---:|---|
| Official Guest Species | 20 | 20 | PASS (100%) |
| Required Animations per Species | 10 | 10 | PASS (100%) |
| Total Guest Sprite Sheets | 200 | 200 | PASS (100%) |
| Total Valid Animation Frames | 800 | 800 | PASS (100%) |
| Missing / Corrupted / Empty Sheets | 0 | 0 | PASS |
| Duplicate Sheet SHA-256 Groups | 0 | 0 | PASS |
| Staff Sprite Sheets in Directory | 8 | 8 | Preserved (separate namespace) |
| Stray / Legacy Files in Directory | 0 | 0 | Clean |
| `chr_capybara_happy.png` Version | A1.1–A1.3-v2 | Verified (`7a8da570...`) | PASS (clean 2 arms + 2 legs) |

## 2. Standard Asset Specification

- **Naming Pattern:** `res://assets/concept_a/animals/chr_{species_id}_{animation}.png`
- **Format:** PNG, RGBA 8-bit (`FORMAT_RGBA8`), transparent background (alpha channel verified on all 200/200 sheets).
- **Dimensions:** `1024 × 256` px (`4` horizontal frames × `256 × 256` px each).
- **Required 10 Animations:** `idle`, `walk`, `sit`, `bath`, `eat`, `drink`, `sleep`, `massage`, `receive`, `happy`.

## 3. Complete 20-Species Inventory

| # | `species_id` | Species Label | Display Name | Rarity | Source Phase | Sheets | Frames | Scale | Notes |
|---:|---|---|---|---|---|---:|---:|---:|---|
| 1 | `capybara` | Capybara | Yumori-san | rare | A1 (v2) | 10/10 | 40 | 1.08 | `happy` verified A1.1–A1.3-v2 (`SHA256: 7a8da570...`) |
| 2 | `rabbit` | Rabbit | Usagi | common | A1 | 10/10 | 40 | 0.90 | All 10 actions valid |
| 3 | `otter` | River Otter | Kawa | uncommon | A1 | 10/10 | 40 | 0.96 | All 10 actions valid |
| 4 | `shiba` | Shiba Inu | Hachi | common | A1 | 10/10 | 40 | 0.98 | All 10 actions valid |
| 5 | `cat` | Cat | Mikan | common | A1 | 10/10 | 40 | 0.94 | All 10 actions valid |
| 6 | `bear` | Brown Bear | Kuma | uncommon | A1 | 10/10 | 40 | 1.12 | All 10 actions valid |
| 7 | `tanuki` | Tanuki | Ponta | legendary | A1 | 10/10 | 40 | 0.96 | All 10 actions valid |
| 8 | `hamster` | Hamster | Mochi | common | A2 | 10/10 | 40 | 0.80 | All 10 actions valid |
| 9 | `duck` | Duck | Yuzu | common | A2 | 10/10 | 40 | 0.86 | All 10 actions valid |
| 10 | `squirrel` | Squirrel | Kuri | common | A2 | 10/10 | 40 | 0.84 | All 10 actions valid |
| 11 | `hedgehog` | Hedgehog | Haru | uncommon | A3 | 10/10 | 40 | 0.82 | All 10 actions valid |
| 12 | `fox` | Red Fox | Kitsune | uncommon | A3 | 10/10 | 40 | 0.98 | All 10 actions valid |
| 13 | `red_panda` | Red Panda | Aka | rare | A3 | 10/10 | 40 | 0.94 | All 10 actions valid |
| 14 | `panda` | Giant Panda | Take | rare | A4 | 10/10 | 40 | 1.08 | All 10 actions valid |
| 15 | `koala` | Koala | Nemu | rare | A4 | 10/10 | 40 | 0.92 | All 10 actions valid |
| 16 | `deer` | Sika Deer | Shika | rare | A4 | 10/10 | 40 | 1.06 | `idle` frame 3 recentered + stray speck removed in A7.3 |
| 17 | `penguin` | Penguin | Sora | epic | A5 | 10/10 | 40 | 0.92 | All 10 actions valid |
| 18 | `arctic_fox` | Arctic Fox | Yuki | epic | A5 | 10/10 | 40 | 0.98 | All 10 actions valid |
| 19 | `polar_bear` | Polar Bear | Shiro | epic | A6 | 10/10 | 40 | 1.14 | All 10 actions valid |
| 20 | `lop_rabbit` | Lop-Eared Rabbit | Komugi | epic | A6 | 10/10 | 40 | 0.90 | All 10 actions valid |

## 4. Staff Sheets (Preserved Separately)

8 staff sheets in `assets/concept_a/animals/` remain untouched and outside the guest roster:
- `chr_staff_bear_idle.png`, `chr_staff_bear_serve.png`, `chr_staff_bear_walk.png`
- `chr_staff_cat_cook.png`, `chr_staff_cat_idle.png`, `chr_staff_cat_serve.png`, `chr_staff_cat_walk.png`
- `chr_staff_otter_desk.png`

## 5. External Source Packs Audit

- Confirmed `Yumori-A1.1-A1.3-v2`, `Yumori-A2`, `Yumori-Guests-A2-A3`, `Yumori-Guests-A4`, and `Yumori-Guests-A5-A6` assets were already merged into `assets/concept_a/animals/` prior to `f006b5b`, and economy changes from `Yumori-A2` are already integrated and passing `verify_a2_balance.gd` (`PASS`).
- No older patch or external ZIP was re-applied during A7.
