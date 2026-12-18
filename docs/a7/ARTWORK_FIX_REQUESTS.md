# YUMORI — PHASE A7.2 / A7.3 ARTWORK QA & FIX REQUESTS

## 1. Summary

- **Audited:** All **200 guest sprite sheets / 800 individual frames** (`1024 × 256` RGBA, 4 × `256 × 256`) via automated pixel QA (`a7_audit_and_contact_sheets.gd`) AND manual visual inspection of 5 generated contact sheets ([cs_01](file:///d:/Project/yumori/docs/a7/screenshots/contact_sheets/cs_01_sp01_05.png), [cs_02](file:///d:/Project/yumori/docs/a7/screenshots/contact_sheets/cs_02_sp06_10.png), [cs_03](file:///d:/Project/yumori/docs/a7/screenshots/contact_sheets/cs_03_sp11_15.png), [cs_04](file:///d:/Project/yumori/docs/a7/screenshots/contact_sheets/cs_04_sp16_20.png), [cs_05](file:///d:/Project/yumori/docs/a7/screenshots/contact_sheets/cs_05_high_risk_focus.png)).
- **Blocking / Critical / High Anatomy or Format Defects:** **0**
- **Safe Technical Fixes Applied in A7.3:** **1** (`chr_deer_idle.png` frame 3 — verified fixed and re-imported).
- **Optional Low-Severity Artist Polish Notes for Future Pass:** **2** (non-blocking; zero gameplay or visual rejection impact).

## 2. Technical Fix Completed in A7.3 (Resolved)

| Asset | Defect Found | Severity | Action Taken in A7.3 | Post-Fix Verification |
|---|---|---|---|---|
| `assets/concept_a/animals/chr_deer_idle.png` (Frame 3) | Horizontal drift `+28.4 px` relative to frames 0–2 (`cx = 157.9` vs `129.5`) PLUS a disconnected `146 px` floating brown paint speck in upper-left of frame 3 (`x < 50, y < 110`). | MEDIUM (Technical) | Cleaned 146 disconnected stray speck pixels and recentered frame 3 by `dx = -28 px` to match frames 0–2 (`cx_span` reduced from `28.4 px` to `1.1 px`). Re-imported cleanly via Godot 4. | Visually inspected fixed PNG + re-ran pixel QA → `flagged = 0`, `status = VALID`. |

## 3. Verified Non-Defects (Explicit Checks)

- **`chr_capybara_happy.png`:** Verified exact SHA-256 `7a8da57017b1b1d228589ebea3b5da36ee527b9a25e34697e92fece2beef6a36` (approved A1.1–A1.3-v2). Visually confirmed clean 2 arms + 2 legs (legacy 3-legged asset is NOT present).
- **High-risk tails / ears / silhouettes (`fox`, `arctic_fox`, `squirrel`, `red_panda`, `rabbit`, `lop_rabbit`, `deer`, `penguin`, `duck`):** Inspected at close zoom in `cs_05_high_risk_focus.png`. Zero tail/ear clipping at frame borders, clean alpha fringes, consistent Concept A2 warm brown watercolor linework.

## 4. Optional Artist Polish Notes (Non-Blocking — For Future ChatGPT Art Pass Only)

| ID | Species / Sheet | Frame | Severity | Observation | Suggested Artist Action (Optional) |
|---|---|---|---|---|---|
| ART-01 | `chr_deer_idle.png` | Frame 1 | LOW | Very subtle double-ear brush smudge behind the left ear tip (~6 px), barely visible at mobile gameplay zoom. Not an anatomy break, and intentionally NOT painted over by code per A7.3 strict preservation rules. | Clean up left-ear tip linework in frame 1 if touching `deer` artwork in a future pass. |
| ART-02 | `eat` / `drink` sheets (`A1` vs `A2–A6`) | All 4 | INFO (Style consistency note) | Original A1 species (`capybara..tanuki`) draw full ramen bowls/cups in-hand, while A2–A6 species consistently include a compact seated stool/bowl silhouette matched cleanly by `WalkableRamenKitchen3D` hiding the separate tabletop bowl/stool during `eat` and `WalkableTeaPavilion3D` hiding the separate tabletop cup during `drink`. No prop duplication occurs at runtime. | No action required; noted for reference if standardizing future Phase B/C species. |
