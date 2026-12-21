const fs = require('node:fs');
const fsamp=48000, len=26*fsamp, tau=2*Math.PI, {sin,cos,exp,abs,sqrt,PI}=Math;
const midi=n=>440*2**((n-69)/12), sample=t=>Math.round(fsamp*t);
const clip=x=>Math.max(0,Math.min(1,x)), ease=x=>.5-.5*cos(PI*clip(x));
let seed=83771;
const rand=()=>{seed=(Math.imul(seed,1664525)+1013904223)>>>0;return seed/4294967296};
const L=new Float64Array(len),R=new Float64Array(len),bL=new Float64Array(len),bR=new Float64Array(len);
function route(pan,send){
  const a=cos(.25*PI*(1+pan)), b=sin(.25*PI*(1+pan));
  return (i,x)=>{L[i]+=x*a; R[i]+=x*b; bL[i]+=x*a*send; bR[i]+=x*b*send;}
}
function pad(on,off,attack,release,n,amp,pan,kind=0){
  let freq=midi(n); const layers=kind===1 ? 2:4;
  for(let part=0;part<layers;part++){
    const pos=kind===1?0:pan+[-.38,.30,.12,-.16][part];
    const emit=route(pos,kind===1?.18:.6);
    let phase=tau*rand(), drift=tau*rand(), sweep=rand()*.09+.055;
    const w=tau*freq/fsamp*(kind===1? [1,.9992][part]:[1,.99725,1.00133,1.0036][part]);
    const att=attack*(1+.14*rand()), rel=release*(1+.13*rand());
    const start=sample(on+rand()*.13),end=Math.min(len,sample(off+rel));
    const vel=amp/sqrt(layers);
    for(let i=start;i<end;i++){
      const t=i/fsamp, tt=(i-start)/fsamp;
      const breath=sin(drift+tau*t*sweep);
      const env=ease(tt/att)*ease((off+rel-t)/rel)*vel*(.87+.12*breath);
      phase+=w*(1+.00045*breath+.00019*sin(1.9*drift+3.85*t));
      const a=sin(phase),b=cos(phase),b2=2*b*b-1;
      const p2=2*a*b,p3=a*(2*b2+1),p4=2*p2*b2,p5=2*p3*b2-a;
      let body=kind===1? a+.5*p2+.215*p3+.051*p4 :
         a+(.27+.075*breath)*p2+(.14+.04*breath)*p3+.046*p4+.041*p5;
      emit(i,env*body);
    }
  }
}
// Split voicings let common tones ring between chapters.
for(const [on,off,att,rel,n,a] of [
  [-.5,5,2.4,2.6,38,.105],[5.05,11.5,2.45,2.4,35,.1],
  [11.3,17.55,2.65,2.85,31,.114],[17.56,20.72,2.25,1.45,33,.089],
  [20.44,23,1.35,3.2,38,.123]
])pad(on,off,att,rel,n,a,0,1);
for(const [on,off,att,rel,notes] of [
  [-.95,4.65,2.6,3.05,[50,57,64,66,73]],
  [4.72,10.8,2.86,3.35,[47,54,57,62,64,73]],
  [10.94,16.92,3.22,3.32,[43,50,59,62,66,69]],
  [16.93,20.3,2.38,2.33,[45,52,57,62,64,71]],
  [19.85,23.02,2.06,3.3,[50,57,59,64,66,69,74]]
]){
  const offset=rand()*.9;
  notes.forEach((n,j)=>pad(on+.13*j,off-.07*j,att,rel,n,
    (.065-(n-49)*.00092)*(.72+.29*rand()),.36*sin(offset+2.39*j)));
}
function chime(on,n,amp,pan,scale=1){
  const f=midi(n), lenSound=10*scale;
  const emit=route(pan,.8);
  const partials=[
    [1,.85,1.46,.012],[1.0014,.35,1.17,.013],[1.9984,.44,.77,.006],
    [3.005,.28,.48,.004],[4.014,.141,.31,.003],[5.436,.087,.24,.0027],
    [6.864,.047,.19,.0024],[8.788,.026,.12,.0018],[9.981,.015,.095,.0017]
  ];
  for(const [mul,vel,decay,attack] of partials){
    const start=sample(on), end=Math.min(len,start+sample(Math.min(lenSound,8.6*decay*scale)));
    const p=tau*rand(), w=tau*f*mul;
    for(let i=start;i<end;i++){
      const t=(i-start)/fsamp;
      const env=amp*vel*(1-exp(-t/attack))*exp(-t/(decay*scale));
      emit(i,env*sin(w*(t+.000024*(1-exp(-t/.011)))+p));
    }
  }
}
function bloom(on,n,amp){
  const f=midi(n),emit=route(0,.28); let lp=0,hp=0,ph=0;
  for(let i=sample(on);i<Math.min(len,sample(on+3));i++){
    const t=(i-sample(on))/fsamp;
    const p=tau*f*(t+.017*(1-exp(-t/.031)));
    lp+=.093*(2*rand()-1-lp);hp+=.031*(lp-hp);
    const pulse=(1-exp(-t/.012))*exp(-t/.39);
    emit(i,amp*(pulse*(sin(p)+.38*sin(2*p)+.11*sin(3*p))+
       1.5*(lp-hp)*exp(-t/.052)*ease(t/.004)));
  }
}
// Six landing points, with quieter, unaccented answers.
for(const [at,n,a] of [[1.5,38,.21],[7.5,35,.2],[10.5,42,.14],[14.6,43,.134],[16.8,38,.17],[21.4,38,.24]])bloom(at,n,a);
for(const k of [
 [1.5,69,.142,-.10,1.35],[1.544,74,.067,.13,1.38],
 [4.28,64,.061,.27],[4.89,66,.066,.19],
 [7.5,59,.135,-.15,1.35],[7.555,78,.052,.18,1.04],
 [10.5,74,.108,.13,1.31],[10.512,69,.057,-.29,1.27],
 [12.08,66,.047,.12,1.16],
 [14.6,71,.122,-.23,1.07],[15.68,69,.065,-.04,.84],
 [16.8,74,.13,.24,1.47],[16.837,66,.082,-.33,1.39],
 [19.06,64,.047,.11,1.4],[19.81,59,.044,-.2,1.22],
 [21.4,62,.16,-.19,1.7],[21.439,69,.112,.2,1.37],[21.49,76,.07,.01,1.19],
 [22.97,74,.071,-.03,1.45]
])chime(...k);
for(const p of [-.72,.72]){
 const emit=route(p,.68);let x=0,y=0,z=0;
 for(let i=0;i<len;i++){
   const t=i/fsamp;
   x+=.10*((rand()-.5)-x);y+=.15*(x-y);z+=.027*(y-z);
   let wind=.014;
   for(const [at,amp] of [[1.5,.038],[7.5,.052],[13,.033],[16.8,.028],[21.4,.075]]){
     const dt=t-at;wind+=amp*exp(-dt*dt/(dt>0?.4:2.4));
   }
   emit(i,wind*(y-z));
 }
}
// Stereo diffusion, 27 ms predelay, then a damped orthogonal FDN.
function diffuse(src,delay,g){
  for(let i=0;i<len;i++){
    const d=i>=delay?src[i-delay]:0;
    const a=src[i]-g*d;
    src[i]=a;
    out[i]=d+g*a;
  }
  src.set(out);
}
const out=new Float64Array(len);
for(const [buf,offset] of [[bL,0],[bR,14]])for(const [d,g] of [[133,.6],[309,.61],[491,.62],[743,.57]])diffuse(buf,d+offset,g);
const delays=[1741,1907,2137,2341,2729,2969,3259,3617];
const lines=delays.map(d=>new Float64Array(d)),ring=new Int32Array(8),lp=new Float64Array(8),base=new Float64Array(8),r=new Float64Array(8);
const gains=delays.map(d=>Math.pow(.001,d/(fsamp*4.55))/Math.sqrt(8));
const predelay=sample(.028);
for(let i=predelay;i<len;i++){
  const a=bL[i-predelay],b=bR[i-predelay];
  for(let j=0;j<8;j++){
    const u=lines[j][ring[j]];
    lp[j]+=.358*(u-lp[j]);base[j]+=.009*(lp[j]-base[j]);r[j]=lp[j]-.36*base[j];
  }
  L[i]+=.24*(r[1]+r[2]-r[4]+r[7]); R[i]+=.24*(r[0]-r[3]+r[5]+r[6]);
  for(let span=1;span<8;span*=2)for(let i0=0;i0<8;i0+=span*2)for(let j=i0;j<i0+span;j++){
    const x=r[j],y=r[j+span];r[j]=x+y;r[j+span]=x-y;
  }
  for(let j=0;j<8;j++){
    lines[j][ring[j]]=r[j]*gains[j]+(j%2?b:a)*(j%3?1:-1)*.64;
    if(++ring[j]>=delays[j])ring[j]=0;
  }
}
const raw=new Float32Array(2*len);let avgL=0,avgR=0;
for(let i=0;i<len;i++){
  const t=i/fsamp,env=ease(t/1.23)*ease((26-t)/3.1);
  avgL+=.0023*(L[i]-avgL);avgR+=.0023*(R[i]-avgR);
  raw[2*i]=env*(L[i]-avgL);raw[2*i+1]=env*(R[i]-avgR);
}
fs.writeFileSync('score-raw.f32',Buffer.from(raw.buffer));
