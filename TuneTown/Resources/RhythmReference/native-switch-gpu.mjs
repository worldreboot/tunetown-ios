// Switch-hold spline mesh modification and assembly using
// VisualBuilder.SetSectionVectors, CalculateSectionVertexWeights,
// and Dynamic.ApplySectionToMesh.
// Vertices stay in the source mesh's local frame. The bundled native shader
// performs bilinear deformation, normal rotation, root transform and track bend.
import {switchMaterialForRole,switchVertexDepth} from './native-switch-overlap.mjs';
import {buildSwitchPath} from './native-switch.mjs';

const f=Math.fround;
const clamp=(v,a=0,b=1)=>Math.max(a,Math.min(b,v));
const mix=(a,b,t)=>a+(b-a)*t;
export const SWITCH_GPU_VECTOR_LIMIT=256;
export const SWITCH_GPU_VECTORS_PER_SECTION=3;
export const SWITCH_GPU_SECTIONS_PER_BATCH=Math.floor(SWITCH_GPU_VECTOR_LIMIT/SWITCH_GPU_VECTORS_PER_SECTION);
const arcCache=new WeakMap();
const activePathCache=new WeakMap();
const geometryCache=new WeakMap();
export const SWITCH_FLICK_INNER_END_OFFSET=-0.07000000029802322;

/** GenerateReferenceInteractionPoints / GenerateInteractionPointsForTime
 * The active spline starts a tile half-height behind the last touch,
 * rather than retaining the consumed reference spline down the entire screen.
 * Original note.time/lane stay the coordinate origin when rebuilding its path.
 */
export function buildSwitchGPUActivePath(path,touchTime,startBufferDuration){
  const old=activePathCache.get(path);
  if(old?.touchTime===touchTime&&old?.startBufferDuration===startBufferDuration)return old.path;
  const note=path.note,source=note.points?.length?note.points:[{time:note.time,lane:note.lane},{time:note.end,lane:note.endLane??note.lane}];
  const end=source.at(-1),references=[];let changesLane=true;
  for(const p of source.slice(0,-1))if(p.time<end.time-.10000000149011612){references.push({...p});changesLane=p.lane!==end.lane;}
  if(changesLane)references.push({time:end.time-.10000000149011612,lane:end.lane,forced:true});
  references.push({time:end.time-.05000000074505806,lane:end.lane,forced:true},{...end});
  const points=[];let firstTime=touchTime,firstLane=note.lane,lastTime=end.time,lastLane=end.lane,hasFirst=false,hasLast=false;
  for(let i=0;i<references.length;i++){
    const p=references[i],previous=references[i-1],next=references[i+1];
    const nextTime=next?.time??p.time;if(touchTime>nextTime)continue;
    if(touchTime<=p.time){
      if(i===0){firstTime=p.time;firstLane=p.lane;hasFirst=true;if(next?.lane===p.lane&&!p.forced)continue;}
      else if(i===references.length-1){lastTime=p.time;lastLane=p.lane;hasLast=true;if(previous?.lane===p.lane&&!p.forced)continue;}
      else if(previous?.lane===p.lane&&next?.lane===p.lane&&!p.forced)continue;
      points.push({time:p.time,lane:p.lane});
    }else{
      const t=clamp((touchTime-p.time)/(nextTime-p.time||1));firstTime=mix(p.time,nextTime,t);firstLane=mix(p.lane,next?.lane??p.lane,t);hasFirst=true;
      if((next?.lane!==p.lane||p.forced)&&Math.abs(nextTime-touchTime)>=Math.max(Math.abs(nextTime-note.time),Math.abs(touchTime-note.time))*1e-6)points.push({time:firstTime,lane:firstLane});
    }
  }
  if(hasFirst)points.unshift({time:firstTime-startBufferDuration,lane:firstLane});
  if(points.length>3&&points[1].lane!==points[2].lane&&points[2].lane!==points[3].lane){
    const factor=clamp(1-Math.abs(points[2].time-points[1].time)/.05000000074505806);
    points[1]={time:mix(points[1].time,(points[0].time+points[2].time)*.5,factor),lane:mix(points[1].lane,(points[0].lane+points[2].lane)*.5,factor)};
  }
  if(hasLast)points.push({time:note.kind==='switch-hold-swipe'?lastTime+startBufferDuration:Math.max(lastTime,touchTime+startBufferDuration),lane:lastLane});
  if(points.length<2){points.length=0;points.push({time:touchTime-startBufferDuration,lane:end.lane},{time:touchTime+startBufferDuration,lane:end.lane});}
  const active=buildSwitchPath({...note,points},{worldSpeed:path.worldSpeed,laneWidth:path.laneWidth,tileWidth:path.tileWidth});
  activePathCache.set(path,{touchTime,startBufferDuration,path:active});return active;
}

