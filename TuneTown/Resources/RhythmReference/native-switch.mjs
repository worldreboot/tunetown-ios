// Switch-hold rule values; configuration: assets/visuals/switch-rules.json.
export const SWITCH_RULES={scores:{1:0,2:40,3:30,4:20,6:50},straightProximity:{6:1.5,2:1.5,3:1.7999999523162842,4:3},turningProximity:{6:.800000011920929,2:.800000011920929,3:1.7999999523162842,4:3},frequencyType:0,frequencySteps:{1:.25,2:.5,3:1,4:2},laneChangeLookaheadDistances:[-3,-1,-.5,.5,1,3],laneChangeAmountRequired:.07500000298023224};
export const isSwitchHold=n=>n.kind==='switch-hold'||n.kind==='switch-hold-swipe';
const clamp=(x,a=0,b=1)=>Math.max(a,Math.min(b,x));
const add=(a,b)=>[a[0]+b[0],a[1]+b[1]],sub=(a,b)=>[a[0]-b[0],a[1]-b[1]],mul=(a,s)=>[a[0]*s,a[1]*s];
const dot=(a,b)=>a[0]*b[0]+a[1]*b[1],cross=(a,b)=>a[0]*b[1]-a[1]*b[0],len=a=>Math.hypot(...a),norm=a=>len(a)>1e-10?mul(a,1/len(a)):[0,1],mix=(a,b,t)=>add(a,mul(sub(b,a),t));
function intersection(p,d,q,e){const c=cross(d,e);return Math.abs(c)<1e-8?mix(p,q,.5):add(p,mul(d,cross(sub(q,p),e)/c));}

export function switchTickTimes(note,bpm,rules=SWITCH_RULES){
  // InteractionInfo.SetupIntermediateBeatTimes passes trunc(startBeat+1), not
  // the raw start, into GenerateSwitchHoldIntermediateBeatScoringTimes.
  const start=Math.trunc(Math.fround(note.beat+1)),end=note.endBeat??note.end*bpm/60;
  const step=rules.frequencySteps[note.frequencyType??rules.frequencyType]??1;
  let first=start+start%step;
  if(Math.abs(Math.fround(first)-Math.fround(start))<Math.max(Math.abs(Math.fround(first)),Math.abs(Math.fround(start)))*1e-6||first===start)first+=step;
  const count=Math.max(0,Math.trunc(Math.fround(Math.fround((end-end%step)-first)/step))+1);
  const times=Array.from({length:count},(_,i)=>(first+Math.fround(step*Math.fround(i)))*60/bpm);
  // The native method intentionally repeats the penultimate timestamp.
  if(times.length>=2)times[times.length-1]=times[times.length-2];
  return times;
}

export function classifySwitchProximity(distance,laneChange,rules=SWITCH_RULES,tileWidth=1){
  for(const type of [6,2,3]){
    const a=rules.straightProximity[type],b=rules.turningProximity[type];
    if(distance<(a+(b-a)*clamp(laneChange))*tileWidth*.5)return type;
  }
  return 4;
}

// The native spline is a strip with rounded corners. Its inner/outer arcs share
// normalized lerps of the corrected perpendiculars, not a cubic.
function cornerData(a,p,b,width){
  const incoming=norm(sub(p,a)),outgoing=norm(sub(b,p)),turn=cross(incoming,outgoing);
  // Native compares incoming.y*outgoing.x-incoming.x*outgoing.y < 0.
  const curvesAway=turn>0,sign=curvesAway?1:-1,n0=mul([incoming[1],-incoming[0]],sign),n1=mul([outgoing[1],-outgoing[0]],sign),s=width*.5;
  const inset=s*Math.abs(cross(incoming,outgoing));
  const before=sub(p,mul(incoming,inset)),after=add(p,mul(outgoing,inset));
  const innerStart=sub(before,mul(n0,s)),innerEnd=sub(after,mul(n1,s));
  const outerStart=add(before,mul(n0,s)),outerEnd=add(after,mul(n1,s));
  const i=intersection(innerStart,incoming,innerEnd,outgoing),o=intersection(outerStart,incoming,outerEnd,outgoing);
  const innerHalf=len(sub(innerStart,i))*.5,outerHalf=len(sub(outerStart,o))*.5;
  const is=add(innerStart,mul(incoming,innerHalf)),ie=sub(innerEnd,mul(outgoing,innerHalf));
  const os=add(outerStart,mul(incoming,outerHalf)),oe=sub(outerEnd,mul(outgoing,outerHalf));
  return {incoming,outgoing,n0,n1,curvesAway,turn,innerStart:is,innerEnd:ie,outerStart:os,outerEnd:oe,innerHalf,outerHalf,center:p};
}
function refineCorner(c,previous,next,width){
  if(Math.abs(c.turn)<1e-7)return null;
  const {incoming,outgoing,n0,n1}=c,ratio=(n,d)=>d===0?0:n/d;
  // GenerateSplineInteractionPoints' second pass: projected
  // neighboring edge budgets replace an arbitrary corner-radius clamp.
  const innerBefore=ratio(c.innerHalf,previous.outerHalf+c.innerHalf)*dot(sub(previous.outerEnd,c.innerStart),incoming);
  const innerAfter=-ratio(c.innerHalf,c.innerHalf+next.outerHalf)*dot(sub(next.outerStart,c.innerEnd),outgoing);
  const outerBefore=ratio(c.outerHalf,previous.innerHalf+c.outerHalf)*dot(sub(previous.innerEnd,c.outerStart),incoming);
  const outerAfter=-ratio(c.outerHalf,c.outerHalf+next.innerHalf)*dot(sub(next.innerStart,c.outerEnd),outgoing);
  const innerTrim=clamp(Math.max(innerBefore,innerAfter),0,c.innerHalf),outerTrim=clamp(Math.max(outerBefore,outerAfter),0,c.outerHalf);
  const is=add(c.innerStart,mul(incoming,innerTrim)),ie=sub(c.innerEnd,mul(outgoing,innerTrim));
  const os=add(c.outerStart,mul(incoming,outerTrim)),oe=sub(c.outerEnd,mul(outgoing,outerTrim));
  const ic=intersection(is,mul(n0,-1),ie,mul(n1,-1)),oc=intersection(os,mul(n0,-1),oe,mul(n1,-1));
  const ir=len(sub(is,ic)),or=len(sub(os,oc));
  const sample=t=>{
    const n=norm(mix(n0,n1,t)),ip=add(ic,mul(n,ir)),op=add(oc,mul(n,or)),across=norm(sub(op,ip)),sign=c.curvesAway?1:-1;
    return {pos:mix(ip,op,.5),widthMultiplier:len(sub(op,ip))/width,tangent:[-across[1]*sign,across[0]*sign],splineTangent:norm(mix(incoming,outgoing,t))};
  };
  const start=sample(0),end=sample(1);
  if(![...start.pos,...end.pos].every(Number.isFinite)||end.pos[1]<=start.pos[1])return null;
  return {start,end,sample,center:c.center,innerTrim,outerTrim};
}

