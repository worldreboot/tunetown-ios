// Rhythm rules and scoring; configuration lives in assets/visuals/rules.json.
import {SWITCH_RULES,isSwitchHold,switchTickTimes,switchLaneAt,switchLaneChangeLerp,classifySwitchProximity,buildSwitchPath} from './native-switch.mjs';
import {nativeStreakFeedbackAction} from './native-hud-state.mjs';
export {isSwitchHold} from './native-switch.mjs';
export const SCORE_TYPES = { 'PERFECT+': 6, PERFECT: 2, GREAT: 3, BAD: 4, MISS: 1 };
export function roundToEven(value) {
  const floor = Math.floor(value), fraction = value - floor;
  return fraction === .5 ? (floor % 2 === 0 ? floor : floor + 1) : Math.round(value);
}
export function stepValue(points, beat, fallback = 1) {
  for (let i = (points?.length || 0) - 1; i >= 0; i--) if (points[i].beat <= beat) return points[i].value;
  return fallback;
}
export const isHold = note => ['hold','hold-swipe','switch-hold','switch-hold-swipe'].includes(note.kind);
export const hasTailSwipe = note => note.kind.endsWith('-swipe');
export function holdTickTimes(note,bpm) {
  if(isSwitchHold(note))return switchTickTimes(note,bpm,note.switchRules||SWITCH_RULES);
  // InteractionInfo.SetupIntermediateBeatTimes: whole beats after the head,
  // including a regular hold's end; a hold-flick stops one beat earlier.
  const end = note.endBeat ?? note.end*bpm/60, last=Math.trunc(end-(hasTailSwipe(note)?1:0)), times=[];
  for(let b=Math.trunc(Math.fround(note.beat+1));b<=last;b++)times.push(b*60/bpm);
  return times;
}
export const flickVectors={1:[0,-1],2:[0,1],3:[-1,0],4:[1,0],5:[-Math.SQRT1_2,-Math.SQRT1_2],6:[Math.SQRT1_2,-Math.SQRT1_2],7:[Math.SQRT1_2,Math.SQRT1_2],8:[-Math.SQRT1_2,Math.SQRT1_2]};
export function matchesFlick(dx,dy,direction,rules,dpi=96) {
  const distance=Math.hypot(dx,dy),v=flickVectors[direction];
  return !!v && distance>=rules.flickThresholdInches*dpi && (dx*v[0]+dy*v[1])/distance>Math.cos((direction<=4?rules.flickAngles.cardinal:rules.flickAngles.diagonal)*Math.PI/180);
}
export function classify(delta, halfWindow, stage, kind, rules) {
  // ScoreTap converts the offset to float before dividing by HalfTimeForScoring.
  const fraction = Math.abs(Math.fround(Math.fround(delta) / halfWindow));
  const table = kind === 'swipe' ? rules.flickTargetAreaFractions : rules.defaultTargetAreaFractions;
  for (const type of [6, 2, 3, 4]) {
    if (fraction <= Math.fround((table[type] ?? 9999) * (stage?.thresholdModifiers?.[type] ?? 1)))
      return ({ 6: 'PERFECT+', 2: 'PERFECT', 3: 'GREAT', 4: 'BAD' })[type];
  }
  return 'BAD';
}
export class RhythmEngine {
  constructor(chart, { rules, offset = 0, autoplay = false, practice = true, onJudge = () => {}, onHoldTick = () => {} } = {}) {
    if (!rules) throw new Error('Original gameplay rules are required.');
    this.rules = rules; this.chart = chart; this.autoplay = autoplay; this.practice = practice; this.onJudge = onJudge;this.onHoldTick=onHoldTick;
    this.stageRules = rules.starMilestones[chart.difficultyId] || [];
    this.tiers = rules.streakMilestones[chart.difficultyId] || [];
    this.notes = chart.notes.map((n, id) => ({ ...n, id, time: n.time + offset, end: n.end + offset, state: 'pending',
      halfWindow: rules.hitAreaDefaultTime * .5 * stepValue(chart.tapAreaModifiers, n.beat ?? n.time * chart.bpm / 60) * (n.kind === 'swipe' ? (rules.hitAreaModifiersByInteractionType[2] ?? 1) : 1) }));
    this.events=[];this.eventIndex=0;this.judged=0;this.streakEvents=[];this.touches=new Map();
    this.switchRules=rules.switchHold||SWITCH_RULES;
    for(const note of this.notes){
      if(isSwitchHold(note)){
        note.switchRules=this.switchRules;note.points=note.points?.map(p=>({...p,time:p.time+offset}));
        note.switchPath=buildSwitchPath(note);note.touchId=null;note.touching=false;note.tickScores=[];note.tickResults=[];
      }
      this.events.push({time:note.time+(autoplay?0:note.halfWindow+1e-7),type:'start',note});
      if(isHold(note)){
        note.tickTimes=holdTickTimes(note,chart.bpm).map(t=>t+offset);
        for(const time of note.tickTimes)this.events.push({time,type:'tick',note});
        this.events.push({time:note.end+(hasTailSwipe(note)&&!autoplay?note.halfWindow+1e-7:0),type:'end',note});
      }
    }
    this.events.sort((a,b)=>a.time-b.time||({start:0,tick:1,end:2}[a.type]-{start:0,tick:1,end:2}[b.type])||a.note.id-b.note.id);
    this.combo = this.maxCombo = this.earned = this.qualityEarned = this.resolved = this.multiplierStreak = 0;
    this.stageIndex = this.stageScore = 0; this.tierIndex = -1; this.shieldUntil = -Infinity;
    this.starHits = new Set(); this.failed = false;
    this.counts = { 'PERFECT+': 0, PERFECT: 0, GREAT: 0, BAD: 0, MISS: 0 };
    this.offsets = []; this.held = new Set();
    this.maxRaw = chart.rawMaxScore || chart.notes.length * 250;
    this.maxDisplay = rules.maxDisplayScores[chart.difficultyId] || 50000;
    this.numStars = chart.numStars || chart.stages?.length || 5;
    this.maxStageScore = this.stageRules.slice(0, this.numStars).reduce((sum, row) => sum + row.score, 0);
  }
  get multiplier() { return this.tiers[this.tierIndex]?.multiplier ?? 1; }
  get streakColor() { return this.tiers[this.tierIndex]?.color || '#ffffff'; }
  get starCount() { return this.starHits.size; }
  get score() {
    // GradingSystem.CalculateBeatmapScoreFromNormalized.
    const interactions = roundToEven(Math.fround((this.maxDisplay - this.maxStageScore) * this.earned / this.maxRaw));
    return Math.min(this.maxDisplay, Math.min(this.stageScore, this.maxStageScore) + interactions);
  }
  get accuracy() { return this.judged ? this.qualityEarned / (this.judged * 250) * 100 : 100; }
  get dialProgress() {
    const previous = this.tiers[this.tierIndex]?.count || 0, next = this.tiers[this.tierIndex + 1]?.count;
    return next ? Math.max(0, Math.min(1, (this.multiplierStreak - previous) / (next - previous))) : 1;
  }
  setSwitchPath(noteId,path){
    const n=this.notes[noteId];if(n&&isSwitchHold(n))n.switchPath=path;
  }
  switchScoreType(note,time,touch){
    if(!touch)return 1;
    const path=note.switchPath,lane=switchLaneAt(note,time,path);
    const tileWidth=path?.tileWidth??.9,laneWidth=path?.laneWidth??1;
    return classifySwitchProximity(Math.abs((touch.position?.lanePosition??touch.lane)-lane)*laneWidth,path?switchLaneChangeLerp(path,time,this.switchRules):0,this.switchRules,tileWidth);
  }
  attachSwitchTouch(note,pointerId,lane,time,position){
    const previous=note.switchHeadEarned,oldMultiplier=note.startMultiplier;
    const touch={lane,position:{lanePosition:lane,...position},noteId:note.id};this.touches.set(pointerId,touch);
    const type=this.switchScoreType(note,time,touch),result=({6:'PERFECT+',2:'PERFECT',3:'GREAT',4:'BAD'})[type]||'BAD';
    note.touchId=pointerId;note.touching=true;
    if(previous===undefined){
      note.startMultiplier=this.multiplier;const before=this.earned;this.startHold(note,result,time-note.time,time);note.switchHeadEarned=this.earned-before;
    }else{
      // ScoreSwitchHoldStart overwrites the start score on regrab, retaining the
      // recorded start multiplier and avoiding a second streak increment.
      const base=this.rules.scores[type]||0,next=roundToEven(Math.fround(base*oldMultiplier));
      this.earned+=next-previous;note.switchHeadEarned=next;this.counts[result]++;this.judged++;this.qualityEarned+=base;
      const streakAction=this.rules.streakScoreTypes.includes(type)?'update':this.reduceStreak(time);
      note.lastJudgeTime=time;note.lastResult=result;note.lastDelta=time-note.time;
      this.streakEvents.push({time,index:this.tierIndex});this.onJudge({result,lane,delta:time-note.time,note,part:'regrab',streakAction});
    }
    return true;
  }
  touchStart(pointerId,lane,time,position={}){
    if(this.touches.has(pointerId))return false;
    this.update(time);
    const touch={lane,position:{lanePosition:lane,...position}};
    const candidates=this.notes.filter(n=>isSwitchHold(n)&&n.touchId===null&&
      ((n.state==='pending'&&Math.abs(time-n.time)<=n.halfWindow)||(n.state==='holding'&&time>=n.time-n.halfWindow&&time<=n.end)));
    candidates.sort((a,b)=>Math.abs(switchLaneAt(a,time,a.switchPath)-touch.position.lanePosition)-Math.abs(switchLaneAt(b,time,b.switchPath)-touch.position.lanePosition));
    const note=candidates.find(n=>Math.abs(switchLaneAt(n,time,n.switchPath)-touch.position.lanePosition)<=1.5);
    if(note)return this.attachSwitchTouch(note,pointerId,lane,time,touch.position);
    this.touches.set(pointerId,touch);return this.press(lane,time);
  }
  touchMove(pointerId,lane,time,position={}){
    const touch=this.touches.get(pointerId);if(!touch)return false;
    touch.lane=lane;touch.position={lanePosition:lane,...position};
    const n=this.notes[touch.noteId];if(n&&isSwitchHold(n)&&n.touchId===pointerId){n.lastProximityScore=this.switchScoreType(n,time,touch);return true;}
    return false;
  }
  touchEnd(pointerId,time){
    const touch=this.touches.get(pointerId);if(!touch)return;
    this.update(time);
    const n=this.notes[touch.noteId];
    if(n&&isSwitchHold(n)){if(n.touchId===pointerId){n.touchId=null;n.touching=false;}}
    else this.release(touch.lane,time);
    this.touches.delete(pointerId);
  }
  suspendTouches(){
    for(const n of this.notes)if(isSwitchHold(n)){n.touchId=null;n.touching=false;}
    this.touches.clear();this.held.clear();
  }
  reduceStreak(time) {
    // StreakTracker.ReduceStreak: drop a multiplier tier, with the original shield.
    if (time < this.shieldUntil) return 'none';
    const snapshot=()=>{const tier=this.tiers[this.tierIndex];return {count:tier?.count??0,multiplier:this.multiplier,full:!!tier?.full,firstMilestone:this.tierIndex<0,hasData:true};};
    const before=snapshot();
    const current = this.tiers[this.tierIndex];
    if (!current || this.tierIndex < 1) { this.tierIndex = -1; this.multiplierStreak = 0; }
    else {
      const targetMultiplier = this.tiers[this.tierIndex - 1].multiplier;
      do { this.tierIndex--; } while (!current.full && this.tierIndex > 0 && this.tiers[this.tierIndex - 1].multiplier === targetMultiplier);
      if (!current.full && this.multiplier === 1) { this.tierIndex = -1; this.multiplierStreak = 0; }
      else this.multiplierStreak = this.tiers[this.tierIndex].count;
    }
    this.combo = 0; this.shieldUntil = time + this.rules.streakShieldTime;
    return nativeStreakFeedbackAction(before,snapshot());
  }
  judgePart(note, result, delta, atTime, part='head') {
    note.lastJudgeTime=atTime;note.lastResult=result;note.lastDelta=delta;
    const type = SCORE_TYPES[result], good = this.rules.streakScoreTypes.includes(type);
    const streakAction=good?'update':this.reduceStreak(atTime);
    this.counts[result]++; this.judged++;
    const base = this.rules.scores[type] || 0;
    this.earned += roundToEven(Math.fround(base * this.multiplier)); this.qualityEarned += base;
    if (good) {
      this.combo++; this.multiplierStreak++; this.maxCombo = Math.max(this.maxCombo, this.combo);
      if (this.tiers[this.tierIndex + 1]?.count <= this.multiplierStreak) this.tierIndex++;
    }
    this.streakEvents.push({time:atTime,index:this.tierIndex});
    if (result !== 'MISS' && note.checkpoint !== undefined && !this.starHits.has(note.checkpoint)) {
      this.starHits.add(note.checkpoint); this.stageScore += this.stageRules[note.checkpoint]?.score || 0;
      this.stageIndex = note.checkpoint + 1;
    }
    if (delta !== null) this.offsets.push(delta * 1000);
    if (result === 'MISS' && !this.practice && !this.autoplay) this.failed = true;
    this.onJudge({ result, lane: part==='tail'?note.endLane:note.lane, delta, note,part,streakAction });
  }
  resolve(note, result, delta = null, atTime = note.time) {
    if (note.state === 'hit' || note.state === 'missed') return;
    this.judgePart(note,result,delta,atTime);
    note.state=result==='MISS'?'missed':'hit';this.resolved++;
    note.completedAt=atTime;
  }
  startHold(note,result,delta,time) {
    note.state='holding';note.startResult=result;note.startDelta=delta;
    this.judgePart(note,result,delta,time);
  }
  completeHold(note,time,result) {
    if(note.state!=='holding')return;
    if(hasTailSwipe(note))this.judgePart(note,result??'MISS',result&&result!=='MISS'?time-note.end:null,time,'tail');
    note.state=result==='MISS'?'missed':'hit';this.resolved++;
    note.completedAt=time;
    if(isSwitchHold(note)){note.touchId=null;note.touching=false;}
  }
  flick(lane,time,directionOrMotion,pointerId) {
    const accepts=n=>typeof directionOrMotion==='number'?directionOrMotion===n.direction:matchesFlick(directionOrMotion.dx,directionOrMotion.dy,n.direction,this.rules,directionOrMotion.dpi);
    const candidates=this.notes.filter(n=>((n.kind==='swipe'&&n.state==='pending'&&n.lane===lane&&Math.abs(time-n.time)<=n.halfWindow)||(hasTailSwipe(n)&&n.state==='holding'&&n.endLane===lane&&Math.abs(time-n.end)<=n.halfWindow&&(!isSwitchHold(n)||(n.touching&&(pointerId===undefined||n.touchId===pointerId)))))&&accepts(n));
    candidates.sort((a,b)=>Math.abs(time-(isHold(a)?a.end:a.time))-Math.abs(time-(isHold(b)?b.end:b.time)));
    const n=candidates[0];if(!n)return false;
    const delta=time-(isHold(n)?n.end:n.time),result=classify(delta,n.halfWindow,this.stageRules[this.stageIndex],isHold(n)?'hold-swipe':'swipe',this.rules);
    if(isHold(n))this.completeHold(n,time,result);else this.resolve(n,result,delta,time);
    return true;
  }
  press(lane, time, direction = 0) {
    this.held.add(lane);
    if(direction)return this.flick(lane,time,direction);
    const releasedSwitch=this.notes.find(n=>isSwitchHold(n)&&n.state==='holding'&&n.touchId===null&&time<=n.end&&Math.abs(switchLaneAt(n,time,n.switchPath)-lane)<.75);
    if(releasedSwitch)return this.attachSwitchTouch(releasedSwitch,'key:'+lane,lane,time,{lanePosition:lane});
    if(this.notes.some(n=>n.state==='holding'&&!isSwitchHold(n)&&n.lane===lane))return true;
    const candidates = this.notes.filter(n => n.state === 'pending' && n.lane === lane && Math.abs(n.time - time) <= n.halfWindow);
    candidates.sort((a, b) => Math.abs(a.time - time) - Math.abs(b.time - time));
    const note = candidates[0]; if (!note || note.kind === 'swipe') return false;
    if(isSwitchHold(note))return this.attachSwitchTouch(note,'key:'+lane,lane,time,{lanePosition:lane});
    const delta = time - note.time;
    const result = classify(delta, note.halfWindow, this.stageRules[this.stageIndex], note.kind, this.rules);
    if (isHold(note)) this.startHold(note,result,delta,time);
    else this.resolve(note, result, delta, time);
    return true;
  }
  release(lane, time) {
    this.held.delete(lane);
    for (const note of this.notes) if (note.state === 'holding' && note.lane === lane) {
      if(isSwitchHold(note)){if(note.touchId==='key:'+lane)this.touchEnd(note.touchId,time);continue;}
      // A regular hold's release collects the points earned so far. It does not
      // invent a second tap grade or award future ticks.
      this.completeHold(note,time,hasTailSwipe(note)?'MISS':undefined);
    }
  }
  update(time) {
    while(!this.failed && this.eventIndex<this.events.length && this.events[this.eventIndex].time<=time){
      const event=this.events[this.eventIndex++],{note}=event;
      if(event.type==='start'&&note.state==='pending'){
        if(!this.autoplay)this.resolve(note,'MISS',null,event.time);
        else if(isHold(note))this.startHold(note,'PERFECT+',0,event.time);
        else this.resolve(note,'PERFECT+',0,event.time);
      }else if(event.type==='tick'&&note.state==='holding'&&isSwitchHold(note)){
        const type=this.autoplay?6:this.switchScoreType(note,event.time,note.touching?this.touches.get(note.touchId):null);
        const score=this.switchRules.scores[type]||0;this.earned+=score;note.tickScores.push(score);note.tickResults.push(type);note.lastProximityScore=type;
        this.onHoldTick({note,time:event.time,lane:switchLaneAt(note,event.time,note.switchPath),scoreType:type,score});
      }else if(event.type==='tick'&&note.state==='holding'&&(this.autoplay||this.held.has(note.lane))){
        this.earned+=this.rules.holdIntermediateScore;this.onHoldTick({note,time:event.time,lane:note.lane});
      }else if(event.type==='end'&&note.state==='holding')this.completeHold(note,event.time,this.autoplay?'PERFECT+':hasTailSwipe(note)?'MISS':undefined);
    }
  }
}
