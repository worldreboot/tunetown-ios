import {sampleSwitchPath} from './native-switch.mjs';
import {nativeSwitchTransform,nativeSwitchTimeToDistance,nativeTrackSpeeds} from './native-track-transform.mjs';
import {compose,multiply} from './original-effects.mjs';

// scene:614 UpArrow serialized Bounds and element140907. Source
// bounds (rather than quantized vertex extrema) drive MeshElementCacheData.
// Body lift uses BaseRepeatMesh519, per SetupForSwitchHoldFlickInteraction.
export const SOURCE_SWITCH_ARROW=Object.freeze({
  widthScale:0.6000000238418579,
  bounds:{center:[2.9802322387695312e-8,9.313225746154785e-10,-1.9371509552001953e-7],extent:[0.30854177474975586,0.019996019080281258,0.29768091440200806]},
  bodyBounds:{extent:[0.3252790570259094,0.09460326284170151,0.5000151991844177]},
  tileWidthFraction:0.8999999761581421,
  // InteractionUtils.CalculateFlickAngle direction table.
  angleDegrees:[0,0,180,270,90,315,45,135,225],
});
export const SOURCE_SWITCH_ARROW_HAZE=Object.freeze({
  widthScale:0.8999999761581421,
  bounds:{center:[0,-2.20252105442853e-9,0],extent:[0.4856412410736084,0.000014887277757225093,0.48764586448669434]},
  heightScale:1.100000023841858,
  childLocalY:-0.0980837345123291,
});
const clamp=x=>Math.max(0,Math.min(1,x));
const cache=new WeakMap();

// CalculateSpriteMeshHeightOffset: extentY * tileWidth/sizeZ * .75.
export function switchArrowHeightOffset(laneWidth,bodyBounds=SOURCE_SWITCH_ARROW.bodyBounds){
  return bodyBounds.extent[1]*(laneWidth*SOURCE_SWITCH_ARROW.tileWidthFraction/(bodyBounds.extent[2]*2))*.75;
}

function geometry(raw,laneWidth,settings){
  const bounds=settings.sourceBounds??SOURCE_SWITCH_ARROW.bounds,widthScale=settings.widthScale??SOURCE_SWITCH_ARROW.widthScale;
  const upOffset=settings.upOffset??switchArrowHeightOffset(laneWidth,settings.bodyBounds);
  const key=JSON.stringify([laneWidth,bounds,widthScale,upOffset]);
  let variants=cache.get(raw);if(!variants){variants=new Map();cache.set(raw,variants);}
  if(variants.has(key))return variants.get(key);
  const size=bounds.extent.map(v=>v*2),width=laneWidth*widthScale,scale=width/size[2],height=size[0]*scale;
  const vertices=new Float32Array(raw.vertices.length*3);
  // CacheData.ctor normalizes each original component to
  // Bounds.min/size. CreateMesh(float,float) then maps across=-Z,
  // height=Y above Bounds.min, longitudinal=X centered on the arrow origin.
  raw.vertices.forEach((v,index)=>{
    const p=v.map((x,i)=>size[i]?clamp((x-(bounds.center[i]-bounds.extent[i]))/size[i]):0);
    vertices.set([width*(.5-p[2]),size[1]*scale*p[1]+upOffset,height*(p[0]-.5)],index*3);
  });
  // The native method updates only vertices and Bounds; source mesh normals
  // are retained. The arrow's local Y rotation/root matrix transforms them.
  const result={vertices,normals:new Float32Array(raw.normals.flat()),uv:new Float32Array(raw.uv.flat()),indices:new Uint16Array(raw.indices),width,height,upOffset};
  variants.set(key,result);return result;
}

/** Rigid native switch-flick arrow, suitable for the original note shader.
 * Return arrays in arrow-local space and bind both returned Unity matrices.
 * Keep source track bend/fade in the shader; do not arc-project these vertices.
 * settings.normalizedSpeed can be the exact nativeTrackSpeeds result used by
 * the body, otherwise settings.speed/modifier calculate the same source rate.
 */
export function buildSwitchArrowGeometry(raw,track,path,note,time,arrowFeedback={},settings={}){
  const normalizedSpeed=settings.normalizedSpeed??nativeTrackSpeeds(track,settings.modifier??1,settings.speed??track.config.timeToPerfect).normalizedSpeed;
  const root=nativeSwitchTransform(track,{startTime:note.time,endTime:note.end,lane:note.lane,normalizedSpeed},time);
  // ActivateForHoldInteraction: X from reference-spline endpoint,
  // Z explicitly from duration*worldSpeed; arrow child/position-root Y are0
  // in prefab22327. UpdateVisual adds animation offsets in local X/Z.
  const tail=sampleSwitchPath(path,note.end),offset=arrowFeedback.offset??[0,0];
  const localPosition=[tail.pos[0]+offset[0],settings.localPositionY??0,nativeSwitchTimeToDistance(note.end-note.time,path.worldSpeed)+offset[1]];
  const degrees=settings.angleDegrees??SOURCE_SWITCH_ARROW.angleDegrees[note.direction]??0,angle=degrees*Math.PI/180;
  const child=compose(localPosition,[0,Math.sin(angle/2),0,Math.cos(angle/2)],[1,1,1]);
  const objectToWorld=new Float32Array(multiply(root.objectToWorld,child));
  // Inverse of the composed rigid transform; shaders consume columns.
  const m=objectToWorld,p=[m[12],m[13],m[14]];
  const worldToObject=new Float32Array([m[0],m[4],m[8],0,m[1],m[5],m[9],0,m[2],m[6],m[10],0,
    -(m[0]*p[0]+m[1]*p[1]+m[2]*p[2]),-(m[4]*p[0]+m[5]*p[1]+m[6]*p[2]),-(m[8]*p[0]+m[9]*p[1]+m[10]*p[2]),1]);
  return {...geometry(raw,track.laneWidth,settings),objectToWorld,worldToObject,localPosition,rootProgress:root.progress,alpha:arrowFeedback.alpha??1};
}

// scene:616, UpHaze element119231 / transform40219. Its parent
// transform40046 initially has +.0980837Y, but ActivateForHoldInteraction
// copies the child's -.0980837Y into that parent.
// Preserve both contributions; the child itself is not reset. Only the arrow
// receives flight offsets in UpdateVisual. OnHoldStart disables this haze.
export function buildSwitchArrowHazeGeometry(raw,track,path,note,time,settings={}){
  return buildSwitchArrowGeometry(raw,track,path,note,time,{offset:[0,0],alpha:1},{
    sourceBounds:SOURCE_SWITCH_ARROW_HAZE.bounds,
    widthScale:SOURCE_SWITCH_ARROW_HAZE.widthScale,
    upOffset:switchArrowHeightOffset(track.laneWidth,settings.bodyBounds)*SOURCE_SWITCH_ARROW_HAZE.heightScale,
    localPositionY:SOURCE_SWITCH_ARROW_HAZE.childLocalY*2,
    ...settings,
  });
}