/** Native three-vector ABI, including signed acos of splineTang, not tang.
 * tang determines the two strip edges; splineTang rotates source normals.
 */
export function writeSwitchSectionVectors(target,sectionIndex,start,end,tileWidth){
  if(!Number.isInteger(sectionIndex)||sectionIndex<0||sectionIndex>=SWITCH_GPU_SECTIONS_PER_BATCH)throw new RangeError('Switch section exceeds the native 256-vector shader array.');
  const offset=sectionIndex*12;
  if(target.length<offset+12)throw new RangeError('Switch vector target is too small.');
  const angle=p=>{const t=p.splineTangent??p.tangent;const a=f(Math.acos(clamp(t[0],-1,1)));return t[1]<=0?-a:a;};
  target.set([angle(start),angle(end),0,0],offset);
  for(const [i,p] of [start,end].entries()){
    const width=f(f(tileWidth*.5)*f(p.widthMultiplier??1));
    const x=f(f(p.tangent[1])*width),z=f(-f(p.tangent[0])*width);
    target.set([f(f(p.pos[0])-x),f(f(p.pos[1])-z),f(f(p.pos[0])+x),f(f(p.pos[1])+z)],offset+4+i*4);
  }
  return target;
}

// Browser-adapter boundary: the existing rounded path exposes sampled section
// points, not Unity's RhythmGameSplinePosition cursor. Arc lookup preserves that
// path and approximates MoveUpOrDownSplineByDistance at 96 steps per section.
function arcTable(path,sample){
  let table=arcCache.get(path);if(table)return table;
  table=[];let distance=0,previous;
  for(const section of path.sections)for(let i=0;i<=96;i++){
    const time=mix(section.startTime,section.endTime,i/96),point={...section.sample(i/96),time};
    if(previous)distance+=Math.hypot(point.pos[0]-previous.pos[0],point.pos[1]-previous.pos[1]);
    table.push({time,distance,point});previous=point;
  }
  if(!table.length)table.push({time:path.note.time,distance:0,point:{...sample(path,path.note.time),time:path.note.time}});
  arcCache.set(path,table);return table;
}
function distanceAtTime(table,time){
  const b=table.find(p=>p.time>=time)||table.at(-1),i=table.indexOf(b),a=table[Math.max(0,i-1)];
  return mix(a.distance,b.distance,a===b?0:clamp((time-a.time)/(b.time-a.time||1)));
}
function atDistance(table,distance,path,sample){
  const first=table[0],last=table.at(-1);
  if(distance<0||distance>last.distance){
    const edge=distance<0?first:last,p=edge.point,t=p.splineTangent??p.tangent,d=distance-edge.distance;
    const pos=[p.pos[0]+t[0]*d,p.pos[1]+t[1]*d];
    return {...p,pos,time:path.note.time+pos[1]/path.worldSpeed};
  }
  const b=table.find(p=>p.distance>=distance)||last,i=table.indexOf(b),a=table[Math.max(0,i-1)];
  const time=mix(a.time,b.time,a===b?0:(distance-a.distance)/(b.distance-a.distance||1));
  return {...sample(path,time),time};
}
const straightOffset=(p,d,path,widthMultiplier=1)=>{
  const t=p.splineTangent??p.tangent,pos=[p.pos[0]+t[0]*d,p.pos[1]+t[1]*d];
  return {...p,pos,tangent:t,splineTangent:t,widthMultiplier,time:path.note.time+pos[1]/path.worldSpeed};
};

