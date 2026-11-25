export const assetURL=url=>globalThis.TuneTownAssets?.resolve(url)||url;
export const identityMatrix=()=>new Float32Array([1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1]);
export async function loadProgram(gl,vertex,fragment){
  const source=await Promise.all([vertex,fragment].map(url=>fetch(url).then(r=>{if(!r.ok)throw new Error('Shader asset unavailable: '+url);return r.text();})));
  const program=gl.createProgram();
  for(const [i,type] of [[0,gl.VERTEX_SHADER],[1,gl.FRAGMENT_SHADER]]){const shader=gl.createShader(type);gl.shaderSource(shader,source[i].replaceAll('gl_FragData[0]','gl_FragColor'));gl.compileShader(shader);if(!gl.getShaderParameter(shader,gl.COMPILE_STATUS))throw new Error(gl.getShaderInfoLog(shader));gl.attachShader(program,shader);}
  gl.linkProgram(program);if(!gl.getProgramParameter(program,gl.LINK_STATUS))throw new Error(gl.getProgramInfoLog(program));return program;
}
export async function loadTextures(gl,definitions){
  const result=new Map();
  await Promise.all(Object.entries(definitions).map(async([key,definition])=>{const image=new Image();image.src=assetURL(definition.url);await image.decode();const texture=gl.createTexture();gl.activeTexture(gl.TEXTURE0);gl.bindTexture(gl.TEXTURE_2D,texture);gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL,true);gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,image);const wrap=value=>value===0?gl.REPEAT:value===2?gl.MIRRORED_REPEAT:gl.CLAMP_TO_EDGE,filter=definition.filterMode===0?gl.NEAREST:gl.LINEAR;for(const [p,v] of [[gl.TEXTURE_MIN_FILTER,filter],[gl.TEXTURE_MAG_FILTER,filter],[gl.TEXTURE_WRAP_S,wrap(definition.wrapU)],[gl.TEXTURE_WRAP_T,wrap(definition.wrapV)]])gl.texParameteri(gl.TEXTURE_2D,p,v);result.set(key,texture);}));return result;
}
export function uniformLocations(gl,program){const values=new Map();return name=>{if(!values.has(name))values.set(name,gl.getUniformLocation(program,name));return values.get(name);};}
export function uploadAttributes(gl,program,buffers,attributes){
  for(const [i,[name,size,data]] of attributes.entries()){const location=gl.getAttribLocation(program,name);if(location<0)continue;if(!buffers[i])buffers[i]=gl.createBuffer();gl.bindBuffer(gl.ARRAY_BUFFER,buffers[i]);gl.bufferData(gl.ARRAY_BUFFER,new Float32Array(data),gl.DYNAMIC_DRAW);gl.enableVertexAttribArray(location);gl.vertexAttribPointer(location,size,gl.FLOAT,false,0,0);}
}
