// TrackGenerationTrackCreator.PopulateTrackSplineData,
// TrackSpline.GetPointAtProgress: original 20-point arc-length track.
export const clamp = (v, a=0, b=1) => Math.max(a, Math.min(b, v));
export function curveValue(keys, time, component) {
  const val = (key, prop) => component ? key[prop]?.[component] : key[prop];
  if (time <= keys[0].time) return val(keys[0], 'value');
  if (time >= keys.at(-1).time) return val(keys.at(-1), 'value');
  const i = keys.findIndex(k => k.time > time), a=keys[i-1], b=keys[i], dt=b.time-a.time, t=(time-a.time)/dt;
  const m0=val(a,'outSlope'),m1=val(b,'inSlope'),v0=val(a,'value'),v1=val(b,'value');
  // Unity uses infinite tangents for stepped animation keys. Export stores null.
  if(m0===null || m1===null) return v0;
  return (2*t**3-3*t*t+1)*v0+(t**3-2*t*t+t)*dt*m0+(-2*t**3+3*t*t)*v1+(t**3-t*t)*dt*m1;
}
export class NativeTrack {
  constructor(config,camera,width,height,laneCount=3) {
    if(!Number.isInteger(laneCount)||laneCount<1||laneCount>8)throw new RangeError('Unsupported lane count');
    this.laneCount=laneCount;this.centerLane=(laneCount-1)/2;
    this.config=config;this.camera=camera;this.width=width;this.height=height;
    this.tan=Math.tan(camera.fieldOfView*Math.PI/360);this.aspect=width/height;
    const bottomWidth=config.endWidth+config.endYFromBottom*(config.endWidth-config.startWidth)/(config.startYFromBottom-config.endYFromBottom);
    const bottomDepth=10/bottomWidth,startDepth=10/config.startWidth;
    const bottomY=-bottomDepth*this.tan,startY=(2*config.startYFromBottom-1)*startDepth*this.tan;
    this.fullWidth=20*this.tan*this.aspect;this.laneWidth=this.fullWidth/laneCount;
    const keys=config.curve,maxTime=keys.at(-1).time,maxValue=Math.max(...keys.map(k=>k.value));
    this.points=[];this.length=0;
    for(let i=config.divisions-1;i>=0;i--) {
      const t=maxTime*i/(config.divisions-1),p={x:0,y:bottomY+(startY-bottomY)*curveValue(keys,t)/maxValue,z:bottomDepth+(startDepth-bottomDepth)*t/maxTime-10};
      if(this.points.length){const a=this.points.at(-1);this.length+=Math.hypot(p.y-a.y,p.z-a.z);}
      p.distance=this.length;this.points.push(p);
    }
    const target=height*(1-config.perfectYFromBottom);
    for(let i=1;i<this.points.length;i++) {
      const a=this.points[i-1],b=this.points[i],ay=this.project(a).y,by=this.project(b).y;
      if(ay<=target && target<=by)this.perfectProgress=(a.distance+(b.distance-a.distance)*(target-ay)/(by-ay))/this.length;
    }
    const n=camera.near,f=camera.far,q=1/this.tan;
    // Unity looks along +Z; adapt its left-handed view to WebGL clip coordinates.
    this.view=new Float32Array([1,0,0,0,0,1,0,0,0,0,-1,0,0,0,-10,1]);
    this.vp=new Float32Array([q/this.aspect,0,0,0,0,q,0,0,0,0,(f+n)/(f-n),1,0,0,10*(f+n)/(f-n)-2*f*n/(f-n),10]);
  }
  sample(progress) {
    const distance=progress*this.length;let i=this.points.findIndex(p=>p.distance>=distance);if(i===0)i=1;else if(i<0)i=this.points.length-1;
    const a=this.points[i-1],b=this.points[i],l=b.distance-a.distance,t=(distance-a.distance)/l,dy=(b.y-a.y)/l,dz=(b.z-a.z)/l;
    return {x:0,y:a.y+(b.y-a.y)*t,z:a.z+(b.z-a.z)*t,dy,dz,ny:-dz,nz:dy,progress};
  }
  progress(songTime,noteTime,travelModifier=1,speed=this.config.timeToPerfect) {return this.perfectProgress+(songTime-noteTime)*this.perfectProgress/(speed*travelModifier);}
  project(p) { const d=p.z+10;return {x:this.width/2+p.x/d/this.tan/this.aspect*this.width/2,y:this.height/2-p.y/d/this.tan*this.height/2,depth:d}; }
  unproject(x,y){
    let a=0,b=1;for(let i=0;i<30;i++){const m=(a+b)/2;if(this.screen(m).y<y)a=m;else b=m;}
    const p=this.sample((a+b)/2),depth=p.z+10;
    return {x:(x-this.width/2)*depth*this.tan*this.aspect/(this.width/2),progress:(a+b)/2};
  }
  point(progress,lane=this.centerLane,across=0,up=0) {const p=this.sample(progress);return {...p,x:(lane-this.centerLane)*this.laneWidth+across,y:p.y+p.ny*up,z:p.z+p.nz*up};}
  screen(progress,lane=this.centerLane) {const p=this.point(progress,lane),s=this.project(p);return {...s,width:this.fullWidth/(p.z+10)/this.tan/this.aspect*this.width/2};}
  fade(progress) {return clamp((progress-this.config.fadeEndProgress)/(this.config.fadeStartProgress-this.config.fadeEndProgress));}
  fadeUniform() {const a=this.sample(this.config.fadeStartProgress),b=this.sample(this.config.fadeEndProgress);return [a.y,a.z,b.y-a.y,b.z-a.z];}
}

