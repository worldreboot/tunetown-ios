import {RhythmEngine} from './native-engine.mjs';

// Training pattern with type-5 switch holds to exercise the interaction code.
export function createSwitchPractice(base,rules){
  const bpm=120,patterns=[
    [[4,0],[6,0],[8,2],[10,2],[12,1],[14,1]],
    [[16,2],[18,1],[20,0],[22,0]],
    [[24,0],[25,1],[26,2],[28,2],[30,0],[32,0]],
    [[34,1],[36,2],[38,1],[40,0],[42,0]],
    [[44,0],[46,1],[48,2],[50,2]],
    [[52,2],[54,0],[56,0],[58,1],[60,1]],
  ];
  const notes=patterns.map((rows,i)=>{
    const points=rows.map(([beat,lane])=>({beat:beat+16,time:(beat+16)*60/bpm,lane})),first=points[0],last=points.at(-1),direction=[0,3,0,6,0,1][i];
    return {beat:first.beat,time:first.time,lane:first.lane,endBeat:last.beat,end:last.time,endLane:last.lane,points,kind:direction?'switch-hold-swipe':'switch-hold',direction,sourceType:5,sourceOrder:i,copySize:0,track:1,checkpoint:i<5?i:undefined};
  });
  const warmup=Array.from({length:25},(_,i)=>({beat:i*.5+4,time:(i*.5+4)*60/bpm,end:(i*.5+4)*60/bpm,endBeat:i*.5+4,lane:i%3,endLane:i%3,kind:'tap',direction:0,sourceType:1,sourceOrder:i,copySize:0,track:1}));
  notes.forEach((n,i)=>n.sourceOrder=i+25);
  const chart={...base,id:-5,title:'Switch-hold practice',artist:'Training pattern · no song recording',training:true,deluxe:true,bpm,difficulty:'Practice',notes:[...warmup,...notes],stages:notes.slice(0,5).map(n=>n.time),numStars:5,duration:41,audio:null,audioMarkers:{},visualImpacts:[],tapAreaModifiers:[],travelModifiers:[],source:{generated:true,noteSchema:'SwitchHoldInteractionData'}};
  const simulation=new RhythmEngine(chart,{rules,autoplay:true,practice:true});simulation.update(chart.duration+1);chart.rawMaxScore=simulation.earned;
  return chart;
}

// Independent training examples. The first two
// pairs trigger the native next-lane overlap predicate. Parallel controls and
// crossings at different control-point beats intentionally leave it unset.
export function createSwitchOverlapPractice(base,rules){
  const bpm=120,patterns=[
    [[20,0],[24,2],[28,2]],
    [[20,2],[24,0],[28,0]],
    [[32,0],[36,2],[40,0],[44,0]],
    [[34,2],[36,0],[40,2],[44,2]],
    [[48,0],[52,1],[56,0]],
    [[48,2],[52,2],[56,2]],
    [[64,0],[68,2],[72,2]],
    [[65,2],[69,0],[73,0]],
  ];
  const warmup=Array.from({length:25},(_,i)=>({beat:i*.5+4,time:(i*.5+4)*60/bpm,end:(i*.5+4)*60/bpm,endBeat:i*.5+4,lane:i%3,endLane:i%3,kind:'tap',direction:0,sourceType:1,sourceOrder:i,copySize:0,track:1}));
  const notes=patterns.map((rows,i)=>{
    const points=rows.map(([beat,lane])=>({beat,time:beat*60/bpm,lane})),first=points[0],last=points.at(-1),direction=[0,0,3,4,0,0,0,0][i];
    return {beat:first.beat,time:first.time,lane:first.lane,endBeat:last.beat,end:last.time,endLane:last.lane,points,kind:direction?'switch-hold-swipe':'switch-hold',direction,sourceType:5,sourceOrder:warmup.length+i,copySize:0,track:1,checkpoint:i%2===0?i/2:undefined};
  });
  const finalTap={beat:80,time:40,endBeat:80,end:40,lane:1,endLane:1,kind:'tap',direction:0,sourceType:1,sourceOrder:33,copySize:0,track:1,checkpoint:4};
  const chart={...base,id:-6,title:'Switch overlap practice',artist:'Custom training pattern · no song recording',training:true,trainingDescription:'Trace both paths with two fingers, lifting and re-grabbing when needed. Flick the arrow tails. This custom pattern includes crossing and parallel paths and has no song recording.',deluxe:true,bpm,difficulty:'Practice',notes:[...warmup,...notes,finalTap],stages:[10,16,24,32,40],numStars:5,duration:42,audio:null,audioMarkers:{},visualImpacts:[],tapAreaModifiers:[],travelModifiers:[],source:{generated:true,customTraining:true,noteSchema:'SwitchHoldInteractionData',purpose:'Overlap rendering verification'}};
  const simulation=new RhythmEngine(chart,{rules,autoplay:true,practice:true});simulation.update(chart.duration+1);chart.rawMaxScore=simulation.earned;
  return chart;
}
