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
    # Overlay: design in red channel, app in cyan; matching pixels look grey.
    dg, ag = d.convert("L"), a.convert("L")
    overlay = Image.merge("RGB", (dg, ag, ag))
    diff = ImageChops.difference(dg, ag).point(lambda v: 255 if v > 40 else 0)
    gap = 40
    sheet = Image.new("RGB", (W * 3 + gap * 2, H + 90), "white")
    draw = ImageDraw.Draw(sheet)
    for i, (img, label) in enumerate([(d, "Figma"), (a, "App"), (overlay, "Overlay: red = Figma only, cyan = app only")]):
        x = i * (W + gap)
        sheet.paste(img, (x, 90))
        draw.text((x, 20), label, fill="black", font_size=48)
    sheet.save(out / design.name)
    print(design.stem, f"{100 * sum(diff.histogram()[255:]) / (W * H):.1f}% pixels differ")
