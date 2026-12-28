# draws the true skeleton of the test body and the place of the wound over the picture
import sys,re,numpy as np; from comp4 import render; from PIL import Image,ImageDraw
sk={};wo={}
for l in open('r_b5.txt'):
    p=l.split()
    if p and p[0]=='SK': sk[p[1]]=[tuple(map(float,q.split(','))) for q in p[2:]]
    if p and p[0]=='WO': wo[p[1]]=tuple(map(float,p[2].split(',')))
W,H=620,400; S=1.7; P=[]
for n in sk:
    for k in('_1','_2'):
        c=(100.2,100.2); im=render(n+k+'.txt',center=c,scale=S,size=(W,H)).convert('RGB'); d=ImageDraw.Draw(im)
        def at(q): return (W/2+((q[0]-q[1])*64-(c[0]-c[1])*64)*S, H/2+((q[0]+q[1])*32-q[2]*192-(c[0]+c[1])*32)*S)
        pts=[at(q) for q in sk[n]]; d.line(pts,fill=(240,220,120),width=5); h=pts[12]; d.ellipse([h[0]-14,h[1]-14,h[0]+14,h[1]+14],outline=(240,220,120),width=4)
        w=at(wo[n]); d.ellipse([w[0]-5,w[1]-5,w[0]+5,w[1]+5],fill=(0,255,255)); d.text((8,8),n[8:]+k,fill=(255,255,0)); P.append(im)
cols=4; out=Image.new('RGB',(W*cols,H*((len(P)+cols-1)//cols)))
for i,im in enumerate(P): out.paste(im,((i%cols)*W,(i//cols)*H))
out.resize((out.width*3//4,out.height*3//4)).save('a1.png')
