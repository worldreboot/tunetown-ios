import {compose,multiply} from './original-effects.mjs';
import {clamp} from './native-track.mjs';
import {backgroundBlend} from './native-background.mjs';

const identity=()=>compose([0,0,0],[0,0,0,1],[1,1,1]);
const rgba=v=>Array.isArray(v)?v:[...(v||'#FFFFFF').replace('#','').match(/../g).map(c=>parseInt(c,16)/255),1].slice(0,4);
const byte=v=>Math.round(clamp(v)*255);
const component=(n,name)=>n.components.find(c=>c.class===name)?.data;

/** Native feature selection: SceneBG.get_LiquidBgSupported and
 * OnVisualIntensityAlphaChanged. No browser hardware heuristics.
 */
export function backgroundDeviceState(alpha,{deluxe=false,profile={}}={}) {
  const waves=profile.gameLowPolyWaves??profile.GameLowPolyWaves??true;
  const liquid=deluxe&&(profile.liquidGradient??profile.LiquidGradient??true);
  return {defaultGradient:alpha>0,defaultAlpha:alpha,lowPolyWaves:waves&&(!deluxe||alpha>0),
    liquidGradient:alpha<1&&liquid,songGradient:alpha<1&&!liquid,songAlpha:1-alpha,liquidSupported:liquid};
}

export function gradientAt(gradient,time) {
  function value(keys,read,fallback){
    if(!keys?.length)return fallback;
    const b=keys.find(k=>k.time>=time)||keys.at(-1),i=keys.indexOf(b),a=keys[Math.max(0,i-1)],p=a===b?0:clamp((time-a.time)/(b.time-a.time));
    const av=read(a),bv=read(b);return Array.isArray(av)?av.map((v,i)=>v+(bv[i]-v)*p):av+(bv-av)*p;
  }
  return [...value(gradient.colors,k=>rgba(k.color).slice(0,3),[1,1,1]),value(gradient.alphas,k=>k.alpha,1)];
}

// Native liquid Setup creates RGBA32 Texture2D(32,1), evaluates i/31,
// then sets Clamp/Bilinear. Returned data uses WebGL bottom-left texture order.
export function gradientTexture(gradient,key='device-vfx-gradient') {
  return {key,width:32,height:1,data:Uint8Array.from(Array.from({length:32},(_,i)=>gradientAt(gradient,i/31).map(byte)).flat()),
    filterMode:1,wrapU:1,wrapV:1};
}

/** GradientCore.PopuplateRadialMesh / RefreshGradientKeys.
 * Five horizontal perimeter segments; vertical count trunc(height/width*5).
 * Each ray is split at the combined gradient key radii and clipped to the
 * rectangular perimeter. Unequal ray lengths retain the native triangulation.
 */