/** Native weighted middle pool; six front and three end sections are allocated
 * separately by the visual builder, never added to individual curve weights.
 */
export function switchGPUSectionWeights(path,{startTime=path.note.time,endTime=path.note.end,time=0,travelSeconds=2,budget=41}={}){
  const center=time+travelSeconds,halfWindow=f(3/path.worldSpeed),window=[center-halfWindow,center+halfWindow],sections=[];
  for(const [sourceIndex,source] of path.sections.entries()){
    const start=Math.max(startTime,source.startTime),end=Math.min(endTime,source.endTime);
    if(end<=start)continue;
    const a=source.sample(0),b=source.sample(1),curve=Math.abs(a.tangent[0]*b.tangent[1]-a.tangent[1]*b.tangent[0])>1e-6;
    const intersects=source.startTime<=window[1]&&source.endTime>=window[0];
    const length=source.length??Math.hypot(b.pos[0]-a.pos[0],b.pos[1]-a.pos[1]);
    // The native curve branch remains weighted7 before the window, but resets
    // sections beginning after its far edge to1. Use each section's linear length.
    const weight=source.startTime>window[1]?1:curve?7:intersects?f(1+f(14*clamp(f(length/22.5)))):1;
    sections.push({sourceIndex,startTime:start,endTime:end,curve,weight,count:0});
  }
  const total=sections.reduce((sum,s)=>f(sum+s.weight),0);let assigned=0,remaining=budget;
  for(let i=0;i<sections.length;i++){
    const section=sections[i];let count=Math.max(2,Math.trunc(f(f(section.weight/total)*budget)));
    assigned+=count;if(i===sections.length-1&&assigned<budget)count+=budget-assigned;
    section.count=Math.max(0,Math.min(remaining,count));remaining-=section.count;
  }
  return {sections,budget,window,remaining};
}

/** Build role/endpoint descriptors before uploading geometry. All times are song
 * times, while endpoint pos remains relative to the note's original local root.
 * intermediateEndTime can supply the original IntermediateBeatsEndTime.
 */
