"""Generate the Jide launcher mark with Pillow; no network assets."""
from pathlib import Path
import json
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
image = Image.new('RGB', (1024, 1024), '#2854D8')
draw = ImageDraw.Draw(image)
draw.rounded_rectangle((224, 208, 800, 816), radius=88, fill='#FFFFFF')
draw.rounded_rectangle((328, 170, 384, 285), radius=26, fill='#BFD0FF')
draw.rounded_rectangle((640, 170, 696, 285), radius=26, fill='#BFD0FF')
draw.line([(338, 518), (460, 640), (686, 412)], fill='#2854D8', width=74, joint='curve')
for x, y in [(338, 518), (460, 640), (686, 412)]:
    draw.ellipse((x-36, y-36, x+36, y+36), fill='#2854D8')
for density, size in [('mdpi', 48), ('hdpi', 72), ('xhdpi', 96), ('xxhdpi', 144), ('xxxhdpi', 192)]:
    path = ROOT / f'android/app/src/main/res/mipmap-{density}/ic_launcher.png'
    path.parent.mkdir(parents=True, exist_ok=True)
    image.resize((size, size), Image.Resampling.LANCZOS).save(path)
folder = ROOT / 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
for item in json.loads((folder / 'Contents.json').read_text())['images']:
    size = round(float(item['size'].split('x')[0]) * int(item['scale'][0]))
    image.resize((size, size), Image.Resampling.LANCZOS).save(folder / item['filename'])
for filename, size in [('favicon.png', 32), ('icons/Icon-192.png', 192), ('icons/Icon-512.png', 512), ('icons/Icon-maskable-192.png', 192), ('icons/Icon-maskable-512.png', 512)]:
    image.resize((size, size), Image.Resampling.LANCZOS).save(ROOT / 'web' / filename)
(ROOT / 'artifacts').mkdir(exist_ok=True)
image.save(ROOT / 'artifacts/icon.png')
print('Generated Android, iOS and Web launcher icons.')
