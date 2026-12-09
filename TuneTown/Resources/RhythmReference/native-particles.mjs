// Browser simulation of serialized ParticleSystem modules, including
// deterministic random streams and ClampVelocity equations.
// Device auto-seeds and complete per-module random-stream scheduling are unobserved.
const clamp=(v,a=0,b=1)=>Math.min(b,Math.max(a,v));
const lerp=(a,b,p)=>a+(b-a)*p;
const identity=()=>[1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1];
const xyz=v=>[v?.x||0,v?.y||0,v?.z||0];
const plus=(a,b)=>a.map((v,i)=>v+b[i]);
const times=(a,b)=>a.map(v=>v*b);
const length=v=>Math.hypot(...v);
const normal=v=>times(v,1/(length(v)||1));
const matrixPoint=(m,p,w=1)=>[m[0]*p[0]+m[4]*p[1]+m[8]*p[2]+m[12]*w,m[1]*p[0]+m[5]*p[1]+m[9]*p[2]+m[13]*w,m[2]*p[0]+m[6]*p[1]+m[10]*p[2]+m[14]*w];
const matrixScale=m=>[Math.hypot(m[0],m[1],m[2]),Math.hypot(m[4],m[5],m[6]),Math.hypot(m[8],m[9],m[10])];
const mixMatrix=(a,b,p)=>a.map((v,i)=>lerp(v,b[i],p));
const f32=Math.fround;
const nativeRandomScale=f32(1/8388607); // Native immediate0x34000001; includes1.
export class UnityParticleRandom {
  constructor(seed=1){this.state=[seed>>>0];for(let i=1;i<4;i++)this.state.push((Math.imul(this.state[i-1],0x6c078965)+1)>>>0);}
  uint32(){const s=this.state,t=(s[0]^(s[0]<<11))>>>0,next=(t^(t>>>8)^s[3]^(s[3]>>>19))>>>0;this.state=[s[1],s[2],s[3],next];return next;}
  value(){return f32((this.uint32()&0x7fffff)*nativeRandomScale);}
}
export const unityParticleRandomFloat=seed=>new UnityParticleRandom(seed).value();
export const NATIVE_MAXIMUM_PARTICLE_TIMESTEP=.10000000149011612;
export function nativeParticleTimesteps(dt,maxStep=NATIVE_MAXIMUM_PARTICLE_TIMESTEP){
  const count=Math.max(1,Math.ceil(Math.abs(dt)/maxStep));return Array(count).fill(dt/count);
}

export function nativeClampVelocity(velocity,module,{dt,age=0,life=1,size=[1,1,1],random=.5}={}){
  const t=clamp(age/life),v=velocity.map(f32),dampen=clamp(module.dampen??1);
  // Limiter precedes drag; powf exponent is abs(dt)*30.
  const damping=f32(1-f32(Math.pow(f32(1-dampen),f32(Math.abs(dt)*30))));
  if(dampen>0){
    if(module.separateAxis)for(let i=0;i<3;i++){
      const limit=Math.abs(particleMinMax(module[['x','y','z'][i]],t,random)),speed=Math.abs(v[i]);
      if(speed>limit)v[i]=f32(Math.sign(v[i])*f32(speed+f32(damping*f32(limit-speed))));
    }else{
      const limit=Math.max(0,particleMinMax(module.magnitude,t,random)),speed=Math.hypot(...v);
      if(speed>limit&&speed>0){const next=f32(speed+f32(damping*f32(limit-speed)));for(let i=0;i<3;i++)v[i]=f32(v[i]/speed*next);}
    }
  }
  const drag=particleMinMax(module.drag,t,random),speed=Math.hypot(...v);
  if(drag&&speed>1e-15){
    // Native size multiplier is projected disk area, not diameter. Velocity
    // multiplier is speed squared, followed by a linear speed subtraction.
    const radius=f32(Math.max(...size)*.5),area=module.multiplyDragByParticleSize?f32(radius*f32(radius*f32(Math.PI))):1;
    const speedFactor=module.multiplyDragByParticleVelocity?f32(speed*speed):1;
    const next=Math.max(0,f32(speed-f32(dt*f32(f32(drag*area)*speedFactor))));
    for(let i=0;i<3;i++)v[i]=f32(v[i]/speed*next);
  }
  return v;
}

