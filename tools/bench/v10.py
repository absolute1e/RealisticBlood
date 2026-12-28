# The ten shots of v10.lua side by side: v10.py out.png new [old]
import sys, numpy as np
from PIL import Image
from comp4 import render
out, rows = sys.argv[1], []
for v in sys.argv[2:]:
    a = [np.asarray(render('shots/v10_%s_%02d.txt' % (v, i), center=(99.6, 100.5), scale=1, size=(400, 260), actors=False))[..., :3] for i in range(1, 11)]
    rows += [np.hstack(a[:5]), np.hstack(a[5:])]
Image.fromarray(np.vstack(rows).astype(np.uint8)).save(out)
