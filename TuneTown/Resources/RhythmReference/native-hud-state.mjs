const clamp=v=>Math.max(0,Math.min(1,v));
const outQuad=t=>1-(1-clamp(t))**2;
export const SCORE_TYPES={'PERFECT+':6,PERFECT:2,GREAT:3,BAD:4,MISS:1};

// Streak feedback selection.
// "First" means no ScoringStreakMilestone object (tierIndex -1),
// not the first configured milestone. HasData also includes a song palette.
// Call only after a reduction; the scoring shield returns "none" before this.
export function nativeStreakFeedbackAction(before,after){
  const multiplierDropped=Math.fround(Math.fround(before.multiplier)-Math.fround(after.multiplier))>Math.fround(.01);
  if(before.count!==after.count&&after.firstMilestone&&!multiplierDropped)return 'clear';
  if((before.hasData&&!after.hasData)||!!before.full!==!!after.full||multiplierDropped)return 'reduce';
  return 'none';
}

// AccuracyFeedbackView / TimeBasedTweener: system-delta OutQuad tweeners are
// ticked before inactivity timers and queued judgments. Starting a tweener does
// not write its first value until the following Update. Native fades restart
// from 0/1, not the interrupted alpha. Callers supply a monotonic UI clock.
class Tween{
  constructor(){this.active=false;}
  start(duration){this.duration=duration;this.elapsed=0;this.active=true;}
  stop(){this.active=false;}
  tick(dt){if(!this.active)return null;this.elapsed+=dt;const value=outQuad(this.duration>0?this.elapsed/this.duration:1);if(this.elapsed>=this.duration)this.active=false;return value;}
}
function channel(alpha=0,visible=false){return {alpha,visible,fadeIn:new Tween(),fadeOut:new Tween()};}
const rgba=c=>[c.r,c.g,c.b,c.a];
const hexColor=value=>{const hex=(value??'#FFFFFF').replace('#','');return [0,2,4].map(i=>parseInt(hex.slice(i,i+2),16)/255).concat(1);};

