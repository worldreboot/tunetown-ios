import {clamp} from './native-track.mjs';
const rgba=hex=>{const v=hex.replace('#','').match(/../g).map(c=>parseInt(c,16)/255);return v.length===3?[...v,1]:v;};
export function streakPalette(index,chart,rules){
  const rowIndex=rules.background.streakVisuals[chart.difficultyId]?.[index]?.songColorIndex??Math.min(index+1,chart.streakColors.length-1);
  const row=chart.streakColors[rowIndex]||{},defaults=rules.colorDefaults;
  return Object.fromEntries(Object.keys(defaults).map(key=>[key,rgba(key==='base'?(rules.streakMilestones[chart.difficultyId]?.[index]?.color||defaults.base):key==='perfectText'?(row.inverted?defaults.perfectTextInverted:defaults.perfectText):(row[key]||defaults[key]))]));
}
const blend=(a,b,p)=>Object.fromEntries(Object.keys(a).map(k=>[k,a[k].map((v,i)=>v+(b[k][i]-v)*p)]));
export function streakPaletteAt(time,chart,rules,events){
  let from=streakPalette(-1,chart,rules),to=from,start=-Infinity,index=-1;
  const at=t=>blend(from,to,clamp((t-start)/rules.colorTweenSeconds)**2);
  for(const event of events){if(event.time>time)break;if(event.index===index)continue;from=at(event.time);to=streakPalette(event.index,chart,rules);start=event.time;index=event.index;}
  return at(time);
}
