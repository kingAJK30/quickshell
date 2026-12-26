"""Build-time: turn a tinted-theming base24 YAML scheme into the JSON that
theme-switch, matugen and the bar all read.

usage: scheme.py SCHEME.yaml THEME_NAME WALLPAPER > theme.json

Missing or malformed colors fail the build. Low contrast only warns: schemes
are used as published, never edited here.
"""
import json
import re
import sys

import yaml

SLOTS = [f"base0{d}" for d in "0123456789ABCDEF"] + [f"base1{d}" for d in range(8)]


def luminance(color):
    def linear(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

    r, g, b = (linear(int(color[i : i + 2], 16) / 255) for i in (1, 3, 5))
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast(a, b):
    low, high = sorted((luminance(a), luminance(b)))
    return (high + 0.05) / (low + 0.05)


path, name, wallpaper = sys.argv[1:]
with open(path) as f:
    scheme = yaml.safe_load(f)

if scheme.get("variant") not in ("light", "dark"):
    sys.exit(f"theme {name}: scheme variant must be light or dark")

colors = {}
for slot in SLOTS:
    value = str(scheme["palette"].get(slot, ""))
    if not re.fullmatch(r"#[0-9a-fA-F]{6}", value):
        sys.exit(f"theme {name}: {slot} is missing or not #rrggbb: {value!r}")
    colors[slot] = value.lower()

minimums = {"base05": 7, "base04": 4.5, "base03": 3}
minimums |= {f"base0{d}": 3 for d in "89ABCDE"}
for slot, minimum in minimums.items():
    ratio = contrast(colors["base00"], colors[slot])
    if ratio < minimum:
        print(f"warning: theme {name}: {slot} contrast {ratio:.1f} < {minimum}", file=sys.stderr)

json.dump(
    {
        "name": name,
        "scheme": scheme["name"],
        "variant": scheme["variant"],
        "wallpaper": wallpaper,
        "colors": colors,
    },
    sys.stdout,
    indent=2,
)
