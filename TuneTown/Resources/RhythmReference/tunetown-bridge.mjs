import {OriginalNoteRenderer} from './original-renderer.mjs';
import {NativeTrack} from './native-track.mjs';
import {NativeHUDState,SCORE_TYPES} from './native-hud-state.mjs';
import {createLaneFeedback,startLaneFeedback,stopLaneFeedback} from './original-note-vfx.mjs';
import {streakPaletteAt} from './native-colors.mjs';
import {resolveDeviceFeatures} from './native-device-profiles.mjs';
import {resolveFeedbackLabel} from './native-feedback-labels.mjs';
import {TuneTownVisualState} from './tunetown-state.mjs';

const canvas=document.querySelector('#game'),status=document.querySelector('#status'),score=document.querySelector('#score'),accuracy=document.querySelector('#accuracy'),progress=document.querySelector('#progress');
const post=value=>{window.webkit?.messageHandlers?.rhythm?.postMessage(value);window.dispatchEvent(new CustomEvent('tunetown-renderer-message',{detail:value}));};
const read=async url=>{const r=await fetch(url);if(!r.ok)throw new Error('Missing rhythm asset: '+url);return r.json();};
let renderer,state,hud,rules,scene,features,labels,track,flashes,ready=false,failed=false,configurationSerial=0,frameHandle=0;
const now=()=>performance.now()/1000;
function fail(error){
  if(failed)return;failed=true;ready=false;cancelAnimationFrame(frameHandle);
  status.hidden=false;status.textContent='Rhythm graphics could not start. Please retry.';canvas.dataset.error=String(error?.message||error);
  post({type:'error',generation:state?.generation,message:String(error?.message||error)});
}
const loaded=(async()=>{
  [rules,scene,features,labels]=await Promise.all(['assets/visuals/rules.json','assets/visuals/effects/scene.json','assets/visuals/device-profiles.json','assets/visuals/feedback-labels.json'].map(read));
  const manifest=await read('assets/visuals/hud-vfx/manifest.json');hud=new NativeHUDState(manifest);
  renderer=new OriginalNoteRenderer(canvas);await renderer.load();return renderer;
})();
// Suppress an unhandled rejection until native configure reports the error.
loaded.catch(fail);
function resize(){
  if(!renderer||!state?.chart)return;
  const rect=canvas.getBoundingClientRect(),width=Math.max(1,rect.width),height=Math.max(1,rect.height);
  renderer.resize(width,height,Math.min(window.devicePixelRatio||1,2));
  track=new NativeTrack(rules.track,scene.camera,width,height,state.laneCount);
  document.documentElement.style.setProperty('--dial-size',height*rules.hudCircleHeightFraction+'px');
  document.documentElement.style.setProperty('--dial-y',height*(1-rules.hudCircleCenterYFraction)+'px');
}
async function configure(message){
  const serial=++configurationSerial;ready=false;failed=false;
  await loaded;if(serial!==configurationSerial)return;
  state=new TuneTownVisualState(rules).configure(message,now());
  document.querySelector('#hud').style.display=message.nativeHUD===true?'none':'flex';
  state.engine.deviceFeatures=resolveDeviceFeatures(features,{profileId:'Default'});
  hud.reset();flashes=Array.from({length:state.laneCount},(_,lane)=>({...createLaneFeedback(),lane}));
  resize();ready=true;status.hidden=true;canvas.dataset.generation=String(state.generation);canvas.dataset.lanes=String(state.laneCount);
  canvas.dataset.state='prepared';document.querySelector('#title').textContent=state.chart.title;
  cancelAnimationFrame(frameHandle);draw();
  if(!failed)post({type:'ready',generation:state.generation});
}
function receive(message){
  try{
    if(message?.type==='configure'){configure(message).catch(fail);return;}
    if(!ready||failed||!state||!state.acceptFrame(message,now()))return;
    for(const event of state.drainJudgments()){
      const {result,note,lane,time,delta}=event,color=hud.manifest.scoreColors[SCORE_TYPES[result]];
      if(result!=='MISS'&&color){
        const flash=note.kind==='hold'?(note.feedbackState??=flashes[lane]):flashes[lane];
        startLaneFeedback(flash,{time,color:color.lane,lane,duration:note.state==='holding'?undefined:.4});
        if(note.state!=='holding')stopLaneFeedback(flash,time);
      }
      const label=resolveFeedbackLabel(labels,{result,timing:delta>0?1:0});
      hud.queue({result,text:label?.text,translationKey:label?.translationId,characterSpacing:label?.characterSpacing,bonus:label?.bonus,
        combo:state.engine.combo,showStreak:true,streakAction:event.streakAction,feedbackAnimations:true});
    }
    canvas.dataset.state=state.state;canvas.dataset.sequence=String(state.sequence);canvas.dataset.judgmentId=String(state.latestJudgmentID);
  }catch(error){fail(error);}
}
function draw(){
  if(!ready||failed)return;
  try{
    const time=state.renderTime(now()),engine=state.engine,palette=streakPaletteAt(time,state.chart,rules,engine.streakEvents);
    engine.hudVFX=hud.update(now());engine.hudVFX.streakColor??=palette.base;engine.animationTime=Math.max(0,time);
    renderer.draw(state.notes,track,time,state.chart,2,flashes,engine.held,rules,palette,null,engine);
    score.textContent=Math.trunc(engine.score).toLocaleString();accuracy.textContent=engine.accuracy.toFixed(1)+'%';
    progress.style.width=Math.max(0,Math.min(100,time/state.chart.duration*100))+'%';
    document.querySelector('#combo').textContent=engine.combo>0?engine.combo+' STREAK':'';
    canvas.dataset.time=time.toFixed(3);canvas.dataset.noteCount=String(state.notes.length);canvas.dataset.score=String(engine.score);
    // Check once after configure: any source shader/buffer failure is surfaced
    // to native before gameplay, not silently hidden beneath a black view.
    if(canvas.dataset.checkedGeneration!==String(state.generation)){
      const error=renderer.gl.getError();canvas.dataset.glError=String(error);if(error!==renderer.gl.NO_ERROR)throw new Error('WebGL error '+error);
      canvas.dataset.checkedGeneration=String(state.generation);
    }
    frameHandle=requestAnimationFrame(draw);
  }catch(error){fail(error);}
}
window.TuneTownPortraitRhythm=Object.freeze({receive});
window.addEventListener('resize',resize);
canvas.addEventListener('webglcontextlost',event=>{event.preventDefault();fail(new Error('The graphics context was lost.'));});
window.addEventListener('pagehide',()=>{ready=false;cancelAnimationFrame(frameHandle);});
post({type:'loaded'});
