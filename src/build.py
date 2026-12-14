# src/app.html + логотипҳо → app/src/main/assets/index.html (ҳамон файл барои телефон ва компютер)
import os
d=os.path.dirname(os.path.abspath(__file__))
s=open(os.path.join(d,'app.html'),encoding='utf-8').read()
for k,f in [('__VC__','v_color.b64'),('__HC__','h_color.b64'),('__HW__','h_white.b64')]:
    s=s.replace(k,open(os.path.join(d,f)).read().strip())
out=os.path.join(d,'..','app','src','main','assets','index.html')
os.makedirs(os.path.dirname(out),exist_ok=True)
open(out,'w',encoding='utf-8').write(s)
print('index.html',len(s))