export function buildNoteLayout(notes,track,speed,spacingFraction,travelValue) {
  // GameInteractionController.CreateInteractionsInternal:
  // neighboring lane borders, simultaneous-note squaring, then CopySize passes.
  const rows=notes.map(n=>{
    const rate=track.perfectProgress/(speed*travelValue(n.beat)),worldRate=rate*track.length;
    const half=track.laneWidth*track.config.interactionVisualAreaHeightToWidthRatio/worldRate/2;
    return {note:n,rate,worldRate,defaultHeight:half*2*worldRate,start:n.time-half,end:n.end+(['hold','switch-hold'].includes(n.kind)?0:half)};
  }).sort((a,b)=>a.note.time-b.note.time||(a.note.sourceOrder??a.note.id)-(b.note.sourceOrder??b.note.id));
  const previous=new Map();
  for(const row of rows){const a=previous.get(row.note.lane);if(a&&row.start<a.end)a.after=row.before=(row.start+a.end)/2;previous.set(row.note.lane,row);}
  for(let i=0;i<rows.length;){let j=i+1;while(j<rows.length&&rows[j].note.beat===rows[i].note.beat)j++;
    const group=rows.slice(i,j),start=Math.max(...group.map(r=>Math.max(r.start,r.before??-Infinity))),end=Math.min(...group.map(r=>Math.min(r.end,r.after??Infinity)));
    for(const r of group){const half=Math.min(r.note.time-start,end-r.note.time)-track.laneWidth*spacingFraction*.5/r.worldRate;r.boundStart=r.note.time-half;r.boundEnd=r.note.end===r.note.time?r.note.time+half:Math.min(r.end,r.after??Infinity);}
    i=j;
  }
  const copy=(to,from)=>{to.boundStart=to.note.time-(from.note.time-from.boundStart);to.boundEnd=to.note.time+(from.boundEnd-from.note.end);};
  for(let i=1;i<rows.length;i++)if(rows[i].note.copySize===1)copy(rows[i],rows[i-1]);
  for(let i=rows.length-2;i>=0;i--)if(rows[i].note.copySize===2)copy(rows[i],rows[i+1]);
  return new Map(rows.map(r=>[r.note.id,{...r,start:Math.max(r.start,r.boundStart),end:Math.min(r.end,r.boundEnd)}]));
}
