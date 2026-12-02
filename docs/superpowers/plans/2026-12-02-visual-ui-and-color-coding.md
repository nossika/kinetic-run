# Visual UI Overhaul And Semantic Color-Coding Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace text-heavy HUD and upgrade cards with `gpt-image` generated icons, a translucent right-side track progress bar, ball-side pushing palm animations, a focused finish header (clear time, finish speed, next track length), and unified green/red/neutral color-coding across all 3D track entities.

**Architecture:** `UiAssets` provides a headless-safe cached texture loader for 12 transparent UI PNG icons/sprites generated via `.agents/skills/gpt-image/scripts/generate.py`. `MaterialLibrary` centralizes semantic color constants (emerald/mint green for positive boosts, coral-to-crimson red for slow zones and obstacles, soft cream/apricot for neutral mixed mechanics) plus a green tailwind barrel texture. `UpgradeEffects` emits clean structured metric fields (`icon_key`, `metric_label`, `value_change_text`, `badge_text`) consumed by clickable `UpgradeDraftPanel` cards, while `GameWorld3D` projects the ball's 3D screen position and radius to `HudOverlay` so `PushPalm` animates on the physical force-application side of the ball.

**Tech Stack:** Godot 4.6.2, GDScript, Jolt Physics 3D, Python 3.12 + OpenAI `gpt-image-2` (`.agents/skills/gpt-image/scripts/generate.py`) + Pillow (`PIL`), `./scripts/test.sh`.

## Global Constraints

- Do not alter physics constants, mass/impulse formulas, `BalanceConfig` length curves (`75.0 * level`), `ROUND_SECONDS` (`30.0`), collision layers, or upgrade math.
- `tests/test_balance_contract.gd` (`_test_bundled_glyphs`) scans every `.gd` file under `res://src` (including comments!) and asserts every CJK character (`U+4E00..U+9FFF`) exists in the subsetted font `assets/fonts/noto_sans_sc_ui.ttf`. Keep all comments in `res://src/**/*.gd` in ASCII English, and only use Chinese characters already supported by `assets/fonts/noto_sans_sc_ui.ttf`.
- Headless test runs (`DisplayServer.get_name() == "headless"`) must never fail or block on texture loading; `UiAssets.load_tex(...)` returns `null` in headless mode just like `MaterialLibrary._load_cached_texture(...)`.
- Pushing RIGHT (`thrust_right` or `thrust_axis > 0.05`) shows `LeftPalm` on the LEFT side of the ball pushing rightward; pushing LEFT (`thrust_left` or `thrust_axis < -0.05`) shows `RightPalm` on the RIGHT side of the ball pushing leftward; pressing both shows both palms; releasing or `respawning` hides both.
- All UI icons and palms must be generated using `.agents/skills/gpt-image/scripts/generate.py` with `--background transparent` (opaque for `barrel_tailwind_green.png`) and cropped/downscaled cleanly into `assets/ui/` and `assets/textures/`.

---

### Task 1: Generate UI Icons, Push Palm, And Green Barrel Texture (`gpt-image`) + `UiAssets` Loader

**Files:**
- Create: `scripts/generate_ui_assets.py`
- Create: `src/ui/ui_assets.gd`
- Create: `assets/ui/palm_push_right.png`
- Create: `assets/ui/icon_timer.png`
- Create: `assets/ui/icon_speed.png`
- Create: `assets/ui/icon_flag_finish.png`
- Create: `assets/ui/icon_track_start.png`
- Create: `assets/ui/icon_ball_marker.png`
- Create: `assets/ui/icon_next_track.png`
- Create: `assets/ui/icon_energy_cell.png`
- Create: `assets/ui/icon_stat_mass.png`
- Create: `assets/ui/icon_stat_boost.png`
- Create: `assets/ui/icon_stat_wave.png`
- Create: `assets/ui/icon_stat_ring.png`
- Create: `assets/textures/barrel_tailwind_green.png`
- Modify: `tests/test_upgrade_ui.gd`

**Interfaces:**
- Consumes: `.agents/skills/gpt-image/scripts/generate.py`
- Produces:
  - `UiAssets.PATHS: Dictionary` mapping `"palm_push_right"`, `"timer"`, `"speed"`, `"flag_finish"`, `"track_start"`, `"ball_marker"`, `"next_track"`, `"energy_cell"`, `"stat_mass"`, `"stat_boost"`, `"stat_wave"`, `"stat_ring"` to `res://assets/ui/*.png`
  - `UiAssets.get_icon(key: String) -> Texture2D` (returns `null` when headless, cached `Texture2D` otherwise)
  - `res://assets/textures/barrel_tailwind_green.png` (`512x512` PNG)

- [ ] **Step 1: Write failing asset manifest test in `tests/test_upgrade_ui.gd`**

At the top of `run()` in `tests/test_upgrade_ui.gd`, add:

```gdscript
	var ui_assets_script: GDScript = load("res://src/ui/ui_assets.gd")
	assert_true(ui_assets_script != null, "UiAssets loader script exists")
	if ui_assets_script != null:
		for key in ["palm_push_right", "timer", "speed", "flag_finish", "track_start", "ball_marker", "next_track", "energy_cell", "stat_mass", "stat_boost", "stat_wave", "stat_ring"]:
			assert_true(ui_assets_script.PATHS.has(key), "UiAssets registers key: " + key)
			var p: String = str(ui_assets_script.PATHS.get(key, ""))
			assert_true(FileAccess.file_exists(p), "Generated UI PNG exists on disk: " + p)
	assert_true(FileAccess.file_exists("res://assets/textures/barrel_tailwind_green.png"), "Generated green tailwind barrel texture exists")
```

- [ ] **Step 2: Run `test_upgrade_ui` to confirm failure**

Run: `./scripts/test.sh --suite=test_upgrade_ui`
Expected: FAIL because `res://src/ui/ui_assets.gd` and the generated PNG files do not exist yet.

- [ ] **Step 3: Create `scripts/generate_ui_assets.py` and generate all 13 assets via `gpt-image`**

