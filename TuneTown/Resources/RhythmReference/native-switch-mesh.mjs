// Legacy world-space browser adapter, retained for comparison/regression tests.
// Runtime Basic rendering now uses native-switch-basic.mjs and the native root.
// CPU implementation of the native basic spline-mesh path using configured
// mesh IDs, UVs, normals, lane-width ratio and bilinear corner deformation.
// Section weighting follows CalculateSectionVertexWeights. The native
// six Perfect-side and three tail-side reserve sections are folded into the
// boundary path sections because the browser path omits Unity's extra buffers.
import {switchVertexDepth} from './native-switch-overlap.mjs';
const clamp=(v,a=0,b=1)=>Math.max(a,Math.min(b,v));
const mix=(a,b,t)=>a+(b-a)*t;
const length=v=>Math.hypot(...v);
const normal=v=>{const n=length(v)||1;return v.map(x=>x/n);};
const arcCache=new WeakMap();

// Basic.BuildSplineMesh / RotateNormalByTangent.
// This native low-device path deliberately uses sign(angle), not sin(angle).
// Cosine magnitude uses +1/-1 according to the angle sign.
// Dynamic shader704 instead uses sin/cos, so do not share this with that path.
export function switchBasicNormal(source,start,end,along){
  const angle=point=>{const t=point.splineTangent??point.tangent;const value=Math.fround(Math.acos(clamp(t[0],-1,1)));return t[1]<=0?-value:value;};
  const a=angle(start),b=angle(end),theta=Math.fround(a+Math.fround(Math.fround(b-a)*Math.fround(clamp(along))));
  const cosine=Math.fround(Math.cos(theta)),sign=theta<0?-1:1;
  return [Math.fround(Math.fround(source[0]*cosine)-Math.fround(source[2]*sign)),source[1],Math.fround(Math.fround(source[0]*sign)+Math.fround(source[2]*cosine))];
}

function arcTable(path,sample){
  if(arcCache.has(path))return arcCache.get(path);
  const start=path.note.time,end=path.note.end,table=[];let distance=0,previous;
  for(let i=0;i<=240;i++){
    const time=mix(start,end,i/240),point=sample(path,time);
    if(previous)distance+=Math.hypot(point.pos[0]-previous.pos[0],point.pos[1]-previous.pos[1]);
    table.push({time,distance,point});previous=point;
  }
  arcCache.set(path,table);return table;
}
function byDistance(table,distance,sample,path){
  const end=table.at(-1),first=table[0];
  if(distance<0||distance>end.distance){
    const edge=distance<0?first:end,delta=distance-edge.distance,p=edge.point,tangent=p.tangent;
    const z=p.pos[1]+tangent[1]*delta;
    return {...p,pos:[p.pos[0]+tangent[0]*delta,z],time:path.note.time+z/path.worldSpeed};
  }
  const b=table.find(p=>p.distance>=distance)||end,i=table.indexOf(b),a=table[Math.max(0,i-1)];
  return {...sample(path,mix(a.time,b.time,a===b?0:(distance-a.distance)/(b.distance-a.distance||1))),time:mix(a.time,b.time,a===b?0:(distance-a.distance)/(b.distance-a.distance||1))};
}
function distanceAtTime(table,time){
  const b=table.find(p=>p.time>=time)||table.at(-1),i=table.indexOf(b),a=table[Math.max(0,i-1)];
  return mix(a.distance,b.distance,a===b?0:clamp((time-a.time)/(b.time-a.time||1)));
}

