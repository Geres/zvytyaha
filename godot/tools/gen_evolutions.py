import json
P='/home/claude/zv-repo/godot/data/game.json'
d=json.load(open(P,encoding='utf-8')); U=d['units']
# прибрати попередню генерацію (повторний запуск)
for k in [k for k,u in U.items() if u.get('stage')]: del U[k]
for u in U.values(): u.pop('evo',None)
base=[k for k,u in U.items() if u.get('price',0)>0 and u['race'] not in ('hero','none') and not u.get('pet') and 'struct' not in u.get('ab',[])]
# війська, яких не купити, але вони бувають в армії (нагороди рогалика, некромантія, підземелля)
base+=[k for k in ['dragon','wolf','bandit','scorp','mummy','zombie','spider','boneshot','mushroom','cavefrog'] if k in U and k not in base]
def ult(u):
    ab=u.get('ab',[])
    if 'shots' in ab: return 'sniper' if 'double' in ab else 'double'
    if 'healer' in ab: return 'aura' if 'aura' not in ab else 'regen'
    if 'magic' in ab or u.get('arch')=='mage': return 'breath' if 'breath' not in ab else 'stun'
    if 'fly' in ab: return 'noret' if 'noret' not in ab else 'twice'
    if 'charge' in ab: return 'twice' if 'twice' not in ab else 'crit'
    if 'undead' in ab: return 'drain' if 'drain' not in ab else 'regen'
    if u['race']=='beast': return 'rage' if 'rage' not in ab else 'twice'
    if 'tough' in ab or 'shieldwall' in ab: return 'aura' if 'aura' not in ab else 'counter'
    for a in ['cleave','crit','counter','twice']:
        if a not in ab: return a
    return 'regen'
def ult2(u, have):
    ab=list(u.get('ab',[]))+have
    for a in (['sniper','crit','evade'] if 'shots' in ab else ['regen','counter','crit','evade','tough','twice','cleave']):
        if a not in ab: return a
    return 'regen'
def mk(u, stage, ult_ab, ult_b=None):
    v=dict(u); v=json.loads(json.dumps(u))
    if stage==1:
        v['hp']=int(round(u['hp']*1.4)); v['a']=u['a']+3; v['d']=u['d']+3
        v['dmg']=[int(round(u['dmg'][0]*1.35))+1,int(round(u['dmg'][1]*1.35))+1]; v['init']=u['init']+1
        if u.get('shots',0)>0: v['shots']=u['shots']+2
        pass
        v['n']=u['n']+' ★'
        v['lore']='Просунуті: досвідченіші й сильніші за звичайних. Бувають лише у вашого героя. '+u.get('lore','')
    elif stage==3:
        v['hp']=int(round(u['hp']*2.8)); v['a']=u['a']+12; v['d']=u['d']+12
        v['dmg']=[int(round(u['dmg'][0]*2.7))+3,int(round(u['dmg'][1]*2.7))+3]; v['init']=u['init']+3; v['sp']=u['sp']+1
        if u.get('shots',0)>0: v['shots']=u['shots']+6
        pass
        v['n']=u['n']+' ★★★'
        ab=list(v.get('ab',[]))
        for x in [ult_ab, ult_b, 'fearless']:
            if x and x not in ab: ab.append(x)
        v['ab']=ab; v['ult']=ult_ab; v['ult2']=ult_b
        v['lore']='Легендарні: найвища стадія розвитку, дві ультимативні навички. Бувають лише у вашого героя. '+u.get('lore','')
    else:
        v['hp']=int(round(u['hp']*2.0)); v['a']=u['a']+7; v['d']=u['d']+7
        v['dmg']=[int(round(u['dmg'][0]*1.9))+2,int(round(u['dmg'][1]*1.9))+2]; v['init']=u['init']+2; v['sp']=u['sp']+1
        if u.get('shots',0)>0: v['shots']=u['shots']+4
        pass
        v['n']=u['n']+' ★★'
        ab=list(v.get('ab',[]))
        if ult_ab not in ab: ab.append(ult_ab)
        if 'fearless' not in ab: ab.append('fearless')
        v['ab']=ab; v['ult']=ult_ab
        v['lore']='Елітні: фінальна стадія розвитку з ультимативною навичкою. Бувають лише у вашого героя. '+u.get('lore','')
    v['stage']=stage; v['evo_only']=True; v['root']=k
    return v
for k in base:
    u=U[k]; ua=ult(u)
    a1=mk(u,1,ua); a2=mk(u,2,ua); a3=mk(u,3,ua,ult2(u,[ua,'fearless']))
    a1['evo']=k+'_e2'; a2['evo']=k+'_e3'
    U[k+'_e3']=a3
    U[k]['evo']=k+'_e1'
    U[k+'_e1']=a1; U[k+'_e2']=a2
json.dump(d,open(P,'w',encoding='utf-8'),ensure_ascii=False,separators=(',',':'))
print(len(base), len(U), U['archer_e3']['n'], U['archer_e3']['ab'], U['knight_e3']['ab'], U['archer_e3']['hp'])
