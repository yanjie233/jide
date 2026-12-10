from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

root = Path(__file__).resolve().parents[1]
font = ImageFont.truetype('/usr/share/fonts/truetype/wqy/wqy-microhei.ttc', 28)
labels = [('tasks', '任务列表与快录'), ('editor', '详细录入与规则'), ('review', '每日结算与复盘'), ('settings', '设置与提醒偏好')]
canvas = Image.new('RGB', (1680, 976), '#E9EDF6')
draw = ImageDraw.Draw(canvas)
for i, (name, label) in enumerate(labels):
    shot = Image.open(root / f'artifacts/{name}.png').convert('RGB')
    shot.thumbnail((390, 844), Image.Resampling.LANCZOS)
    x = 24 + i * 414
    draw.text((x, 22), label, font=font, fill='#172137')
    canvas.paste(shot, (x, 78))
canvas.save(root / 'artifacts/jide-preview.jpg', quality=92)
print('Created screenshot contact sheet.')