Create `scripts/generate_ui_assets.py` that invokes `.agents/skills/gpt-image/scripts/generate.py` (with `concurrent.futures.ThreadPoolExecutor(max_workers=4)` for fast parallel generation), trims transparent margins on UI icons with Pillow (`Image.getbbox()`), centers in a square canvas with clean padding, and resizes with `Image.Resampling.LANCZOS`:

```python
#!/usr/bin/env python3
"""Generate Kinetic Run UI icons, palm sprite, and green barrel texture via gpt-image skill."""

from __future__ import annotations

import concurrent.futures
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
GENERATE_SCRIPT = ROOT / ".agents/skills/gpt-image/scripts/generate.py"
UI_DIR = ROOT / "assets/ui"
TEX_DIR = ROOT / "assets/textures"

STYLE_PREFIX = (
    "Cute tactile 3D clay and warm painted wood toy game UI icon, soft studio lighting, "
    "clean bold silhouette, zero text, zero letters, zero numbers, centered single object, "
    "isolated on completely transparent background: "
)

ASSETS = [
    {
        "out": UI_DIR / "palm_push_right.png",
        "size_px": 256,
        "transparent": True,
        "prompt": (
            STYLE_PREFIX
            + "a soft cream-white gloved cartoon open hand pushing toward the right side, "
            "palm facing right in clean side-three-quarter view with subtle warm breeze arcs "
            "in front of the palm, gentle rounded fingers together, toy-like smooth clay finish."
        ),
    },
    {
        "out": UI_DIR / "icon_timer.png",
        "size_px": 128,
        "transparent": True,
        "prompt": STYLE_PREFIX + "a charming rounded brass-and-cream stopwatch timer icon with a emerald green dial hand.",
    },
    {
        "out": UI_DIR / "icon_speed.png",
        "size_px": 128,
        "transparent": True,
        "prompt": STYLE_PREFIX + "an emerald-green aerodynamic forward chevron comet icon with three crisp motion streaks pointing right.",
    },
    {
        "out": UI_DIR / "icon_flag_finish.png",
        "size_px": 128,
        "transparent": True,
        "prompt": STYLE_PREFIX + "a cute waving black-and-cream checkered racing finish flag on a short warm wooden pole.",
    },
    {
        "out": UI_DIR / "icon_track_start.png",
        "size_px": 128,
        "transparent": True,
        "prompt": STYLE_PREFIX + "a compact emerald-green upward launch pad emblem with a single clean upward triangle arrow.",
    },
    {
        "out": UI_DIR / "icon_ball_marker.png",
        "size_px": 128,
        "transparent": True,
        "prompt": STYLE_PREFIX + "a glossy coral-orange and cream striped toy marble ball icon with a bright highlight.",
    },
    {
        "out": UI_DIR / "icon_next_track.png",
        "size_px": 128,
        "transparent": True,
        "prompt": STYLE_PREFIX + "a miniature curved wooden toy racetrack ribbon stretching forward into perspective with an emerald arrow tip.",
    },
    {
        "out": UI_DIR / "icon_energy_cell.png",
        "size_px": 128,
        "transparent": True,
        "prompt": STYLE_PREFIX + "a plump glowing amber-gold lightning bolt icon with smooth rounded toy bevels.",
    },
    {
        "out": UI_DIR / "icon_stat_mass.png",
        "size_px": 128,
        "transparent": True,
        "prompt": STYLE_PREFIX + "a cute rounded bronze-and-iron calibration weight bell icon with a top ring handle, no text.",
    },
    {
        "out": UI_DIR / "icon_stat_boost.png",
        "size_px": 128,
        "transparent": True,
        "prompt": STYLE_PREFIX + "a cute mint-and-emerald toy rocket thruster nozzle firing a bright stylized flame jet.",
    },
    {
        "out": UI_DIR / "icon_stat_wave.png",
        "size_px": 128,
        "transparent": True,
        "prompt": STYLE_PREFIX + "concentric glowing teal-and-amber shockwave ripples expanding outward around a tiny central sphere.",
    },
    {
        "out": UI_DIR / "icon_stat_ring.png",
        "size_px": 128,
        "transparent": True,
        "prompt": STYLE_PREFIX + "a bright emerald-green glowing torus bonus ring tilted at a dynamic angle with two tiny sparkle stars.",
    },
    {
        "out": TEX_DIR / "barrel_tailwind_green.png",
        "size_px": 512,
        "transparent": False,
        "prompt": (
            "Seamless flat cylindrical wrap texture for a cute storybook 3D toy boost barrel: "
            "vibrant emerald-and-mint green painted metal bands with clean cream-white upward chevron "
            "boost arrows around the middle, subtle matte clay-paint brush texture, zero text, "
            "zero letters, zero numbers, evenly lit flat albedo texture."
        ),
    },
]


def postprocess(raw_path: Path, out_path: Path, target_px: int, transparent: bool) -> None:
    out_path.parent.mkdir(parents=True, exist_ok=True)
    with Image.open(raw_path) as im:
        if transparent:
            rgba = im.convert("RGBA")
            alpha = rgba.getchannel("A")
            mask = alpha.point(lambda a: 255 if a > 16 else 0)
            bbox = mask.getbbox()
            if bbox:
                rgba = rgba.crop(bbox)
            w, h = rgba.size
            side = max(w, h)
            pad = int(side * 0.08)
            canvas_side = side + pad * 2
            square = Image.new("RGBA", (canvas_side, canvas_side), (0, 0, 0, 0))
            square.paste(rgba, ((canvas_side - w) // 2, (canvas_side - h) // 2), rgba)
            resized = square.resize((target_px, target_px), Image.Resampling.LANCZOS)
            resized.save(out_path, format="PNG", optimize=True)
        else:
            rgb = im.convert("RGB")
            resized = rgb.resize((target_px, target_px), Image.Resampling.LANCZOS)
            resized.save(out_path, format="PNG", optimize=True)


def generate_one(item: dict) -> str:
    out_path: Path = item["out"]
    if out_path.exists() and out_path.stat().st_size > 512:
        return f"SKIP (exists): {out_path.relative_to(ROOT)}"
    with tempfile.TemporaryDirectory(prefix="gpt_img_") as tmp:
        cmd = [
            sys.executable,
            str(GENERATE_SCRIPT),
            "--prompt",
            item["prompt"],
            "--size",
            "1024x1024",
            "--quality",
            "medium",
            "--format",
            "png",
            "--output-dir",
            tmp,
        ]
        if item["transparent"]:
            cmd.extend(["--background", "transparent"])
        proc = subprocess.run(cmd, cwd=str(ROOT), capture_output=True, text=True, check=True)
        match = re.search(r"Image 1:\s+(\S+)\s+\(saved\)", proc.stdout)
        if not match:
            pngs = list(Path(tmp).glob("*.png"))
            if not pngs:
                raise RuntimeError(f"No output PNG for {out_path.name}: {proc.stdout}\n{proc.stderr}")
            raw_file = pngs[0]
        else:
            raw_file = Path(match.group(1))
        postprocess(raw_file, out_path, item["size_px"], item["transparent"])
    return f"OK: {out_path.relative_to(ROOT)}"


def main() -> int:
    with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
        futures = [pool.submit(generate_one, item) for item in ASSETS]
        for fut in concurrent.futures.as_completed(futures):
            print(fut.result(), flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
```

