import {clamp} from './native-track.mjs';

export function backgroundBlend(time, chart, rules, events) {
  const config=rules.background, rows=config.streakVisuals[chart.difficultyId]||[];
  let from=0,to=0,start=-Infinity;
  const at=t=>from+(to-from)*clamp((t-start)/config.transitionSeconds)**2;
  for(const event of events){
    if(event.time>time)break;
    const next=(rows[event.index]?.intensity??0)>=config.changeAtIntensity?1:0;
    if(next!==to){from=at(event.time);to=next;start=event.time;}
  }
  return at(time);
}

const channels=color=>color.match(/[0-9a-f]{2}/gi).map(v=>parseInt(v,16));
function interpolate(keys,time,value){
  if(!keys.length)return value==='alpha'?1:[0,0,0];
  const b=keys.find(k=>k.time>=time)||keys.at(-1),i=keys.indexOf(b),a=keys[Math.max(0,i-1)];
  const p=a===b?0:clamp((time-a.time)/(b.time-a.time));
  return value==='alpha'?a.alpha+(b.alpha-a.alpha)*p:channels(a.color).map((c,i)=>c+(channels(b.color)[i]-c)*p);
}
export function gradientStops(gradient){
  return [...new Set([0,1,...gradient.colors.map(k=>k.time),...gradient.alphas.map(k=>k.time)])].sort((a,b)=>a-b).map(time=>{
    const rgb=interpolate(gradient.colors,time,'color'),alpha=interpolate(gradient.alphas,time,'alpha');
    return {time,color:`rgba(${rgb.join(',')},${alpha})`};
  });
}
export function drawBackground(ctx,time,chart,width,height,rules,engine){
  const x=width*.5,y=height*(1-rules.hudCircleCenterYFraction);
  // GradientCore normalizes distance by the furthest viewport corner.
  const radius=Math.hypot(Math.max(x,width-x),Math.max(y,height-y));
  function draw(gradient,alpha){
    const fill=ctx.createRadialGradient(x,y,0,x,y,radius);
    for(const stop of gradientStops(gradient))fill.addColorStop(stop.time,stop.color);
    ctx.globalAlpha=alpha;ctx.fillStyle=fill;ctx.fillRect(0,0,width,height);
  }
  ctx.save();ctx.fillStyle='#000';ctx.fillRect(0,0,width,height);
  const mix=backgroundBlend(time,chart,rules,engine.streakEvents);
  // Native radial fallback: liquid/wave variants depend on device feature flags.
  draw(chart.backgroundGradient,mix);draw(rules.background.defaultGradient,1-mix);
  ctx.restore();
}
