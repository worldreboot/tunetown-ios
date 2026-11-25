// Interaction overlap selection and mesh positioning,
// RhythmGameSplineVisualElement.ActivateForInteraction and
// RhythmGameSplineMeshFactory.Setup / SetTopVertDepthValue.
import {isSwitchHold} from './native-switch.mjs';
const f=Math.fround;
export const SWITCH_DEPTH=Object.freeze({baseDefault:f(.1),baseTop:.5,inner:1,rim:1,offsetStart:f(.4),topTolerance:f(.001)});
export const FLOAT_MIN_DENORMAL=1.401298464324817e-45;

// Inlined Unity Mathf.Approximately: strict '<', float32 arithmetic, and the
// device's Mathf.Epsilon * 8 floor. Supplying that epsilon preserves devices
// that flush subnormals; ordinary positive chart beats use the relative term.
export function switchBeatsApproximately(a,b,epsilon=FLOAT_MIN_DENORMAL){
  a=f(a);b=f(b);
  return Math.abs(f(b-a))<Math.max(f(f(1e-6)*Math.max(Math.abs(a),Math.abs(b))),f(epsilon*8));
}
export function switchDepthOffset(beatProgress){
  const t=f(beatProgress);
  if(t<0)return SWITCH_DEPTH.offsetStart;
  if(t>1)return 0;
  // MathUtils.Interpclamp: separate FMUL then FADD (not an FMA).
  return f(f(-SWITCH_DEPTH.offsetStart*t)+SWITCH_DEPTH.offsetStart);
}

function pointBeat(point,bpm){
  const beat=point.beat??(Number.isFinite(bpm)?point.time*bpm/60:undefined);
  if(!Number.isFinite(beat))throw new TypeError('Switch control points require beat values, or time and BPM.');
  return f(beat);
}
function interactionBeats(note,bpm){
  const start=note.beat??(Number.isFinite(bpm)?note.time*bpm/60:undefined);
  const end=note.endBeat??(Number.isFinite(bpm)?note.end*bpm/60:start);
  if(!Number.isFinite(start)||!Number.isFinite(end))throw new TypeError('Interactions require start/end beats, or time and BPM.');
  return {start:f(start),end:f(end)};
}

/** Return native overlap/depth metadata without mutating chart notes.
 * Use all interactions, including ordinary taps, so the last START beat is
 * the same denominator as the native list. sourceOrder restores that list
 * after the browser's time/lane sort. The optional denominator is for callers
 * that already retain the original complete interaction list elsewhere.
 */
export function classifySwitchOverlaps(notes,{bpm,nativeLastInteractionStartBeat,epsilon=FLOAT_MIN_DENORMAL}={}){
  const rows=notes.map((note,index)=>({note,index,id:note.id??index,order:note.sourceOrder??index,...interactionBeats(note,bpm)})).sort((a,b)=>a.order-b.order||a.index-b.index);
  const lastStart=f(nativeLastInteractionStartBeat??rows.at(-1)?.start??0),byId=new Map(),pairs=[];
  for(const row of rows){
    byId.set(row.id,{overlaps:false,beatProgress:0,depthOffset:SWITCH_DEPTH.offsetStart});
    if(isSwitchHold(row.note)){
      const points=row.note.points;
      if(!points?.length)throw new TypeError('Original switch control points are required for overlap classification.');
      row.points=points.map(p=>({beat:pointBeat(p,bpm),lane:p.lane}));
    }
  }
  for(let i=0;i<rows.length;i++){
    const a=rows[i];if(!a.points)continue;
    for(let j=i+1;j<rows.length;j++){
      const b=rows[j];if(a.end<b.start)break;
      if(!b.points)continue;
      let matched=false;
      for(let ai=0;ai<a.points.length&&!matched;ai++){
        const ap=a.points[ai];
        for(let bi=0;bi<b.points.length;bi++){
          const bp=b.points[bi];
          if(switchBeatsApproximately(ap.beat,bp.beat,epsilon)){
            // Native checks either NEXT lane against the other's current lane.
            // Sharing a current lane, or merely crossing between beats, does
            // not set the native SwitchHoldOverlapsWithAnother flag.
            if(b.points[bi+1]?.lane===ap.lane||a.points[ai+1]?.lane===bp.lane){matched=true;break;}
          }else if(ap.beat<bp.beat)break;
        }
      }
      if(matched){
        pairs.push([a.id,b.id]);
        for(const row of [a,b]){
          const beatProgress=f(row.start/lastStart);
          byId.set(row.id,{overlaps:true,beatProgress,depthOffset:switchDepthOffset(beatProgress)});
        }
      }
    }
  }
  return {byId,pairs,nativeLastInteractionStartBeat:lastStart};
}

function materialRole(role){
  if(role==='rim'||role.includes('Rim'))return 'rim';
  if(role==='inner'||role==='DotMesh'||role.startsWith('Inner'))return 'inner';
  if(role==='haze'||role.startsWith('Haze'))return 'haze';
  if(role==='base'||role.startsWith('Base'))return 'base';
  throw new RangeError(`Unknown source switch role ${role}`);
}
/** Original provider enums are stable across the device/basic substitution. */
export function switchMaterialForRole(role,{basic=false,overlaps=false}={}){
  const r=materialRole(role),depth=overlaps&&(r==='base'||r==='rim');
  const nativeEnum=r==='base'?(depth?21:20):r==='rim'?(depth?28:27):r==='inner'?22:23;
  const material=r==='base'?(depth?(basic?'21':'20'):(basic?'19':'18')):r==='rim'?(depth?(basic?'29':'28'):(basic?'27':'26')):r==='inner'?(basic?'25':'24'):(basic?'23':'22');
  return {material,shader:r==='haze'?(basic?'716':'710'):depth?(basic?'709':'719'):(basic?'690':'704'),nativeEnum};
}
/** Source tangent.x before deformation. Only regular BaseRepeatMesh receives
 * the top-face override; CP/Deluxe variants were cloned before that override.
 * Haze shaders do not consume tangent depth; zero is an unused placeholder.
 */
export function switchVertexDepth(role,vertex,mesh){
  const r=materialRole(role);
  if(r==='inner')return SWITCH_DEPTH.inner;
  if(r==='rim')return SWITCH_DEPTH.rim;
  if(r==='haze')return 0;
  if(role==='BaseRepeatMesh'){
    if(!mesh?.bounds)throw new TypeError('Source bounds are required for the regular repeat top-depth test.');
    if(Math.abs(f(f(vertex[1])-f(mesh.bounds.max[1])))<SWITCH_DEPTH.topTolerance)return SWITCH_DEPTH.baseTop;
  }
  return SWITCH_DEPTH.baseDefault;
}