export function radialGradientMesh(width,height,center,gradient,horizontalSegments=5) {
  const vertices=[],uv=[],colors=[],indices=[],w=width/2,h=height/2;
  const cx=width*center[0]-w,cy=height*center[1]-h,radius=Math.hypot(Math.max(width*center[0],width*(1-center[0])),Math.max(height*center[1],height*(1-center[1])));
  const times=[...new Set([...gradient.colors.map(k=>k.time),...gradient.alphas.map(k=>k.time)])].sort((a,b)=>a-b);
  const add=(x,y,color)=>{const i=vertices.length;vertices.push([x,y,0]);uv.push([clamp((x+w)/width),clamp((y+h)/height)]);colors.push(color.map(v=>byte(v)/255));return i;};
  add(cx,cy,gradientAt(gradient,times[0]??0));
  const perimeter=[[-w,h]],nx=horizontalSegments,ny=Math.trunc(height/width*nx);
  for(let i=1;i<=nx;i++)perimeter.push([width*i/nx-w,h]);
  for(let i=1;i<=ny;i++)perimeter.push([w,height-height*i/ny-h]);
  for(let i=1;i<=nx;i++)perimeter.push([width-width*i/nx-w,-h]);
  for(let i=1;i<ny;i++)perimeter.push([-w,height*i/ny-h]);
  const spokes=perimeter.map(([x,y])=>{
    const dx=x-cx,dy=y-cy,distance=Math.hypot(dx,dy),result=[];
    for(let j=1;j<times.length;j++){
      if(distance<=radius*times[j]){result.push(add(x,y,gradientAt(gradient,radius>0?distance/radius:0)));break;}
      const p=radius*times[j]/distance;result.push(add(cx+dx*p,cy+dy*p,gradientAt(gradient,times[j])));
    }
    return result;
  });
  for(let ray=0;ray<spokes.length;ray++){
    const previous=spokes[ray],current=spokes[(ray+1)%spokes.length];
    if(!previous.length||!current.length)continue;
    for(let i=0;i<Math.max(previous.length,current.length);i++){
      const p=Math.min(i,previous.length-1),c=Math.min(i,current.length-1);
      if(i===0)indices.push(0,previous[p],current[c]);
      else if(previous.length<=i)indices.push(current[i],current[i-1],previous[p]);
      else {indices.push(previous[i-1],previous[i],current[c]);if(i<current.length)indices.push(current[i],current[i-1],previous[p-1]);}
    }
  }
  return {vertices,uv,colors,indices};
}

export function inverseAffine(m) {
  const a=m[0],b=m[4],c=m[8],d=m[1],e=m[5],f=m[9],g=m[2],h=m[6],i=m[10],det=a*(e*i-f*h)-b*(d*i-f*g)+c*(d*h-e*g);
  const r=[(e*i-f*h)/det,(f*g-d*i)/det,(d*h-e*g)/det,0,(c*h-b*i)/det,(a*i-c*g)/det,(b*g-a*h)/det,0,(b*f-c*e)/det,(c*d-a*f)/det,(a*e-b*d)/det,0,0,0,0,1];
  for(let j=0;j<3;j++)r[12+j]=-(r[j]*m[12]+r[4+j]*m[13]+r[8+j]*m[14]);return r;
}

export function deviceCamera(camera,width,height) {
  let world=identity();for(const t of [...camera.transformChain].reverse())world=multiply(world,compose(t.position,t.rotation,t.scale));
  const aspect=width/height,n=camera.near,f=camera.far;
  let projection;
  if(camera.orthographic){const y=camera.orthographicSize;projection=[1/(y*aspect),0,0,0,0,1/y,0,0,0,0,2/(f-n),0,0,0,-(f+n)/(f-n),1];}
  else {const q=1/Math.tan(camera.fieldOfView*Math.PI/360);projection=[q/aspect,0,0,0,0,q,0,0,0,0,(f+n)/(f-n),1,0,0,-2*f*n/(f-n),0];}
  return {vp:multiply(projection,inverseAffine(world)),cameraPos:[world[12],world[13],world[14]],world};
}

const queue=m=>m.renderQueue>=0?m.renderQueue:(m.shaderTags.QUEUE==='Transparent'?3000:2000);
const whiteGradient={colors:[{time:0,color:'#FFFFFF'},{time:1,color:'#FFFFFF'}],alphas:[{time:0,alpha:0},{time:1,alpha:0}]};

