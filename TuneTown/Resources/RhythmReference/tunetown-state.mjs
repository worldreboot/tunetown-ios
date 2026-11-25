// Rendering adapter only. Native TuneTown remains authoritative for chart
// identity, audio timing, input, scoring, run tokens and reward submissions.
export const visualJudgment=result=>({perfect:'PERFECT+',great:'PERFECT',good:'GREAT',okay:'GREAT',miss:'MISS'})[result];
const finite=v=>typeof v==='number'&&Number.isFinite(v);
const clamp=(v,a=0,b=1)=>Math.max(a,Math.min(b,v));
const requireValue=(condition,message)=>{if(!condition)throw new TypeError(message);};
const hex=value=>/^#[0-9a-f]{6}$/i.test(value||'')?value:'#766BFF';
const shade=(value,scale)=>'#'+value.slice(1).match(/../g).map(x=>Math.round(parseInt(x,16)*scale).toString(16).padStart(2,'0')).join('');

export class TuneTownVisualState {
  constructor(rules){this.rules=rules;this.generation=null;this.sequence=-1;this.state='idle';}
  configure(message,now=0){
    requireValue(message?.type==='configure','Expected configure message');
    requireValue((Number.isSafeInteger(message.generation)&&message.generation>=0)||(typeof message.generation==='string'&&message.generation.length>0),'Invalid generation');
    const source=message.chart,laneCount=message.laneCount??4;
    requireValue(Number.isInteger(laneCount)&&laneCount>=1&&laneCount<=8,'Invalid lane count');
    requireValue(source&&Array.isArray(source.notes)&&source.notes.length>0&&source.notes.length<=20000,'Chart has no usable notes');
    const ids=new Set(),bpm=finite(source.bpm)&&source.bpm>0?source.bpm:120;
    const notes=source.notes.map((n,index)=>{
      requireValue(Number.isSafeInteger(n.id)&&!ids.has(n.id),'Invalid or duplicate note id');ids.add(n.id);
      requireValue(Number.isInteger(n.lane)&&n.lane>=0&&n.lane<laneCount,'Invalid chart lane');
      requireValue(finite(n.time)&&n.time>=0&&finite(n.end)&&n.end>=n.time,'Invalid note timing');
      requireValue(n.kind==='tap'||n.kind==='hold','Unsupported rewarded chart note type');
      return {...n,beat:n.time*bpm/60,endBeat:n.end*bpm/60,sourceOrder:index,copySize:0,state:'pending',halfWindow:.15};
    });
    const color=hex(source.color),dark=shade(color,.12),difficultyId=5;
    this.generation=message.generation;this.sequence=-1;this.laneCount=laneCount;
    this.chart={id:'tunetown-'+message.generation,title:String(source.title??''),artist:String(source.artist??''),color,bpm,difficultyId,deluxe:false,
      duration:Math.max(finite(source.duration)?source.duration:0,...notes.map(n=>n.end)),notes,travelModifiers:[],tapAreaModifiers:[],visualImpacts:[],
      // TuneTown supplies one album tint rather than PortraitRhythm's authored palette.
      backgroundGradient:{colors:[{time:0,color},{time:1,color:dark}],alphas:[{time:0,alpha:1},{time:1,alpha:1}]},
      streakColors:Array.from({length:4},(_,i)=>({glow:color,vfx:i>1?color:'#FFFFFF',whizzbang:color,speaker:dark,perfectBar:i>1?dark:'#FFFFFF',inverted:i>1})),
      source:{integration:'TuneTown native chart; original rendering assets'}};
    this.notes=notes;this.noteById=new Map(notes.map(n=>[n.id,n]));this.state='prepared';this.time=0;this.receivedAt=now;
    this.engine={notes,score:0,combo:0,maxCombo:0,accuracy:0,tierIndex:-1,streakEvents:[],starHits:new Set(),held:new Set(),touches:new Map(),autoplay:false,debugTileVfx:true,debugTileHitAnimation:true};
    this.seenJudgments=new Set();this.latestJudgmentID=-1;this.pendingJudgments=[];return this;
  }
  acceptFrame(frame,now=0){
    if(frame?.type!=='frame'||frame.generation!==this.generation||!Number.isSafeInteger(frame.sequence)||frame.sequence<=this.sequence)return false;
    requireValue(finite(frame.time),'Invalid frame clock');
    requireValue(['idle','prepared','countdown','running','paused','finished','failed'].includes(frame.state),'Invalid session state');
    requireValue(Array.isArray(frame.notes),'Missing native note states');
    for(const n of frame.notes){
      requireValue(this.noteById.has(n.id),'Unknown native note id');
      requireValue(['pending','holding','hit','missed'].includes(n.state),'Invalid native note state');
      for(const key of ['hitTime','completedAt'])requireValue(n[key]==null||finite(n[key]),'Invalid native note timestamp');
    }
    for(const key of ['score','combo','maxCombo','accuracy'])requireValue(finite(frame[key])&&frame[key]>=0,'Invalid native '+key);
    this.sequence=frame.sequence;this.time=frame.time;this.receivedAt=now;this.state=frame.state;
    for(const source of frame.notes){
      const n=this.noteById.get(source.id);n.state=source.state;
      if(source.hitTime!=null){n.startDelta=source.hitTime-n.time;n.startResult=visualJudgment(source.result)||'PERFECT+';}
      if(source.completedAt!=null)n.completedAt=source.completedAt;
      if(source.result)n.lastResult=visualJudgment(source.result);
    }
    const engine=this.engine,oldCombo=engine.combo;
    for(const key of ['score','combo','maxCombo','accuracy'])engine[key]=frame[key];
    engine.held=new Set((frame.held||[]).filter(lane=>Number.isInteger(lane)&&lane>=0&&lane<this.laneCount));
    // Original MusicEQController normalization is (dB + 48) / 48 without a
    // clamp. The configured gain curve, scaler and bars apply their own limits.
    const eq=Array.isArray(frame.eq)&&frame.eq.length===8?frame.eq.map(v=>finite(v)?v:0):Array(8).fill(0);
    engine.visualizerEQ={meters8:eq};
    const tiers=this.rules.streakMilestones[this.chart.difficultyId]||[];
    let tier=-1;for(let i=0;i<tiers.length;i++)if(engine.combo>=tiers[i].count)tier=i;
    if(tier!==engine.tierIndex){
      const oldTier=engine.tierIndex;engine.tierIndex=tier;engine.streakEvents.push({time:frame.time,index:tier});
      // TuneTown has no authored visual-impact track. Trigger one ring
      // at each rising milestone using the integration threshold policy.
      if(tier>oldTier)this.chart.visualImpacts.push({time:frame.time,ids:[4]});
    }
    const incoming=Array.isArray(frame.judgments)?frame.judgments:[];
    for(const event of incoming){
      if(!Number.isSafeInteger(event.id)||this.seenJudgments.has(event.id)||!this.noteById.has(event.noteId)||!finite(event.time)||!finite(event.delta))continue;
      const result=visualJudgment(event.result);if(!result)continue;
      const note=this.noteById.get(event.noteId);if(event.lane!==note.lane)continue;
      this.seenJudgments.add(event.id);this.latestJudgmentID=Math.max(this.latestJudgmentID,event.id);
      this.pendingJudgments.push({...event,result,note,streakAction:result==='MISS'?(oldCombo>0?'reduce':'clear'):'update'});
    }
    return true;
  }
  drainJudgments(){return this.pendingJudgments.splice(0);}
  renderTime(now){
    // Only visual motion is interpolated. Never advance native judgment state.
    const advancing=this.state==='running'||this.state==='countdown';
    return this.time+(advancing?clamp(now-this.receivedAt,0,.1):0);
  }
}
