"""Side-by-side sheets: Figma frame | app screenshot | overlay, one per screen.

Reads ios/design/<screen>.png (Figma frames exported at 3x, 1170 px wide) and
ios/screenshots/<screen>.png (simulator), writes ios/compare/<screen>.png.
"""
import pathlib
from PIL import Image, ImageChops, ImageDraw

root = pathlib.Path(__file__).resolve().parent.parent
out = root / "compare"
out.mkdir(exist_ok=True)
W, H = 1170, 2532
for design in sorted((root / "design").glob("*.png")):
    shot = root / "screenshots" / design.name
    if not shot.exists():
        continue
    d = Image.open(design).convert("RGB")
    a = Image.open(shot).convert("RGB")
    a = a.resize((W, round(a.height * W / a.width)), Image.LANCZOS).crop((0, 0, W, H))
    d = d.crop((0, 0, W, H))
    # Devices have different top safe areas, so line the app up with the design
    # first: try vertical shifts below the status bar and keep the closest one.
    dg_full, ag_full = d.convert("L"), a.convert("L")
    def score(dy):
        band_d = dg_full.crop((0, 300, W, 1800))
        band_a = ag_full.crop((0, 300 - dy, W, 1800 - dy))
        return sum(i * n for i, n in enumerate(ImageChops.difference(band_d, band_a).histogram()))
    shift = min(range(-90, 91, 3), key=score)
    shifted = Image.new("RGB", (W, H), a.getpixel((5, H - 5)))
    shifted.paste(a, (0, shift))
    a = shifted
    # Overlay: dark where both match; red = only in Figma, cyan = only in the app.
    dg, ag = d.convert("L"), a.convert("L")
    overlay = Image.merge("RGB", (ag, dg, dg))
    diff = ImageChops.difference(dg, ag).point(lambda v: 255 if v > 40 else 0)
    gap = 40
    sheet = Image.new("RGB", (W * 3 + gap * 2, H + 90), "white")
    draw = ImageDraw.Draw(sheet)
    for i, (img, label) in enumerate([(d, "Figma"), (a, "App"), (overlay, f"Overlay (app moved {shift // 3:+d} pt): red = Figma only, cyan = app only")]):
        x = i * (W + gap)
        sheet.paste(img, (x, 90))
        draw.text((x, 20), label, fill="black", font_size=48)
    sheet.save(out / design.name)
    print(design.stem, f"{100 * sum(diff.histogram()[255:]) / (W * H):.1f}% pixels differ")
