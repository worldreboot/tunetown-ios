// Bundled Kiona SDF glyphs and TextMeshPro GLSL, resources shader 702.
import {assetURL} from './webgl-assets.mjs';
export class OriginalTargetText {
  constructor(gl){this.gl=gl;}
  async load(){
    const gl=this.gl;
    this.font=await(await fetch('assets/visuals/perfect-text.json')).json();
    const [vs,fs]=await Promise.all(['vert','frag'].map(ext=>fetch('assets/visuals/shaders/text.'+ext).then(r=>r.text())));
    this.program=gl.createProgram();
    for(const [type,source] of [[gl.VERTEX_SHADER,vs],[gl.FRAGMENT_SHADER,fs.replace('gl_FragData[0]','gl_FragColor')]]){
      const shader=gl.createShader(type);gl.shaderSource(shader,source);gl.compileShader(shader);
      if(!gl.getShaderParameter(shader,gl.COMPILE_STATUS))throw new Error(gl.getShaderInfoLog(shader));
      gl.attachShader(this.program,shader);
    }
    gl.linkProgram(this.program);if(!gl.getProgramParameter(this.program,gl.LINK_STATUS))throw new Error(gl.getProgramInfoLog(this.program));
    gl.useProgram(this.program);
    this.u=name=>gl.getUniformLocation(this.program,name);
    for(const [name,value] of Object.entries(this.font.materialFloats))gl.uniform1f(this.u(name),value);
    for(const [name,value] of Object.entries(this.font.materialColors))gl.uniform4f(this.u(name),value.r,value.g,value.b,value.a);
    const identity=new Float32Array([1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1]);
    for(const matrix of ['unity_ObjectToWorld','unity_WorldToObject','_EnvMatrix'])gl.uniform4fv(this.u('hlslcc_mtx4x4'+matrix+'[0]'),identity);
    gl.uniform4f(this.u('_FaceTex_ST'),1,1,0,0);gl.uniform4f(this.u('_OutlineTex_ST'),1,1,0,0);
    gl.uniform1i(this.u('_MainTex'),7);gl.uniform1i(this.u('_FaceTex'),4);gl.uniform1i(this.u('_OutlineTex'),4);
    this.buffers=Array.from({length:5},()=>gl.createBuffer());
    const image=new Image();image.src=assetURL(this.font.atlas);await image.decode();
    gl.activeTexture(gl.TEXTURE7);gl.bindTexture(gl.TEXTURE_2D,gl.createTexture());gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL,true);
    gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,image);
    for(const [parameter,value] of [[gl.TEXTURE_MIN_FILTER,gl.LINEAR],[gl.TEXTURE_MAG_FILTER,gl.LINEAR],[gl.TEXTURE_WRAP_S,gl.CLAMP_TO_EDGE],[gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE]])gl.texParameteri(gl.TEXTURE_2D,parameter,value);
  }
  draw(track,color=[.6117647,.6117647,.6117647,1]){
    const gl=this.gl,font=this.font;gl.useProgram(this.program);
    gl.uniform4fv(this.u('hlslcc_mtx4x4unity_MatrixVP[0]'),track.vp);
    gl.uniform4fv(this.u('hlslcc_mtx4x4glstate_matrix_projection[0]'),track.vp);
    gl.uniform4f(this.u('_ScreenParams'),gl.canvas.width,gl.canvas.height,1+1/gl.canvas.width,1+1/gl.canvas.height);
    gl.uniform3f(this.u('_WorldSpaceCameraPos'),0,0,-10);
    const ppu=768/track.fullWidth,fontSize=font.fontSize*font.defaultPixelsPerUnit/ppu;
    // TMP's perspective text scale is one tenth of its point-based font size.
    const scale=fontSize/font.face.m_PointSize*.1,spacing=font.characterSpacing*fontSize*.001;
    const glyphs=Array.from(font.text,ch=>font.glyphs.find(g=>g.m_Index===font.characters.find(c=>c.m_Unicode===ch.codePointAt(0))?.m_GlyphIndex));
    const total=glyphs.reduce((n,g)=>n+g.m_Metrics.m_HorizontalAdvance*scale+spacing,0)-spacing;
    let cursor=-total/2;
    const positions=[],normals=[],uvs=[],colors=[],extras=[],anchor=track.sample(track.perfectProgress);
    const baseline=-(font.face.m_AscentLine+font.face.m_DescentLine)/2*scale,padding=font.padding;
    for(const glyph of glyphs){
      const m=glyph.m_Metrics,r=glyph.m_GlyphRect;
      const left=cursor+(m.m_HorizontalBearingX-padding)*scale,right=left+(m.m_Width+padding*2)*scale;
      const top=baseline+(m.m_HorizontalBearingY+padding)*scale,bottom=top-(m.m_Height+padding*2)*scale;
      for(const [x,y,u,v] of [[left,bottom,0,0],[right,bottom,1,0],[left,top,0,1],[left,top,0,1],[right,bottom,1,0],[right,top,1,1]]){
        positions.push(x,anchor.y-y*anchor.dy,anchor.z-y*anchor.dz);
        normals.push(0,anchor.ny,anchor.nz);colors.push(...color);
        uvs.push((r.m_X-padding+u*(r.m_Width+padding*2))/font.atlasSize[0],(r.m_Y-padding+v*(r.m_Height+padding*2))/font.atlasSize[1],0,scale);
        extras.push(0,0);
      }
      cursor+=m.m_HorizontalAdvance*scale+spacing;
    }
    for(const [i,name,size,data] of [[0,'in_POSITION0',3,positions],[1,'in_NORMAL0',3,normals],[2,'in_COLOR0',4,colors],[3,'in_TEXCOORD0',4,uvs],[4,'in_TEXCOORD1',2,extras]]){
      const location=gl.getAttribLocation(this.program,name);if(location<0)continue;
      gl.bindBuffer(gl.ARRAY_BUFFER,this.buffers[i]);gl.bufferData(gl.ARRAY_BUFFER,new Float32Array(data),gl.DYNAMIC_DRAW);gl.enableVertexAttribArray(location);gl.vertexAttribPointer(location,size,gl.FLOAT,false,0,0);
    }
    gl.blendFunc(gl.ONE,gl.ONE_MINUS_SRC_ALPHA);gl.drawArrays(gl.TRIANGLES,0,positions.length/3);gl.blendFunc(gl.SRC_ALPHA,gl.ONE_MINUS_SRC_ALPHA);
  }
}