export function switchMeshSectionPlan(path,sample,{startTime=path.note.time,endTime=path.note.end,time=0,travelSeconds=2,repeatSections=80,perfectReserve=6,endReserve=3}={}){
  const center=time+travelSeconds,halfWindow=3/path.worldSpeed;
  const budget=Math.max(0,repeatSections-perfectReserve-endReserve),sections=[];
  for(const source of path.sections){
    const start=Math.max(source.startTime,startTime),end=Math.min(source.endTime,endTime);if(end<=start)continue;
    const a=source.sample(0),b=source.sample(1),curve=Math.abs(a.tangent[0]*b.tangent[1]-a.tangent[1]*b.tangent[0])>1e-6;
    const intersects=source.startTime<=center+halfWindow&&source.endTime>=center-halfWindow;
    const worldLength=Math.hypot(b.pos[0]-a.pos[0],b.pos[1]-a.pos[1]);
    // LinearSection.Length is distance, not a turn angle.
    const weight=curve?7:intersects?Math.fround(1+14*clamp(worldLength/22.5)):1;
    sections.push({startTime:start,endTime:end,curve,weight,count:0});
  }
  const total=Math.fround(sections.reduce((sum,s)=>Math.fround(sum+s.weight),0));
  let assigned=0,remaining=budget;
  for(let i=0;i<sections.length;i++){
    const section=sections[i];let count=Math.max(2,Math.trunc(Math.fround(Math.fround(section.weight/total)*budget)));
    assigned+=count;if(i===sections.length-1&&assigned<budget)count+=budget-assigned;
    // BuildSplineMesh separately clamps each requested section count by its
    // remaining pool, important for pathological very short adjacent sections.
    section.count=Math.min(remaining,count);remaining-=section.count;
  }
  if(sections.length){sections[0].count+=perfectReserve;sections.at(-1).count+=endReserve;}
  const segments=[];
  for(const section of sections)for(let i=0;i<section.count;i++){
    const a=mix(section.startTime,section.endTime,i/section.count),b=mix(section.startTime,section.endTime,(i+1)/section.count);
    segments.push({a:{...sample(path,a),time:a},b:{...sample(path,b),time:b}});
  }
  return {sections,segments,window:[center-halfWindow,center+halfWindow],budget};
}

