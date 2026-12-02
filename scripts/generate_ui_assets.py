#!/usr/bin/env python3
"""Generate Kinetic Run UI icons, palm sprite, and green barrel texture via gpt-image skill."""

from __future__ import annotations

import concurrent.futures
import re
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
    "isolated on a flat uniform pure neon magenta (#FF00FF) studio backdrop with zero cast shadow and zero gradient: "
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
        "prompt": STYLE_PREFIX + "a charming rounded brass-and-cream stopwatch timer icon with an emerald green dial hand, no numbers.",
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
        "prompt": STYLE_PREFIX + "concentric glowing teal-and-amber 3D shockwave rings floating freely around a tiny central sphere.",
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


def _chroma_key_magenta(rgba: Image.Image) -> Image.Image:
    """Unmix opaque #FF00FF backdrop into clean antialiased RGBA with magenta spill suppression."""
    w, h = rgba.size
    px = rgba.load()
    border = []
    for x in range(w):
        border.append(px[x, 0][:3])
        border.append(px[x, h - 1][:3])
    for y in range(h):
        border.append(px[0, y][:3])
        border.append(px[w - 1, y][:3])
    mid = len(border) // 2
    r0 = sorted(c[0] for c in border)[mid]
    g0 = sorted(c[1] for c in border)[mid]
    b0 = sorted(c[2] for c in border)[mid]
    m_bg = float(min(r0, b0) - g0)
    if m_bg < 80.0:
        return rgba

    low_t = 22.0
    high_t = m_bg * 0.62
    for y in range(h):
        for x in range(w):
            r, g, b, _ = px[x, y]
            m = float(min(r, b) - g)
            if m >= high_t:
                px[x, y] = (0, 0, 0, 0)
            elif m <= low_t:
                if m > 4.0:
                    excess = int(m - 4.0)
                    b = max(0, b - excess)
                    r = max(0, r - excess // 2)
                px[x, y] = (r, g, b, 255)
            else:
                alpha_f = max(0.0, min(1.0, 1.0 - (m - low_t) / (high_t - low_t)))
                inv = 1.0 - alpha_f
                denom = max(alpha_f, 0.08)
                rf = int(max(0.0, min(255.0, (r - inv * r0) / denom)))
                gf = int(max(0.0, min(255.0, (g - inv * g0) / denom)))
                bf = int(max(0.0, min(255.0, (b - inv * b0) / denom)))
                mf = min(rf, bf) - gf
                if mf > 0:
                    bf = max(0, bf - mf)
                    rf = max(0, rf - mf // 2)
                px[x, y] = (rf, gf, bf, int(round(alpha_f * 255)))
    return rgba


def postprocess(raw_path: Path, out_path: Path, target_px: int, transparent: bool) -> None:
    out_path.parent.mkdir(parents=True, exist_ok=True)
    with Image.open(raw_path) as im:
        if transparent:
            rgba = im.convert("RGBA")
            min_a, _ = rgba.getchannel("A").getextrema()
            if min_a >= 250:
                rgba = _chroma_key_magenta(rgba)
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
