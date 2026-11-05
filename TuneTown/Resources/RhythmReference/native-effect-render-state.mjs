/** Material and queue state shared by the original background, music visualizer
 * and chart impacts. Source level3 has sorting layer/order zero on all 598
 * renderers and no SortingGroup; render queue must therefore span all families.
 */
export const effectMaterial=(command,fallback)=>command.material||command.sourceMaterial||fallback;

export function effectRenderQueue(material) {
  if(material?.renderQueue>=0)return material.renderQueue;
  const tag=material?.shaderTags?.QUEUE||'Geometry',match=/^(Background|Geometry|AlphaTest|Transparent|Overlay)\s*([+-]\s*\d+)?$/i.exec(tag);
  if(!match)return 2000;
  return {background:1000,geometry:2000,alphatest:2450,transparent:3000,overlay:4000}[match[1].toLowerCase()]+Number((match[2]||'0').replace(/\s/g,''));
}

// Orthographic GameCamera sorts transparent renderer bounds back to front.
// Both world-space device meshes and Logo-local commands use that same camera;
// projecting the actual bounds center puts their different matrices in one
// comparable depth space. Do not compare local transform Z across families.
export function effectCommandDepth(command,defaultVP) {
  const points=command.vertices;if(!points?.length)return 0;
  const min=[Infinity,Infinity,Infinity],max=[-Infinity,-Infinity,-Infinity];
  for(const p of points)for(let i=0;i<3;i++){min[i]=Math.min(min[i],p[i]||0);max[i]=Math.max(max[i],p[i]||0);}
  let center=min.map((v,i)=>(v+max[i])/2).concat(1);
  for(const matrix of [command.objectToWorld,command.vp||defaultVP])if(matrix)center=[0,1,2,3].map(r=>matrix[r]*center[0]+matrix[4+r]*center[1]+matrix[8+r]*center[2]+matrix[12+r]*center[3]);
  return center[3]!==0?center[2]/center[3]:center[2];
}

export function sortEffectCommands(commands,defaultVP,fallback) {
  return commands.map((command,index)=>({command,index,queue:effectRenderQueue(effectMaterial(command,fallback)),depth:effectCommandDepth(command,defaultVP)}))
    .sort((a,b)=>a.queue-b.queue||(a.queue>2500?b.depth-a.depth:a.depth-b.depth)||a.index-b.index).map(row=>row.command);
}

export function applyEffectRenderState(gl,command,material) {
  const state=command.renderState||material?.renderState,blend=command.blendState||material?.blendState;
  const values=[gl.ZERO,gl.ONE,gl.DST_COLOR,gl.SRC_COLOR,gl.ONE_MINUS_DST_COLOR,gl.SRC_ALPHA,gl.ONE_MINUS_SRC_COLOR,gl.DST_ALPHA,gl.ONE_MINUS_DST_ALPHA,gl.SRC_ALPHA_SATURATE,gl.ONE_MINUS_SRC_ALPHA];
  if(blend){
    gl.blendFuncSeparate(values[blend.srcBlend],values[blend.destBlend],values[blend.srcBlendAlpha],values[blend.destBlendAlpha]);
    const operations=[gl.FUNC_ADD,gl.FUNC_SUBTRACT,gl.FUNC_REVERSE_SUBTRACT];
    gl.blendEquationSeparate(operations[blend.blendOp??0],operations[blend.blendOpAlpha??0]);
  }else{
    gl.blendFunc(command.premultiplied?gl.ONE:gl.SRC_ALPHA,command.blend==='additive'?gl.ONE:gl.ONE_MINUS_SRC_ALPHA);
    gl.blendEquationSeparate(gl.FUNC_ADD,gl.FUNC_ADD);
  }
  const mask=blend?.colMask??15;gl.colorMask(!!(mask&8),!!(mask&4),!!(mask&2),!!(mask&1));
  if(state?.zTest){gl.enable(gl.DEPTH_TEST);gl.depthFunc([gl.ALWAYS,gl.NEVER,gl.LESS,gl.EQUAL,gl.LEQUAL,gl.GREATER,gl.NOTEQUAL,gl.GEQUAL,gl.ALWAYS][state.zTest]);}else gl.disable(gl.DEPTH_TEST);
  gl.depthMask(!!state?.zWrite);
  if(state?.culling){gl.enable(gl.CULL_FACE);gl.frontFace(gl.CW);gl.cullFace(state.culling===1?gl.FRONT:gl.BACK);}else gl.disable(gl.CULL_FACE);
}