export function effectiveParticleMatrix(system,matrix,localScale,rotationMatrix){
  const d=system.data||system;
  if(d.scalingMode!==1&&d.scalingMode!==2)return [...matrix];
  const own=d.scalingMode===2?[1,1,1]:localScale||system.transformChain?.at(-1)?.scale||matrixScale(matrix),out=[...matrix];
  const rotation=d.scalingMode===2&&rotationMatrix?rotationMatrix:matrix;
  for(let axis=0;axis<3;axis++){
    const size=Math.hypot(rotation[axis*4],rotation[axis*4+1],rotation[axis*4+2]);
    for(let row=0;row<3;row++)out[axis*4+row]=(size?rotation[axis*4+row]/size:axis===row?1:0)*own[axis];
  }
  return out;
}

function bezier(a,b,c,d,t){const u=1-t;return u*u*u*a+3*u*u*t*b+3*u*t*t*c+t*t*t*d;}
export function particleCurve(keys,time){
  if(!keys?.length)return 0;
  if(time<=keys[0].time)return keys[0].value;
  if(time>=keys.at(-1).time)return keys.at(-1).value;
  const j=keys.findIndex(k=>k.time>time),a=keys[j-1],b=keys[j],dt=b.time-a.time;
  if(a.outSlope===null||b.inSlope===null||!Number.isFinite(a.outSlope)||!Number.isFinite(b.inSlope))return a.value;
  const t=(time-a.time)/dt;
  if((a.weightedMode&2)||(b.weightedMode&1)){
    const wa=(a.weightedMode&2)?a.outWeight:1/3,wb=(b.weightedMode&1)?b.inWeight:1/3;
    let lo=0,hi=1;for(let i=0;i<28;i++){const mid=(lo+hi)/2;if(bezier(0,wa,1-wb,1,mid)<t)lo=mid;else hi=mid;}
    return bezier(a.value,a.value+a.outSlope*dt*wa,b.value-b.inSlope*dt*wb,b.value,(lo+hi)/2);
  }
  return (2*t**3-3*t*t+1)*a.value+(t**3-2*t*t+t)*dt*a.outSlope+(-2*t**3+3*t*t)*b.value+(t**3-t*t)*dt*b.inSlope;
}
export function particleMinMax(curve,time=0,random=.5){
  if(!curve)return 0;
  switch(curve.minMaxState){
    case 1:return (curve.scalar??1)*particleCurve(curve.maxCurve?.m_Curve,time);
    case 2:return (curve.scalar??1)*lerp(particleCurve(curve.minCurve?.m_Curve,time),particleCurve(curve.maxCurve?.m_Curve,time),random);
    case 3:return lerp(curve.minScalar??0,curve.scalar??0,random);
    default:return curve.scalar??0;
  }
}
const color=v=>[v?.r??1,v?.g??1,v?.b??1,v?.a??1];
function gradientChannel(g,time,channel){
  const alpha=channel===3,n=g?.[alpha?'m_NumAlphaKeys':'m_NumColorKeys']||0;
  if(!n)return 1;
  const keys=Array.from({length:n},(_,i)=>({time:g[(alpha?'atime':'ctime')+i]/65535,value:color(g['key'+i])[channel]})).sort((a,b)=>a.time-b.time);
  if(time<=keys[0].time)return keys[0].value;
  if(time>=keys.at(-1).time)return keys.at(-1).value;
  const b=keys.findIndex(k=>k.time>time),a=keys[b-1];
  return g.m_Mode===1?a.value:lerp(a.value,keys[b].value,(time-a.time)/(keys[b].time-a.time));
}
export function particleGradient(gradient,time=0,random=.5){
  if(!gradient)return [1,1,1,1];
  const min=()=>[0,1,2,3].map(c=>gradientChannel(gradient.minGradient,time,c));
  const max=t=>[0,1,2,3].map(c=>gradientChannel(gradient.maxGradient,t,c));
  switch(gradient.minMaxState){
    case 1:return max(time);
    case 2:return color(gradient.minColor).map((v,i)=>lerp(v,color(gradient.maxColor)[i],random));
    case 3:{const a=min(),b=max(time);return a.map((v,i)=>lerp(v,b[i],random));}
    case 4:return max(random);
    default:return color(gradient.maxColor);
  }
}
function integral(curve,time,random){
  if(!curve||time<=0)return 0;
  if(curve.minMaxState===0||curve.minMaxState===3)return particleMinMax(curve,0,random)*time;
  const exact=keys=>{
    if(!keys?.length)return 0;
    let sum=keys[0].value*Math.min(time,Math.max(0,keys[0].time));
    for(let i=1;i<keys.length;i++){
      const a=keys[i-1],b=keys[i],dt=b.time-a.time;
      if(time<=a.time)break;
      const u=clamp((time-a.time)/dt);
      if(a.outSlope===null||b.inSlope===null){sum+=a.value*dt*u;continue;}
      const A=2*a.value-2*b.value+dt*(a.outSlope+b.inSlope),B=-3*a.value+3*b.value-dt*(2*a.outSlope+b.inSlope),C=dt*a.outSlope;
      sum+=dt*(A*u**4/4+B*u**3/3+C*u*u/2+a.value*u);
    }
    if(time>keys.at(-1).time)sum+=keys.at(-1).value*(time-Math.max(0,keys.at(-1).time));
    return sum;
  };
  if(![...(curve.minCurve?.m_Curve||[]),...(curve.maxCurve?.m_Curve||[])].some(k=>k.weightedMode)){
    const b=exact(curve.maxCurve?.m_Curve);return (curve.scalar??1)*(curve.minMaxState===2?lerp(exact(curve.minCurve?.m_Curve),b,random):b);
  }
  // Weighted Bézier quadrature is independent of the render frame rate.
  const n=24,h=time/n;let sum=particleMinMax(curve,0,random)+particleMinMax(curve,time,random);
  for(let i=1;i<n;i++)sum+=(i%2?4:2)*particleMinMax(curve,i*h,random);
  return sum*h/3;
}
function rotateEuler(p,euler){
  // Unity uses ZXY Euler rotation order for the shape transform.
  let [x,y,z]=p;const [rx,ry,rz]=euler;
  [x,y]=[x*Math.cos(rz)-y*Math.sin(rz),x*Math.sin(rz)+y*Math.cos(rz)];
  [y,z]=[y*Math.cos(rx)-z*Math.sin(rx),y*Math.sin(rx)+z*Math.cos(rx)];
  return [x*Math.cos(ry)+z*Math.sin(ry),y,-x*Math.sin(ry)+z*Math.cos(ry)];
}

