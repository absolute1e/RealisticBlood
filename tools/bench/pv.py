from comp4 import render; from PIL import Image,ImageDraw,ImageFont
f=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',18)
L=[('v_ph1','Пистолет в голову: 0,2 с',(97.6,99.6),1.9),('v_sg1','Дробовик вблизи: 0,2 с',(97.6,99.6),1.9),('v_kn1','Клинок: 0,2 с',(97.6,99.6),1.9),
('v_ph2','То же через секунду',(97.6,99.6),1.9),('v_sg2','То же через секунду',(97.6,99.6),1.9),('v_kn2','То же через секунду',(98,100.2),1.9),
('v_a','Лужи сразу после роста',(101,100),1.5),('v_b','Через 3,5 минуты',(101,100),1.5),('v_c','Через 13 минут: высохли',(101,100),1.5)]
S=Image.new('RGB',(1860,1290),(24,24,24)); d=ImageDraw.Draw(S)
for i,(n,t,c,k) in enumerate(L):
    x,y=620*(i%3),430*(i//3); S.paste(render('shots/%s.txt'%n,center=c,scale=k),(x,y+30)); d.text((x+10,y+4),t,font=f,fill=(235,230,220))
S.save('../../docs/preview.png')
