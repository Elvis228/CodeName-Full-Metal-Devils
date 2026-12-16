#!/usr/bin/env python3
"""Write side-by-side PNGs for matched frames from two Godot capture suites."""

import argparse
import json
import math
from pathlib import Path

from PIL import Image, ImageDraw


def capture_index(directory):
    manifest = json.loads((directory / "capture_manifest.json").read_text(encoding="utf-8"))
    return {capture["capture_id"]: capture for capture in manifest["captures"]}


def verify_match(before, after):
    for key in ("width", "height", "preset", "rain", "setup", "hud", "domain"):
        if before[key] != after[key]:
            raise ValueError(f"{before['capture_id']}: settings differ ({key})")
    a, b = before["camera"], after["camera"]
    rotation_delta = max(abs((x - y + 180) % 360 - 180) for x, y in zip(a["rotation_deg"], b["rotation_deg"]))
    if math.dist(a["position"], b["position"]) > 0.01 or rotation_delta > 0.15 or abs(a["fov_v"] - b["fov_v"]) > 0.01:
        raise ValueError(f"{before['capture_id']}: camera transforms differ")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("baseline", type=Path)
    parser.add_argument("improved", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("shots", nargs="+", help="Capture IDs, e.g. 02_street_wet 09_annex")
    parser.add_argument("--before-label", default="Baseline")
    parser.add_argument("--after-label", default="Visual overhaul v1")
    args = parser.parse_args()
    before = capture_index(args.baseline)
    after = capture_index(args.improved)
    args.output.mkdir(parents=True, exist_ok=True)
    for shot in args.shots:
        a, b = before[shot], after[shot]
        verify_match(a, b)
        width = min(a["width"], 960)
        height = round(a["height"] * width / a["width"])
        board = Image.new("RGB", (2 * width + 8, height + 36), "#151820")
        label = ImageDraw.Draw(board)
        for x, directory, entry, title in (
            (0, args.baseline, a, args.before_label), (width + 8, args.improved, b, args.after_label)
        ):
            with Image.open(directory / entry["file"]) as frame:
                board.paste(frame.convert("RGB").resize((width, height), Image.Resampling.LANCZOS), (x, 36))
            label.text((x + 13, 9), title, fill="#eff3f6", font_size=17)
        board.save(args.output / f"{shot}.png", optimize=True)
        print(f"Matched {shot}")


if __name__ == "__main__":
    main()
