// Uses the bundled vertices, UVs, normals, textures and GLSL programs.
// Native spline deformation and the configured gameplay camera supply world data.
import { isHold,hasTailSwipe,stepValue,isSwitchHold } from './native-engine.mjs';
import {buildNoteLayout} from './native-track.mjs';
import {OriginalTargetText} from './original-text.mjs';
import {OriginalSwitchRenderer} from './original-switch-renderer.mjs';
import {OriginalParticles} from './original-particles.mjs';
import {sampleNoteHit,configNoteEaseToNative,sampleArrowHit,sampleLaneFeedback} from './original-note-vfx.mjs';
import {OriginalEffectsRenderer} from './original-effects-renderer.mjs';
import {OriginalAccuracyText} from './original-accuracy-text.mjs';
import {OriginalTrackVFX} from './native-track-vfx.mjs';
import {NativeTrackEqualizer} from './native-track-equalizer.mjs';
import {OriginalHUDRenderer} from './original-hud-renderer.mjs';
import {buildSwitchArrowGeometry,buildSwitchArrowHazeGeometry} from './native-switch-arrow.mjs';
import {nativeTrackShaderUniforms,nativeTrackSpeeds} from './native-track-transform.mjs';
import {assetURL} from './webgl-assets.mjs';
const identity = () => new Float32Array([1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,1]);

