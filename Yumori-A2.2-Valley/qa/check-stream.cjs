const fs=require('fs'),assert=require('assert')
const d=JSON.parse(fs.readFileSync(process.argv[2],'utf8')),rows=require('../design/stream-trial.json').controls
const dist=(a,b)=>Math.hypot(a[0]-b[0],a[1]-b[1])
let path=[],min=Infinity,cl=[],arc=0,near
for(let i=0;i<rows.length-1;i++)for(let j=0;j<40;j++){
let a=rows[i],b=rows[i+1],p=rows[i-1]||a,n=rows[i+2]||b,t=j/40
let v=a.map((x,k)=>x+0.5*t*((b[k]-p[k])+t*((2*p[k]-5*x+4*b[k]-n[k])+t*(3*x-p[k]-3*b[k]+n[k]))))
if(path.length)arc+=dist(path.at(-1),v)
path.push(v)
}
path.push(rows.at(-1))
let marks=[];for(let [id,s] of Object.entries(d.sites))for(let [k,v] of Object.entries(s.local))if(/^(entry|exit|Q[123])$/.test(k))marks.push([id,k,[v[0]+s.center[0],v[1]+s.center[1]]])
for(let [id,k,p] of marks) for(let v of path){let gap=dist(p,v)-v[2]/2;if(gap<min){min=gap;near=[id,k,p,v]}}
let lanes=[]
for(let [id,l] of Object.entries(d.lanes))for(let i=1;i<l.length;i++){let a=l[i-1],b=l[i];for(let j=0;j<=50;j++){let p=a.map((x,k)=>x+(b[k]-x)*j/50);lanes.push([Math.min(...path.map(v=>dist(v,p)-v[2]/2)),id,p])}}
let kmax=0
for(let i=1;i<path.length-1;i++){
 let a=path[i-1],b=path[i],c=path[i+1],k=2*Math.abs((a[0]-b[0])*(c[1]-b[1])-(a[1]-b[1])*(c[0]-b[0]))/(dist(a,b)*dist(b,c)*dist(a,c));if(k*b[2]/2>kmax){kmax=k*b[2]/2;cl=b}
}
console.log({min,near,marks:marks.length,arc,kmax,cl,lanes:lanes.sort((a,b)=>a[0]-b[0]).slice(0,2)})
for(let [id,s] of Object.entries(d.sites)) {
 let g=Math.min(...path.map(v=>Math.hypot(...s.center.map((x,i)=>Math.max(0,Math.abs(v[i]-x)-s.size[i]/2)))-v[2]/2))
 if(g<1.5) console.log('near water:',id,g)
}
assert(marks.length===70 && min>0 && kmax<1 && lanes[0][0]>0)
for(let [name,{A,mid,B}] of Object.entries(d.bridges)){
 let i=path.findIndex(v=>dist(mid,v)<1e-6)
 assert(i>0 && i<path.length-1)
 let a=path[i-1],b=path[i+1]
 let dot=Math.abs((B[0]-A[0])*(b[0]-a[0])+(B[1]-A[1])*(b[1]-a[1]))/dist(A,B)/dist(a,b)
 console.log(name,'normalized |dot|',dot)
 assert(dot<0.005)
}
console.log("PASS / sampled geometry only")
