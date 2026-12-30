# The update from an older version: up.py NEW_client OLD_client [OLD_client ...]   (folders 42/media/lua/client). JAVA and GAME_LUA (media/lua of the game) come from the environment.
import os,sys,subprocess,re
from concurrent.futures import ThreadPoolExecutor
B=os.path.dirname(os.path.abspath(__file__)); java=os.environ.get('JAVA','java'); options=os.environ['GAME_LUA'].replace('\\','/')+'/client/PZAPI/ModOptions.lua'
def host(root,*files):
    r=subprocess.run([java,'-cp','out','Host',root.replace('\\','/'),*files],cwd=B,capture_output=True,text=True,encoding='utf-8',errors='replace',timeout=110)
    return [l for l in (r.stdout+r.stderr).split('\n') if re.match('ok|FAIL|written|LUA ERROR|     settings|floor|wall kind|  now',l) or 'xception' in l or 'could not' in l]
new=sys.argv[1]; os.makedirs(B+'/shots',exist_ok=True)
def check(old):
    v=re.search('RB.VERSION = "(.*?)"',open(old+'/RealisticBlood/RB_Core.lua',encoding='utf-8').read())[1]
    def save(): return host(old,'mock.lua','up.lua')+host(new,'mock.lua','shots/up_save_%s.lua'%v,'up.lua')
    def options_(): return host(old,options,'opts.lua')+host(new,options,'shots/up_opts_%s.lua'%v,'opts.lua')
    with ThreadPoolExecutor(2) as p: a,b=p.submit(save),p.submit(options_); return v,a.result()+b.result()
bad=0
with ThreadPoolExecutor(3) as p:
    for v,out in p.map(check,sys.argv[2:]):
        n=sum(l.startswith('ok') for l in out); print('===== from',v); print('\n'.join(out)); f=[l for l in out if l.startswith(('FAIL','LUA ERROR')) or 'xception' in l]; bad+=len(f)+(n+len(f)<10)
print('bad',bad); sys.exit(bad>0)
