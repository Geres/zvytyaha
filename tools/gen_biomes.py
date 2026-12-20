"""Перефарбовує палітру KayKit (hexagons_medieval.png) під біоми земель: трава, листя і вода."""
import colorsys, sys
from PIL import Image
SRC = "godot/assets/kaykit/hex/hexagons_medieval.png"
# (відтінок, насиченість, множник яскравості, додаток яскравості) для трави / листя / води (None — без змін)
B = {
 "forest":  [(0.30, 0.62, 0.80, 0), (0.42, 0.60, 0.75, 0), None],
 "hills":   [(0.21, 0.50, 0.95, 0), (0.36, 0.50, 0.85, 0), None],
 "steppe":  [(0.13, 0.52, 1.30, 0), (0.20, 0.45, 0.90, 0), None],
 "desert":  [(0.10, 0.46, 0.85, 0.22), (0.18, 0.40, 0.85, 0), (0.50, 0.55, 1.0, 0)],
 "snow":    [(0.58, 0.08, 0.22, 0.62), (0.44, 0.30, 0.75, 0), (0.55, 0.35, 1.0, 0.05)],
 "swamp":   [(0.19, 0.42, 0.70, 0), (0.25, 0.50, 0.65, 0), (0.22, 0.45, 0.55, 0)],
 "dead":    [(0.08, 0.16, 0.75, 0), (0.09, 0.12, 0.60, 0), (0.75, 0.25, 0.45, 0)],
 "volcano": [(0.03, 0.22, 0.50, 0), (0.02, 0.45, 0.55, 0), (0.06, 0.95, 1.0, 0.25)],
}
im = Image.open(SRC).convert("RGBA")
px = list(im.get_flattened_data())
cache = {}
for name, (grass, fol, water) in B.items():
    out = []
    for p in px:
        r, g, b, a = p
        key = (r, g, b)
        h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
        rule = None
        if s > 0.2 and 0.17 < h < 0.40: rule = grass
        elif s > 0.2 and 0.40 <= h < 0.52: rule = fol
        elif s > 0.45 and 0.52 <= h < 0.60 and v > 0.6: rule = water
        if rule is None:
            out.append(p); continue
        nh, ns, vm, va = rule
        nv = min(1.0, v * vm + va)
        rr, gg, bb = colorsys.hsv_to_rgb(nh, ns * min(1.0, s / 0.6), nv)
        out.append((int(rr * 255), int(gg * 255), int(bb * 255), a))
    o = Image.new("RGBA", im.size); o.putdata(out)
    o.save(f"godot/data/tex/pal_{name}.png")
    print(name)