export function switchGPUSectionPlan(manifest,path,sample,options={}){
  const {note=path.note,time=note.time,travelSeconds=2,holding=false,touchTime,consumedTime,checkpoint=false,deluxe=false,haze=false,tileWidth=path.tileWidth,intermediateEndTime=note.intermediateEndTime??note.end}=options;
  const touch=clamp(consumedTime??(holding?(touchTime??time):note.time),note.time,note.end);
  // GetStartBufferDuration reads the source corrected VisualStartTime.
  // Callers with layout borders pass it explicitly; the default is the native
  // half tile height/worldSpeed from GetInteractionVisualDefaultSizeInformation.
  const defaultHeight=path.laneWidth*(options.track?.config?.interactionVisualAreaHeightToWidthRatio??1);
  const startBufferDuration=options.startBufferDuration??note.startBufferDuration??f(defaultHeight/path.worldSpeed)*.5;
  path=buildSwitchGPUActivePath(path,touch,startBufferDuration);
  const rules=manifest.nativeRules,defs=manifest.definitions,meshes=manifest.meshes;
  const raw=role=>meshes[defs[role]?.mesh],regular=raw('BaseRepeatMesh');
  if(!regular||!path.sections.length)return {base:[],inner:[],haze:[],rim:[],weights:{sections:[]}};
  const referenceWidth=f((regular.sourceBounds?.m_Extent?.z??((regular.bounds.max[2]-regular.bounds.min[2])*.5))*2),yScale=f(tileWidth/referenceWidth);
  const vertexYOffset=f(f((regular.sourceBounds?.m_Extent?.y??((regular.bounds.max[1]-regular.bounds.min[1])*.5))*2)*yScale);
  // CacheMesh uses the front reference width for inner/haze
  // meshes. UniformStretch scales their longitudinal extent by tile/reference.
  const extent=role=>{const mesh=raw(role);if(!mesh)return 0;const reference=role.startsWith('Base')?mesh:raw('BaseFrontMesh');const width=reference.bounds.max[2]-reference.bounds.min[2];return (mesh.bounds.max[0]-mesh.bounds.min[0])*(defs[role].uniformStretch?tileWidth/width:1);};
  const table=arcTable(path,sample),endDistance=table.at(-1).distance;
  const point=d=>atDistance(table,d,path,sample),first=point(0),last=point(endDistance);
  const prefix=checkpoint?'CP':deluxe?'Deluxe':'',role=part=>`Base${part}Mesh${prefix}`;
  // Native builder sizes caps from the regular provider even when the selected
  // mesh family is CP/Deluxe; their shipped extents happen to be equal.
  const frontDistance=Math.min(endDistance,extent('BaseFrontMesh'));
  const backDistance=Math.max(frontDistance,endDistance-extent('BaseEndMesh'));
  const frontEnd=point(frontDistance),backStart=point(backDistance);
  const dotLength=extent('DotMesh'),dotEnd=point(Math.min(endDistance,distanceAtTime(table,touch)+dotLength*.5));
  const middleStart=dotEnd.time<=backStart.time?dotEnd:backStart;
  const innerLimit=intermediateEndTime+(note.kind==='switch-hold-swipe'?SWITCH_FLICK_INNER_END_OFFSET:0);
  const intermediate=point(Math.min(backDistance,distanceAtTime(table,innerLimit)));
  const innerEndStart=point(Math.max(0,distanceAtTime(table,intermediate.time)-extent('InnerEndMesh')));
  const middleEnd=innerEndStart.time>=middleStart.time?innerEndStart:middleStart;
  const repeats=options.repeatSections??rules.regularSections??50,perfectReserve=rules.sectionsToPerfectPoint??6,endReserve=rules.sectionsAtEnd??3;
  const weights=switchGPUSectionWeights(path,{startTime:middleStart.time,endTime:middleEnd.time,time:Math.min(time,note.end),travelSeconds,budget:Math.max(0,repeats-perfectReserve-endReserve)});
  // CreatePositionAtTime retains a section at a coincident start/end cursor.
  // Keep the fixed native mesh pool there, with zero-length endpoint vectors.
  if(!weights.sections.length&&weights.budget>0)weights.sections.push({sourceIndex:path.sections.length-1,startTime:middleStart.time,endTime:middleStart.time,curve:false,weight:1,count:weights.budget});
  const base=[{role:role('Front'),a:first,b:frontEnd,phase:'front'}],inner=[],hazeSections=[];
  const pushInterpolated=(out,role,a,b,count,phase)=>{for(let i=0;i<count;i++)out.push({role,a:{...sample(path,mix(a.time,b.time,i/count)),time:mix(a.time,b.time,i/count)},b:{...sample(path,mix(a.time,b.time,(i+1)/count)),time:mix(a.time,b.time,(i+1)/count)},phase});};
  pushInterpolated(base,role('Repeat'),frontEnd,middleStart,perfectReserve,'perfect-reserve');
  const dotStart=straightOffset(dotEnd,-dotLength,path);
  inner.push({role:'DotMesh',a:dotStart,b:{...dotEnd,tangent:dotEnd.splineTangent??dotEnd.tangent,widthMultiplier:1},phase:'dot'});
  if(haze){
    // Source front haze is a broad, separate quad centered half a dot behind
    // dotEnd. WidthMultiplier4 and longitudinal halfExtent*3 are native values.
    const center=straightOffset(dotEnd,-dotLength*.5,path),half=extent('HazeFrontMesh')*.5*3;
    hazeSections.push({role:'HazeFrontMesh',a:straightOffset(center,-half,path,4),b:straightOffset(center,half,path,4),phase:'haze-front'});
    hazeSections.push({role:'HazeRepeatMesh',a:center,b:middleStart,phase:'haze-bridge'});
  }
  for(const section of weights.sections)for(let i=0;i<section.count;i++){
    const ta=mix(section.startTime,section.endTime,i/section.count),tb=mix(section.startTime,section.endTime,(i+1)/section.count);
    const a={...sample(path,ta),time:ta},b={...sample(path,tb),time:tb};
    base.push({role:role('Repeat'),a,b,phase:'middle'});
    inner.push({role:'InnerRepeatMesh',a,b,phase:'middle'});
    if(haze)hazeSections.push({role:'HazeRepeatMesh',a,b,phase:'middle'});
  }
  // Native end reserves start at IntermediateBeatsEndTime, whereas the final
  // inner segment spans its preceding cap length. Source seam mapping joins
  // the base's first reserve mesh to the preceding middle mesh at that boundary.
  pushInterpolated(base,role('Repeat'),intermediate,backStart,endReserve,'end-reserve');
  base.push({role:role('End'),a:backStart,b:last,phase:'end'});
  inner.push({role:'InnerEndMesh',a:middleEnd,b:intermediate,phase:'inner-end'});
  if(haze)hazeSections.push({role:'HazeEndMesh',a:middleEnd,b:point(distanceAtTime(table,middleEnd.time)+extent('HazeEndMesh')),phase:'haze-end'});
  const rim=(checkpoint||deluxe)&&defs.BaseEndMeshRimCP?.mesh?base.map(s=>({...s,role:s.role.replace(/Mesh(?:CP|Deluxe)?$/,'MeshRimCP')})):[];
  // AddMesh rebases inner/haze mesh minY onto the RECALCULATED base top,
  // cancelling ModifyMesh's original vertexYOffset (retained as setup evidence).
  return {base,inner,haze:hazeSections,rim,weights,referenceWidth,yScale,vertexYOffset,tileWidth,topHeight:(regular.bounds.max[1]-regular.bounds.min[1])*yScale,touchTime:touch,startBufferDuration,activePath:path,boundaries:{first,frontEnd,dotStart,dotEnd,middleStart,middleEnd,intermediate,backStart,last}};
}

