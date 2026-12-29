# After RB_floor_* were made anew: is every picture that was there before still the same, pixel by pixel? same_turned.py OLD_FOLDER OLD_LUA NEW_FOLDER NEW_LUA
import re,sys,numpy as np
from PIL import Image
def read(folder,lua):
    t=open(lua,encoding='utf-8').read(); out={}; sheets={}
    for m in re.finditer(r"^    (\w+) = \{ grounds = (\d+), shapes = (\d+), dirs = (\d+), frames = (\d+), sizes = \{ (.*?) \}, at = \{(.*?)^    \} \},",t,re.M|re.S):
        n=[int(v) for v in re.findall(r'-?\d+',m[7])]; out[m[1]]=(int(m[5]),m[6],[n[i:i+7] for i in range(0,len(n),7)])
    def cut(p,frames):
        s,x,y,w,h=p[:5]
        if s not in sheets: sheets[s]=np.asarray(Image.open('%s/RB_floor_%d.png'%(folder,s)).convert('RGBA'))
        return sheets[s][y:y+h,x:x+(w+1)*frames-1]
    return out,cut
a,ca=read(sys.argv[1],sys.argv[2]); b,cb=read(sys.argv[3],sys.argv[4]); bad=0; n=0
for k,(frames,sizes,at) in a.items():
    if k not in b or b[k][0]!=frames or b[k][1]!=sizes or len(b[k][2])!=len(at): print('FAIL',k,'is another one'); bad+=1; continue
    for p,q in zip(at,b[k][2]):
        n+=1
        if p[3:]!=q[3:] or not np.array_equal(ca(p,frames),cb(q,frames)): bad+=1
print('ok  ' if not bad else 'FAIL','the pictures of before: %d, changed %d | new kinds: %s'%(n,bad,', '.join(sorted(set(b)-set(a)))))