export function buildSwitchPath(note,{worldSpeed=1,laneWidth=1,tileWidth=laneWidth*.9}={}){
  const source=note.points?.length?note.points:[{time:note.time,lane:note.lane},{time:note.end,lane:note.endLane??note.lane}];
  const points=source.map(p=>({time:p.time,pos:[(p.lane-note.lane)*laneWidth,(p.time-note.time)*worldSpeed]}));
  const cornerPoints=points.map((p,i)=>cornerData(points[Math.max(0,i-1)].pos,p.pos,points[Math.min(points.length-1,i+1)].pos,tileWidth));
  const corners=cornerPoints.map((c,i)=>i&&i<points.length-1?refineCorner(c,cornerPoints[i-1],cornerPoints[i+1],tileWidth):null),sections=[];
  let cursor=points[0].pos;
  const linear=(a,b)=>{if(b[1]>a[1]+1e-9)sections.push({startTime:note.time+a[1]/worldSpeed,endTime:note.time+b[1]/worldSpeed,sample:t=>({pos:mix(a,b,t),tangent:norm(sub(b,a)),widthMultiplier:1})});};
  for(let i=1;i<points.length;i++){
    const c=corners[i];
    if(c){linear(cursor,c.start.pos);sections.push({startTime:note.time+c.start.pos[1]/worldSpeed,endTime:note.time+c.end.pos[1]/worldSpeed,sample:c.sample});cursor=c.end.pos;}
    else {linear(cursor,points[i].pos);cursor=points[i].pos;}
  }
  const path={note,laneWidth,tileWidth,worldSpeed,points,corners,sections,arc:[],length:0};
  let prev;
  for(const s of sections)for(let i=0;i<=96;i++){const t=s.startTime+(s.endTime-s.startTime)*i/96,p=s.sample(i/96).pos;if(prev)path.length+=len(sub(p,prev));path.arc.push({time:t,pos:p,distance:path.length});prev=p;}
  return path;
}

export function sampleSwitchPath(path,time){
  const sections=path.sections;if(!sections.length)return {pos:[0,0],lane:path.note.lane,tangent:[0,1],widthMultiplier:1,time};
  const section=sections.find(s=>time<=s.endTime)||sections.at(-1),t=clamp((time-section.startTime)/(section.endTime-section.startTime));
  const p=section.sample(t);return {...p,lane:path.note.lane+p.pos[0]/path.laneWidth,time};
}
export function switchLaneAt(note,time,path){
  if(path)return sampleSwitchPath(path,time).lane;
  const points=note.points?.length?note.points:[{time:note.time,lane:note.lane},{time:note.end,lane:note.endLane??note.lane}];
  const b=points.find(p=>p.time>=time)||points.at(-1),i=points.indexOf(b),a=points[Math.max(0,i-1)];
  return a.lane+(b.lane-a.lane)*(a===b?0:clamp((time-a.time)/(b.time-a.time)));
}
export function switchFeedbackLane(note,time,pointerLane,path){
  // CalculateLaneOffsetAtTime: feedback follows one
  // quarter of the displacement from reference spline to the active finger.
  const lane=switchLaneAt(note,time,path);return pointerLane===undefined?lane:lane+(pointerLane-lane)*.25;
}
export function switchLaneChangeLerp(path,time,rules=SWITCH_RULES){
  if(!path.arc.length)return 0;
  const sample=sampleSwitchPath(path,time),after=path.arc.find(p=>p.time>=time)||path.arc.at(-1),j=path.arc.indexOf(after),before=path.arc[Math.max(0,j-1)];
  const distance=before.distance+(after.distance-before.distance)*(before===after?0:clamp((time-before.time)/(after.time-before.time)));
  let amount=0;
  for(const offset of rules.laneChangeLookaheadDistances){const d=clamp(distance+offset,0,path.length),b=path.arc.find(p=>p.distance>=d)||path.arc.at(-1),i=path.arc.indexOf(b),a=path.arc[Math.max(0,i-1)],x=a.pos[0]+(b.pos[0]-a.pos[0])*(a===b?0:clamp((d-a.distance)/(b.distance-a.distance||1)));amount=Math.max(amount,Math.abs(x-sample.pos[0])/rules.laneChangeAmountRequired);}
  return clamp(amount);
}