Create `src/ui/ui_assets.gd`:

```gdscript
class_name UiAssets
extends RefCounted

const PATHS: Dictionary = {
	"palm_push_right": "res://assets/ui/palm_push_right.png",
	"timer": "res://assets/ui/icon_timer.png",
	"speed": "res://assets/ui/icon_speed.png",
	"flag_finish": "res://assets/ui/icon_flag_finish.png",
	"track_start": "res://assets/ui/icon_track_start.png",
	"ball_marker": "res://assets/ui/icon_ball_marker.png",
	"next_track": "res://assets/ui/icon_next_track.png",
	"energy_cell": "res://assets/ui/icon_energy_cell.png",
	"stat_mass": "res://assets/ui/icon_stat_mass.png",
	"stat_boost": "res://assets/ui/icon_stat_boost.png",
	"stat_wave": "res://assets/ui/icon_stat_wave.png",
	"stat_ring": "res://assets/ui/icon_stat_ring.png",
}

static var _cache: Dictionary = {}


static func is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


static func get_icon(key: String) -> Texture2D:
	if is_headless() or not PATHS.has(key):
		return null
	if _cache.has(key):
		return _cache[key] as Texture2D
	var tex := load(str(PATHS[key])) as Texture2D
	_cache[key] = tex
	return tex
```

Run `python3 scripts/generate_ui_assets.py` to generate all 13 images and inspect several generated PNGs visually with `Read` to verify transparent backgrounds and zero text artifacts.

- [ ] **Step 4: Run `test_upgrade_ui` and `test_balance_contract`**

Run:

```sh
./scripts/test.sh --suite=test_upgrade_ui --suite=test_balance_contract
```

Expected: PASS (Godot `--import` imports all new PNGs cleanly and assertions pass).

- [ ] **Step 5: Commit**

```bash
git add scripts/generate_ui_assets.py src/ui/ui_assets.gd assets/ui/*.png assets/ui/*.import assets/textures/barrel_tailwind_green.png assets/textures/barrel_tailwind_green.png.import tests/test_upgrade_ui.gd
git commit -m "feat(ui): generate transparent UI icons, palm sprite, and green barrel art"
```

---

### Task 2: Track Entities Semantic Color System (Green Positive / Red Negative / Neutral Mixed)

**Files:**
- Modify: `src/core/material_library.gd`
- Modify: `src/track/entities/boost_pad.gd`
- Modify: `src/track/entities/aerial_bonus_ring.gd`
- Modify: `src/track/entities/spring_pad.gd`
- Modify: `src/track/entities/explosive_barrel.gd`
- Modify: `src/track/entities/wind_zone.gd`
- Modify: `src/track/entities/slime_zone.gd`
- Modify: `src/track/entities/bouncer_slime.gd`
- Modify: `src/track/entities/crate_obstacle.gd`
- Modify: `src/track/entities/wooden_pin.gd`
- Modify: `src/track/entities/aerial_blocker.gd`
- Modify: `src/track/entities/shield_brute.gd`
- Modify: `src/track/entities/pinball_bumper.gd`
- Modify: `tests/test_entities.gd`

**Interfaces:**
- Consumes: `res://assets/textures/barrel_tailwind_green.png`
- Produces:
  - `MaterialLibrary.TEX_BARREL_TAILWIND_GREEN`
  - `MaterialLibrary.COLOR_POS_BOOST_PAD`, `COLOR_POS_RING`, `COLOR_POS_TRAIL_RING`, `COLOR_POS_SPRING`, `COLOR_POS_BARREL`, `COLOR_POS_WIND`
  - `MaterialLibrary.COLOR_NEG_SLIME_ZONE`, `COLOR_NEG_BOUNCER_OUTER`, `COLOR_NEG_BOUNCER_CORE`, `COLOR_NEG_CRATE_LIGHT`, `COLOR_NEG_CRATE_HEAVY`, `COLOR_NEG_PIN_BODY`, `COLOR_NEG_PIN_STRIPE`, `COLOR_NEG_BALLOON`, `COLOR_NEG_MAG_IRON`, `COLOR_NEG_BRUTE_IRON`, `COLOR_NEG_WIND`
  - `MaterialLibrary.COLOR_NEUTRAL_BUMPER`, `COLOR_NEUTRAL_CROSSWIND`

- [ ] **Step 1: Add failing semantic color assertions to `tests/test_entities.gd`**

Add `_test_semantic_color_coding()` in `tests/test_entities.gd` and call it from `run()`:

