"""Measure paired SDR menu and transport captures produced by tests/material_surface.lua."""
import argparse
import json
from pathlib import Path
from statistics import median

from PIL import Image, ImageChops


def luminance(rgb):
    channels = [c / 255 for c in rgb]
    r, g, b = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in channels]
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast(first, second):
    return (max(first, second) + 0.05) / (min(first, second) + 0.05)


class SurfaceSample:
    def __init__(self, directory, name, view):
        self.image = Image.open(directory / (name + ".png")).convert("RGB")
        self.back = Image.open(directory / (name + "-back.png")).convert("RGB")
        self.sx = self.image.width / view["osd"]["playresx"]
        self.sy = self.image.height / view["osd"]["playresy"]
        self.text = {}
        self.marks = {}

    def point(self, x, y):
        return round(x * self.sx), round(y * self.sy)

    def pixel(self, x, y):
        return self.image.getpixel(self.point(x, y))

    def glyph(self, label, x1, y1, x2, y2, dark_ink=False):
        left, top = self.point(x1, y1)
        right, bottom = self.point(x2, y2)
        pairs = []
        for y in range(top, bottom):
            for x in range(left, right):
                fore, back = self.image.getpixel((x, y)), self.back.getpixel((x, y))
                if (max(back) - max(fore) if dark_ink else max(fore) - max(back)) > 3:
                    pairs.append((luminance(fore), luminance(back)))
        if len(pairs) < 12:
            raise ValueError("No measurable text in " + label)
        # Exclude antialiased fringes and shadow. Compare the solid strokes with the same pixel in the paired capture.
        pairs.sort(key=lambda p: abs(p[0] - p[1]), reverse=True)
        self.text[label] = round(median(contrast(*pair) for pair in pairs[:max(6, len(pairs) // 10)]), 2)

    def mark(self, label, x, y, neighbours):
        fore = luminance(self.pixel(x, y))
        self.marks[label] = round(min(contrast(fore, luminance(self.pixel(*p))) for p in neighbours), 2)

    def icon(self, box):
        left, top = self.point(box["x1"], box["y1"])
        right, bottom = self.point(box["x2"], box["y2"])
        crop = (left, top, right, bottom)
        delta = ImageChops.difference(self.image.crop(crop), self.back.crop(crop)).convert("L")
        ink = delta.point(lambda v: 255 if v >= 40 else 0).getbbox()
        if not ink:
            raise ValueError("No visible icon inside " + str(box))
        x1, y1, x2, y2 = ink
        return {"width": round((x2 - x1) / self.sx, 2), "height": round((y2 - y1) / self.sy, 2),
                "dx": round((x1 + x2 - right + left) / (2 * self.sx), 2),
                "dy": round((y1 + y2 - bottom + top) / (2 * self.sy), 2)}

    def face(self, x, y):
        cx, cy = self.point(x, y)
        def is_face(px, py):
            rgb = self.image.getpixel((px, py))
            return min(rgb) > 210 and max(rgb) - min(rgb) < 16
        left = right = cx
        top = bottom = cy
        while left > 0 and is_face(left - 1, cy): left -= 1
        while right + 1 < self.image.width and is_face(right + 1, cy): right += 1
        while top > 0 and is_face(cx, top - 1): top -= 1
        while bottom + 1 < self.image.height and is_face(cx, bottom + 1): bottom += 1
        return [round((right - left + 1) / self.sx, 2), round((bottom - top + 1) / self.sy, 2)]

    def readout_gap(self, x, y, right, face_width):
        start, top = self.point(x + face_width / 2 + 1, y - 9)
        end, bottom = self.point(right, y + 10)
        for col in range(start, end):
            for row in range(top, bottom):
                fore, back = self.image.getpixel((col, row)), self.back.getpixel((col, row))
                if luminance(fore) - luminance(back) > 0.25:
                    return round(col / self.sx - (x + face_width / 2), 2)
        raise ValueError("Percentage readout is missing")


def sample(directory, name, view):
    s = SurfaceSample(directory, name, view)
    g, rows = view["menu"], view["rows"]
    x, y, w = g["x"], g["y"], g["w"]
    if name.endswith("-settings"):
        if rows[0].get("track") is None:
            seg_row = next((row for row in rows if row.get("segmented")), rows[0])
            opt_row = next((row for row in rows if row.get("toggle")), rows[1] if len(rows) > 1 else rows[0])
            r0 = seg_row["rect"]
            cy0 = (r0["y1"] + r0["y2"]) / 2
            n_seg = 3
            seg_w = (r0["x2"] - r0["x1"]) / n_seg
            sel = 3 if "frosted-dark" in name else (2 if "sheer-glass" in name else 1)
            unsel_idx = 2 if sel != 2 else 1
            unsel_x = r0["x1"] + seg_w * (unsel_idx - 0.5)
            # Measure active glass pill surface & highlight rim separation against the recessed glass trough
            pill_lums = [luminance(s.pixel(px, py))
                         for py in (r0["y1"] + 6, r0["y1"] + 7, r0["y2"] - 6)
                         for px in range(int(r0["x1"] + seg_w * (sel - 1) + 10), int(r0["x1"] + seg_w * sel - 10), 3)]
            trough_lum = luminance(s.pixel(unsel_x, r0["y1"] + 10))
            s.marks["selection_fill"] = round(contrast(max(pill_lums), trough_lum), 2) if pill_lums else 1.0
            # Measure text inside each segment against its own glass pill/trough surface
            for side_idx in range(1, n_seg + 1):
                lx1 = r0["x1"] + seg_w * (side_idx - 1) + 4
                lx2 = r0["x1"] + seg_w * side_idx - 4
                bg_lum = luminance(s.pixel(r0["x1"] + seg_w * (side_idx - 0.5), r0["y1"] + 9))
                left_p, top_p = s.point(lx1, cy0 - 10)
                right_p, bottom_p = s.point(lx2, cy0 + 10)
                cands = []
                for py in range(top_p, bottom_p):
                    for px in range(left_p, right_p):
                        lum = luminance(s.image.getpixel((px, py)))
                        cands.append(contrast(lum, bg_lum))
                s.text[f"seg_{side_idx}"] = round(max(cands), 2) if cands else 1.0
            r1 = opt_row["rect"]
            cy1 = (r1["y1"] + r1["y2"]) / 2
            s.glyph("option", r1["x1"] + 38, cy1 - 10, r1["x2"] - 56, cy1 + 11)
            sw_lums = [luminance(s.pixel(px, cy1)) for px in range(int(r1["x2"] - 48), int(r1["x2"] - 4), 2)]
            s.marks["switch"] = round(contrast(max(sw_lums), min(sw_lums)), 2)
            return {"text": s.text, "marks": s.marks}

        s.glyph("title", x + 14, y + 6, x + w * 0.75, y + 32)

        s.glyph("header_value", x + w * 0.55, y + 6, x + w - 14, y + 32)
        for i, row in enumerate(rows[:2], 1):
            r, t = row["rect"], row["track"]
            cy = t["cy"]
            filled = view.get("selection_style") == "fill"
            s.glyph("name_" + str(i), r["x1"] + (10 if filled else 26), cy - 10, t["x1"] - 18, cy + 11,
                    dark_ink=filled and i == view["selected"])
            s.glyph("percent_" + str(i), t["x2"] + 16, cy - 10, r["x2"] - 7, cy + 11)
        row = rows[view["selected"] - 1]
        r, t = row["rect"], row["track"]
        kx, ky = t["x2"], t["cy"]
        if view.get("selection_style") == "fill":
            other = rows[2 - view["selected"]]["track"]
            s.mark("selection_fill", r["x1"] + 6, ky, [(r["x1"] + 6, other["cy"])])
        else:
            check_pixels = [luminance(s.pixel(r["x1"] + dx, ky + dy)) for dx in range(6, 22) for dy in range(-7, 8)]
            s.marks["check"] = round(contrast(max(check_pixels), luminance(s.pixel(r["x1"] + 23, ky))), 2)
        r = rows[2]["rect"]
        cy = (r["y1"] + r["y2"]) / 2
        s.glyph("option", r["x1"] + 28, cy - 10, r["x1"] + 164, cy + 11)
        s.mark("switch", r["x2"] - 36, cy, [(r["x2"] - 23, cy)])
    else:
        s.glyph("title", x + 14, y + 6, x + w / 2, y + 32)
        s.glyph("header_value", x + w * 0.55, y + 6, x + w - 14, y + 32)
        r, t = rows[0]["rect"], rows[0]["track"]
        length = t["x2"] - t["x1"]
        kx, ky = t["x1"] + length / 7, t["cy"]
        ref = t["x1"] + length * 3 / 7
        for label, at in [("low", t["x1"] + 15), ("normal", ref), ("high", t["x2"] - 10)]:
            s.glyph(label, at - 17, r["y2"] - 22, at + 17, r["y2"] - 1)
        s.mark("normal_tick", ref, ky + 11, [(ref - 4, ky + 11), (ref + 4, ky + 11)])
        s.mark("unfilled_track", t["x2"] - 15, ky, [(t["x2"] - 15, ky + 6)])
    s.mark("thumb", kx, ky, [(kx, ky - 15)])
    s.mark("focus_ring", kx, ky - 11, [(kx, ky - 14), (kx, ky - 9)])
    body = s.face(kx, ky)
    # Sample inside the saturated segment, away from the thumb and its keyboard ring.
    result = {"text": s.text, "marks": s.marks, "thumb_osd": body, "active_rgb": s.pixel(t["x1"] + (kx - t["x1"]) / 4, ky)}
    if name.endswith("-settings"):
        result["percent_gap_osd"] = s.readout_gap(kx, ky, row["rect"]["x2"], body[0])
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("capture_dir", type=Path)
    parser.add_argument("--out", type=Path)
    args = parser.parse_args()
    report = json.loads((args.capture_dir / "report.json").read_text(encoding="utf-8-sig"))
    views = report["views"]
    expected = {f"{lit}-{mode}-{theme}-{page}" for lit in ("light", "dark") for mode in ("gpu", "ass")
                for theme in ("liquid-glass", "frosted-dark") for page in ("settings", "speed")}
    if set(views) != expected:
        raise ValueError("Missing or unexpected material captures")
    results = {name: sample(args.capture_dir, name, views[name]) for name in sorted(expected)}
    failures = []
    for name, s in results.items():
        for group, minimum in (("text", 4.5), ("marks", 3)):
            failures.extend(f"{name}/{k}" for k, v in s[group].items() if v < minimum)
        if "thumb_osd" in s:
            width, height = s["thumb_osd"]
            if abs(width - 30) > 1 or abs(height - 16) > 1 or s.get("percent_gap_osd", 8) < 8:
                failures.append(name + "/thumb_or_readout_geometry")
        if "active_rgb" in s and max(abs(a - b) for a, b in zip(s["active_rgb"], (0, 136, 255))) > 7:
            failures.append(name + "/accent")
    gaps = [s["percent_gap_osd"] for s in results.values() if "percent_gap_osd" in s]
    summary = {"views": len(results), "min_text": min(min(s["text"].values()) for s in results.values()),
               "min_marks": min(min(s["marks"].values()) for s in results.values()),
               "min_percent_gap_osd": min(gaps) if gaps else None,
               "failures": failures}
    deck, icons = {}, {}
    if "deck_views" in report:
        if set(report["deck_views"]) != {name.rsplit("-", 1)[0] + "-deck" for name in expected}:
            raise ValueError("Missing or unexpected transport captures")
        for name, view in report["deck_views"].items():
            surface = SurfaceSample(args.capture_dir, name, view)
            for key, box in view["controls"].items():
                surface.glyph(key, box["x1"], box["y1"], box["x2"], box["y2"], dark_ink=False)
                if surface.text[key] < (4.5 if key in ("time_pos", "speed") else 3.0):
                    failures.append(name + "/" + key)
                if view.get("measure_icons") and key not in ("time_pos", "speed"):
                    geom = surface.icon(box)
                    icons.setdefault(name, {})[key] = geom
                    target = 18 if key == "play_pause" else 20
                    if abs(max(geom["width"], geom["height"]) - target) > 1.5 or max(abs(geom["dx"]), abs(geom["dy"])) > 1.5:
                        failures.append(name + "/" + key + "_geometry")
            deck[name] = surface.text
        summary["deck_views"] = len(deck)
        summary["min_deck_contrast"] = min(v for controls in deck.values() for v in controls.values())
    if args.out:
        args.out.write_text(json.dumps({"summary": summary, "samples": results, "deck": deck, "icons": icons}, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(summary))
    return bool(failures)


if __name__ == "__main__":
    raise SystemExit(main())
