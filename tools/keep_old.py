# After textures.py: puts the shapes that existed before into the new sheets pixel by pixel, so that blood in old saves keeps its look to the dot
# (another version of numpy rounds a few edge pixels differently). Usage: keep_old.py FOLDER_WITH_OLD_SHEETS FOLDER_WITH_NEW_SHEETS
import numpy as np, sys, os
from PIL import Image
OLD, NEW = sys.argv[1:3]
# sheet: width and height of a cell, shapes in the old and in the new sheet
SHEETS = {'burst': (192, 96, 8, 12), 'spray': (192, 96, 8, 12), 'speck': (128, 128, 8, 12), 'wall': (128, 128, 8, 12), 'spot': (64, 64, 16, 24),
          'mist': (128, 128, 8, 12), 'thread': (64, 32, 8, 12), 'long': (128, 64, 8, 12)}
for name, (cw, ch, before, now) in SHEETS.items():
    a = np.asarray(Image.open(os.path.join(OLD, 'RB_%s.png' % name)).convert('RGBA'))
    path = os.path.join(NEW, 'RB_%s.png' % name)
    b = np.array(Image.open(path).convert('RGBA'))
    if a.shape[0] // ch * (a.shape[1] // cw) < 16 * before or b.shape[0] // ch * (b.shape[1] // cw) < 16 * now: sys.exit('%s: not the sheets expected' % name)
    for frame in range(16):
        for s in range(before):
            c, d = frame * before + s, frame * now + s
            n, m = a.shape[1] // cw, b.shape[1] // cw
            b[d // m * ch:d // m * ch + ch, d % m * cw:d % m * cw + cw] = a[c // n * ch:c // n * ch + ch, c % n * cw:c % n * cw + cw]
    Image.fromarray(b).save(path, optimize=True)
    print(name, b.shape[1], b.shape[0], os.path.getsize(path) // 1024, 'KB')
