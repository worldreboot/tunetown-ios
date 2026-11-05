// Original scene GLSL and meshes, projected by the injected orthographic
// GameCamera independently of the perspective rhythm-track camera.
import {OriginalEffects} from './original-effects.mjs';
import {OriginalVisualizer} from './original-visualizer.mjs';
import {NativeDeviceVFX} from './native-device-vfx.mjs';
import {loadProgram,loadTextures,uniformLocations,uploadAttributes,identityMatrix} from './webgl-assets.mjs';
import {effectMaterial,sortEffectCommands,applyEffectRenderState} from './native-effect-render-state.mjs';

export function visualizerProjection(width,height,rules,speakerSize){
  const s=height*rules.hudCircleHeightFraction/speakerSize[1],center=2*rules.hudCircleCenterYFraction-1;
  // GameCamera135997 injects orthographic Camera40608 (size5,Z=-10).
  // RhythmGameCamera40607 is the separate perspective camera for the track.
  const near=.10000000149011612,far=2000;
  return new Float32Array([2*s/width,0,0,0,0,2*s/height,0,0,0,0,2/(far-near),0,0,center,(20-far-near)/(far-near),1]);
}
export class OriginalEffectsRenderer{
  constructor(gl){this.gl=gl;this.effects=new OriginalEffects();this.visualizer=new OriginalVisualizer();this.deviceVFX=new NativeDeviceVFX();this.programs=new Map();this.buffers=[];this.dynamicTextures=new Map();}
  async load(){
    await Promise.all([this.effects.load(),this.visualizer.load(),this.deviceVFX.load()]);
    const scenes=[this.effects.scene,this.visualizer.scene,this.deviceVFX.scene];
    const textures={};
    for(const scene of scenes){for(const [key,d] of Object.entries({...scene.textures,...scene.sprites})){textures[key]=d;textures[d.url]=d;}}
    this.textures=await loadTextures(this.gl,textures);
    for(const scene of scenes)for(const material of Object.values(scene.materials||{})){
      const source=material.shaderSource;if(!source)continue;
      const key=source.vertex;
      if(!this.programs.has(key)){const program=await loadProgram(this.gl,source.vertex,source.fragment),types=new Map();for(let i=0;i<this.gl.getProgramParameter(program,this.gl.ACTIVE_UNIFORMS);i++){const a=this.gl.getActiveUniform(program,i);types.set(a.name.replace(/\[0\]$/,''),a.type);}this.programs.set(key,{program,u:uniformLocations(this.gl,program),types});}
    }
    this.spriteMaterial=Object.values(this.effects.scene.materials)[0];
    const gl=this.gl;this.white=gl.createTexture();gl.bindTexture(gl.TEXTURE_2D,this.white);gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,1,1,0,gl.RGBA,gl.UNSIGNED_BYTE,new Uint8Array([255,255,255,255]));
    this.ready=true;
  }
  draw(time,chart,rules,engine,width,height){
    if(!this.ready)return;
    if(this.engine!==engine){this.engine=engine;this.animationEpoch=performance.now();}
    const animationTime=engine.animationTime??(performance.now()-this.animationEpoch)/1000;
    const gl=this.gl,vp=visualizerProjection(width,height,rules,this.effects.scene.speakerSize);
    const profile=engine.deviceFeatures||{},commands=[...this.deviceVFX.commands(time,{width,height,chart,rules,engine,profile,deluxe:chart.deluxe,animationTime}),...this.visualizer.commands(time,{chart,rules,streakEvents:engine.streakEvents,eq:engine.visualizerEQ,deluxe:chart.deluxe,animationTime,equalizersActive:profile.gameHudEqualizers!==false}),...(profile.whizzbangsEnabled===false?[]:this.effects.commands(time,chart,rules,engine))];
    gl.disable(gl.DEPTH_TEST);gl.depthMask(false);gl.disable(gl.CULL_FACE);gl.enable(gl.BLEND);gl.colorMask(true,true,true,true);
    for(const cmd of sortEffectCommands(commands,vp,this.spriteMaterial)){
      const material=effectMaterial(cmd,this.spriteMaterial),source=material.shaderSource||cmd.customShader,entry=this.programs.get(source?.vertex);if(!entry||!cmd.vertices?.length)continue;
      const {program,u,types}=entry;gl.useProgram(program);
      gl.uniform4fv(u('hlslcc_mtx4x4unity_ObjectToWorld[0]'),cmd.objectToWorld||identityMatrix());gl.uniform4fv(u('hlslcc_mtx4x4unity_WorldToObject[0]'),cmd.worldToObject||identityMatrix());gl.uniform4fv(u('hlslcc_mtx4x4unity_MatrixVP[0]'),cmd.vp||vp);gl.uniform3fv(u('_WorldSpaceCameraPos'),cmd.cameraPos||[0,0,-10]);
      gl.uniform4f(u('_Time'),time/20,time,time*2,time*3);
      const set=(name,value)=>{if(!types.has(name))return;const type=types.get(name),v=Array.isArray(value)?value:value&&typeof value==='object'?['r','g','b','a'].map(k=>value[k]):value,n=type===gl.FLOAT_VEC2?2:type===gl.FLOAT_VEC3?3:type===gl.FLOAT_VEC4?4:1;if(n>1)gl['uniform'+n+'fv'](u(name),v.slice(0,n));else if(type===gl.BOOL||type===gl.INT)gl.uniform1i(u(name),v);else gl.uniform1f(u(name),v);};
      // SpriteRenderer tint/reflections are already in command vertex data.
      // The built-in shader still multiplies these per-renderer uniforms;
      // initialize them before applying the original material properties.
      if(material.shader==='Sprites/Default'){set('_Flip',[1,1]);set('_RendererColor',[1,1,1,1]);set('_Color',[1,1,1,1]);}
      for(const [name,value] of Object.entries(material.floats||{}))set(name,value);
      for(const [name,value] of Object.entries({...material.colors,...cmd.uniforms})){
        set(name,value);
      }
      let slot=0;
      if(cmd.textureDefinition&&!this.dynamicTextures.has(cmd.textureDefinition.key)){const d=cmd.textureDefinition,texture=gl.createTexture();gl.activeTexture(gl.TEXTURE0);gl.bindTexture(gl.TEXTURE_2D,texture);gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,d.width,d.height,0,gl.RGBA,gl.UNSIGNED_BYTE,d.data);for(const [p,v] of [[gl.TEXTURE_MIN_FILTER,gl.LINEAR],[gl.TEXTURE_MAG_FILTER,gl.LINEAR],[gl.TEXTURE_WRAP_S,gl.CLAMP_TO_EDGE],[gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE]])gl.texParameteri(gl.TEXTURE_2D,p,v);this.dynamicTextures.set(d.key,texture);}
      const bindings={...material.textures,...cmd.textureBindings};if(!Object.keys(bindings).length)bindings._MainTex={texture:cmd.url};
      for(const [name,binding] of Object.entries(bindings)){
        gl.activeTexture(gl.TEXTURE0+slot);gl.bindTexture(gl.TEXTURE_2D,this.dynamicTextures.get(binding.texture)||this.textures.get(binding.texture)||this.textures.get(cmd.url)||this.white);gl.uniform1i(u(name),slot++);
        gl.uniform4fv(u(name+'_ST'),[...(binding.scale||[1,1]),...(binding.offset||[0,0])]);
      }
      if(!cmd.colors)cmd.colors=cmd.vertices.map(()=>[1,1,1,1]);
      const indices=cmd.indices||cmd.vertices.map((_,i)=>i),expand=data=>indices.flatMap(i=>data[i]);
      const attributes=[['in_POSITION0',3,expand(cmd.vertices)],['in_TEXCOORD0',2,expand(cmd.uv)],['in_COLOR0',4,expand(cmd.colors)]];for(const [name,data] of [['in_TEXCOORD1',cmd.uv1],['in_TEXCOORD2',cmd.uv2],['in_NORMAL0',cmd.normals]])if(data?.length)attributes.push([name,data[0].length,expand(data)]);uploadAttributes(gl,program,this.buffers,attributes);
      applyEffectRenderState(gl,cmd,material);
      gl.drawArrays(gl.TRIANGLES,0,indices.length);
    }
    gl.colorMask(true,true,true,true);gl.depthMask(true);gl.clear(gl.DEPTH_BUFFER_BIT);gl.depthFunc(gl.LEQUAL);gl.blendFunc(gl.SRC_ALPHA,gl.ONE_MINUS_SRC_ALPHA);gl.disable(gl.CULL_FACE);gl.frontFace(gl.CCW);gl.enable(gl.DEPTH_TEST);
  }
}