export class NativeDeviceVFX {
  constructor(scene){if(scene)this.initialize(scene);}
  initialize(scene){this.scene=scene;this.ready=true;this.meshCache=new Map();return this;}
  async load(){return this.initialize(await(await fetch('assets/visuals/device-vfx/scene.json')).json());}
  commands(time,{width,height,chart,rules,engine,profile={},deluxe=false,animationTime=time,alpha,useDeluxeGoldSkin,camera:cameraOverride}={}) {
    if(!this.ready)return [];
    const scene=this.scene,camera=cameraOverride||scene.camera,cam=deviceCamera(camera,width,height),events=engine?.streakEvents||[];
    const defaultAlpha=alpha??1-backgroundBlend(time,chart,rules,events),state=backgroundDeviceState(defaultAlpha,{deluxe,profile});
    const componentBG=component(scene.nodes[0],'RhythmGameSceneBG'),rawBlack=componentBG.blackBackgroundGrad;
    const black={colors:Array.from({length:rawBlack.m_NumColorKeys},(_,i)=>({time:rawBlack['ctime'+i]/65535,color:['r','g','b'].map(k=>byte(rawBlack['key'+i][k]))})),
      alphas:Array.from({length:rawBlack.m_NumAlphaKeys},(_,i)=>({time:rawBlack['atime'+i]/65535,alpha:rawBlack['key'+i].a}))};
    // source serialized gradient is RGBA; convert raw byte channels to floats.
    black.colors=black.colors.map(k=>({...k,color:[...k.color.map(v=>v/255),1]}));
    const goldSkin=useDeluxeGoldSkin??(deluxe&&scene.deluxeGoldSkinEnabled);
    const defaultGradient=goldSkin?black:rules.background.defaultGradient,songGradient=chart.backgroundGradient;
    const root=scene.nodes[0],rootMatrix=compose(root.position,root.rotation,root.scale),depth=root.position[2]-cam.cameraPos[2];
    const viewHeight=camera.orthographic?camera.orthographicSize*2:Math.tan(camera.fieldOfView*Math.PI/360)*depth*2,viewWidth=viewHeight*width/height;
    const matrices=scene.nodes.map((n,i)=>i===0?rootMatrix:multiply(rootMatrix,compose(n.position,n.rotation,n.scale))),draws=[];
    for(let i=1;i<scene.nodes.length;i++){
      const n=scene.nodes[i];let active=false,gradient,mesh,textureDefinition,textureBindings,uniforms={_Time:[animationTime/20,animationTime,animationTime*2,animationTime*3]};
      if(n.id===241){active=state.defaultGradient;gradient=defaultGradient;uniforms._Alpha=state.defaultAlpha;}
      if(n.id===243){active=state.songGradient;gradient=songGradient;uniforms._Alpha=state.songAlpha;}
      if(n.id===594){active=state.liquidGradient;gradient=whiteGradient;uniforms._Alpha=state.songAlpha;
        textureDefinition=gradientTexture(songGradient,'device-vfx-gradient-'+chart.id);textureBindings={_MainTex:{texture:textureDefinition.key,scale:scene.materials[n.materials[0]].textures._MainTex.scale,offset:[0,0]}};}
      if(n.id===439)active=state.lowPolyWaves;
      if(!active)continue;
      if(gradient){const key=JSON.stringify([viewWidth,viewHeight,rules.hudCircleCenterYFraction,gradient]);mesh=this.meshCache.get(key);
        if(!mesh){mesh=radialGradientMesh(viewWidth,viewHeight,[.5,rules.hudCircleCenterYFraction],gradient);this.meshCache.set(key,mesh);}}
      else mesh=scene.meshes[n.mesh];
      const material=scene.materials[n.materials[0]],objectToWorld=matrices[i],worldToObject=inverseAffine(objectToWorld);
      if(n.id===439)uniforms._ScrollSpeed=material.colors._ScrollSpeed.slice(0,2);
      draws.push({name:n.name,node:n.id,vertices:mesh.vertices,uv:mesh.uv?.length?mesh.uv:mesh.vertices.map(()=>[0,0]),uv1:mesh.uv1,uv2:mesh.uv2,normals:mesh.normals,
        colors:mesh.colors?.length?mesh.colors.map(c=>c.some(v=>v>1)?c.map(v=>v/255):c):mesh.vertices.map(()=>[1,1,1,1]),indices:mesh.indices,
        material,uniforms,textureDefinition,textureBindings,objectToWorld,worldToObject,vp:cam.vp,cameraPos:cam.cameraPos,
        renderState:material.renderState,blendState:material.blendState,order:queue(material),coordinateSystem:'UnityWorld'});
    }
    return draws.sort((a,b)=>a.order-b.order);
  }
}
export {NativeDeviceVFX as OriginalDeviceVFX};
