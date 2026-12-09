import {buildSwitchPath,sampleSwitchPath,isSwitchHold} from './native-switch.mjs';
import {buildSwitchBasicGeometry} from './native-switch-basic.mjs';
import {buildSwitchGPUGeometry} from './native-switch-gpu.mjs';
import {classifySwitchOverlaps,switchMaterialForRole} from './native-switch-overlap.mjs';
import {nativeSwitchTransform,nativeTrackShaderUniforms,nativeTrackSpeeds} from './native-track-transform.mjs';
import {nativeSwitchVisualUniforms} from './native-switch-visual-uniforms.mjs';
import {stepValue} from './native-engine.mjs';
import {loadProgram,loadTextures,uniformLocations,uploadAttributes} from './webgl-assets.mjs';

// These are Unity's serialized BlendMode / CompareFunction values, not GL enums.
function applySourceState(gl,state){
  const factors=[gl.ZERO,gl.ONE,gl.DST_COLOR,gl.SRC_COLOR,gl.ONE_MINUS_DST_COLOR,gl.SRC_ALPHA,gl.ONE_MINUS_SRC_COLOR,gl.DST_ALPHA,gl.ONE_MINUS_DST_ALPHA,gl.SRC_ALPHA_SATURATE,gl.ONE_MINUS_SRC_ALPHA];
  const compare=[null,gl.NEVER,gl.LESS,gl.EQUAL,gl.LEQUAL,gl.GREATER,gl.NOTEQUAL,gl.GEQUAL,gl.ALWAYS],b=state.blend;
  gl.enable(gl.BLEND);gl.blendEquation(gl.FUNC_ADD);gl.blendFuncSeparate(factors[b.srcBlend],factors[b.destBlend],factors[b.srcBlendAlpha],factors[b.destBlendAlpha]);
  gl.colorMask(!!(b.colMask&8),!!(b.colMask&4),!!(b.colMask&2),!!(b.colMask&1));
  if(state.zTest){gl.enable(gl.DEPTH_TEST);gl.depthFunc(compare[state.zTest]);}else gl.disable(gl.DEPTH_TEST);
  gl.depthMask(!!state.zWrite);
  // The source top faces retain clockwise winding through this VP adapter.
  gl.frontFace(gl.CW);
  if(state.culling){gl.enable(gl.CULL_FACE);gl.cullFace(state.culling===2?gl.BACK:gl.FRONT);}else gl.disable(gl.CULL_FACE);
}

