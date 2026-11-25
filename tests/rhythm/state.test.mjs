import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {TuneTownVisualState,visualJudgment} from '../../TuneTown/Resources/RhythmReference/tunetown-state.mjs';
import {NativeTrack,buildNoteLayout} from '../../TuneTown/Resources/RhythmReference/native-track.mjs';
const root=new URL('../../TuneTown/Resources/RhythmReference/',import.meta.url);
const rules=JSON.parse(await readFile(new URL('assets/visuals/rules.json',root)));
const scene=JSON.parse(await readFile(new URL('assets/visuals/effects/scene.json',root)));
const fixture=()=>({type:'configure',generation:1,laneCount:4,chart:{title:'Fixture',bpm:120,color:'#5680FF',duration:8,notes:[0,1,2,3].map(id=>({id,lane:id,time:2,end:id===3?4:2,kind:id===3?'hold':'tap'}))}});
const nativeFrame=(overrides={})=>({type:'frame',generation:1,sequence:1,time:2,state:'running',score:1234,combo:4,maxCombo:4,accuracy:87.5,notes:[0,1,2,3].map(id=>({id,state:id===3?'holding':'hit',hitTime:2,result:'perfect',...(id===3?{}:{completedAt:2})})),held:[3],eq:Array(8).fill(.25),judgments:[],...overrides});
const adapter=()=>new TuneTownVisualState(rules).configure(fixture(),10);

test('four simultaneous source lanes retain chart identity and timing',()=>{
  const s=adapter();assert.deepEqual(s.notes.map(n=>[n.id,n.lane,n.time,n.end]),[[0,0,2,2],[1,1,2,2],[2,2,2,2],[3,3,2,4]]);
  assert.equal(s.chart.visualImpacts.length,0);assert.equal(s.chart.notes,s.engine.notes);
});
test('invalid charts cannot silently collapse or fabricate note identities',()=>{
  for(const mutate of [m=>m.chart.notes[3].lane=4,m=>m.chart.notes[3].id=2,m=>m.chart.notes[3].end=1,m=>m.chart.notes[3].time=NaN,m=>m.chart.notes[3].kind='switch-hold']){
    const m=fixture();mutate(m);assert.throws(()=>new TuneTownVisualState(rules).configure(m));
  }
});
test('native score and accuracy are displayed without PortraitRhythm recomputation',()=>{
  const s=adapter();s.acceptFrame(nativeFrame(),11);
  assert.equal(s.engine.score,1234);assert.equal(s.engine.accuracy,87.5);assert.equal(s.engine.combo,4);
  assert.deepEqual([...s.engine.held],[3]);assert.deepEqual(s.engine.visualizerEQ.meters8,Array(8).fill(.25));
  assert.equal(s.notes[3].state,'holding');assert.equal(s.notes[3].completedAt,undefined);
});
test('finite native EQ values retain the source unclamped normalization',()=>{
  const s=adapter();s.acceptFrame(nativeFrame({eq:[-1,-.5,0,.25,.5,1,1.25,NaN]}),11);
  assert.deepEqual(s.engine.visualizerEQ.meters8,[-1,-.5,0,.25,.5,1,1.25,0]);
});
test('render clock interpolation is bounded and frozen when paused',()=>{
  const s=adapter();s.acceptFrame(nativeFrame(),10);assert.equal(s.renderTime(10.05),2.0500000000000007);assert.equal(s.renderTime(100),2.1);
  s.acceptFrame(nativeFrame({sequence:2,state:'paused',time:2.08}),11);assert.equal(s.renderTime(99),2.08);
});
test('stale sequences and old replay generations cannot change state',()=>{
  const s=adapter();s.acceptFrame(nativeFrame(),10);assert.equal(s.acceptFrame(nativeFrame({score:9999}),20),false);
  s.configure({...fixture(),generation:2},21);assert.equal(s.acceptFrame(nativeFrame({sequence:99}),22),false);
  assert.equal(s.engine.score,0);assert.equal(s.notes[0].state,'pending');assert.equal(s.seenJudgments.size,0);
});
test('hold-start and tail effects deduplicate by native judgment ID',()=>{
  const s=adapter(),head={id:1,noteId:3,lane:3,time:2,result:'perfect',delta:0};
  s.acceptFrame(nativeFrame({judgments:[head]}),11);assert.equal(s.drainJudgments().length,1);
  s.acceptFrame(nativeFrame({sequence:2,judgments:[head]}),12);assert.equal(s.drainJudgments().length,0);
  const tail={...head,id:2,time:4};s.acceptFrame(nativeFrame({sequence:3,time:4,judgments:[head,tail],notes:[{id:3,state:'hit',hitTime:2,completedAt:4,result:'perfect'}]}),13);
  assert.equal(s.drainJudgments().length,1);assert.equal(s.notes[3].completedAt,4);assert.equal(s.engine.score,1234);
});
test('malformed and mismatched judgment effects cannot target another note',()=>{
  const s=adapter();s.acceptFrame(nativeFrame({judgments:[{id:1,noteId:0,lane:3,time:2,result:'perfect',delta:0},{id:2,noteId:1,lane:1,time:NaN,result:'perfect',delta:0}]}),11);
  assert.equal(s.drainJudgments().length,0);
});
test('original visual grades are only an explicit presentation mapping',()=>{
  assert.deepEqual(['perfect','great','good','miss'].map(visualJudgment),['PERFECT+','PERFECT','GREAT','MISS']);
  assert.equal(visualJudgment('unrecognized'),undefined);
});
test('native combo thresholds drive original intensity without repeated pulses',()=>{
  const s=adapter();s.acceptFrame(nativeFrame({combo:10}),11);assert.equal(s.engine.tierIndex,2);assert.deepEqual(s.chart.visualImpacts,[{time:2,ids:[4]}]);
  s.acceptFrame(nativeFrame({sequence:2,combo:11,time:2.2}),12);assert.equal(s.chart.visualImpacts.length,1);
  s.acceptFrame(nativeFrame({sequence:3,combo:0,time:2.3}),13);assert.equal(s.engine.tierIndex,-1);assert.equal(s.chart.visualImpacts.length,1);
});
test('four-lane projection is symmetric with distinct positions and unchanged camera',()=>{
  const t=new NativeTrack(rules.track,scene.camera,390,844,4),s=new NativeTrack(rules.track,scene.camera,390,844);
  assert.equal(t.laneCount,4);assert.equal(t.centerLane,1.5);assert.equal(s.centerLane,1);assert.equal(s.laneCount,3);
  const x=[0,1,2,3].map(l=>t.point(t.perfectProgress,l).x);
  assert.equal(new Set(x).size,4);assert.ok(Math.abs(x[0]+x[3])<1e-9);assert.ok(Math.abs(x[1]+x[2])<1e-9);
  assert.equal(t.point(t.perfectProgress).x,0);assert.deepEqual(t.vp,s.vp);assert.equal(t.laneWidth*4,t.fullWidth);
});
test('four-lane simultaneous layout preserves all four independent note bounds',()=>{
  const s=adapter(),t=new NativeTrack(rules.track,scene.camera,390,844,4),layout=buildNoteLayout(s.notes,t,2,rules.interactionSpacingLaneWidthFraction,()=>1);
  assert.equal(layout.size,4);for(const row of layout.values()){assert.ok(Number.isFinite(row.start));assert.ok(row.end>row.start);}
});
