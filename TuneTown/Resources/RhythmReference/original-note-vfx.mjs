// Note feedback animation behavior.
// Geometry and material data: assets/visuals/note-vfx/manifest.json.
const clamp=v=>Math.min(1,Math.max(0,v));
export const ORIGINAL_NOTE_VFX=Object.freeze({arrowDuration:0.15000000596046448,arrowTravelMultiplier:0.6000000238418579,laneStopFade:.4,laneChangeFade:.1,perfectPlusPulseEnabled:false});
// DOTween enum, distinct from com.spaceape.config.EaseType (0/1/2).
export function configNoteEaseToNative(ease){return [1,5,6][ease]??5;}
export function nativeNoteEase(progress,ease=5){
 const t=clamp(progress);
 if(ease===5||ease==='InQuad')return t*t;
 if(ease===6||ease==='OutQuad')return 1-(1-t)*(1-t);
 if(ease===1||ease==='Linear')return t;
 throw new RangeError(`Unsupported note ease ${ease}`);
}
const q=0.7071067690849304;
const DIRECTIONS={1:[0,1],2:[0,-1],3:[-1,0],4:[1,0],5:[-q,q],6:[q,q],7:[q,-q],8:[-q,-q],up:[0,1],down:[0,-1],left:[-1,0],right:[1,0],'up-left':[-q,q],'up-right':[q,q],'down-right':[q,-q],'down-left':[-q,-q]};
export function sampleArrowHit({time,hitTime,fullTrackWidth=1,direction=1,alphaMultiplier=1}){
 const started=Number.isFinite(hitTime)&&time>=hitTime;
 const raw=started?clamp((time-hitTime)/ORIGINAL_NOTE_VFX.arrowDuration):0;
 const progress=nativeNoteEase(raw,6),d=DIRECTIONS[direction]||[0,0];
 const travel=fullTrackWidth*ORIGINAL_NOTE_VFX.arrowTravelMultiplier*progress;
 return {offset:[d[0]*travel,d[1]*travel],alpha:(1-progress)*alphaMultiplier,visible:!started||raw<1,progress};
}
/** hitTime is the actual tap/hold-start time; stopTime is the hold-stop/flick-release time.
 * fadeOutEase must be the converted DOTween enum from TapFeedbackData, not config enum.
 * Tap.DoHitAnimation has no hit growth. Perfect+ prefab fields are dormant.
 */
export function sampleNoteHit({time,hitTime,kind='tap',holding=false,stopTime,fadeOutTime=.30000001192092896,fadeOutEase=5,alphaMultiplier=1,tileHitAnimation=true,fullTrackWidth=1,direction=1}){
 const started=Number.isFinite(hitTime)&&time>=hitTime;
 const hold=kind.includes('hold'),flick=kind.includes('flick')||kind.includes('swipe');
 const fadeTime=hold?stopTime:hitTime;
 const fading=Number.isFinite(fadeTime)&&time>=fadeTime;
 const raw=fading?(fadeOutTime>0?clamp((time-fadeTime)/fadeOutTime):1):0;
 const alpha=(fading?1-nativeNoteEase(raw,fadeOutEase):1)*alphaMultiplier;
 const animated=tileHitAnimation||hold&&flick;
 const white=started&&(hold||!flick)&&animated;
 const visible=animated?(!fading||raw<1):!started;
 return {alpha:visible?alpha:0,visible,hazeVisible:!started,solidColorOverride:white?1:0,materialType:white?5:null,bodyColor:white?[1,1,1,alpha]:null,scale:1,
  arrow:flick?sampleArrowHit({time,hitTime:hold?stopTime:hitTime,fullTrackWidth,direction,alphaMultiplier}):null,
  // Holding retains white until DoHideAnimation; intermediate beat callback is empty.
  holding:hold&&started&&!fading&&holding,perfectPlusPulseEnabled:false};
}
export function createLaneFeedback(){return {active:false,fading:false,start:0,end:0,color:[1,1,1,0],lane:0};}
/** HighlightWithColor overloads: missing duration is the native indefinitely held highlight. */
export function startLaneFeedback(state,{time,color,lane=state.lane,duration}){
 state.active=true;state.fading=Number.isFinite(duration);state.start=time;state.end=state.fading?time+duration:Number.MAX_VALUE;state.color=[...color];state.lane=lane;return state;
}
export function stopLaneFeedback(state,time,duration=ORIGINAL_NOTE_VFX.laneStopFade){
 if(state.active){state.fading=true;state.start=time;state.end=time+duration;}return state;
}
export function sampleLaneFeedback(state,time){
 if(!state.active||time<state.start||time>=state.end){state.active=false;return {visible:false,color:[...state.color.slice(0,3),0],lane:state.lane};}
 const alpha=state.color[3]*(state.fading?1-(time-state.start)/(state.end-state.start):1);
 return {visible:true,color:[...state.color.slice(0,3),alpha],lane:state.lane};
}