export class OriginalSwitchRenderer {
  constructor(gl){this.gl=gl;this.programs=new Map();this.buffers=[];this.index=gl.createBuffer();this.consumed=new Map();}
  async load(){
    const gl=this.gl;this.manifest=await(await fetch('assets/visuals/switch/manifest.json')).json();
    this.capabilities={fragmentDepth:!!gl.getExtension('EXT_frag_depth'),maxVertexUniformVectors:gl.getParameter(gl.MAX_VERTEX_UNIFORM_VECTORS),gpu:false};
    const compile=async id=>{const s=this.manifest.shaders[id];const program=await loadProgram(gl,s.webglVertex||s.vertex,s.webglFragment||s.fragment);this.programs.set(id,{program,u:uniformLocations(gl,program)});};
    for(const id of ['690','716',...(this.capabilities.fragmentDepth?['709']:[])])await compile(id);
    // The original program declares256 vectors in addition to its matrices.
    // Retain the shipped basic family on hardware without that uniform budget.
    if(this.capabilities.maxVertexUniformVectors>256){
      try{for(const id of ['704','710',...(this.capabilities.fragmentDepth?['719']:[])])await compile(id);this.capabilities.gpu=true;}
      catch(error){this.capabilities.gpuError=String(error.message);}
    }
    this.textures=await loadTextures(gl,this.manifest.textures);
  }
  prepare(notes,track,chart,speed,engine,layout){
    this.engine=engine;this.layout=layout;
    if(this.notes===notes&&this.track===track&&this.speed===speed)return;
    if(this.notes!==notes)this.consumed.clear();this.notes=notes;this.track=track;this.speed=speed;
    this.overlap=classifySwitchOverlaps(notes,{bpm:chart.bpm});
    for(const note of notes)if(isSwitchHold(note)){
      const {worldSpeed}=nativeTrackSpeeds(track,stepValue(chart.travelModifiers,note.beat),speed);
      const path=buildSwitchPath(note,{worldSpeed,laneWidth:track.laneWidth,tileWidth:track.laneWidth*this.manifest.nativeRules.tileWidthLaneFraction});
      if(engine)engine.setSwitchPath(note.id,path);else note.switchPath=path;
    }
  }
  draw(notes,track,time,chart,speed,rules,palette,extraPasses=[]){
    const gl=this.gl,basic=this.engine?.deviceFeatures.basicSwitchHolds!==false||!this.capabilities.gpu,commands=[...extraPasses];
    const globals=nativeTrackShaderUniforms(track);
    for(const note of notes){
      if(!note.switchPath)continue;
      const finished=note.state==='hit',age=time-note.completedAt;if(finished&&(age<0||age>=rules.hitFeedback.fadeOutTime))continue;
      const modifier=stepValue(chart.travelModifiers,note.beat),holding=note.state==='holding'&&(this.engine.autoplay||note.touching);
      if(holding)this.consumed.set(note.id,Math.max(this.consumed.get(note.id)??note.time,Math.min(time,note.end)));
      const consumedTime=this.consumed.get(note.id),visualTime=finished?note.completedAt:time;
      const hitAnimation=note.startResult!==undefined&&this.engine.debugTileHitAnimation!==false;
      const overlap=this.overlap.byId.get(note.id),overlaps=overlap?.overlaps&&this.capabilities.fragmentDepth;
      const start=this.layout?.get(note.id)?.start;
      const startBufferDuration=start===undefined?track.laneWidth*track.config.interactionVisualAreaHeightToWidthRatio/(2*note.switchPath.worldSpeed):note.time-start;
      const options={note,track,time:visualTime,speed,modifier,travelSeconds:speed*modifier,holding,touchTime:time,consumedTime,startBufferDuration,checkpoint:note.checkpoint!==undefined,deluxe:chart.training||chart.deluxe,haze:note.checkpoint===undefined&&this.engine.debugTileVfx!==false&&!hitAnimation,overlaps};
      const visualUniforms=nativeSwitchVisualUniforms({note,startBufferDuration,consumedTime,holding,mainAlpha:finished?1-(age/rules.hitFeedback.fadeOutTime)**2:1});
      const batches=(basic?buildSwitchBasicGeometry:buildSwitchGPUGeometry)(this.manifest,note.switchPath,sampleSwitchPath,options);
      const pose=nativeSwitchTransform(track,{startTime:note.time,endTime:note.end,lane:note.lane,normalizedSpeed:nativeTrackSpeeds(track,modifier,speed).normalizedSpeed},time);
      for(const batch of batches){
        const selection=switchMaterialForRole(batch.role,{basic,overlaps}),material=this.manifest.materials[selection.material],entry=this.programs.get(material.shader);
        if(!entry||!batch.indices.length)continue;
        const inner=selection.nativeEnum===22,haze=selection.nativeEnum===23;
        const queue=inner?this.manifest.renderQueues.inner:haze?this.manifest.renderQueues.haze:overlaps?this.manifest.renderQueues.overlap:this.manifest.renderQueues.body;
        commands.push({batch,material,entry,pose,hitAnimation,fadeEndTime:visualUniforms.fadeEndTime,depthOffset:overlap?.depthOffset??0,fade:inner?visualUniforms.innerAlpha:haze?visualUniforms.hazeAlpha:visualUniforms.bodyAlpha,inner,queue});
      }
    }
    // Native queues order all bodies before all inner strips/haze, including
    // simultaneous interactions. Per-note batching breaks overlap occlusion.
    commands.sort((a,b)=>a.queue-b.queue);
    for(const command of commands){
      if(command.draw){command.draw();continue;}
      const {batch,material,entry,pose,hitAnimation,fadeEndTime,depthOffset,fade,inner}=command;
      const {program,u}=entry;gl.useProgram(program);
      gl.uniform4fv(u('hlslcc_mtx4x4unity_ObjectToWorld[0]'),pose.objectToWorld);gl.uniform4fv(u('hlslcc_mtx4x4unity_WorldToObject[0]'),pose.worldToObject);
      gl.uniform4fv(u('hlslcc_mtx4x4unity_MatrixVP[0]'),track.vp);gl.uniform4fv(u('hlslcc_mtx4x4unity_MatrixV[0]'),track.view);
      for(const [key,value] of Object.entries(material.floats))if(key!=='_VectorsPerSegment')gl.uniform1f(u(key),value);
      for(const [key,c] of Object.entries(material.colors))gl.uniform4f(u(key),c.r,c.g,c.b,c.a);
      gl.uniform4fv(u('_TrackBendData'),globals.bendData);gl.uniform2fv(u('_TrackBendDirection'),globals.bendDirection);
      if(!basic){gl.uniform4fv(u('_Vectors[0]'),batch.vectors);gl.uniform1i(u('_VectorsPerSegment'),3);}
      gl.uniform4fv(u('_TrackFadeData'),globals.fadeData);
      gl.uniform1f(u('_DepthValueOffset'),depthOffset);gl.uniform1f(u('_InteractionAlpha'),fade);
      gl.uniform1f(u('_FadeEndTime'),fadeEndTime);gl.uniform1f(u('_FadeDuration'),material.floats._FadeDuration??this.manifest.shaders[material.shader].floatDefaults._FadeDuration??0);
      const channel=hitAnimation&&inner?0:1;
      gl.uniform1f(u('_SolidColorOverride'),hitAnimation?1:0);gl.uniform4f(u('_SolidColor'),channel,channel,channel,1);gl.uniform4fv(u('_TintColor'),new Float32Array(palette.glow));
      let slot=0;for(const [name,definition] of Object.entries(material.textures)){
        gl.uniform4f(u(name+'_ST'),definition.scale.x,definition.scale.y,definition.offset.x,definition.offset.y);
        gl.activeTexture(gl.TEXTURE0+slot);gl.bindTexture(gl.TEXTURE_2D,this.textures.get(definition.texture));gl.uniform1i(u(name),slot++);
      }
      const attributes=[['in_POSITION0',3,batch.vertices],['in_NORMAL0',3,batch.normals],['in_TEXCOORD0',2,batch.uv],['in_TEXCOORD1',2,batch.uv2],['in_TANGENT0',3,batch.tangents]];
      if(!basic)attributes.push(['in_TEXCOORD2',2,batch.uv3]);
      uploadAttributes(gl,program,this.buffers,attributes);
      gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER,this.index);gl.bufferData(gl.ELEMENT_ARRAY_BUFFER,new Uint16Array(batch.indices),gl.DYNAMIC_DRAW);
      applySourceState(gl,this.manifest.shaders[material.shader].renderState);
      gl.drawElements(gl.TRIANGLES,batch.indices.length,gl.UNSIGNED_SHORT,0);
    }
    this.lastFrame={mode:basic?'basic':'gpu',overlapPairs:this.overlap.pairs.length,depthDraws:commands.filter(c=>c.material&&this.manifest.shaders[c.material.shader].renderState.zWrite).length,draws:commands.length,fragmentDepth:this.capabilities.fragmentDepth};
    gl.colorMask(true,true,true,true);gl.blendFunc(gl.SRC_ALPHA,gl.ONE_MINUS_SRC_ALPHA);gl.depthMask(true);gl.depthFunc(gl.LEQUAL);gl.enable(gl.DEPTH_TEST);gl.frontFace(gl.CCW);gl.disable(gl.CULL_FACE);
  }
}
