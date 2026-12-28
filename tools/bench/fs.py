# The pictures of the strings: from one frame to the next blood is only added at the front (0 to 5) or taken away (6 to 15), never put somewhere else.
import numpy as np
from PIL import Image
bad=0; worst=0
for name,cw,ch in(('thread',64,32),('long',128,64)):
    a=np.asarray(Image.open('../../42/media/textures/RB/RB_%s.png'%name))[...,3]/255.; n=a.shape[1]//cw
    def cell(k,j): c=j*8+k; return a[c//n*ch:c//n*ch+ch,c%n*cw:c%n*cw+cw]
    for k in range(8):
        for j in range(15):
            p,q=cell(k,j),cell(k,j+1); small,big=(p,q) if j<5 else (q,p); out=np.clip(small-big,0,1).sum()/max(1,small.sum()); worst=max(worst,out); bad+=out>.12
print(('FAIL ' if bad else 'ok   ')+'frames of a string follow each other: %d of 240 do not, at most %.0f%% of the blood somewhere else'%(bad,worst*100))