export class OriginalNoteRenderer {
  constructor(canvas) {
    this.canvas = canvas;
    this.gl = canvas.getContext('webgl', { alpha: false, antialias: true });
    if (!this.gl) throw new Error('WebGL is required for the original note graphics.');
    this.meshes = new Map();
    this.textures=new Map();
  }
  async load() {
    this.manifest = await (await fetch('assets/visuals/manifest.json')).json();
    this.visuals=await(await fetch('assets/visuals/visual-settings.json')).json();
    const shader = this.manifest.shader;
    const [vs, fs] = await Promise.all([fetch(shader.vertex).then(r => r.text()), fetch(shader.fragment).then(r => r.text())]);
    const gl = this.gl;
    const compile = (kind, text) => {
      const s = gl.createShader(kind); gl.shaderSource(s, text); gl.compileShader(s);
      if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(s));
      return s;
    };
    this.program = gl.createProgram();
    gl.attachShader(this.program, compile(gl.VERTEX_SHADER, vs));
    gl.attachShader(this.program, compile(gl.FRAGMENT_SHADER, fs.replace('gl_FragData[0]', 'gl_FragColor')));
    gl.linkProgram(this.program);
    if (!gl.getProgramParameter(this.program, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(this.program));
    const [tv,tf]=await Promise.all([fetch(this.manifest.trackShader.vertex).then(r=>r.text()),fetch(this.manifest.trackShader.fragment).then(r=>r.text())]);
    this.trackProgram=gl.createProgram();gl.attachShader(this.trackProgram,compile(gl.VERTEX_SHADER,tv));gl.attachShader(this.trackProgram,compile(gl.FRAGMENT_SHADER,tf.replace('gl_FragData[0]','gl_FragColor')));gl.linkProgram(this.trackProgram);
    if(!gl.getProgramParameter(this.trackProgram,gl.LINK_STATUS))throw new Error(gl.getProgramInfoLog(this.trackProgram));
    this.trackU=Object.fromEntries(['hlslcc_mtx4x4unity_ObjectToWorld[0]','hlslcc_mtx4x4unity_MatrixVP[0]','_TrackBendData','_TrackFadeData','_TrackBendDirection','_MainTex_ST','_MainTex'].map(n=>[n,gl.getUniformLocation(this.trackProgram,n)]));
    this.trackA=Object.fromEntries(['in_POSITION0','in_COLOR0','in_TEXCOORD0'].map(n=>[n,gl.getAttribLocation(this.trackProgram,n)]));
    this.trackBuffers=[gl.createBuffer(),gl.createBuffer(),gl.createBuffer()];
    gl.useProgram(this.program);
    this.u = {};
    for (const name of ['hlslcc_mtx4x4unity_ObjectToWorld', 'hlslcc_mtx4x4unity_WorldToObject', 'hlslcc_mtx4x4unity_MatrixV', 'hlslcc_mtx4x4unity_MatrixVP']) this.u[name] = gl.getUniformLocation(this.program, name + '[0]');
    for (const name of ['_TrackBendData','_TrackFadeData','_TrackBendDirection','_Albedo_ST','_Blend','_SolidColorOverride','_SolidColor','_Albedo','_MatCap']) this.u[name] = gl.getUniformLocation(this.program, name);
    this.a = Object.fromEntries(['in_POSITION0','in_NORMAL0','in_TEXCOORD0'].map(name => [name, gl.getAttribLocation(this.program, name)]));
    for (const [name, raw] of Object.entries(this.manifest.meshes)) {
      const mesh = { count: raw.indices.length };
      mesh.raw=raw;mesh.minX=Math.min(...raw.vertices.map(v=>v[0]));mesh.rangeX=Math.max(...raw.vertices.map(v=>v[0]))-mesh.minX;
      mesh.positions=new Float32Array(raw.vertices.length*3);mesh.normals=new Float32Array(raw.normals.length*3);
      for (const [property, source] of [['position',raw.vertices],['normal',raw.normals],['uv',raw.uv]]) {
        mesh[property] = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, mesh[property]); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array(source.flat()), gl.STATIC_DRAW);
      }
      mesh.index = gl.createBuffer(); gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, mesh.index); gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, new Uint16Array(raw.indices), gl.STATIC_DRAW); this.meshes.set(name,mesh);
    }
    await Promise.all([this.loadTexture(this.manifest.textures.TapNote_Texture.url,0),this.loadTexture(this.manifest.textures.MatCap_Flamingo.url,1),this.loadTexture('assets/game/lanes_3.png',2),this.loadTexture(this.visuals.targetSprites.PerfectBarSpriteMesh.url,3),this.loadTexture(this.visuals.targetSprites.PerfectIndentSpriteMesh.url,5),this.loadTexture(this.visuals.targetSprites.PerfectTextSpriteMesh.url,6)]);
    const white=this.whiteTexture=gl.createTexture();gl.activeTexture(gl.TEXTURE4);gl.bindTexture(gl.TEXTURE_2D,white);gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,1,1,0,gl.RGBA,gl.UNSIGNED_BYTE,new Uint8Array([255,255,255,255]));
    gl.uniform1i(this.u._Albedo,0); gl.uniform1i(this.u._MatCap,1);
    gl.uniform4f(this.u._TrackFadeData,1e8,1e8,1e8,1e8); gl.uniform4f(this.u._TrackBendData,1e8,1e8,1e8,1e8); gl.uniform2f(this.u._TrackBendDirection,0,0);
    gl.uniform4f(this.u._Albedo_ST,1,1,0,0); gl.uniform1f(this.u._Blend,1); gl.uniform1f(this.u._SolidColorOverride,0); gl.uniform4f(this.u._SolidColor,1,1,1,1);
    gl.enable(gl.DEPTH_TEST);gl.depthFunc(gl.LEQUAL); gl.disable(gl.CULL_FACE); gl.enable(gl.BLEND); gl.blendFunc(gl.SRC_ALPHA,gl.ONE_MINUS_SRC_ALPHA);
    this.targetText=new OriginalTargetText(gl);await this.targetText.load();
    this.switches=new OriginalSwitchRenderer(gl);await this.switches.load();
    this.particles=new OriginalParticles(gl);await this.particles.load();
    this.trackVFX=new OriginalTrackVFX(gl);await this.trackVFX.load();
    this.trackEqualizer=new NativeTrackEqualizer(gl);await this.trackEqualizer.load();
    await this.loadNoteVFX();
    this.backgroundEffects=new OriginalEffectsRenderer(gl);await this.backgroundEffects.load();
    this.accuracyText=new OriginalAccuracyText(gl);await this.accuracyText.load();
    this.hudSprites=new OriginalHUDRenderer(gl);await this.hudSprites.load(this.accuracyText.manifest,this.particles.manifest.checkpoint);
    this.backgroundProgram=gl.createProgram();
    gl.attachShader(this.backgroundProgram,compile(gl.VERTEX_SHADER,'attribute vec2 position;varying vec2 uv;void main(){uv=(position+1.0)*.5;gl_Position=vec4(position,0.,1.);}'));
    gl.attachShader(this.backgroundProgram,compile(gl.FRAGMENT_SHADER,'precision mediump float;uniform sampler2D image;varying vec2 uv;void main(){gl_FragColor=texture2D(image,uv);}'));
    gl.linkProgram(this.backgroundProgram);
    if(!gl.getProgramParameter(this.backgroundProgram,gl.LINK_STATUS))throw new Error(gl.getProgramInfoLog(this.backgroundProgram));
    this.backgroundTexture=gl.createTexture();this.backgroundBuffer=gl.createBuffer();
    gl.bindBuffer(gl.ARRAY_BUFFER,this.backgroundBuffer);gl.bufferData(gl.ARRAY_BUFFER,new Float32Array([-1,-1,1,-1,-1,1,-1,1,1,-1,1,1]),gl.STATIC_DRAW);
    this.ready = true;
  }
  async loadTexture(url, slot) {
    const image = new Image(); image.src = assetURL(url); await image.decode();
    const gl = this.gl, texture = gl.createTexture(); gl.activeTexture(gl.TEXTURE0 + slot); gl.bindTexture(gl.TEXTURE_2D,texture); gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL,true);
    this.textures.set(slot,texture);
    gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,image);
    gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR); gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MAG_FILTER,gl.LINEAR); gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_S,gl.CLAMP_TO_EDGE); gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE);
  }
  resize(width, height, ratio) {
    this.width=width;this.height=height;this.canvas.width=Math.round(width*ratio);this.canvas.height=Math.round(height*ratio);
    this.gl.viewport(0,0,this.canvas.width,this.canvas.height);
  }
  draw(notes,track,time,chart,speed,flashes=[],held=new Set(),rules,palette,background,engine) {
    const gl = this.gl; gl.clearColor(0,0,0,0);gl.clear(gl.COLOR_BUFFER_BIT|gl.DEPTH_BUFFER_BIT); if(!this.ready)return;
    if(background)this.drawBackground(background);
    this.backgroundEffects.draw(time,chart,rules,engine,this.width,this.height);
    this.trackVFX.draw(time,track,chart,speed,rules,engine,{pass:'background'});gl.clear(gl.DEPTH_BUFFER_BIT);
    for(const slot of [0,1]){gl.activeTexture(gl.TEXTURE0+slot);gl.bindTexture(gl.TEXTURE_2D,this.textures.get(slot));}
    if(this.layoutNotes!==notes||this.layoutTrack!==track||this.layoutSpeed!==speed){this.layoutNotes=notes;this.layoutTrack=track;this.layoutSpeed=speed;this.layout=buildNoteLayout(notes,track,speed,rules.interactionSpacingLaneWidthFraction,b=>stepValue(chart.travelModifiers,b));}
    this.switches.prepare(notes,track,chart,speed,engine,this.layout);
    this.drawTrack(track,flashes,held,chart,speed,rules,palette,time,engine);
    for(const slot of [0,1]){gl.activeTexture(gl.TEXTURE0+slot);gl.bindTexture(gl.TEXTURE_2D,this.textures.get(slot));}
    gl.useProgram(this.program);
    gl.uniform4fv(this.u.hlslcc_mtx4x4unity_MatrixVP,track.vp);gl.uniform4fv(this.u.hlslcc_mtx4x4unity_MatrixV,track.view);
    gl.uniform4fv(this.u.hlslcc_mtx4x4unity_ObjectToWorld,identity());gl.uniform4fv(this.u.hlslcc_mtx4x4unity_WorldToObject,identity());
    gl.uniform4fv(this.u._TrackFadeData,new Float32Array(track.fadeUniform()));
    const switchNotes=[],switchArrows=[];
    for(const note of notes){
      if(note.state==='missed')continue;
      const age=time-note.completedAt,finished=note.state==='hit',layout=this.layout.get(note.id);
      if(finished&&(age<0||age>=rules.hitFeedback.fadeOutTime))continue;
      const hitTime=isHold(note)?(note.state==='holding'||finished?note.time+(note.startDelta||0):undefined):note.completedAt;
      const feedback=sampleNoteHit({time,hitTime,stopTime:finished?note.completedAt:undefined,kind:note.kind,holding:note.state==='holding',fadeOutTime:rules.hitFeedback.fadeOutTime,fadeOutEase:configNoteEaseToNative(rules.hitFeedback.fadeOutEase),fullTrackWidth:track.fullWidth,direction:note.direction});
      const fade=feedback.alpha;
      const modifier=stepValue(chart.travelModifiers,note.beat),head=finished?(rules.snapScoreTypes.includes(({ 'PERFECT+':6,PERFECT:2,GREAT:3,BAD:4 })[note.lastResult])?track.perfectProgress:track.progress(note.completedAt,note.time,modifier,speed)):track.progress(time,note.time,modifier,speed),tail=track.progress(time,note.end,modifier,speed);
      if(head<-.2||tail>1.4)continue;
      const h=layout.defaultHeight,half=h/track.length/2;
      let front=head+(note.time-layout.start)*layout.rate,back=head-(layout.end-note.time)*layout.rate,name='Tap_Note_Standard',areas=[[0,.17],[.4,.6],[.83,1]];
      if(isHold(note)){
        front=(note.state==='holding'||finished?track.perfectProgress:head)+(note.time-layout.start)*layout.rate;
        back=track.progress(finished?note.completedAt:time,layout.end,modifier,speed);name=hasTailSwipe(note)?'Tap_Note_HoldandSwipe__newarrow':'Tap_Note_Hold';
        areas=hasTailSwipe(note)?[[0,.08],[.2,.28],[.48,1]]:[[0,.215],[.4,.58],[.8,1]];
      }else if(note.kind==='swipe')name='Tap_Note_Plain_newarrow';
      if(isSwitchHold(note))switchNotes.push(note);
      else{
        this.drawSplineMesh(name,track,note.lane,back,front,h,areas,0,.9,feedback.bodyColor??undefined,fade);
        if(note.checkpoint!==undefined)this.drawSplineMesh(isHold(note)?'Tap_Note_CP_BoarderHold':'Tap_Note_CP_Boarder',track,note.lane,back,front,h,areas,0,.9,feedback.bodyColor??[1,.82,.38,fade]);
        if(feedback.hazeVisible&&this.noteVFX){
          // Native GetHeightForWidth uses cached Bounds.size.Y (mesh thickness),
          // not longitudinal mesh X. Cache ctor preserves the original XYZ axes.
          const sourceSize=this.noteVFX.nativeMeshSizes[this.meshes.get(name).raw.meshId];
          const hazeHeight=track.laneWidth*.8999999761581421*sourceSize.y/sourceSize.z*1.100000023841858,center=head;
          if(isHold(note)){
            const offsets=hasTailSwipe(note)?[.009999999776482582,.20000000298023224]:[-.10000000149011612,0];
            const hazeFront=head-offsets[0]*track.laneWidth/track.length,hazeBack=tail+offsets[1]*track.laneWidth/track.length;
            if(hazeFront>hazeBack)this.drawSplineMesh('OriginalHazeHold',track,note.lane,hazeBack,hazeFront,hazeHeight,[[0,.25],[.75,1]],0,1,undefined,1,{haze:true,tint:palette.glow});
          }
          this.drawSplineMesh('OriginalHazeTap',track,note.lane,center-hazeHeight/track.length/2,center+hazeHeight/track.length/2,hazeHeight,[],0,.9,undefined,1,{haze:true,tint:palette.glow});
        }
      }
      if((note.kind==='swipe'||hasTailSwipe(note))&&(!finished||feedback.arrow?.visible)){
        const p=hasTailSwipe(note)?tail:head,angle=({1:0,2:Math.PI,3:-Math.PI/2,4:Math.PI/2,5:-Math.PI/4,6:Math.PI/4,7:Math.PI*.75,8:-Math.PI*.75})[note.direction]||0;
        if(isSwitchHold(note))switchArrows.push({note,p,half,h,angle,arrow:feedback.arrow});
        else {
          const arrow=feedback.arrow,offset=arrow?.offset??[0,0],ap=p-offset[1]/track.length;
          this.drawSplineMesh('UpArrow',track,note.endLane??note.lane,ap-half*.6,ap+half*.6,h*.6,[],angle,.6,undefined,arrow?.alpha??1,{across:offset[0]});
          if(feedback.hazeVisible&&this.noteVFX)this.drawSplineMesh('OriginalHazeArrow',track,note.endLane??note.lane,p-half*.9,p+half*.9,h*.9,[],angle,.9,undefined,1,{haze:true,arrow:true,tint:palette.glow});
        }
      }
    }
    const switchPasses=switchArrows.filter(({note})=>note.startResult===undefined||engine.debugTileHitAnimation===false).map(({note})=>({queue:3052,draw:()=>this.drawSwitchArrowHaze(note,track,time,chart,speed,palette)}));
    this.switches.draw(switchNotes,track,time,chart,speed,rules,palette,switchPasses);
    // Read-only diagnostics for capability/overlap checks across device presets.
    const switchFrame=this.switches.lastFrame;
    this.canvas.dataset.switchRenderer=switchFrame.mode;
    this.canvas.dataset.switchOverlapPairs=String(switchFrame.overlapPairs);
    this.canvas.dataset.switchDepthDraws=String(switchFrame.depthDraws);
    this.canvas.dataset.switchFragmentDepth=String(switchFrame.fragmentDepth);
    gl.useProgram(this.program);for(const slot of [0,1]){gl.activeTexture(gl.TEXTURE0+slot);gl.bindTexture(gl.TEXTURE_2D,this.textures.get(slot));}
    for(const {note,arrow} of switchArrows)this.drawSwitchArrow(note,track,time,chart,speed,arrow);
    this.particles.draw(time,notes,track,chart,speed,rules,engine);
    this.trackVFX.draw(time,track,chart,speed,rules,engine,{pass:'track'});
    const viewport={width:this.width,height:this.height,yFraction:rules.accuracyFeedbackYFraction};
    if(engine.hudVFX){
      this.hudSprites.drawShading(engine.hudVFX,viewport);
      this.accuracyText.draw({...engine.hudVFX,...viewport});
      if(engine.deviceFeatures.uiFeedbackAnimations!==false)this.hudSprites.drawPulse(engine.hudVFX,viewport);
    }
    this.hudSprites.drawCheckpoint(this.particles.checkpointSprites||[],viewport);
  }
  drawBackground(canvas){
    const gl=this.gl;gl.useProgram(this.backgroundProgram);gl.disable(gl.DEPTH_TEST);gl.disable(gl.BLEND);
    gl.activeTexture(gl.TEXTURE0);gl.bindTexture(gl.TEXTURE_2D,this.backgroundTexture);gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL,true);
    gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,canvas);
    for(const [parameter,value] of [[gl.TEXTURE_MIN_FILTER,gl.LINEAR],[gl.TEXTURE_MAG_FILTER,gl.LINEAR],[gl.TEXTURE_WRAP_S,gl.CLAMP_TO_EDGE],[gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE]])gl.texParameteri(gl.TEXTURE_2D,parameter,value);
    gl.uniform1i(gl.getUniformLocation(this.backgroundProgram,'image'),0);
    const a=gl.getAttribLocation(this.backgroundProgram,'position');gl.bindBuffer(gl.ARRAY_BUFFER,this.backgroundBuffer);gl.enableVertexAttribArray(a);gl.vertexAttribPointer(a,2,gl.FLOAT,false,0,0);gl.drawArrays(gl.TRIANGLES,0,6);gl.enable(gl.BLEND);gl.enable(gl.DEPTH_TEST);
  }
  drawTrack(track,flashes,held,chart,speed,rules,palette,time,engine) {
    const gl=this.gl,u=this.trackU;gl.useProgram(this.trackProgram);gl.disable(gl.DEPTH_TEST);
    gl.uniform4fv(u['hlslcc_mtx4x4unity_ObjectToWorld[0]'],identity());gl.uniform4fv(u['hlslcc_mtx4x4unity_MatrixVP[0]'],track.vp);
    gl.uniform4fv(u._TrackFadeData,new Float32Array(track.fadeUniform()));gl.uniform4f(u._TrackBendData,1e8,1e8,1e8,1e8);gl.uniform2f(u._TrackBendDirection,0,0);gl.uniform4f(u._MainTex_ST,1,1,0,0);
    const positions=[],uvs=[],colors=[];
    const quad=(a,b,left=-track.fullWidth/2,right=track.fullWidth/2,colorAt=()=>[1,1,1,1],uvRect=null)=>{
      for(const [p,x,tx,ty] of [[a,left,0,1],[b,left,0,0],[a,right,1,1],[a,right,1,1],[b,left,0,0],[b,right,1,0]]){
        const q=track.point(p,track.centerLane??1,x);positions.push(q.x,q.y,q.z);uvs.push(...(uvRect?[uvRect[0]+tx*(uvRect[2]-uvRect[0]),uvRect[1]+ty*(uvRect[3]-uvRect[1])]:[tx,1-p]));colors.push(...colorAt(p));
      }
    };
    const flush=slot=>{
      gl.uniform1i(u._MainTex,slot);
      for(const [i,name,size,data] of [[0,'in_POSITION0',3,positions],[1,'in_TEXCOORD0',2,uvs],[2,'in_COLOR0',4,colors]]){
        gl.bindBuffer(gl.ARRAY_BUFFER,this.trackBuffers[i]);gl.bufferData(gl.ARRAY_BUFFER,new Float32Array(data),gl.DYNAMIC_DRAW);gl.enableVertexAttribArray(this.trackA[name]);gl.vertexAttribPointer(this.trackA[name],size,gl.FLOAT,false,0,0);
      }
      gl.drawArrays(gl.TRIANGLES,0,positions.length/3);positions.length=uvs.length=colors.length=0;
    };
    for(let i=1;i<track.points.length;i++){
      const a=track.points[i-1].distance/track.length,b=track.points[i].distance/track.length,color=p=>{const t=p<.7?1:(1-p)/.3;return [.3294118+.6705882*t,.3294118+.6705882*t,.3529412+.6470588*t,1];};
      if((track.laneCount??3)===3)quad(a,b,undefined,undefined,color);
      // Reuse the source middle-lane strip for each TuneTown lane. Source UVs
      // and texture stay intact; a four-lane chart never collapses into three.
      else for(let lane=0;lane<track.laneCount;lane++)quad(a,b,-track.fullWidth/2+lane*track.laneWidth,-track.fullWidth/2+(lane+1)*track.laneWidth,color,[1/3,1-b,2/3,1-a]);
    }
    flush(2);
    this.trackEqualizer.draw(time,track,chart,rules,engine);gl.useProgram(this.trackProgram);gl.disable(gl.DEPTH_TEST);gl.blendFunc(gl.SRC_ALPHA,gl.ONE_MINUS_SRC_ALPHA);
    for(let lane=0;lane<flashes.length;lane++){
      const state=flashes[lane];if(!state||typeof state!=='object')continue;
      const sample=sampleLaneFeedback(state,time);if(!sample.visible)continue;
      const index=sample.lane??lane;
      const range=this.noteVFX.laneFeedback.normal,start=range.settings.startSplineProgress,end=range.settings.endSplineProgress;
      for(let i=1;i<track.points.length;i++){const a=Math.max(start,track.points[i-1].distance/track.length),b=Math.min(end,track.points[i].distance/track.length);if(a<b)quad(a,b,-track.fullWidth/2+index*track.laneWidth,-track.fullWidth/2+(index+1)*track.laneWidth,()=>sample.color,[0,(end-b)/(end-start),1,(end-a)/(end-start)]);}
    }
    if(positions.length){gl.activeTexture(gl.TEXTURE4);gl.bindTexture(gl.TEXTURE_2D,this.textures.get(4));flush(4);}
    gl.activeTexture(gl.TEXTURE4);gl.bindTexture(gl.TEXTURE_2D,this.whiteTexture);
    const p=track.perfectProgress,target=this.visuals.target;
    const sprite=(width,height,definition,slot,tint)=>{
      const [sw,sh]=definition.rect,[bl,bb,br,bt]=definition.border,ppu=768/track.fullWidth;
      const left=Math.min(bl/ppu,width/2),right=Math.min(br/ppu,width/2),bottom=Math.min(bb/ppu,height/2),top=Math.min(bt/ppu,height/2);
      const xs=[-width/2,-width/2+left,width/2-right,width/2],ys=[p+height/2/track.length,p+(height/2-bottom)/track.length,p-(height/2-top)/track.length,p-height/2/track.length];
      const us=[0,bl/sw,1-br/sw,1],vs=[0,bb/sh,1-bt/sh,1],c=tint?Object.fromEntries(['r','g','b','a'].map((k,i)=>[k,tint[i]])):definition.tint;
      for(let y=0;y<3;y++)for(let x=0;x<3;x++)if(xs[x+1]>xs[x]&&ys[y]>ys[y+1])quad(ys[y+1],ys[y],xs[x],xs[x+1],()=>[c.r,c.g,c.b,c.a],[us[x],vs[y],us[x+1],vs[y+1]]);
      flush(slot);
    };
    const speedWorld=track.length*track.perfectProgress/(speed*stepValue(chart.travelModifiers,0));
    const barHeight=rules.defaultTargetAreaFractions[2]*stepValue(chart.tapAreaModifiers,0)*rules.hitAreaDefaultTime*speedWorld+track.laneWidth*target.perfectZoneExtraHeightFractionOfLaneWidth;
    sprite(track.fullWidth*target.indentFractionOfTrackWidth,track.laneWidth*track.config.interactionVisualAreaHeightToWidthRatio*target.indentHeightMultipler,this.visuals.targetSprites.PerfectIndentSpriteMesh,5);
    sprite(track.fullWidth*target.perfectZoneFractionOfTrackWidth,barHeight,this.visuals.targetSprites.PerfectBarSpriteMesh,3,palette.perfectBar);
    const textWidth=track.fullWidth*target.perfectZoneTextFractionOfTrackWidth,textDef=this.visuals.targetSprites.PerfectTextSpriteMesh;
    sprite(textWidth,textWidth*textDef.rect[1]/textDef.rect[0],textDef,6,palette.perfectText);
    this.targetText.draw(track,palette.perfectText);
    gl.enable(gl.DEPTH_TEST);
  }
  async loadNoteVFX(){
    const gl=this.gl,m=this.noteVFX=await(await fetch('assets/visuals/note-vfx/manifest.json')).json(),shader=m.shaders['699'];
    await this.loadTexture(m.laneFeedback.normal.spriteUrl,4);
    const sources=await Promise.all([shader.webglVertex,shader.webglFragment].map(url=>fetch(url).then(r=>r.text())));
    this.hazeProgram=gl.createProgram();
    for(let i=0;i<2;i++){const s=gl.createShader(i?gl.FRAGMENT_SHADER:gl.VERTEX_SHADER);gl.shaderSource(s,sources[i]);gl.compileShader(s);if(!gl.getShaderParameter(s,gl.COMPILE_STATUS))throw new Error(gl.getShaderInfoLog(s));gl.attachShader(this.hazeProgram,s);}
    gl.linkProgram(this.hazeProgram);if(!gl.getProgramParameter(this.hazeProgram,gl.LINK_STATUS))throw new Error(gl.getProgramInfoLog(this.hazeProgram));
    this.hazeU=Object.fromEntries(['hlslcc_mtx4x4unity_ObjectToWorld[0]','hlslcc_mtx4x4unity_MatrixVP[0]','_TrackFadeData','_TrackBendData','_TrackBendDirection','_MainTex_ST','_TintColor','_AdditiveScale','_MainTex'].map(n=>[n,gl.getUniformLocation(this.hazeProgram,n)]));
    this.hazeA=Object.fromEntries(['in_POSITION0','in_COLOR0','in_TEXCOORD0'].map(n=>[n,gl.getAttribLocation(this.hazeProgram,n)]));
    for(const [name,id] of [['OriginalHazeTap','617'],['OriginalHazeHold','618'],['OriginalHazeArrow','616']]){
      // Haze plane assets omit normals; shader699 does not consume a normal attribute.
      // Supply unused CPU normals solely for the shared deformation buffer path.
      const source=m.meshes[id],raw={...source,normals:source.normals??source.vertices.map(()=>[0,1,0])},mesh={raw,count:raw.indices.length,minX:raw.bounds.min[0],rangeX:raw.bounds.max[0]-raw.bounds.min[0],positions:new Float32Array(raw.vertices.length*3),normals:new Float32Array(raw.normals.length*3)};
      for(const [key,data] of [['position',raw.vertices],['normal',raw.normals],['uv',raw.uv]]){mesh[key]=gl.createBuffer();gl.bindBuffer(gl.ARRAY_BUFFER,mesh[key]);gl.bufferData(gl.ARRAY_BUFFER,new Float32Array(data.flat()),gl.STATIC_DRAW);}
      mesh.index=gl.createBuffer();gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER,mesh.index);gl.bufferData(gl.ELEMENT_ARRAY_BUFFER,new Uint16Array(raw.indices),gl.STATIC_DRAW);this.meshes.set(name,mesh);
    }
    this.hazeTextures={};
    await Promise.all([9,10].map(async id=>{
      const material=m.materials[String(id)],texture=m.textures[material.textures._MainTex.texture],image=new Image();image.src=assetURL(texture.url);await image.decode();
      const t=this.hazeTextures[id]=gl.createTexture();gl.activeTexture(gl.TEXTURE0);gl.bindTexture(gl.TEXTURE_2D,t);gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL,true);gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,image);
      for(const [p,v] of [[gl.TEXTURE_MIN_FILTER,gl.LINEAR],[gl.TEXTURE_MAG_FILTER,gl.LINEAR],[gl.TEXTURE_WRAP_S,gl.CLAMP_TO_EDGE],[gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE]])gl.texParameteri(gl.TEXTURE_2D,p,v);
    }));
  }
  drawSwitchArrow(note,track,time,chart,speed,feedback){
    const gl=this.gl,mesh=this.meshes.get('UpArrow');if(!mesh||!note.switchPath)return;
    const geometry=buildSwitchArrowGeometry(mesh.raw,track,note.switchPath,note,time,feedback,{normalizedSpeed:nativeTrackSpeeds(track,stepValue(chart.travelModifiers,note.beat),speed).normalizedSpeed});
    const globals=nativeTrackShaderUniforms(track);gl.useProgram(this.program);
    gl.uniform4fv(this.u.hlslcc_mtx4x4unity_ObjectToWorld,geometry.objectToWorld);gl.uniform4fv(this.u.hlslcc_mtx4x4unity_WorldToObject,geometry.worldToObject);
    gl.uniform4fv(this.u._TrackBendData,globals.bendData);gl.uniform2fv(this.u._TrackBendDirection,globals.bendDirection);gl.uniform4fv(this.u._TrackFadeData,globals.fadeData);
    for(const slot of [0,1]){gl.activeTexture(gl.TEXTURE0+slot);gl.bindTexture(gl.TEXTURE_2D,this.textures.get(slot));}
    for(const [key,data] of [['position',geometry.vertices],['normal',geometry.normals]]){gl.bindBuffer(gl.ARRAY_BUFFER,mesh[key]);gl.bufferData(gl.ARRAY_BUFFER,data,gl.DYNAMIC_DRAW);}
    for(const [name,key,size] of [['in_POSITION0','position',3],['in_NORMAL0','normal',3],['in_TEXCOORD0','uv',2]]){const a=this.a[name];if(a<0)continue;gl.bindBuffer(gl.ARRAY_BUFFER,mesh[key]);gl.enableVertexAttribArray(a);gl.vertexAttribPointer(a,size,gl.FLOAT,false,0,0);}
    const hitAnimation=note.startResult!==undefined&&this.switches.engine.debugTileHitAnimation!==false,channel=hitAnimation?0:1;
    gl.uniform1f(this.u._SolidColorOverride,hitAnimation?1:0);gl.uniform4f(this.u._SolidColor,channel,channel,channel,geometry.alpha);
    // Provider enum7 clones material11/shader706 at queue3055: no depth test
    // or writes. Geometry-depth LEQUAL incorrectly hides arrows behind the
    // switch overlap shader's explicit fragment depth.
    gl.disable(gl.DEPTH_TEST);gl.depthMask(false);gl.enable(gl.CULL_FACE);gl.cullFace(gl.BACK);gl.frontFace(gl.CW);
    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER,mesh.index);gl.drawElements(gl.TRIANGLES,mesh.count,gl.UNSIGNED_SHORT,0);
    gl.enable(gl.DEPTH_TEST);gl.depthMask(true);gl.disable(gl.CULL_FACE);gl.frontFace(gl.CCW);
    // Ordinary notes use a CPU world-space adapter in the following frame.
    gl.uniform4fv(this.u.hlslcc_mtx4x4unity_ObjectToWorld,identity());gl.uniform4fv(this.u.hlslcc_mtx4x4unity_WorldToObject,identity());gl.uniform4f(this.u._TrackBendData,1e8,1e8,1e8,1e8);gl.uniform2f(this.u._TrackBendDirection,0,0);
  }
  drawSwitchArrowHaze(note,track,time,chart,speed,palette){
    const gl=this.gl,mesh=this.meshes.get('OriginalHazeArrow'),u=this.hazeU,a=this.hazeA;if(!mesh||!note.switchPath)return;
    const geometry=buildSwitchArrowHazeGeometry(mesh.raw,track,note.switchPath,note,time,{normalizedSpeed:nativeTrackSpeeds(track,stepValue(chart.travelModifiers,note.beat),speed).normalizedSpeed}),globals=nativeTrackShaderUniforms(track);
    gl.useProgram(this.hazeProgram);gl.uniform4fv(u['hlslcc_mtx4x4unity_ObjectToWorld[0]'],geometry.objectToWorld);gl.uniform4fv(u['hlslcc_mtx4x4unity_MatrixVP[0]'],track.vp);
    gl.uniform4fv(u._TrackBendData,globals.bendData);gl.uniform2fv(u._TrackBendDirection,globals.bendDirection);gl.uniform4fv(u._TrackFadeData,globals.fadeData);
    gl.uniform4f(u._MainTex_ST,1,1,0,0);gl.uniform4fv(u._TintColor,palette.glow);gl.uniform1f(u._AdditiveScale,2);gl.uniform1i(u._MainTex,0);
    gl.activeTexture(gl.TEXTURE0);gl.bindTexture(gl.TEXTURE_2D,this.hazeTextures[9]);
    gl.bindBuffer(gl.ARRAY_BUFFER,mesh.position);gl.bufferData(gl.ARRAY_BUFFER,geometry.vertices,gl.DYNAMIC_DRAW);
    for(const [name,key,size] of [['in_POSITION0','position',3],['in_TEXCOORD0','uv',2]]){const location=a[name];if(location<0)continue;gl.bindBuffer(gl.ARRAY_BUFFER,mesh[key]);gl.enableVertexAttribArray(location);gl.vertexAttribPointer(location,size,gl.FLOAT,false,0,0);}
    if(a.in_COLOR0>=0){gl.disableVertexAttribArray(a.in_COLOR0);gl.vertexAttrib4f(a.in_COLOR0,1,1,1,1);}
    // Native provider enum8/material9: queue3052, additive RGB, no culling/depth.
    gl.disable(gl.DEPTH_TEST);gl.depthMask(false);gl.disable(gl.CULL_FACE);gl.colorMask(true,true,true,false);gl.blendFunc(gl.SRC_ALPHA,gl.ONE);
    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER,mesh.index);gl.drawElements(gl.TRIANGLES,mesh.count,gl.UNSIGNED_SHORT,0);
  }
  drawSplineMesh(name,track,lane,back,front,defaultHeight,areas,angle=0,widthScale=.9,color,alpha=1,fx={}) {
    const gl=this.gl,mesh=this.meshes.get(name);if(!mesh)return;
    const haze=fx.haze&&this.hazeProgram,a=haze?this.hazeA:this.a,u=haze?this.hazeU:this.u;
    gl.useProgram(haze?this.hazeProgram:this.program);
    if(haze){
      gl.disable(gl.DEPTH_TEST);gl.depthMask(false);gl.blendFunc(gl.SRC_ALPHA,gl.ONE);gl.colorMask(true,true,true,false);
      gl.uniform4fv(u['hlslcc_mtx4x4unity_ObjectToWorld[0]'],identity());gl.uniform4fv(u['hlslcc_mtx4x4unity_MatrixVP[0]'],track.vp);
      gl.uniform4fv(u._TrackFadeData,new Float32Array(track.fadeUniform()));gl.uniform4f(u._TrackBendData,1e8,1e8,1e8,1e8);gl.uniform2f(u._TrackBendDirection,0,0);
      gl.uniform4f(u._MainTex_ST,1,1,0,0);gl.uniform4fv(u._TintColor,fx.tint||[1,1,1,1]);gl.uniform1f(u._AdditiveScale,2);gl.uniform1i(u._MainTex,0);
      gl.activeTexture(gl.TEXTURE0);gl.bindTexture(gl.TEXTURE_2D,this.hazeTextures[fx.arrow?9:10]);
      if(a.in_COLOR0>=0){gl.disableVertexAttribArray(a.in_COLOR0);gl.vertexAttrib4f(a.in_COLOR0,1,1,1,alpha);}
    }else for(const slot of [0,1]){gl.activeTexture(gl.TEXTURE0+slot);gl.bindTexture(gl.TEXTURE_2D,this.textures.get(slot));}

    const settings=this.visuals.noteMeshes[name];if(settings){areas=settings.dontStretchAreas;widthScale=settings.widthScale;}
    const span=(front-back)*track.length,fixed=areas.reduce((sum,[a,b])=>sum+b-a,0),base=Math.min(defaultHeight*mesh.rangeX,span),stretch=(span-base*fixed)/Math.max(1e-6,1-fixed);
    const map=t=>{
      let pos=0,cursor=0;
      for(const [a,b] of areas){if(t<a)return pos+(t-cursor)*stretch;pos+=(a-cursor)*stretch;if(t<=b)return pos+(t-a)*base;pos+=(b-a)*base;cursor=b;}
      return pos+(t-cursor)*stretch;
    };
    for(let i=0;i<mesh.raw.vertices.length;i++){
      const v=mesh.raw.vertices[i],normal=mesh.raw.normals[i];
      // CacheMesh normalizes original width before applying element.widthScale.
      const zRange=mesh.rangeZ??(mesh.rangeZ=Math.max(...mesh.raw.vertices.map(v=>v[2]))-Math.min(...mesh.raw.vertices.map(v=>v[2]))),uniformScale=track.laneWidth*widthScale/zRange;
      let along=map((v[0]-mesh.minX)/mesh.rangeX),across=v[2]*uniformScale;
      if(angle){const a=along-span/2;along=span/2+a*Math.cos(angle)-across*Math.sin(angle);across=a*Math.sin(angle)+across*Math.cos(angle);}
      const p=track.point(front-along/track.length,lane,across+(fx.across||0),v[1]*uniformScale);
      mesh.positions.set([p.x,p.y,p.z],i*3);
      // The original mesh X runs from the head toward the back of the track.
      const nx=normal[2],ny=-normal[0]*p.dy+normal[1]*p.ny,nz=-normal[0]*p.dz+normal[1]*p.nz;
      mesh.normals.set([nx,ny,nz],i*3);
    }
    for(const [key,data] of [['position',mesh.positions],['normal',mesh.normals]]){gl.bindBuffer(gl.ARRAY_BUFFER,mesh[key]);gl.bufferData(gl.ARRAY_BUFFER,data,gl.DYNAMIC_DRAW);}
    for(const [attribute,property,size] of [['in_POSITION0','position',3],['in_NORMAL0','normal',3],['in_TEXCOORD0','uv',2]]) {
      const location=a[attribute];if(location===undefined||location<0)continue;gl.bindBuffer(gl.ARRAY_BUFFER,mesh[property]);gl.enableVertexAttribArray(location);gl.vertexAttribPointer(location,size,gl.FLOAT,false,0,0);
    }
    if(!haze){gl.uniform1f(this.u._SolidColorOverride,color?1:0);gl.uniform4fv(this.u._SolidColor,color||[1,1,1,alpha]);}
    gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER,mesh.index);gl.drawElements(gl.TRIANGLES,mesh.count,gl.UNSIGNED_SHORT,0);
    if(haze){gl.enable(gl.DEPTH_TEST);gl.depthMask(true);gl.colorMask(true,true,true,true);gl.blendFunc(gl.SRC_ALPHA,gl.ONE_MINUS_SRC_ALPHA);}
  }
}