/** Retain source attributes and the native endpoint-vector ABI. Each submesh
 * has independent section numbering and uniform storage, capped at85sections.
 * There is deliberately no track.point call or CPU normal rotation here.
 */
export function buildSwitchGPUGeometry(manifest,path,sampleAtTime,options={}){
  if(!path||!sampleAtTime)return [];
  const plan=switchGPUSectionPlan(manifest,path,sampleAtTime,options),out=[];
  const defs=manifest.definitions,meshes=manifest.meshes;
  const key=[plan.tileWidth,Boolean(options.overlaps),...['base','rim','inner','haze'].map(group=>`${plan[group]?.[0]?.role}:${plan[group]?.length}`)].join('|');
  let cache=geometryCache.get(manifest);if(!cache){cache=new Map();geometryCache.set(manifest,cache);}
  const cached=cache.get(key);
  if(cached){
    // The native factory allocates source mesh attributes once. Dynamic update
    // only replaces endpoint vectors; avoid reconstructing/welding thousands of
    // identical vertices per note per frame in the browser as well.
    return cached.map(template=>{
      const vectors=new Float32Array(SWITCH_GPU_VECTOR_LIMIT*4);
      const sections=template.sections.map((metadata,i)=>{
        const section=plan[template.group][template.sectionStart+i];
        writeSwitchSectionVectors(vectors,i,section.a,section.b,plan.tileWidth);
        return {...section,index:i,vertexOffset:metadata.vertexOffset,vertexCount:metadata.vertexCount};
      });
      return {...template,vectors,sections};
    });
  }
  for(const group of ['base','rim','inner','haze']){
    const sourceSections=plan[group];if(!sourceSections?.length)continue;
    let batch,previous,sourceSectionIndex=0;
    const createBatch=role=>{
      const material=switchMaterialForRole(role,{overlaps:options.overlaps}).material;
      batch={material,role,group,sectionStart:sourceSectionIndex,vertices:[],normals:[],uv:[],uv2:[],uv3:[],tangents:[],indices:[],vectors:new Float32Array(SWITCH_GPU_VECTOR_LIMIT*4),vectorCount:0,vectorsPerSegment:3,sections:[]};
      out.push(batch);previous=null;
    };
    for(const section of sourceSections){
      const mesh=meshes[defs[section.role]?.mesh];if(!mesh)continue;
      if(!batch||batch.sections.length>=SWITCH_GPU_SECTIONS_PER_BATCH)createBatch(section.role);
      const sectionIndex=batch.sections.length,offset=batch.vertices.length/3,bounds=mesh.bounds;
      const center=bounds.min.map((v,i)=>(v+bounds.max[i])*.5),span=bounds.max[0]-bounds.min[0];
      const yOffset=group==='base'?0:plan.topHeight;
      writeSwitchSectionVectors(batch.vectors,sectionIndex,section.a,section.b,plan.tileWidth);
      batch.sections.push({...section,index:sectionIndex,vertexOffset:offset,vertexCount:mesh.vertices.length});
      batch.vectorCount=batch.sections.length*3;
      for(let i=0;i<mesh.vertices.length;i++){
        const vertex=mesh.vertices[i],normal=mesh.normals[i]??[0,1,0];
        batch.vertices.push(f(vertex[0]-center[0]),f((vertex[1]-bounds.min[1])*plan.yScale+yOffset),f(vertex[2]-center[2]));
        batch.normals.push(...normal);batch.uv.push(...mesh.uv[i]);batch.uv2.push(sectionIndex,0);
        // ModifyMesh does not clamp: outer haze/rim vertices can extend beyond
        // the nominal strip. Clamping here clips the source silhouette.
        batch.uv3.push(f(.5-(vertex[2]-center[2])/plan.referenceWidth),f(.5+(vertex[0]-center[0])/span));
        batch.tangents.push(switchVertexDepth(section.role,vertex,mesh),0,0);
      }
      const remap=new Map();
      if(previous&&group!=='haze'){
        // GenerateMappingsFromFrontOfMeshAToBackOfMeshB. Map each
        // incoming min-X seam to the preceding max-X seam. UV discontinuities
        // duplicate the PRECEDING vertex (with the incoming UV), preserving its
        // section/normal/depth attributes as the native factory does.
        const prev=previous.mesh,pbounds=prev.bounds,pSpan=pbounds.max[0]-pbounds.min[0],epsilon=f(.001);
        for(let i=0;i<mesh.vertices.length;i++){
          const v=mesh.vertices[i];if(Math.abs(v[0]-bounds.min[0])>=epsilon)continue;
          let match=-1,best=Infinity;
          for(let j=0;j<prev.vertices.length;j++){
            const p=prev.vertices[j],mappedX=mix(bounds.min[0],bounds.max[0],clamp((pbounds.max[0]-p[0])/pSpan));
            const d=(mappedX-v[0])**2+(p[1]-v[1])**2+(p[2]-v[2])**2;
            if(d<=best){best=d;match=j;}
          }
          if(match<0||Math.sqrt(best)>=epsilon)continue;
          let mapped=previous.offset+match;
          const differentUV=mesh.uv[i].some((v,k)=>Math.abs(v-prev.uv[match][k])>.0001);
          const duplicateUV=section.role.includes('Repeat');
          if(differentUV&&duplicateUV){
            const duplicate=batch.vertices.length/3;
            for(const [key,width] of [['vertices',3],['normals',3],['uv2',2],['uv3',2],['tangents',3]])batch[key].push(...batch[key].slice(mapped*width,mapped*width+width));
            batch.uv.push(...mesh.uv[i]);mapped=duplicate;
          }
          remap.set(i,mapped);
        }
      }
      for(const index of mesh.indices)batch.indices.push(remap.get(index)??offset+index);
      previous={mesh,offset};
      sourceSectionIndex++;
    }
  }
  cache.set(key,out);
  return out;
}