export class NativeHUDState{
  constructor(manifest){this.manifest=manifest;this.reset();}
  reset(){
    this.frame=0;this.pendingScore=this.pendingMiss=null;this.queuedFrame=0;
    this.current=null;this.lastTime=-Infinity;this.bestStart=-Infinity;
    this.master=channel(1,true);this.feedback=channel();this.streak=channel();
    this.feedbackTimer=this.streakTimer=-Infinity;this.feedbackPulse=new Tween();this.streakPulse=new Tween();
    this.prefabs=new Map();this.streakScale=1;this.streakText='';this.streakColor=undefined;this.streakAmount=0;
  }
  _show(channel,duration,force=false){
    channel.fadeOut.stop();
    if((!channel.visible||force)&&!channel.fadeIn.active){channel.visible=true;channel.fadeIn.start(duration);}
  }
  _hide(channel,duration){
    channel.fadeIn.stop();
    if(channel.visible&&!channel.fadeOut.active){channel.visible=false;channel.fadeOut.start(duration);}
  }
  show(){this._show(this.master,this.manifest.settings.masterFadeInTime);}
  hide(){this._hide(this.master,this.manifest.settings.masterFadeOutTime);this.feedbackTimer=this.streakTimer=0;}
  // Native UpdateStreak/ReduceStreak are immediate; only judgment selection is
  // queued. Explicit streakAction preserves the caller's scoring-event policy.
  updateStreak(event){
    const s=this.manifest.settings,action=event.streakAction??(event.combo>0?'update':'clear');
    if(action==='none')return;
    if(action==='clear'){this._hide(this.streak,s.textFadeInTime);this.streakAmount=event.combo??0;return;}
    if(action==='reduce'){
      this._show(this.streak,s.textFadeInTime);this.streakText='STREAK LOST'; // accuracy-feedback-streak-lost, LangConfig.bytes
      this.streakColor=rgba(s.colorForMissStreak);this.streakPulse.start(s.textPulseTime);
      if(this.master.visible)this.streakTimer=s.missStreakNonActivityHideTime;
    }else{
      if(event.hasStreakData===false)this._hide(this.streak,s.textFadeInTime);
      else{
        this._show(this.streak,s.textFadeInTime);this.streakText=event.showStreak&&event.combo>0?`${event.combo} STREAK`:'';
        this.streakColor=event.streakColor;this.streakPulse.start(s.textPulseTime);
      }
      if(this.master.visible)this.streakTimer=s.streakNonActivityHideTime;
    }
    this.streakAmount=event.combo??this.streakAmount;
  }
  queue(event){
    if(event.streakAction!=='none'&&(event.combo!==undefined||event.streakAction))this.updateStreak(event);
    // UpdateFeedback only sets the deadline when no score is pending. A new
    // judgment within the same two-frame window replaces the score, not time.
    if(event.result==='MISS'){
      if(!this.pendingMiss&&!this.pendingScore)this.queuedFrame=this.frame+1;
      this.pendingMiss=event;
    }else{
      if(!this.pendingScore)this.queuedFrame=this.frame+1;
      this.pendingScore=event;
    }
  }
  _tickChannel(channel,dt){
    const down=channel.fadeOut.tick(dt),up=channel.fadeIn.tick(dt);
    if(down!==null)channel.alpha=1-down;if(up!==null)channel.alpha=up;
  }
  _select(event,time){
    const s=this.manifest.settings,key=event.translationKey??event.text??event.result,changed=this.current?.key!==key;
    // AccuracyFeedbackText.Initialise sets CanvasGroup.alpha=1, then disables
    // the Canvas. Selecting it retains that value until the next tween Tick.
    if(!this.prefabs.has(key))this.prefabs.set(key,{alpha:1,scale:1});
    this.current={...event,key};this.feedback.alpha=this.prefabs.get(key).alpha;
    this._show(this.feedback,s.textFadeInTime,changed);
    this.feedbackPulse.start(s.textPulseTime);
    if(this.master.visible)this.feedbackTimer=s.feedbackNonActivityHideTime;
    if(event.result!=='MISS'&&event.feedbackAnimations!==false&&s.scoresTypeForBestAnimation.includes(SCORE_TYPES[event.result]))this.bestStart=time;
  }
  update(time){
    if(time<this.lastTime)this.reset();
    const dt=Number.isFinite(this.lastTime)?Math.max(0,time-this.lastTime):0;this.lastTime=time;this.frame++;
    const s=this.manifest.settings;
    this._tickChannel(this.master,dt);this._tickChannel(this.feedback,dt);this._tickChannel(this.streak,dt);
    const pulse=this.feedbackPulse.tick(dt),streakPulse=this.streakPulse.tick(dt);
    if(this.current){const p=this.prefabs.get(this.current.key);p.alpha=this.feedback.alpha;if(pulse!==null)p.scale=1+(s.pulseScale-1)*(1-pulse);}
    if(streakPulse!==null)this.streakScale=1+(s.pulseScale-1)*(1-streakPulse);
    if(this.feedbackTimer>=0){this.feedbackTimer-=dt;if(this.feedbackTimer<0)this._hide(this.feedback,s.textFadeInTime);}
    if(this.streakTimer>=0){this.streakTimer-=dt;if(this.streakTimer<0)this._hide(this.streak,s.textFadeInTime);}
    if((this.pendingScore||this.pendingMiss)&&this.frame>this.queuedFrame){
      const event=this.pendingScore??this.pendingMiss;
      if(this.pendingScore)this.pendingScore=null;else this.pendingMiss=null;
      this._select(event,time);
    }
    const result=this.current?.result,type=SCORE_TYPES[result],prefab=this.current?this.prefabs.get(this.current.key):null;
    return {
      text:this.current?.text??result??'',bonus:this.current?.bonus??type===6,characterSpacing:this.current?.characterSpacing,streakText:this.streakText,
      color:this.manifest.scoreColors[type]?.text??[1,1,1,1],streakColor:this.streakColor,
      graphicsColor:result==='MISS'?hexColor(this.manifest.feedbackWrongLaneColor):(this.manifest.scoreColors[type]?.text??[1,1,1,1]),
      alpha:prefab?.alpha??0,masterAlpha:this.master.alpha,bestAlpha:this.master.alpha,
      streakAlpha:this.streak.alpha,scale:prefab?.scale??1,streakScale:this.streakScale,bestAge:time-this.bestStart,
    };
  }
}
