from simulate import *
out=Path('package');out.mkdir(exist_ok=True)
profiles=[('base',21,.3,0,True),('save',21,0,0,True),('invest',21,.6,0,True),('slow',15,.3,0,True),('fast',27,.3,0,True),('offline8h',21,.3,7200,True),('no_staff',21,.3,0,False),('no_upgrades',21,0,0,False)]
seeds=[17,29,41,53,67,73,83,97,109,127]
def write(name,header,rows):
 with open(out/name,'w',encoding='utf-8-sig',newline='') as f:csv.writer(f).writerows([header]+rows)
def run():
 raw=[];snap=[];summary={}
 for name,v,b,off,staff in profiles:
  results=[]
  for seed in seeds:
   o,s=sim(v,b,seed,420,off,staff)
   assert len(o)==12 and list(o)==steps
   a=[round(o[k]/60,3) for k in steps]
   raw.append([name,v,b,seed]+a)
   results.append((a,s))
   for t,stats in s.items():snap.append([name,seed,t]+stats)
  med=lambda items:round(statistics.median(items),3)
  summary[name]=dict(times=[med(i) for i in zip(*(x[0] for x in results))],low=min(x[0][-1] for x in results),high=max(x[0][-1] for x in results),snap={t:[med(i) for i in zip(*(x[1][t] for x in results))] for t in s})
  print(name,summary[name]['times'],summary[name]['snap'][180][5])
 write('milestones.csv',['scenario','services_per_min','upgrade_fraction','seed']+[k+'_min' for k in steps],raw)
 write('snapshots.csv',['scenario','seed','online_min','expansions','services','resort_level','idle_per_s','wallet','service_share_pct_online','building_upgrades','staff_upgrades','hearts_earned','offline_coins'],snap)
 Path('summary.json').write_text(json.dumps(summary))
if __name__=='__main__':run()