```gdscript
func _test_semantic_color_coding() -> void:
	var mat_script: GDScript = load("res://src/core/material_library.gd")
	var factory_script: GDScript = load("res://src/track/entities/track_entity_factory.gd")
	assert_true(mat_script != null and factory_script != null, "MaterialLibrary and factory exist")
	if mat_script == null or factory_script == null:
		return

	# Positive green palette checks (green dominates red)
	for pos_col in [
		mat_script.COLOR_POS_BOOST_PAD,
		mat_script.COLOR_POS_RING,
		mat_script.COLOR_POS_TRAIL_RING,
		mat_script.COLOR_POS_SPRING,
		mat_script.COLOR_POS_BARREL,
	]:
		assert_gt(pos_col.g, pos_col.r + 0.20, "Positive item color is distinctly green: " + str(pos_col))

	# Negative red palette checks (red dominates green)
	for neg_col in [
		mat_script.COLOR_NEG_SLIME_ZONE,
		mat_script.COLOR_NEG_BOUNCER_OUTER,
		mat_script.COLOR_NEG_CRATE_LIGHT,
		mat_script.COLOR_NEG_CRATE_HEAVY,
		mat_script.COLOR_NEG_PIN_BODY,
		mat_script.COLOR_NEG_BALLOON,
		mat_script.COLOR_NEG_MAG_IRON,
		mat_script.COLOR_NEG_BRUTE_IRON,
	]:
		assert_gt(neg_col.r, neg_col.g + 0.20, "Negative hazard/obstacle color is distinctly red: " + str(neg_col))

	var tw_wind = factory_script.create_wind_zone(Vector3.ZERO, Vector3(6, 4, 12), "tailwind")
	var hw_wind = factory_script.create_wind_zone(Vector3.ZERO, Vector3(6, 4, 12), "headwind")
	var cw_wind = factory_script.create_wind_zone(Vector3.ZERO, Vector3(6, 4, 12), "cross_right")
	assert_gt(tw_wind.wind_tint.g, tw_wind.wind_tint.r + 0.20, "Tailwind tint is green")
	assert_gt(hw_wind.wind_tint.r, hw_wind.wind_tint.g + 0.20, "Headwind tint is red")
	assert_lt(absf(cw_wind.wind_tint.r - cw_wind.wind_tint.g), 0.16, "Crosswind tint stays warm neutral")
	tw_wind.free()
	hw_wind.free()
	cw_wind.free()
```

- [ ] **Step 2: Run `test_entities` to confirm failure**

Run: `./scripts/test.sh --suite=test_entities`
Expected: FAIL because `COLOR_POS_BOOST_PAD` and the other semantic color constants are not defined yet.

- [ ] **Step 3: Implement unified semantic palette in `MaterialLibrary` and all track entities**

In `src/core/material_library.gd`:
1. Add texture constant and semantic color constants:
```gdscript
const TEX_BARREL_TAILWIND_GREEN: String = "res://assets/textures/barrel_tailwind_green.png"

const COLOR_POS_BOOST_PAD := Color(0.14, 0.80, 0.44)
const COLOR_POS_RING := Color(0.18, 0.84, 0.48)
const COLOR_POS_TRAIL_RING := Color(0.46, 0.92, 0.74)
const COLOR_POS_SPRING := Color(0.20, 0.82, 0.50)
const COLOR_POS_BARREL := Color(0.18, 0.78, 0.46)
const COLOR_POS_WIND := Color(0.42, 0.88, 0.66, 0.42)

const COLOR_NEG_SLIME_ZONE := Color(0.84, 0.20, 0.26, 0.74)
const COLOR_NEG_BOUNCER_OUTER := Color(0.88, 0.24, 0.26)
const COLOR_NEG_BOUNCER_CORE := Color(0.98, 0.42, 0.40)
const COLOR_NEG_CRATE_LIGHT := Color(0.94, 0.44, 0.38)
const COLOR_NEG_CRATE_HEAVY := Color(0.70, 0.18, 0.16)
const COLOR_NEG_PIN_BODY := Color(0.96, 0.56, 0.50)
const COLOR_NEG_PIN_STRIPE := Color(0.80, 0.14, 0.14)
const COLOR_NEG_BALLOON := Color(0.92, 0.30, 0.28)
const COLOR_NEG_MAG_IRON := Color(0.56, 0.20, 0.20)
const COLOR_NEG_BRUTE_IRON := Color(0.48, 0.16, 0.16)
const COLOR_NEG_WIND := Color(0.92, 0.32, 0.28, 0.40)

const COLOR_NEUTRAL_BUMPER := Color(0.94, 0.78, 0.42)
const COLOR_NEUTRAL_CROSSWIND := Color(0.94, 0.90, 0.78, 0.36)
```
2. Update `make_wood_crate_material(is_heavy: bool)` so both light and heavy crates use `TEX_CRATE_BALSA_WOOD` tinted with `COLOR_NEG_CRATE_HEAVY` (heavy) and `COLOR_NEG_CRATE_LIGHT` (light) instead of painted blue.
3. Update `make_cast_iron_material(tint)` lower RGB clamp to `0.18` so crimson iron tints stay distinctly red:
```gdscript
		mat.albedo_color = Color(
			clampf(tint.r * 1.85, 0.18, 1.15),
			clampf(tint.g * 1.85, 0.18, 1.15),
			clampf(tint.b * 1.85, 0.18, 1.25),
			tint.a
		)
```
4. Update `make_retro_barrel_material()` to load `TEX_BARREL_TAILWIND_GREEN` with `Color(0.96, 1.0, 0.97)` when texture is present and fallback `COLOR_POS_BARREL` when null.
5. Update `make_jelly_outer_material(color: Color)` so its outline derives from `color` rather than hardcoded green:
```gdscript
	var dark := color.darkened(0.62)
	dark.a = 1.0
	mat.next_pass = make_toon_outline_material(0.032, dark)
```