export function buildSwitchGeometry(manifest,path,sampleAtTime,{note=path.note,track,time,speed=2,modifier=1,holding=false,touchTime,consumedTime,checkpoint=false,deluxe=false,haze=false}={}){
  if(!track||!path||!sampleAtTime)return [];
  const defs=manifest.definitions,meshes=manifest.meshes,rules=manifest.nativeRules;
  const raw=name=>meshes[defs[name]?.mesh];
  const repeat=raw('BaseRepeatMesh'),refWidth=repeat.bounds.max[2]-repeat.bounds.min[2];
  const tileWidth=track.laneWidth*rules.tileWidthLaneFraction,yScale=tileWidth/refWidth;
  const topHeight=(repeat.bounds.max[1]-repeat.bounds.min[1])*yScale;
  const table=arcTable(path,sampleAtTime),endDistance=table.at(-1).distance;
  const fromTime=clamp(consumedTime??(holding?(touchTime??time):note.time),note.time,note.end);
  const first=distanceAtTime(table,fromTime),last=endDistance;
  if(last-first<1e-6)return [];
  const batches=new Map();
  const batch=(material,role)=>{if(!batches.has(material))batches.set(material,{material,role,vertices:[],normals:[],uv:[],uv2:[],tangents:[],indices:[]});return batches.get(material);};
  const project=(pos,height)=>{
    const vertexTime=note.time+pos[1]/path.worldSpeed;
    const progress=track.progress(time,vertexTime,modifier,speed);
    const p=track.point(progress,note.lane,pos[0],height);
    return {p,vertexTime,progress};
  };
  const append=(role,start,end,material,heightOffset=0,points)=>{
    const source=raw(role);if(!source||end<=start)return;
    const output=batch(material,role),offset=output.vertices.length/3;
    const a=points?.a??byDistance(table,start,sampleAtTime,path),b=points?.b??byDistance(table,end,sampleAtTime,path);
    const corners=point=>{
      const t=point.tangent,w=tileWidth*.5*(point.widthMultiplier??1),px=t[1]*w,pz=-t[0]*w;
      return [[point.pos[0]-px,point.pos[1]-pz],[point.pos[0]+px,point.pos[1]+pz]];
    };
    const [al,ar]=corners(a),[bl,br]=corners(b),bounds=source.bounds;
    const center=bounds.min.map((v,i)=>(v+bounds.max[i])/2),span=bounds.max[0]-bounds.min[0];
    for(let i=0;i<source.vertices.length;i++){
      const v=source.vertices[i],n=source.normals[i];
      // Native ModifyMesh writes UV3 from centered source X/Z. Native basic
      // builder then interpolates the four path-edge corners by those values.
      const u=clamp(.5-(v[2]-center[2])/refWidth),along=clamp(.5+(v[0]-center[0])/span);
      const left=[mix(al[0],bl[0],along),mix(al[1],bl[1],along)];
      const right=[mix(ar[0],br[0],along),mix(ar[1],br[1],along)];
      const pos=[mix(left[0],right[0],u),mix(left[1],right[1],u)];
      const height=(v[1]-bounds.min[1])*yScale+heightOffset;
      const {p,vertexTime}=project(pos,height);
      output.vertices.push(p.x,p.y,p.z);output.uv.push(...source.uv[i]);output.uv2.push(vertexTime,0);
      output.tangents.push(switchVertexDepth(role,v,source),0,0);
      const [nx,ny,nz]=switchBasicNormal(n,a,b,along);
      output.normals.push(...normal([nx,ny*p.ny-nz*p.dy,ny*p.nz-nz*p.dz]));
    }
    for(const index of source.indices)output.indices.push(index+offset);
  };
  const prefix=checkpoint?'CP':deluxe?'Deluxe':'';
  const role=(part)=>prefix?`Base${part}Mesh${prefix}`:`Base${part}Mesh`;
  const capLength=name=>{const s=raw(name);return (s.bounds.max[0]-s.bounds.min[0])*yScale;};
  const front=capLength(role('Front')),back=capLength(role('End'));
  const capScale=Math.min(1,(last-first)/(front+back+1e-9));
  const bodyFirst=first+front*capScale,bodyLast=last-back*capScale;
  append(role('Front'),first,bodyFirst,'19');
  const count=rules.basicSections||80;
  const plan=switchMeshSectionPlan(path,sampleAtTime,{startTime:byDistance(table,bodyFirst,sampleAtTime,path).time,endTime:byDistance(table,bodyLast,sampleAtTime,path).time,time,travelSeconds:speed*modifier,repeatSections:count,perfectReserve:rules.sectionsToPerfectPoint||6,endReserve:rules.sectionsAtEnd||3});
  for(const segment of plan.segments)append(role('Repeat'),0,1,'19',0,segment);
  append(role('End'),bodyLast,last,'19');
  const dot=raw('DotMesh'),dotLength=(dot.bounds.max[0]-dot.bounds.min[0])*yScale;
  append('DotMesh',first-dotLength*.5,first+dotLength*.5,'25',topHeight);
  const innerCount=count-(rules.extraSections||9),innerEndLength=capLength('InnerEndMesh');
  const innerLast=Math.max(bodyFirst,last-innerEndLength);
  const innerPlan=switchMeshSectionPlan(path,sampleAtTime,{startTime:byDistance(table,bodyFirst,sampleAtTime,path).time,endTime:byDistance(table,innerLast,sampleAtTime,path).time,time,travelSeconds:speed*modifier,repeatSections:innerCount,perfectReserve:0,endReserve:0});
  for(const segment of innerPlan.segments)append('InnerRepeatMesh',0,1,'25',topHeight,segment);
  append('InnerEndMesh',innerLast,last,'25',topHeight);
  // This package has null separate rim meshes. CreateMeshes tests that exact
  // reference before adding a rim submesh; its CP base already carries the rim.
  if((checkpoint||deluxe)&&defs.BaseEndMeshRimCP?.mesh){
    append('BaseFrontMeshRimCP',first,bodyFirst,'27',topHeight);
    for(const segment of plan.segments)append('BaseRepeatMeshRimCP',0,1,'27',topHeight,segment);
    append('BaseEndMeshRimCP',bodyLast,last,'27',topHeight);
  }
  if(haze){
    // Native haze has a separate additive material and source meshes.
    const hf=capLength('HazeFrontMesh'),he=capLength('HazeEndMesh'),hstart=first-hf*.5,hend=last+he*.5;
    append('HazeFrontMesh',hstart,bodyFirst,'23',topHeight);
    for(const segment of plan.segments)append('HazeRepeatMesh',0,1,'23',topHeight,segment);
    append('HazeEndMesh',bodyLast,hend,'23',topHeight);
  }
  return [...batches.values()];
}
