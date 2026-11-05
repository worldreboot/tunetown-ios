import {loadProgram,loadTextures,uniformLocations,uploadAttributes,identityMatrix} from './webgl-assets.mjs';
import {sampleBestAnimation,sampleFeedbackShading} from './original-hud-vfx.mjs';

// UI/Additive must blend against the scene color, not a transparent HTML overlay.
// Source material43 writes RGB only, preserving the opaque Android backbuffer.
export function hudSpriteGeometry(image,{width,height,yFraction=.7,reference=true}={}){
  const referenceHeight=height/width*720;
  const positions=[],uvs=[],colors=[],pivot=image.pivot||[.5,.5];
  const scale=image.scale||[1,1],angle=image.rotation||0,c=Math.cos(angle),s=Math.sin(angle);
  for(const [u,v] of [[0,0],[1,0],[0,1],[0,1],[1,0],[1,1]]){
    let x=(u-pivot[0])*image.width,y=(v-pivot[1])*image.height;
    if(image.transform){const [a,b,c,d,tx,ty]=image.transform;[x,y]=[a*x+c*y+tx,b*x+d*y+ty];}
    else {[x,y]=[x*scale[0],y*scale[1]];[x,y]=[image.x+c*x-s*y,image.y+(reference?1:-1)*(s*x+c*y)];}
    if(reference){x-=360;y+=referenceHeight*(yFraction-.5)-50;}
    else {x=(x-width/2)*720/width;y=(height/2-y)*720/width;}
    positions.push(x,y,0);uvs.push(u,v);colors.push(...(image.color||[1,1,1,1]));
  }
  return {positions,uvs,colors};
}

export class OriginalHUDRenderer{
  constructor(gl){this.gl=gl;this.buffers=[];this.programs=new Map();}
  async load(manifest,checkpoint){
    this.manifest=manifest;const gl=this.gl;
    const textures={};for(const sprite of [...Object.values(manifest.sprites),...(checkpoint?.sprites||[])])textures[sprite.url]=sprite;
    this.textures=await loadTextures(gl,textures);
    for(const [role,source] of Object.entries(manifest.spriteShaders)){
      const shader=source.variants.find(s=>!s.clipRect&&s.alphaClip===source.alphaClip)||source.variants.find(s=>!s.clipRect);
      const program=await loadProgram(gl,shader.vertex,shader.fragment);this.programs.set(role,{program,u:uniformLocations(gl,program),source});
    }
  }
  drawImages(images,{width,height,yFraction,alpha=1,tint=[1,1,1,1],reference=true}={}){
    if(alpha<=0)return;const gl=this.gl,rh=height/width*720;
    const projection=new Float32Array([2/720,0,0,0,0,2/rh,0,0,0,0,-1,0,0,0,0,1]);
    gl.disable(gl.DEPTH_TEST);gl.depthMask(false);gl.disable(gl.CULL_FACE);gl.enable(gl.BLEND);
    for(const image of images){
      const role=image.blend==='lighter'?'additive':'normal',{program,u,source}=this.programs.get(role);
      const url=image.url||this.manifest.sprites[image.sprite]?.url,texture=this.textures.get(url);if(!texture)continue;
      const geometry=hudSpriteGeometry(image,{width,height,yFraction,reference});
      gl.useProgram(program);gl.uniform4fv(u('hlslcc_mtx4x4unity_ObjectToWorld[0]'),identityMatrix());gl.uniform4fv(u('hlslcc_mtx4x4unity_MatrixVP[0]'),projection);
      gl.uniform4fv(u('_Color'),[tint[0],tint[1],tint[2],(tint[3]??1)*alpha]);gl.uniform4f(u('_TextureSampleAdd'),0,0,0,0);
      gl.activeTexture(gl.TEXTURE0);gl.bindTexture(gl.TEXTURE_2D,texture);gl.uniform1i(u('_MainTex'),0);
      uploadAttributes(gl,program,this.buffers,[['in_POSITION0',3,geometry.positions],['in_COLOR0',4,geometry.colors],['in_TEXCOORD0',2,geometry.uvs]]);
      const factors=[gl.ZERO,gl.ONE,gl.DST_COLOR,gl.SRC_COLOR,gl.ONE_MINUS_DST_COLOR,gl.SRC_ALPHA,gl.ONE_MINUS_SRC_COLOR,gl.DST_ALPHA,gl.ONE_MINUS_DST_ALPHA,gl.SRC_ALPHA_SATURATE,gl.ONE_MINUS_SRC_ALPHA],b=source.blend;
      gl.blendFuncSeparate(factors[b.srcBlend],factors[b.destBlend],factors[b.srcBlendAlpha],factors[b.destBlendAlpha]);
      const mask=source.colorMask;gl.colorMask(!!(mask&8),!!(mask&4),!!(mask&2),!!(mask&1));gl.drawArrays(gl.TRIANGLES,0,6);
    }
    gl.colorMask(true,true,true,true);gl.depthMask(true);gl.enable(gl.DEPTH_TEST);gl.blendFunc(gl.SRC_ALPHA,gl.ONE_MINUS_SRC_ALPHA);
  }
  drawShading(sample,viewport){
    const frame=sampleFeedbackShading(this.manifest,sample);if(frame.visible)this.drawImages(frame.images,{...viewport,alpha:frame.alpha});
  }
  drawPulse(sample,viewport){
    const frame=sampleBestAnimation(this.manifest,sample.bestAge);if(frame.visible)this.drawImages(frame.images,{...viewport,alpha:frame.alpha*(sample.masterAlpha??1),tint:sample.graphicsColor??sample.color});
  }
  drawCheckpoint(images,viewport){this.drawImages(images, {...viewport,reference:false});}
}