Update each entity script to reference `MaterialLibrary` semantic constants:
- `boost_pad.gd`: `MaterialLibrary.COLOR_POS_BOOST_PAD`
- `aerial_bonus_ring.gd`: outer torus uses `MaterialLibrary.COLOR_POS_TRAIL_RING if source_kind == Source.TRAIL else MaterialLibrary.COLOR_POS_RING`; inner acrylic uses `Color(0.52, 0.94, 0.72, 0.88)`
- `spring_pad.gd`: top pad uses `MaterialLibrary.COLOR_POS_SPRING`
- `explosive_barrel.gd`: weight label ink `Color(0.12, 0.34, 0.20)` when intact
- `wind_zone.gd`: `tailwind`/`updraft` -> `MaterialLibrary.COLOR_POS_WIND`; `headwind`/`high_downdraft_left`/`high_downdraft_right` -> `MaterialLibrary.COLOR_NEG_WIND`; `cross_left`/`cross_right`/default -> `MaterialLibrary.COLOR_NEUTRAL_CROSSWIND`
- `slime_zone.gd`: `MaterialLibrary.COLOR_NEG_SLIME_ZONE`
- `bouncer_slime.gd`: outer `MaterialLibrary.COLOR_NEG_BOUNCER_OUTER`, core `MaterialLibrary.COLOR_NEG_BOUNCER_CORE`, weight label ink `Color(0.99, 0.95, 0.92)`
- `crate_obstacle.gd`: heavy trim band `Color(0.44, 0.14, 0.13)`
- `wooden_pin.gd`: body `MaterialLibrary.COLOR_NEG_PIN_BODY`, stripe `MaterialLibrary.COLOR_NEG_PIN_STRIPE`
- `aerial_blocker.gd`: `soft_balloon` `MaterialLibrary.COLOR_NEG_BALLOON` + knot `Color(0.78, 0.20, 0.18)`; `mag_iron` `MaterialLibrary.COLOR_NEG_MAG_IRON` + magnetic ring `Color(0.92, 0.36, 0.34, 0.76)`
- `shield_brute.gd`: body `MaterialLibrary.COLOR_NEG_BRUTE_IRON` + grip `Color(0.86, 0.34, 0.30)`
- `pinball_bumper.gd`: bounce ring `MaterialLibrary.COLOR_NEUTRAL_BUMPER`

- [ ] **Step 4: Run `test_entities` and `test_balance_contract`**

Run:

