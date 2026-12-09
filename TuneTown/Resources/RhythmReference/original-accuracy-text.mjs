// Original Termina Heavy SDF atlas498, material127 and TextMeshPro shader702.
import {hudRectTransform} from './original-hud-vfx.mjs';
import {assetURL} from './webgl-assets.mjs';
const identity=()=>new Float32Array([1,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1]);
export function layoutAccuracyText(manifest,text,{fontSize=42,scale=1,bold=false,center='cap',color=[1,1,1,1],x=0,y=0,fontId='104594',characterSpacing=manifest.texts['106463'].m_characterSpacing,baselineOffset=0}={}){
 const font=manifest.fonts[fontId],face=font.m_FaceInfo,padding=font.m_AtlasPadding;
 const glyphScale=fontSize/face.m_PointSize*face.m_Scale*scale;
 const spacing=characterSpacing*fontSize*.01*scale;
 const glyphMap=new Map(font.m_GlyphTable.map(g=>[g.m_Index,g])),charMap=new Map(font.m_CharacterTable.map(c=>[c.m_Unicode,c.m_GlyphIndex]));
 const glyphs=Array.from(String(text),ch=>glyphMap.get(charMap.get(ch.codePointAt(0)))).filter(Boolean);
 const width=glyphs.reduce((sum,g)=>sum+g.m_Metrics.m_HorizontalAdvance*glyphScale+spacing,0)-(glyphs.length?spacing:0);
 const bounds=glyphs.reduce((b,g)=>[Math.min(b[0],g.m_Metrics.m_HorizontalBearingY-g.m_Metrics.m_Height),Math.max(b[1],g.m_Metrics.m_HorizontalBearingY)],[Infinity,-Infinity]);
 const baseline=(center==='geometry'&&glyphs.length?-(bounds[0]+bounds[1])*.5*glyphScale:-face.m_CapLine*.5*glyphScale)+baselineOffset;
 const positions=[],normals=[],uvs=[],colors=[],extras=[];let cursor=-width/2;
 for(const glyph of glyphs){
  const m=glyph.m_Metrics,r=glyph.m_GlyphRect;
  if(r.m_Width&&r.m_Height){
   const left=x+cursor+(m.m_HorizontalBearingX-padding)*glyphScale,right=left+(m.m_Width+padding*2)*glyphScale;
   const top=y+baseline+(m.m_HorizontalBearingY+padding)*glyphScale,bottom=top-(m.m_Height+padding*2)*glyphScale;
   for(const [px,py,u,v] of [[left,bottom,0,0],[right,bottom,1,0],[left,top,0,1],[left,top,0,1],[right,bottom,1,0],[right,top,1,1]]){
    positions.push(px,py,0);normals.push(0,0,-1);colors.push(...color);
    uvs.push((r.m_X-padding+u*(r.m_Width+padding*2))/font.m_AtlasWidth,(r.m_Y-padding+v*(r.m_Height+padding*2))/font.m_AtlasHeight,0,bold?-glyphScale:glyphScale);extras.push(0,0);
   }
  }
  cursor+=m.m_HorizontalAdvance*glyphScale+spacing;
 }
 return {positions,normals,uvs,colors,extras,width,glyphScale,baseline,glyphCount:glyphs.length};
}
const component=(node,type)=>node.components.find(c=>c.type===type)?.data;
const tintAlpha=(color,alpha)=>[...color.slice(0,3),(color[3]??1)*alpha];
function transformTextGeometry(geometry,matrix,scale){
 const p=geometry.positions;for(let i=0;i<p.length;i+=3){const x=p[i],y=p[i+1];p[i]=matrix[0]*x+matrix[2]*y+matrix[4];p[i+1]=matrix[1]*x+matrix[3]*y+matrix[5];}
 for(let i=3;i<geometry.uvs.length;i+=4)geometry.uvs[i]*=scale;
 return geometry;
}
/** AccuracyFeedbackText.Initialise enables a distinct BonusText
 * object. English LangConfig uses PERFECT plus <sup><size=140>+</size></sup>.
 * The HorizontalLayoutGroup centers the preferred-width main label; the bonus
 * remains a child anchored at its upper-right, outside that layout width. */