export class ParticleEmitter {
  constructor(system,seed=1){this.system=system;this.data=system.data||system;this.seed=seed>>>0;this.reset();}
  reset(time=0){
    this.randomState=new UnityParticleRandom(this.seed);this.start=time;this.last=time;this.previousMatrix=null;this.live=[];this.fraction=0;this.first=true;this.physicsFrames=[];
    this.delay=particleMinMax(this.data.startDelay,0,this.random());this.rateRandom=this.random();this.distanceRandom=this.random();
    this.emitterVelocity=[0,0,0];this.localScale=null;this.startColor=null;this.sizeMultiplier=1;this.rotationMatrix=null;this.previousRotationMatrix=null;return this;
  }
  random(){return this.randomState.value();}
  phase(time){const d=this.data,speed=d.simulationSpeed||1,elapsed=(time-this.start)*speed-this.delay,duration=Math.max(1e-6,d.lengthInSec||1);return d.looping?((elapsed%duration)+duration)%duration/duration:clamp(elapsed/duration);}
  shape(){
    const shape=this.data.ShapeModule;if(!shape?.enabled)return {position:[0,0,0],direction:[0,0,1]};
    const radius=shape.radius?.value??1,arc=(shape.arc?.value??360)*Math.PI/180,angle=this.random()*arc;
    const inner=radius*(1-clamp(shape.radiusThickness??1)),r=Math.sqrt(lerp(inner*inner,radius*radius,this.random()));
    let p=[0,0,0],direction=[0,0,1];
    if(shape.type===12)p=[(this.random()*2-1)*radius,0,0];
    else if(shape.type===10){p=[r*Math.cos(angle),r*Math.sin(angle),0];direction=normal(p);}
    else if(shape.type===4||shape.type===8){
      p=[r*Math.cos(angle),r*Math.sin(angle),0];const a=(shape.angle??0)*Math.PI/180;
      direction=normal([Math.cos(angle)*Math.sin(a)*r/(radius||1),Math.sin(angle)*Math.sin(a)*r/(radius||1),Math.cos(a)]);
      if(shape.type===8)p=plus(p,times(direction,this.random()*(shape.length||0)));
    }else if(shape.type===5)p=[(this.random()-.5),(this.random()-.5),(this.random()-.5)];
    else {const z=this.random()*2-1,theta=this.random()*Math.PI*2;direction=[Math.sqrt(1-z*z)*Math.cos(theta),Math.sqrt(1-z*z)*Math.sin(theta),z];p=times(direction,Math.cbrt(this.random())*radius);}
    const s=shape.m_Scale||{x:1,y:1,z:1},e=xyz(shape.m_Rotation).map(v=>v*Math.PI/180);
    p=plus(rotateEuler(p.map((v,i)=>v*[s.x,s.y,s.z][i]),e),xyz(shape.m_Position));direction=rotateEuler(direction,e);
    const randomDirection=shape.randomDirectionAmount||0;
    if(randomDirection){const z=this.random()*2-1,a=this.random()*Math.PI*2,v=[Math.sqrt(1-z*z)*Math.cos(a),Math.sqrt(1-z*z)*Math.sin(a),z];direction=normal(direction.map((n,i)=>lerp(n,v[i],randomDirection)));}
    if(shape.sphericalDirectionAmount)direction=normal(direction.map((n,i)=>lerp(n,normal(p)[i],shape.sphericalDirectionAmount)));
    return {position:p,direction};
  }
  spawn(time,matrix,tint,rotationMatrix=this.rotationMatrix){
    const d=this.data,initial=d.InitialModule;if(!initial?.enabled)return;
    const speed=d.simulationSpeed||1,phase=this.phase(time),shape=this.shape(),world=d.moveWithTransform===1;
    const emissionMatrix=effectiveParticleMatrix(this.system,matrix,this.localScale,rotationMatrix),shapeOnly=d.scalingMode===2;
    const shapeWorld=matrixPoint(shapeOnly?matrix:emissionMatrix,shape.position);
    // Shape-only scaling stretches the emission volume, then particles move in
    // unscaled coordinates. A rotation hint preserves axes lost to native zero scales.
    const shapeOffset=shapeWorld.map((v,i)=>v-emissionMatrix[12+i]);
    const localPosition=shapeOnly?[0,1,2].map(axis=>shapeOffset.reduce((sum,v,row)=>sum+v*emissionMatrix[axis*4+row],0)):shape.position;
    const life=Math.max(0,particleMinMax(initial.startLifetime,phase,this.random()));if(!life)return;
    this.live=this.live.filter(p=>(time-p.birth)*speed<p.life);
    if(this.live.length>=Math.max(0,initial.maxNumParticles??1000))return;
    const sizeX=particleMinMax(initial.startSize,phase,this.random()),size=(initial.size3D?[sizeX,particleMinMax(initial.startSizeY,phase,this.random()),particleMinMax(initial.startSizeZ,phase,this.random())]:[sizeX,sizeX,sizeX]).map(v=>v*this.sizeMultiplier);
    let velocity=times(shape.direction,particleMinMax(initial.startSpeed,phase,this.random()));
    const rotation=initial.rotation3D?[particleMinMax(initial.startRotationX,phase,this.random()),particleMinMax(initial.startRotationY,phase,this.random()),particleMinMax(initial.startRotation,phase,this.random())]:[0,0,particleMinMax(initial.startRotation,phase,this.random())];
    if(this.random()<(initial.randomizeRotationDirection||0))for(let i=0;i<3;i++)rotation[i]*=-1;
    const inheritance=d.InheritVelocityModule,inheritRandom=this.random();
    if(world){velocity=matrixPoint(emissionMatrix,velocity,0);if(inheritance?.enabled&&inheritance.m_Mode===0)velocity=plus(velocity,times(this.emitterVelocity,particleMinMax(inheritance.m_Curve,0,inheritRandom)));}
    const uv=d.UVModule,startFrame=particleMinMax(uv?.startFrame,phase,this.random());
    const particle={birth:time,life,position:world?shapeWorld:localPosition,velocity,size,rotation,
      color:this.startColor?[...this.startColor]:particleGradient(initial.startColor,phase,this.random()).map((v,i)=>v*tint[i]),world,worldScale:matrixScale(emissionMatrix),
      randoms:Array.from({length:9},()=>this.random()),inheritRandom,startFrame,row:Math.floor(this.random()*(uv?.tilesY||1)),
      flipU:this.random()<(uv?.flipU||0),flipV:this.random()<(uv?.flipV||0),gravity:particleMinMax(initial.gravityModifier,phase,this.random()),
      physics:{frame:this.physicsFrames.length,time,position:world?[...shapeWorld]:[...localPosition],velocity:[...velocity]}};
    this.live.push(particle);
  }
  advance(time,matrix=identity(),{emitting=true,tint=[1,1,1,1],startColor=null,localScale=null,sizeMultiplier=1,rotationMatrix=null}={}){
    if(!Number.isFinite(time)||matrix.some(v=>!Number.isFinite(v)))return this;
    if(time<this.last-1e-8)this.reset(time);
    this.localScale=localScale;this.startColor=startColor;this.sizeMultiplier=sizeMultiplier;this.rotationMatrix=rotationMatrix;
    const d=this.data,speed=d.simulationSpeed||1,from=this.last,to=time,dt=Math.max(0,to-from),previous=this.previousMatrix||matrix;
    this.emitterVelocity=dt>0?times(matrixPoint(matrix,[0,0,0]).map((v,i)=>v-matrixPoint(previous,[0,0,0])[i]),1/dt):[0,0,0];
    const emission=d.EmissionModule,activeStart=this.start+this.delay/speed,activeEnd=d.looping?Infinity:activeStart+(d.lengthInSec||1)/speed,births=[];
    if(emitting&&emission?.enabled&&to>=activeStart){
      const a=Math.max(from,activeStart),b=Math.min(to,activeEnd),span=Math.max(0,b-a);
      if(span>0){
        // Subdivide variable-rate curves at most once per 1/60 simulated second.
        const variable=[emission.rateOverTime,emission.rateOverDistance].some(c=>c?.minMaxState===1||c?.minMaxState===2),steps=variable?Math.min(4096,Math.max(1,Math.ceil(span*speed*60))):1;
        for(let step=0;step<steps;step++){
          const t0=a+span*step/steps,t1=a+span*(step+1)/steps,middle=(t0+t1)/2;
          const rate=Math.max(0,particleMinMax(emission.rateOverTime,this.phase(middle),this.rateRandom));
          const distance=Math.max(0,particleMinMax(emission.rateOverDistance,this.phase(middle),this.distanceRandom));
          // Inherited velocity uses measured world emitter velocity in
          // Local, World and Shape spaces, multiplied by simulation dt.
          const amount=(rate+distance*length(this.emitterVelocity))*(t1-t0)*speed,before=this.fraction,total=before+amount,count=Math.floor(total+1e-10);
          for(let j=1;j<=Math.min(count,20000)&&births.length<20000;j++){const when=lerp(t0,t1,clamp((j-before)/(amount||1)));births.push({time:when,count:1});}
          this.fraction=Math.max(0,total-count);
        }
      }
      const duration=Math.max(1e-6,d.lengthInSec||1),elapsed0=(from-this.start)*speed-this.delay,elapsed1=(to-this.start)*speed-this.delay;
      const cycle0=d.looping?Math.max(0,Math.floor(elapsed0/duration)):0,cycle1=d.looping?Math.max(0,Math.floor(elapsed1/duration)):0;
      for(let cycle=cycle0;cycle<=Math.min(cycle1,cycle0+4096);cycle++)for(const burst of emission.m_Bursts||[]){
        const interval=burst.repeatInterval||.01,repeats=burst.cycleCount===0?Math.ceil(duration/interval):Math.max(1,burst.cycleCount||1);
        for(let j=0;j<Math.min(repeats,10000);j++){
          const age=cycle*duration+burst.time+j*interval;if(age>cycle*duration+duration)break;
          const when=activeStart+age/speed;
          if(when>to+1e-10||when<from-1e-10||(!this.first&&when<=from+1e-10)||when>activeEnd)continue;
          if(births.length<20000)births.push({time:when,burst});
        }
      }
    }
    births.sort((a,b)=>a.time-b.time);
    for(const birth of births){
      let count=birth.count;
      if(birth.burst)count=this.random()<=(birth.burst.probability??1)?Math.max(0,Math.round(particleMinMax(birth.burst.countCurve,this.phase(birth.time),this.random()))):0;
      const at=dt?clamp((birth.time-from)/dt):1,birthMatrix=mixMatrix(previous,matrix,at);
      const rotation=rotationMatrix&&this.previousRotationMatrix?mixMatrix(this.previousRotationMatrix,rotationMatrix,at):rotationMatrix;
      for(let i=0;i<Math.min(count,Math.max(0,d.InitialModule?.maxNumParticles??1000));i++)this.spawn(birth.time,birthMatrix,tint,rotation);
    }
    if(d.ClampVelocityModule?.enabled&&dt>0){let at=from;for(const step of nativeParticleTimesteps(dt*speed,this.system.maximumParticleTimestep)){const end=at+step/speed;this.physicsFrames.push({from:at,to:end});at=end;}}
    this.live=this.live.filter(p=>(time-p.birth)*speed<p.life);this.previousMatrix=[...matrix];this.previousRotationMatrix=rotationMatrix?[...rotationMatrix]:null;this.last=time;this.first=false;return this;
  }
  motion(p,age,size){
    const module=this.data.ClampVelocityModule;
    if(!module?.enabled)return plus(plus(p.position,times(p.velocity,age)),[0,-4.905*p.gravity*age*age,0]);
    const speed=this.data.simulationSpeed||1,target=p.birth+age/speed,cache=p.physics;
    if(target<cache.time-1e-10){cache.frame=0;cache.time=p.birth;cache.position=[...p.position];cache.velocity=[...p.velocity];}
    const integrate=(position,velocity,from,to)=>{
      const at=(from-p.birth)*speed,dt=(to-from)*speed,t=clamp(at/p.life),sizing=this.data.SizeModule;
      const factors=sizing?.enabled?(sizing.separateAxes?[sizing.curve,sizing.y,sizing.z]:[sizing.curve,sizing.curve,sizing.curve]):null;
      const currentSize=p.size.map((v,i)=>v*(factors?Math.max(0,particleMinMax(factors[i],t,p.randoms[sizing.separateAxes?i:0])):1));
      const v=[...velocity];v[1]=f32(v[1]-9.81*p.gravity*dt);
      const next=nativeClampVelocity(v,module,{dt,age:at,life:p.life,size:currentSize,random:p.randoms[6]});
      return {position:position.map((v,i)=>f32(v+f32(next[i]*dt))),velocity:next};
    };
    // Render-frame dt is divided into equal steps
    // only when simulation dt exceeds MaximumParticleTimestep (configured 0.1s).
    while(cache.frame<this.physicsFrames.length){
      const frame=this.physicsFrames[cache.frame],from=Math.max(cache.time,frame.from,p.birth);
      if(target<frame.to-1e-10)return target>from?integrate(cache.position,cache.velocity,from,target).position:[...cache.position];
      if(frame.to>from){const next=integrate(cache.position,cache.velocity,from,frame.to);cache.position=next.position;cache.velocity=next.velocity;cache.time=frame.to;}
      cache.frame++;
    }
    let position=[...cache.position],velocity=[...cache.velocity],from=cache.time;
    if(target>from)for(const dt of nativeParticleTimesteps((target-from)*speed,this.system.maximumParticleTimestep)){
      const to=from+dt/speed,next=integrate(position,velocity,from,to);position=next.position;velocity=next.velocity;from=to;
    }
    return position;
  }
  particles(time,matrix=this.previousMatrix||identity()){
    const d=this.data,speed=d.simulationSpeed||1,result=[],simulationMatrix=effectiveParticleMatrix(this.system,matrix,this.localScale,this.rotationMatrix);
    for(const p of this.live){
      const age=(time-p.birth)*speed;if(age<0||age>=p.life)continue;
      const t=clamp(age/p.life),size=[...p.size],module=d.SizeModule,rotation=[...p.rotation];
      if(module?.enabled){const factors=module.separateAxes?[module.curve,module.y,module.z]:[module.curve,module.curve,module.curve];for(let i=0;i<3;i++)size[i]*=Math.max(0,particleMinMax(factors[i],t,p.randoms[module.separateAxes?i:0]));}
      const angular=d.RotationModule;
      if(angular?.enabled){const curves=angular.separateAxes?[angular.x,angular.y,angular.curve]:[null,null,angular.curve];for(let i=0;i<3;i++)if(curves[i])rotation[i]+=integral(curves[i],t,p.randoms[1+i])*p.life;}
      const colors=d.ColorModule?.enabled?particleGradient(d.ColorModule.gradient,t,p.randoms[4]):[1,1,1,1];
      const rgba=p.color.map((v,i)=>Math.max(0,v*colors[i]));rgba[3]=clamp(rgba[3]);
      let position=this.motion(p,age,size);
      if(p.world&&d.InheritVelocityModule?.enabled&&d.InheritVelocityModule.m_Mode===1)position=plus(position,times(this.emitterVelocity,integral(d.InheritVelocityModule.m_Curve,t,p.inheritRandom)*p.life));
      if(!p.world)position=matrixPoint(simulationMatrix,position);
      // Local scaling applies this ParticleSystem transform's scale, excluding
      // ancestor scale from both the particle size and its shape/motion transform.
      const scale=d.scalingMode===2?[1,1,1]:d.scalingMode===1?matrixScale(simulationMatrix):p.world?p.worldScale:matrixScale(matrix);
      for(let i=0;i<3;i++)size[i]=Math.max(0,size[i]*scale[i]);
      let uv=[0,0,1,1];const sheet=d.UVModule;
      if(sheet?.enabled){
        const nx=Math.max(1,sheet.tilesX||1),ny=Math.max(1,sheet.tilesY||1),total=sheet.animationType===1?nx:nx*ny;
        let phase=t;if(sheet.timeMode===1){const a=sheet.speedRange?.x||0,b=sheet.speedRange?.y||1;phase=clamp((length(p.velocity)-a)/(b-a||1));}else if(sheet.timeMode===2)phase=age*(sheet.fps||30)/total;
        const frame=(p.startFrame+particleMinMax(sheet.frameOverTime,phase,p.randoms[5])*(sheet.cycles||1));
        const index=Math.floor(((frame%1)+1)%1*total),x=index%nx,y=sheet.animationType===1?(sheet.rowMode===1?p.row:sheet.rowIndex||0):Math.floor(index/nx);
        uv=[x/nx,1-(y+1)/ny,(x+1)/nx,1-y/ny];
      }
      if(p.flipU)[uv[0],uv[2]]=[uv[2],uv[0]];if(p.flipV)[uv[1],uv[3]]=[uv[3],uv[1]];
      result.push({position,size,rotation,color:rgba,uv,alignment:this.system.renderer?.m_RenderAlignment??0,
        pivot:xyz(this.system.renderer?.m_Pivot),material:this.system.materials?.[0]??null});
    }
    return result;
  }
}