```sh
./scripts/test.sh --suite=test_entities --suite=test_balance_contract
```

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add src/core/material_library.gd src/track/entities/*.gd tests/test_entities.gd
git commit -m "feat(track): unify entity colors into green positive, red negative, and warm neutral"
```

---

### Task 3: Icon-First Finish Header And Minimal Clickable Upgrade Cards

**Files:**
- Modify: `src/upgrades/upgrade_effects.gd`
- Modify: `src/ui/upgrade_draft_panel.gd`
- Modify: `tests/test_upgrade_ui.gd`

**Interfaces:**
- Consumes: `UiAssets.get_icon(key: String) -> Texture2D`
- Produces:
  - `UpgradeEffects.preview(...)` dictionary additionally exposes:
    - `icon_key: String` (`"stat_mass" | "stat_boost" | "stat_wave" | "stat_ring"`)
    - `metric_label: String` (concise attribute/effect name using bundled glyphs)
    - `value_change_text: String` (clean `before → after unit`, e.g. `"1.50 → 1.32 kg"`, `"4.00 → 8.00 m/s"`)
    - `badge_text: String` (`"+100%"`, `"-12%"`, `"NEW"`)
  - `UpgradeDraftPanel.show_choices(cleared_level: int, previews: Array[Dictionary], next_length_m: float, report: Dictionary) -> void` renders icon-first finish header (`elapsed_s`, `finish_speed_mps`, and `→ next_length_m`) and clickable stat-focused cards without default prose clutter

- [ ] **Step 1: Update `tests/test_upgrade_ui.gd` draft header and card assertions**

In `tests/test_upgrade_ui.gd`, update the `UpgradeDraftPanel` section so it asserts the new spec:

```gdscript
		panel.call("show_choices", 5, previews, 225.0, {"elapsed_s": 8.2, "finish_speed_mps": 14.6, "remaining_s": 6.0, "falls": 1})
		var visible_text := _visible_text(panel)
		assert_true(visible_text.contains("1.50") and visible_text.contains("1.32"), "Visible default card displays actual before/after stats")
		assert_true(visible_text.contains("4.00") and visible_text.contains("8.00"), "Visible default card displays repeatable before/after values")
		assert_true(visible_text.contains("+100%"), "Visible default card renders repeatable relative badge")
		assert_true(visible_text.contains("NEW"), "Visible default card renders NEW badge on Rank-0 unlock")
		assert_true(visible_text.contains("8.20 s") and visible_text.contains("14.6 m/s"), "Visible header shows clear time and finish speed")
		assert_true(visible_text.contains("225 m"), "Visible header briefly shows next level length")
		assert_false(visible_text.contains("坠落"), "Visible header omits fall count")
		assert_false(visible_text.contains("通关耗时"), "Visible header uses icons instead of verbose text prefix")
		assert_false(visible_text.contains("示例 ·"), "Default card omits verbose example prefix")
		assert_false(visible_text.contains("变化："), "Default card omits verbose relative prefix")
		assert_false(visible_text.contains(preview.short_cost), "Default card omits tradeoff prose")
		assert_false(visible_text.contains("额外自推合计最多45m/s/步"), "Default card hides F1 protection details")
		assert_false(visible_text.contains("当前路线有对应机会"), "Default card hides F1 opportunity line")
```

Also add a direct card-click test verifying `gui_input` with `InputEventMouseButton` (`MOUSE_BUTTON_LEFT`, `pressed = true`) emits `upgrade_chosen` with the clicked index.

- [ ] **Step 2: Run `test_upgrade_ui` to confirm failure**

Run: `./scripts/test.sh --suite=test_upgrade_ui`
Expected: FAIL because `UpgradeDraftPanel` still omits `225 m`, still prints `"通关耗时"`, `"变化："`, and `short_cost`.

- [ ] **Step 3: Implement structured card fields in `UpgradeEffects` and icon-first `UpgradeDraftPanel`**

In `src/upgrades/upgrade_effects.gd`, add helper methods using ONLY glyphs already present in `noto_sans_sc_ui.ttf`:

```gdscript
static func icon_key_for(def: UpgradeDefinition) -> String:
	if def.id in ["ballast", "light_shell", "heavy_fall"]:
		return "stat_mass"
	if def.id in ["landing_wave", "impact_wave", "wave_lens", "elastic_skin", "wide_shell"]:
		return "stat_wave"
	if def.id in ["ring_bloom", "ring_trail", "air_steering", "loss_cell"]:
		return "stat_ring"
	return "stat_boost"


static func _clean_metric_and_value(def: UpgradeDefinition, before: BuildState, after: BuildState, eligible: bool) -> Dictionary:
	var a := before.get_level(def.id)
	var b := a + int(eligible)
	if not def.stat_key.is_empty():
		var k := def.stat_key
		var v0 := before.stats.get_stat(k)
		var v1 := after.stats.get_stat(k)
		var unit: String = {"mass": " kg", "radius": " m"}.get(k, "")
		var label: String = {"mass": "质量", "radius": "半径", "bounce": "弹性", "linear_damp": "阻尼", "air_gravity_scale": "空中重力", "air_control": "空中侧推"}.get(k, k)
		var cap := "（上限）" if eligible and absf((v1 - v0)) + 0.0001 < absf(def.increment) else ""
		return {"label": label, "value": "%.2f → %.2f%s%s" % [v0, v1, unit, cap]}
	if not def.event_name.is_empty():
		var old_ex := example_for(def, a, before.stats)
		var new_ex := example_for(def, b, after.stats)
		var label_map := {
			"landing_drive": "落地提速",
			"landing_wave": "落地冲量",
			"rebound_drive": "反弹提速",
			"impact_drive": "破障提速",
			"impact_wave": "破障冲量",
		}
		if new_ex.get("kind", "") == "wave":
			return {"label": label_map.get(def.id, def.title), "value": "%.1f → %.1f N·s" % [float(old_ex.get("impulse_ns", 0.0)), float(new_ex.get("impulse_ns", 0.0))]}
		return {"label": label_map.get(def.id, def.title), "value": "%.2f → %.2f m/s" % [float(old_ex.get("delta_v", 0.0)), float(new_ex.get("delta_v", 0.0))]}
	match def.id:
		"loss_cell":
			return {"label": "储能容量", "value": "%.0f → %.0f J" % [60.0 * float(a), 60.0 * float(b)]}
		"external_sail":
			return {"label": "场景借力", "value": "%.0f%% → %.0f%%" % [before.stats.get_stat("external_boost_mult") * 100.0, after.stats.get_stat("external_boost_mult") * 100.0]}
		"wave_lens":
			return {"label": "波范围", "value": "%.0f%% → %.0f%%" % [before.stats.get_stat("shockwave_radius_mult") * 100.0, after.stats.get_stat("shockwave_radius_mult") * 100.0]}
		"ring_bloom":
			return {"label": "额外星环", "value": "%d → %d" % [a, b]}
		"air_ignition":
			var dv0 := minf(BalanceConfig.MAX_STEP_BOOST, BalanceConfig.AIR_IGNITION_DELTA_V * float(a))
			var dv1 := minf(BalanceConfig.MAX_STEP_BOOST, BalanceConfig.AIR_IGNITION_DELTA_V * float(b))
			return {"label": "腾空提速", "value": "%.2f → %.2f m/s" % [dv0, dv1]}
		"ring_trail":
			var tr0 := 0.0 if a <= 0 else minf(BalanceConfig.MAX_STEP_BOOST, AerialBonusRing.RING_BOOST_PER_KG * float(a) * before.stats.get_stat("external_boost_mult"))
			var tr1 := minf(BalanceConfig.MAX_STEP_BOOST, AerialBonusRing.RING_BOOST_PER_KG * float(b) * after.stats.get_stat("external_boost_mult"))
			return {"label": "追击推进", "value": "%.2f → %.2f m/s" % [tr0, tr1]}
	return {"label": def.title, "value": "Lv.%d → Lv.%d" % [a, b]}
```

Include `"icon_key"`, `"metric_label"`, `"value_change_text"`, and `"badge_text"` (`"NEW"` when `relative_text == "新增"` else `relative_text`) in the dictionary returned by `UpgradeEffects.preview(...)` (keeping `relative_text == "新增"` intact for existing logic assertions).

Refactor `src/ui/upgrade_draft_panel.gd`:
- Header (`PanelContainer`): centered `HBoxContainer` with:
  - `[icon_timer 28x28] + Label("%.2f s" % elapsed_s, 28)`
  - `[icon_speed 28x28] + Label("%.1f m/s" % finish_speed_mps, 28, SAGE_ACCENT)`
  - Next-track pill (`visible = next_length_m > 0.0`): `[icon_next_track 22x22] + Label("→ %.0f m" % next_length_m, 17, INK_MUTED)`
- Each card (`PanelContainer`, `custom_minimum_size = Vector2(336, 268)`, `mouse_filter = MOUSE_FILTER_STOP`, `mouse_default_cursor_shape = CURSOR_POINTING_HAND`):
  - Connects `mouse_entered` to highlight `_selected_idx = idx` and `gui_input` on `MOUSE_BUTTON_LEFT` press to `_confirm(idx)`!
  - Top bar `HBoxContainer`: key tag `[1]`, `TextureRect` (`44x44`, `UiAssets.get_icon(preview.icon_key)`), title `Label` (`24px`), right-aligned `Lv.X → Y` `Label` (`15px`, `INK_MUTED`).
  - Center `VBoxContainer` (`SIZE_EXPAND_FILL`, centered):
    - `metric_label` (`16px`, `INK_MUTED`, centered)
    - `value_change_text` (`26px`, `INK_PRIMARY`, centered)
    - Pill `PanelContainer` (`SAGE_ACCENT` soft mint background) holding `badge_text` (`15px`, `SAGE_ACCENT`, centered)
  - Collapsible `_detail_boxes` (`visible = details_open`, toggled via `F1`) retains full formula/protection lines.
- Footer hint reduced to `"1 / 2 / 3 · 回车选卡  ·  F1 数值详情"`.

- [ ] **Step 4: Run `test_upgrade_ui` and `test_balance_contract`**

Run:

```sh
./scripts/test.sh --suite=test_upgrade_ui --suite=test_balance_contract
```

Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add src/upgrades/upgrade_effects.gd src/ui/upgrade_draft_panel.gd tests/test_upgrade_ui.gd
git commit -m "feat(ui): streamline finish header and upgrade cards around icons and stat deltas"
```

---

### Task 4: Icon-First HUD, Right Translucent Track Bar, Ball-Side Push Palms & Visual Screenshots

**Files:**
- Modify: `src/ui/push_palm.gd`
- Modify: `src/ui/hud_overlay.gd`
- Modify: `src/gameplay/game_world_3d.gd`
- Modify: `tests/test_upgrade_ui.gd`
- Modify: `tests/fixtures/render_upgrade_ui.gd`

**Interfaces:**
- Consumes: `UiAssets.get_icon(...)`, `ChaseCamera3D.unproject_position(world_pos: Vector3) -> Vector2`
- Produces:
  - `PushPalm` (`push_rightward: bool`, `pressing: bool`): renders `palm_push_right.png` (`flip_h = not push_rightward`) with translucent cyclic inward shove (`+10 px`) and subtle squash-and-stretch
  - `HudOverlay.set_ball_screen_anchor(screen_pos: Vector2, screen_radius: float) -> void`
  - `HudOverlay` child nodes `TimeBar`, `TrackBar`, `TrackBallMarker`, `LeftPalm`, `RightPalm`
  - Force-side rule: right thrust activates `LeftPalm` (positioned left of `ball_screen_pos`), left thrust activates `RightPalm` (positioned right of `ball_screen_pos`)

- [ ] **Step 1: Update HUD and force-side palm assertions in `tests/test_upgrade_ui.gd`**

Update the HUD and `GameWorld3D` palm assertions in `tests/test_upgrade_ui.gd`:

```gdscript
		var time_bar: ProgressBar = hud.find_child("TimeBar", true, false)
		var track_bar: ProgressBar = hud.find_child("TrackBar", true, false)
		var track_marker: Control = hud.find_child("TrackBallMarker", true, false)
		var left_palm: Control = hud.find_child("LeftPalm", true, false)
		var right_palm: Control = hud.find_child("RightPalm", true, false)
		assert_true(track_marker != null, "Right track bar includes ball position marker")
		hud.call("set_ball_screen_anchor", Vector2(640.0, 440.0), 42.0)
		run.time_remaining = 30.0
		hud.call("update_from_state", run, build, {"length_m": 500.0}, 0.0, 0.0)
		assert_approx(time_bar.value, 0.0, 0.1, "Full time leaves the time bar empty")
		assert_approx(track_bar.value, 0.0, 0.1, "Start leaves the track bar empty")
		run.time_remaining = 15.0
		# Negative thrust_axis (pushing ball LEFT) -> force comes from RIGHT side -> RightPalm visible!
		hud.call("update_from_state", run, build, {"length_m": 500.0, "speed_mps": 10.0}, 123.0, -1.0)
		assert_approx(time_bar.value, 50.0, 0.1, "Top bar shows elapsed time")
		assert_approx(track_bar.value, 24.6, 0.1, "Right bar shows track progress")
		assert_true(_visible_text(hud).contains("377 m"), "Right bar compactly shows remaining meters")
		assert_false(_visible_text(hud).contains("种子"), "In-race HUD omits seed text clutter")
		assert_false(_visible_text(hud).contains("松手停止"), "In-race HUD omits verbose control instructions")
		assert_true(right_palm.visible, "Pushing ball left shows right-side palm pushing leftward")
		assert_false(left_palm.visible, "Left palm stays hidden during left-only push")
		assert_gt(right_palm.position.x, 640.0, "RightPalm sits to the right of ball center")
		# Positive thrust_axis (pushing ball RIGHT) -> force comes from LEFT side -> LeftPalm visible!
		hud.call("update_from_state", run, build, {"length_m": 500.0}, 250.0, 1.0)
		assert_approx(track_bar.value, 50.0, 0.1, "Halfway track fills halfway from the start")
		assert_true(left_palm.visible, "Pushing ball right shows left-side palm pushing rightward")
		assert_false(right_palm.visible, "Right palm stays hidden during right-only push")
		assert_lt(left_palm.position.x + left_palm.size.x, 640.0, "LeftPalm sits to the left of ball center")
		hud.call("update_from_state", run, build, {"length_m": 500.0, "thrust_left": true, "thrust_right": true}, 250.0, 0.0)
		assert_true(left_palm.visible and right_palm.visible, "Simultaneous left and right thrust displays both palms")
```

Also add single-side `KEY_RIGHT` -> `w_left.visible and not w_right.visible` check in the `GameWorld3D` input test block!

- [ ] **Step 2: Run `test_upgrade_ui` to confirm failure**

Run: `./scripts/test.sh --suite=test_upgrade_ui`
Expected: FAIL because `TrackBallMarker` and `set_ball_screen_anchor` do not exist yet and left/right palm mapping is still inverted.

- [ ] **Step 3: Implement `PushPalm`, `HudOverlay`, `GameWorld3D` projection, and `render_upgrade_ui.gd`**

1. Rewrite `src/ui/push_palm.gd`:
```gdscript
class_name PushPalm
extends Control

var pressing := false
var push_rightward := true
var _phase := 0.0
var _icon_rect: TextureRect = null


func _ready() -> void:
	custom_minimum_size = Vector2(88, 88)
	size = Vector2(88, 88)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	pivot_offset = size * 0.5
	_icon_rect = TextureRect.new()
	_icon_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_rect.texture = UiAssets.get_icon("palm_push_right")
	_icon_rect.flip_h = not push_rightward
	add_child(_icon_rect)
	_sync_pose()


func _process(delta: float) -> void:
	if pressing:
		_phase += delta * 5.6
	else:
		_phase = 0.0
	_sync_pose()
	if _icon_rect != null and _icon_rect.texture == null:
		queue_redraw()


func _sync_pose() -> void:
	if _icon_rect == null:
		return
	_icon_rect.flip_h = not push_rightward
	var wave := 0.5 + 0.5 * sin(_phase * TAU) if pressing else 0.0
	var dir := 1.0 if push_rightward else -1.0
	_icon_rect.position = Vector2(dir * wave * 11.0, 0.0)
	_icon_rect.pivot_offset = size * 0.5
	_icon_rect.scale = Vector2(1.0 - wave * 0.08, 1.0 + wave * 0.06)
	modulate = Color(1.0, 1.0, 1.0, (0.48 + wave * 0.18) if pressing else 0.0)


func _draw() -> void:
	if not pressing or (_icon_rect != null and _icon_rect.texture != null):
		return
	var wave := 0.5 + 0.5 * sin(_phase * TAU)
	var dir := 1.0 if push_rightward else -1.0
	var c := size * 0.5 + Vector2(dir * wave * 8.0, 0.0)
	draw_circle(c, 24.0, Color(0.98, 0.95, 0.88, 0.52))
```

2. Rewrite `src/ui/hud_overlay.gd`:
- Top translucent timer pill (`PanelContainer`, width `340px`):
  - `HBoxContainer` centered: `#%d` level tag (`14px`, `INK_MUTED`) + `TextureRect` (`26x26`, `UiAssets.get_icon("timer")`) + `_timer_label` (`28px`, `"30.00 s"`).
  - `TimeBar` (`ProgressBar`, height `10px`, fill style swaps to `CORAL_ALERT` when `run.time_remaining <= 8.0`).
- Right-side translucent track bar (`PanelContainer`, `offset_left = -76, offset_right = -16, offset_top = -175, offset_bottom = 175`, panel alpha `0.36`):
  - `TextureRect` (`28x28`, `UiAssets.get_icon("flag_finish")`)
  - Track rail `Control` (`custom_minimum_size = Vector2(28, 210)`, `SIZE_EXPAND_FILL`):
    - Centered `TrackBar` (`ProgressBar`, `FILL_BOTTOM_TO_TOP`, width `12px`, full height, translucent rail + emerald green fill)
    - Overlaid `TrackBallMarker` (`TextureRect`, `24x24`, `UiAssets.get_icon("ball_marker")`, positioned at `y = (1.0 - track_ratio) * (rail_h - 24.0)`)
  - `TextureRect` (`24x24`, `UiAssets.get_icon("track_start")`)
  - `_remaining_label` (`13px`, `"%.0f m" % maxf(0.0, length - progress_m)`)
- Bottom-right compact speed & cell pill (`PanelContainer`):
  - Row 1: `TextureRect` (`24x24`, `UiAssets.get_icon("speed")`) + `_speed_label` (`24px`, `"%.1f m/s"`)
  - Row 2 (`_cell_row`, visible only when `owns_cell`): `TextureRect` (`18x18`, `UiAssets.get_icon("energy_cell")`) + `_cell_bar` (`90x10`) + `_cell_label` (`13px`, `"%.1f / %.0f J"`)
- Ball-side palms (`LeftPalm` with `push_rightward = true`, `RightPalm` with `push_rightward = false`):
  - `set_ball_screen_anchor(screen_pos: Vector2, screen_radius: float)` stores `_ball_screen_pos` and `_ball_screen_radius` (`_has_ball_anchor = true`) and repositions both palms around `_ball_screen_pos`:
    - `LeftPalm.position = Vector2(clampf(anchor.x - r - 8.0 - pw, 12.0, maxf(12.0, vp_w - 190.0)), clampf(anchor.y - ph * 0.5, 64.0, maxf(64.0, vp_h - ph - 24.0)))`
    - `RightPalm.position = Vector2(clampf(anchor.x + r + 8.0, 12.0, maxf(12.0, vp_w - 92.0 - pw)), clampf(anchor.y - ph * 0.5, 64.0, maxf(64.0, vp_h - ph - 24.0)))`
  - Force-side activation in `update_thrust_indicators(thrust_axis, left_active, right_active)`:
    - `var show_left_palm := right_active or thrust_axis > 0.05` (pushing ball RIGHT -> palm on LEFT of ball)
    - `var show_right_palm := left_active or thrust_axis < -0.05` (pushing ball LEFT -> palm on RIGHT of ball)

3. In `src/gameplay/game_world_3d.gd` inside `_refresh_hud()`:
- Compute screen anchor when `chase_camera != null and player_ball != null and get_viewport() != null`:
```gdscript
	if chase_camera != null and player_ball != null and get_viewport() != null and get_viewport().get_visible_rect().size.x > 1.0:
		var ball_world := player_ball.global_position
		if not chase_camera.is_position_behind(ball_world):
			var center_2d := chase_camera.unproject_position(ball_world)
			var edge_world := ball_world + chase_camera.global_transform.basis.x.normalized() * player_ball.current_radius
			var radius_px := clampf(center_2d.distance_to(chase_camera.unproject_position(edge_world)), 24.0, 110.0)
			hud_overlay.set_ball_screen_anchor(center_2d, radius_px)
```

4. Extend `tests/fixtures/render_upgrade_ui.gd` to also capture:
- `hud-push-right.png` (showing `LeftPalm` right next to the ball pushing rightward, top timer bar, right translucent track bar with flag/start/ball marker, and green/red track items ahead!)
- `draft-three.png` and `draft-details.png` (showing the new icon-first finish header + minimal upgrade cards)
- `track-colors.png` (a clear 3D showcase shot containing positive green items `BoostPad`, `AerialBonusRing`, `SpringPad`, `ExplosiveBarrel` alongside negative red obstacles `BouncerSlime`, `SlimeZone`, `CrateObstacle`, `WoodenPin`, `ShieldBrute` and neutral `PinballBumper`).

- [ ] **Step 4: Run full test suite and capture visual verification screenshots**

Run:

```sh
./scripts/test.sh
GODOT_BIN="${GODOT_BIN:-/Applications/Godot.app/Contents/MacOS/Godot}" "$GODOT_BIN" --path . -s res://tests/fixtures/render_upgrade_ui.gd
```

Expected: All test suites PASS (`0 failed`), and `build/screenshots/*.png` are rendered cleanly. Inspect every rendered screenshot with `Read` to verify visual layout, transparency, icon legibility, and color coding.

- [ ] **Step 5: Commit**

```bash
git add src/ui/push_palm.gd src/ui/hud_overlay.gd src/gameplay/game_world_3d.gd tests/test_upgrade_ui.gd tests/fixtures/render_upgrade_ui.gd
git commit -m "feat(ui): add icon HUD, translucent track progress bar, and ball-side pushing palms"
```
