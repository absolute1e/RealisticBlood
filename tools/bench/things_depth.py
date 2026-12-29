# Cuts the depth maps of single tiles out of the sheets of the installed game, for the pictures of the bench: things_depth.py GAME/media name ... They go to tools/portable/things and not into the repository.
import re,sys,os,numpy as np
from PIL import Image
G=sys.argv[1]; A=dict(m.groups() for m in (re.match(r'\s*(\S+) = (\S+?),?\s*$',l) for l in open(G+'/tileDepthTextureAssignments.txt',encoding='utf-8',errors='replace')) if m)
n=0
for name in sys.argv[2:]:
    s,_,i=A.get(name,name).rpartition('_'); p=G+'/depthmaps/DEPTH_%s.png'%s
    if not os.path.exists(p): print('no map:',name); continue
    a=np.asarray(Image.open(p).convert('RGBA')); i=int(i); c=a[i//8*256:i//8*256+256,i%8*128:i%8*128+128]
    if c.shape[:2]!=(256,128) or not c[...,3].any(): print('empty map:',name); continue
    Image.fromarray(c).save('../portable/things/depth_%s.png'%name); n+=1
print(n,'depth maps')