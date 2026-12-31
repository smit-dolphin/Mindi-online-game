"""Makes the trimmed, phone-sized pictures in ui/art from the originals in assets.
Run it from the project folder after changing a picture in assets:
    python3 tools/prepare_art.py        (needs the Pillow package)
"""
from pathlib import Path
from PIL import Image, ImageFilter

LONGEST_SIDE = {"game_logos": 660, "chip_icons": 260, "icons": 200, "table": 440}
SPECIAL = {"icon_trophy": 660, "icon_sound": 340, "icon_bot": 280, "dealer_button": 120}
SKIP = {"card_table"}  # The app uses the 3D rooms in ui/art instead.

for folder, side in LONGEST_SIDE.items():
    for source in sorted(Path("assets", folder).glob("*.png")):
        if source.stem in SKIP:
            continue
        picture = Image.open(source).convert("RGBA")
        solid = picture.getchannel("A").point(lambda value: 255 if value > 20 else 0)
        picture = picture.crop(solid.getbbox())
        side_wanted = SPECIAL.get(source.stem, side)
        picture.thumbnail((side_wanted, side_wanted), Image.LANCZOS)
        picture.save(Path("ui/art", source.name), optimize=True)
        print(source.stem, picture.size)

# The little tables on the join screen.
table = Image.open("assets/table/card_table.png").convert("RGBA")
table = table.crop(table.getchannel("A").point(lambda value: 255 if value > 20 else 0).getbbox())
# Trims a thin coloured edge left in the original.
table.putalpha(table.getchannel("A").filter(ImageFilter.MinFilter(5)))
table.thumbnail((700, 700), Image.LANCZOS)
table.save("ui/art/mini_table.png", optimize=True)
