"""help\\*.png for Help > How to use: cuts screenshots of the app (taken at 125 %) and puts the numbers on them.
usage: make_help.py <folder with new.png, push.png, left.png, done.png>, only the ones there are made again"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
# name: (screenshot, cut (left, top, right, bottom), where the numbers go in the screenshot)
CUTS = {
    'step1': ('new', (9, 160, 413, 420), [(262, 283), (262, 226), (60, 389)]),
    'step2': ('new', (9, 436, 413, 812), [(262, 504), (262, 726), (60, 777)]),
    'step3': ('push', (34, 768, 420, 1048), [(286, 830), (84, 886), (84, 933), (84, 1014)]),
    'games': ('new', (428, 66, 1530, 408), [(456, 92), (804, 256), (538, 360)]),
    'left': ('left', (436, 412, 1522, 1146), [(630, 588), (800, 662), (1392, 780), (1316, 442)]),
    'done': ('done', (780, 652, 1504, 956), [(1364, 683), (800, 768), (800, 890)]),
}


def main(shots):
    font = ImageFont.truetype('segoeuib.ttf', 17)
    os.makedirs(os.path.join(HERE, 'help'), exist_ok=True)
    for name, (shot, cut, marks) in CUTS.items():
        if not os.path.exists(os.path.join(shots, shot + '.png')):
            continue
        im = Image.open(os.path.join(shots, shot + '.png')).convert('RGB')
        big = ImageDraw.Draw(im)
        for i, (x, y) in enumerate(marks, 1):
            big.ellipse((x - 15, y - 15, x + 15, y + 15), fill='#D83B01', outline='white', width=2)
            big.text((x, y), str(i), font=font, fill='white', anchor='mm')
        im.crop(cut).save(os.path.join(HERE, 'help', name + '.png'), optimize=True)


if __name__ == '__main__':
    main(sys.argv[1])
