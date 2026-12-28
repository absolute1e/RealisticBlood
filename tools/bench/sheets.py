# Каждый рисунок крови: размер листа такой, какой ждёт игра, и мягкий край.
# 1. Игра хранит текстуру в размере, округлённом вверх до степени двойки, и отсчитывает части листа от него. Лист другого размера она показывает со сдвигом.
# 2. Рисунок должен кончиться до края своей клетки, иначе его край выглядит срезанным.
# sheets.py [папка 42/media]
import sys,re,glob,os,numpy as np
from PIL import Image
base=sys.argv[1] if len(sys.argv)>1 else '../../42/media'
lua=open(base+'/lua/client/RealisticBlood/RB_Shapes.lua',encoding='utf-8').read()
S={m[0]:tuple(map(int,m[1:])) for m in re.findall(r'sheet\("(\w+)", (\d+), (\d+), (\d+), (\d+), (\d+)\)',lua)}
for n in glob.glob(base+'/textures/RB/RB_*_[0-3].png'):
    n=os.path.basename(n)[3:-4]
    if not n.startswith('floor'): S[n]=(1024,1024,128,80,3)
two=lambda v:v>0 and v&(v-1)==0
bad=[];hard=[];cells=0
for f in sorted(glob.glob(base+'/textures/RB/RB_*.png')):
    n=os.path.basename(f)[3:-4]; a=np.asarray(Image.open(f).convert('RGBA'))[...,3]; h,w=a.shape
    if not(two(w) and two(h)): bad.append('%s %dx%d'%(n,w,h))
    if n.startswith('floor') or n not in S: continue
    W,H,cw,ch,_=S[n]
    if (W,H)!=(w,h): bad.append('%s is %dx%d, the mod thinks %dx%d'%(n,w,h,W,H))
    if n=='trail': continue        # its lower and upper ends are cut on purpose: the foot of the wall and the place where a run began
    for y in range(0,h-ch+1,ch):
        for x in range(0,w-cw+1,cw):
            c=a[y:y+ch,x:x+cw]
            if not c.any(): continue
            cells+=1; e=max(c[0].max(),c[-1].max(),c[:,0].max(),c[:,-1].max())
            if e>0: hard.append((int(e),'%s cell %d,%d'%(n,x//cw,y//ch)))
print(('FAIL ' if bad else 'ok   ')+'sizes the game expects',bad)
print(('FAIL ' if hard else 'ok   ')+'soft edge: pictures',cells,'cut',len(hard),sorted(hard)[-4:])
