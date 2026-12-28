# After turned.py: is every picture that was there before still the same? same.py OLD_LUA OLD_PNG_FOLDER NEW_LUA NEW_PNG_FOLDER
import sys,re,numpy as np
from PIL import Image
def load(lua,folder):
    t=open(lua,encoding='utf-8').read(); S={}
    def sheet(n):
        if n not in S: S[n]=np.asarray(Image.open('%s/RB_floor_%d.png'%(folder,n)))
        return S[n]
    K={}
    for m in re.finditer(r'\n    (\w+) = \{ grounds = (\d), shapes = (\d+), dirs = (\d+), frames = (\d+), sizes = \{ (.*?) \}, at = \{(.*?)\n    \} \}',t,re.S):
        K[m[1]]=(int(m[5]),(m[2],m[3],m[4],m[6]),list(map(int,re.findall(r'-?\d+',m[7]))))
    return K,sheet
a,sa=load(*sys.argv[1:3]); b,sb=load(*sys.argv[3:5]); n=bad=0
for k,(fr,head,at) in a.items():
    if k not in b or b[k][:2]!=(fr,head) or len(b[k][2])!=len(at): print('FAIL',k,'has changed'); bad+=1; continue
    for i in range(0,len(at),7):
        s,x,y,w,h,l,t=at[i:i+7]; S,X,Y,W,H,L,T=b[k][2][i:i+7]; n+=1; q=fr*(w+1)-1
        if (w,h,l,t)!=(W,H,L,T) or not np.array_equal(sa(s)[y:y+h,x:x+q],sb(S)[Y:Y+h,X:X+q]): bad+=1
print(('FAIL ' if bad else 'ok   ')+'pictures that stay the same: %d, changed %d, new kinds: %s'%(n,bad,' '.join(k for k in b if k not in a)))
