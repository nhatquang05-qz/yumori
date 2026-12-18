import json,random,math,csv,statistics,sys
from pathlib import Path
from collections import Counter
B=json.loads(Path('balance.json').read_text(encoding='utf8'))
F=B['facilities'];Z=B['zones']; S=B['staff']; order=list(F); steps=B['path']
def rnd(x):return math.floor(x+.5)
def mult(n):return 1.0721523584**n*1.2**(n/25)/(1+n/100)**1.35
def staffcost(n):return rnd(S['upgrade_base_cost']*S['upgrade_cost_growth']**n)
def sim(speed=21,budget=.3,seed=41,stop=420,off=0,staff=True):
 rng=random.Random(seed)
 cash=500;hearts=idle=paid=exp=count=reserve=spent=staffspent=0;lv=1
 levels={k:0 for k in order[:7]};stafflv=Counter();sx=Counter();opened={};snap={};total_off=0
 ips=values=ids=weights=None
 def rates():
  nonlocal ips,values,ids,weights
  ids=list(levels);ids_by_type=Counter(F[k]['type'] for k in ids)
  factors={k:mult(n)*(1+S['revenue_bonus_per_level']*stafflv[F[k]['staff_id']]) for k,n in levels.items()}
  ips=sum(F[k]['base_income_per_sec']*factors[k] for k in ids)
  values=[F[k]['base_revenue']*factors[k] for k in ids]
  weights=[B['mix'][F[k]['type']]/ids_by_type[F[k]['type']] for k in ids]
 rates()
 next_service=6
 for t in range(1,stop*60+1):
  cash+=ips;idle+=ips;reserve+=ips*budget
  if off and t==601:
   total_off=ips*off;cash+=total_off
  if t>=next_service:
   next_service+=rng.uniform(.6,1.4)*60/speed
   j=rng.choices(range(len(ids)),weights)[0]
   k=ids[j];val=values[j];s=F[k]['staff_id'];n=stafflv[s]
   score=min(1,(n+.95*min(1,sx[s]/rnd(40*1.25**n)))/19) if s else 0
   hearts+=1+score+min(.5,val*(.0002+.0001*score))
   if s:sx[s]+=10
   cash+=val;paid+=val;exp+=8;count+=1;reserve+=val*budget
  if t%5==0:
   while lv<50 and exp>=rnd(100*1.22**(lv-1)):
    exp-=rnd(100*1.22**(lv-1));lv+=1
   if len(opened)<len(steps):
    k=steps[len(opened)];z=k in Z;f=Z[k] if z else F[k]
    cost=f['unlock_cost_coins' if z else 'construction_cost']
    if cash>=cost and lv>=f['unlock_resort_level'] and count>=f['required_guests_served']:
     opened[k]=t;cash-=cost;spent+=cost;exp+=60 if z else 50
     if not z:levels[k]=0;rates()
   if staff:
    available=sorted({F[k]['staff_id'] for k in ids}-{''},key=lambda s:(stafflv[s],s))
    s=available[0];cost=staffcost(stafflv[s])
    if stafflv[s]<19 and hearts>=cost:
     hearts-=cost;staffspent+=cost;stafflv[s]+=1;sx[s]=0;rates()
   if budget and t%15==0:
    changed=False
    for _ in range(50):
     cost,k=min((F[k]['upgrade_base_cost']*F[k]['cost_growth']**v,k) for k,v in levels.items())
     if min(cash,reserve)<cost:break
     cash-=cost;reserve-=cost;levels[k]+=1;exp+=12;changed=True
    if changed:rates()
  if t in (180,600,1800,3600,7200,10800,14400,18000,21600,25200):
   snap[t//60]=[len(levels)-7,count,lv,round(ips,2),round(cash,2),round(paid/(idle+paid)*100,2),sum(levels.values()),sum(stafflv.values()),round(hearts+staffspent,1),round(total_off,2)]
 return opened,snap
if __name__=='__main__':
 for v,b in [(21,.3),(21,0),(21,.6),(15,.3),(27,.3)]:
  o,s=sim(v,b)
  print(v,b,[round(t/60,1) for t in o.values()],s[30],s[180])