export function layoutFeedbackText(manifest,{text='',bonus=text==='PERFECT+',streakText='',color=[1,1,1,1],alpha=1,scale=1,streakAlpha=1,streakScale=1,streakColor=color,masterAlpha=1,y=0,characterSpacing}={}){
 const root=manifest.feedbackHierarchy,rootRect=component(root,'RectTransform'),mainNode=root.children.find(n=>component(n,'TextMeshProUGUI')),mainDef=component(mainNode,'TextMeshProUGUI');
 const owner={width:720,height:125.60000610351562,pivot:[.5,.5],transform:[1,0,0,1,0,y],scale:[1,1]};
 const rootBox=hudRectTransform(rootRect,owner,{scale:{x:scale,y:scale,z:1}}),result=[];
 if(text&&alpha*masterAlpha>0){
  const label=bonus?text.replace(/\+$/,''):text,size=mainDef.m_enableAutoSizing?mainDef.m_fontSizeMax:mainDef.m_fontSize;
  const main=layoutAccuracyText(manifest,label,{fontSize:size,color:tintAlpha(color,alpha*masterAlpha),characterSpacing:characterSpacing??mainDef.m_characterSpacing});
  // Native HorizontalLayoutGroup childControlWidth/Height, forceExpandHeight:
  // centered preferred width and the parent's full100reference-pixel height.
  const mainBox={width:main.width,height:rootBox.height,pivot:[.5,.5],transform:rootBox.transform,scale:rootBox.scale};
  result.push({role:'feedback',text:label,...transformTextGeometry(main,mainBox.transform,scale)});
  const plusNode=mainNode.children.find(n=>component(n,'TextMeshProUGUI'));
  if(bonus&&plusNode?.active){
   const def=component(plusNode,'TextMeshProUGUI'),rect=component(plusNode,'RectTransform'),font=manifest.fonts[String(def.m_fontAsset.m_PathID)],face=font.m_FaceInfo;
   const rich=def.m_text,sizeTag=rich.match(/<size=([\d.]+)>/),sup=rich.includes('<sup>'),fontSize=sizeTag?Number(sizeTag[1]):def.m_fontSize;
   // <sup> precedes <size>, so its baseline offset uses the serialized base
   // font size (1 here), while the absolute size tag controls the glyph scale.
   // Preserve that cached layout rather than treating the autosize ceiling as
   // the resolved size; full TMP iterative autosizing is not emulated here.
   const fontScale=sup?face.m_SuperscriptSize:1,baseSize=def.m_fontSize;
   const box=hudRectTransform(rect,mainBox),centerX=box.width*(.5-box.pivot[0]),centerY=box.height*(.5-box.pivot[1]);
   const baselineOffset=sup?face.m_SuperscriptOffset*baseSize/face.m_PointSize*face.m_Scale*fontScale:0;
   const plus=layoutAccuracyText(manifest,rich.replace(/<[^>]*>/g,''),{fontId:String(def.m_fontAsset.m_PathID),fontSize,scale:fontScale,characterSpacing:def.m_characterSpacing,color:tintAlpha(color,alpha*masterAlpha),x:centerX,y:centerY,baselineOffset});
   result.push({role:'bonus',text:'+',richText:rich,rect:box,...transformTextGeometry(plus,box.transform,scale)});
  }
 }
 if(streakText&&streakAlpha*masterAlpha>0){
  const def=manifest.texts['105873'],ancestors=manifest.textAncestors.streak,info=ancestors.find(n=>n.name==='Streak Info').transform;
  const infoBox=hudRectTransform(info,owner,{scale:{x:streakScale,y:streakScale,z:1}}),box=hudRectTransform(component(manifest.streakHierarchy,'RectTransform'),infoBox);
  const streak=layoutAccuracyText(manifest,streakText,{fontSize:def.m_fontSize,bold:!!(def.m_fontStyle&1),center:'geometry',characterSpacing:def.m_characterSpacing,color:tintAlpha(streakColor,streakAlpha*masterAlpha)});
  result.push({role:'streak',text:streakText,...transformTextGeometry(streak,box.transform,streakScale)});
 }
 return result;
}
export class OriginalAccuracyText {
 constructor(gl){this.gl=gl;}
 async load(gl=this.gl){
  this.gl=gl;if(!gl)throw new Error('OriginalAccuracyText requires a WebGL context.');
  this.manifest=await(await fetch('assets/visuals/hud-vfx/manifest.json')).json();
  const shader=this.manifest.fontShader,sources=await Promise.all([shader.vertex,shader.fragment].map(url=>fetch(url).then(r=>r.text())));
  this.program=gl.createProgram();
  for(let i=0;i<2;i++){
   const s=gl.createShader(i?gl.FRAGMENT_SHADER:gl.VERTEX_SHADER);gl.shaderSource(s,sources[i].replaceAll('gl_FragData[0]','gl_FragColor'));gl.compileShader(s);
   if(!gl.getShaderParameter(s,gl.COMPILE_STATUS))throw new Error(gl.getShaderInfoLog(s));gl.attachShader(this.program,s);
  }
  gl.linkProgram(this.program);if(!gl.getProgramParameter(this.program,gl.LINK_STATUS))throw new Error(gl.getProgramInfoLog(this.program));
  this.uniforms=new Map();this.u=name=>{if(!this.uniforms.has(name))this.uniforms.set(name,gl.getUniformLocation(this.program,name));return this.uniforms.get(name);};
  this.attributes=Object.fromEntries(['in_POSITION0','in_NORMAL0','in_COLOR0','in_TEXCOORD0','in_TEXCOORD1'].map(n=>[n,gl.getAttribLocation(this.program,n)]));
  this.buffers=Array.from({length:5},()=>gl.createBuffer());
  const image=new Image();image.src=assetURL(this.manifest.fontAtlas);await image.decode();
  this.atlas=gl.createTexture();gl.activeTexture(gl.TEXTURE0);gl.bindTexture(gl.TEXTURE_2D,this.atlas);gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL,true);gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,image);
  for(const [p,v] of [[gl.TEXTURE_MIN_FILTER,gl.LINEAR],[gl.TEXTURE_MAG_FILTER,gl.LINEAR],[gl.TEXTURE_WRAP_S,gl.CLAMP_TO_EDGE],[gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE]])gl.texParameteri(gl.TEXTURE_2D,p,v);
  this.white=gl.createTexture();gl.activeTexture(gl.TEXTURE1);gl.bindTexture(gl.TEXTURE_2D,this.white);gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,1,1,0,gl.RGBA,gl.UNSIGNED_BYTE,new Uint8Array([255,255,255,255]));
  gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR);gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MAG_FILTER,gl.LINEAR);
  this.ready=true;return this;
 }
 draw({width,height,yFraction=.7,...sample}){
  if(!this.ready)return;const gl=this.gl,m=this.manifest,referenceWidth=720,referenceHeight=height/width*referenceWidth;
  gl.useProgram(this.program);gl.disable(gl.DEPTH_TEST);gl.depthMask(false);gl.disable(gl.CULL_FACE);gl.enable(gl.BLEND);gl.colorMask(true,true,true,true);gl.blendFunc(gl.ONE,gl.ONE_MINUS_SRC_ALPHA);
  for(const [name,value] of Object.entries(m.fontMaterial.floats))gl.uniform1f(this.u(name),value);
  for(const [name,value] of Object.entries(m.fontMaterial.colors))gl.uniform4f(this.u(name),value.r,value.g,value.b,value.a);
  for(const name of ['hlslcc_mtx4x4unity_ObjectToWorld[0]','hlslcc_mtx4x4unity_WorldToObject[0]','hlslcc_mtx4x4_EnvMatrix[0]'])gl.uniform4fv(this.u(name),identity());
  const projection=new Float32Array([2/referenceWidth,0,0,0,0,2/referenceHeight,0,0,0,0,-1,0,0,0,0,1]);
  for(const name of ['hlslcc_mtx4x4unity_MatrixVP[0]','hlslcc_mtx4x4glstate_matrix_projection[0]'])gl.uniform4fv(this.u(name),projection);
  gl.uniform4f(this.u('_ScreenParams'),gl.canvas.width,gl.canvas.height,1+1/gl.canvas.width,1+1/gl.canvas.height);gl.uniform3f(this.u('_WorldSpaceCameraPos'),0,0,-10);
  gl.uniform4f(this.u('_FaceTex_ST'),1,1,0,0);gl.uniform4f(this.u('_OutlineTex_ST'),1,1,0,0);gl.uniform4f(this.u('_Time'),0,0,0,0);
  gl.uniform1i(this.u('_MainTex'),0);gl.uniform1i(this.u('_FaceTex'),1);gl.uniform1i(this.u('_OutlineTex'),1);
  gl.activeTexture(gl.TEXTURE0);gl.bindTexture(gl.TEXTURE_2D,this.atlas);gl.activeTexture(gl.TEXTURE1);gl.bindTexture(gl.TEXTURE_2D,this.white);
  const y=referenceHeight*(yFraction-.5);
  for(const data of layoutFeedbackText(m,{...sample,y})){
   for(const [i,name,size,source] of [[0,'in_POSITION0',3,data.positions],[1,'in_NORMAL0',3,data.normals],[2,'in_COLOR0',4,data.colors],[3,'in_TEXCOORD0',4,data.uvs],[4,'in_TEXCOORD1',2,data.extras]]){
    const location=this.attributes[name];if(location<0)continue;gl.bindBuffer(gl.ARRAY_BUFFER,this.buffers[i]);gl.bufferData(gl.ARRAY_BUFFER,new Float32Array(source),gl.DYNAMIC_DRAW);gl.enableVertexAttribArray(location);gl.vertexAttribPointer(location,size,gl.FLOAT,false,0,0);
   }
   gl.drawArrays(gl.TRIANGLES,0,data.positions.length/3);
  }
  gl.depthMask(true);gl.enable(gl.DEPTH_TEST);gl.blendFunc(gl.SRC_ALPHA,gl.ONE_MINUS_SRC_ALPHA);
 }
}
