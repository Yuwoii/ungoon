#!/usr/bin/env python3
"""Rasterise the app-icon drawing plan (UngoonCore `AppIconAsset.planJSON`) into 1024 px PNGs.

Called by scripts/gen-appicon.sh; not meant to be run by hand.
  gen-appicon.py <plan.json> <out-dir>           write the PNGs
  gen-appicon.py <plan.json> <out-dir> --check   exit 1 if a checked-in PNG differs from the plan

Needs Pillow (NUC: python3-pil 12.x). Drawn at 4x and downscaled (LANCZOS) for smooth edges. Any is saved as RGB
(no alpha: the App Store icon must be opaque); Dark and Tinted as RGBA on a transparent ground. Transparent pixels
carry the mark's colour (alpha 0) so the downscale leaves no dark fringe.
"""
import json
import math
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

SUPERSAMPLE = 4


def rgb(hex_string):
    value = hex_string.lstrip("#")
    return tuple(int(value[i : i + 2], 16) for i in (0, 2, 4))


def render(plan):
    side = int(round(plan["side"]))
    big = side * SUPERSAMPLE
    s = float(SUPERSAMPLE)
    mark = rgb(plan["mark"])
    if plan["ground"] is None:
        image = Image.new("RGBA", (big, big), mark + (0,))
        ink = mark + (255,)
    else:
        image = Image.new("RGBA", (big, big), rgb(plan["ground"]) + (255,))
        ink = mark + (255,)
    draw = ImageDraw.Draw(image)

    cx, cy = plan["centre"][0] * s, plan["centre"][1] * s
    radius = plan["ringRadius"] * s
    stroke = plan["strokeWidth"] * s
    outer = radius + stroke / 2
    # Pillow: angles in degrees from 3 o'clock, clockwise (y down), width drawn inward from the bounding box.
    draw.arc(
        [cx - outer, cy - outer, cx + outer, cy + outer],
        start=plan["arcStartDegrees"],
        end=plan["arcEndDegrees"],
        fill=ink,
        width=int(round(stroke)),
    )

    def disk(x, y, diameter):
        r = diameter / 2
        draw.ellipse([x - r, y - r, x + r, y + r], fill=ink)

    if plan["roundCaps"]:
        for degrees in (plan["arcStartDegrees"], plan["arcEndDegrees"]):
            a = math.radians(degrees)
            disk(cx + radius * math.cos(a), cy + radius * math.sin(a), stroke)

    disk(plan["dotCentre"][0] * s, plan["dotCentre"][1] * s, plan["dotDiameter"] * s)

    small = image.resize((side, side), Image.LANCZOS)
    if plan["ground"] is not None:
        small = small.convert("RGB")
    return small


def main():
    if len(sys.argv) < 3:
        print(__doc__, file=sys.stderr)
        return 2
    plan_path, out_dir = Path(sys.argv[1]), Path(sys.argv[2])
    check = "--check" in sys.argv[3:]
    plans = json.loads(plan_path.read_text())["variants"]
    failed = False
    for plan in plans:
        target = out_dir / plan["filename"]
        image = render(plan)
        if check:
            if not target.exists():
                print(f"missing: {target}")
                failed = True
                continue
            existing = Image.open(target)
            if existing.mode != image.mode or existing.size != image.size or ImageChops.difference(
                existing.convert("RGBA"), image.convert("RGBA")
            ).getbbox() is not None:
                print(f"differs from the plan: {target}")
                failed = True
        else:
            image.save(target, format="PNG", optimize=True)
            print(f"wrote {target} ({image.mode}, {image.size[0]}x{image.size[1]})")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
