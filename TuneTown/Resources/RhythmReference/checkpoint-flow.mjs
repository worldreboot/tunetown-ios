import {particleCurve} from './native-particles.mjs';

const clamp=v=>Math.min(1,Math.max(0,v));
function ease(action,time){
  const t=clamp(time),settings=action.Ease;
  if(settings?.Ease===37)return particleCurve(settings.Curve.m_Curve,t);
  return t;
}

// NewCheckpointHUDFeedback positions its Visuals at the supplied screen point.
// FlowMotion124744 animates these four images in place; no flight is serialized.
export function checkpointSpriteCommands(checkpoint,age,origin,referenceScale=1){
  if(!checkpoint||age<0||age>checkpoint.duration)return [];
  return checkpoint.sprites.map(sprite=>{
    let alpha=sprite.color[3],scale=[...sprite.scale];
    for(const step of checkpoint.steps){
      if(step.Target.m_PathID!==sprite.gameObject)continue;
      for(const record of step.actions){
        const a=record.data;if(!a.Enabled)continue;
        const p=ease(a,(age-step.time-step.Delay)/step.Duration);
        if(record.type.class==='UIAnimFadeAction'){
          const from=a.Direction===0?a.Alpha:sprite.color[3],to=a.Direction===0?sprite.color[3]:a.Alpha;
          alpha=from+(to-from)*p;
        }else if(record.type.class==='UIAnimScaleAction'){
          const value=[a.Scale.x,a.Scale.y,a.Scale.z];
          const from=a.Direction===0?value:sprite.scale,to=a.Direction===0?sprite.scale:value;
          scale=from.map((v,i)=>v+(to[i]-v)*p);
        }
      }
    }
    return {url:sprite.url,x:origin.x+sprite.position[0]*referenceScale,y:origin.y-sprite.position[1]*referenceScale,
      width:sprite.size[0]*referenceScale,height:sprite.size[1]*referenceScale,scale:scale.slice(0,2),
      rotation:0,color:[...sprite.color.slice(0,3),clamp(alpha)],blend:'lighter'};
  }).filter(command=>command.color[3]>0);
}

// Coroutine waits are counted in rendered UI frames, not guessed milliseconds.
export class CheckpointFrameQueue {
  constructor(frameDelay=4){this.delay=frameDelay;this.pending=[];}
  add(event){this.pending.push({...event,remaining:this.delay});}
  advance(){
    const ready=[];for(const event of this.pending)if(--event.remaining<=0)ready.push(event);
    this.pending=this.pending.filter(event=>event.remaining>0);return ready;
  }
}
