import {curveValue} from './native-track.mjs';
export function multiplyHUDTransforms(a,b){return [a[0]*b[0]+a[2]*b[1],a[1]*b[0]+a[3]*b[1],a[0]*b[2]+a[2]*b[3],a[1]*b[2]+a[3]*b[3],a[0]*b[4]+a[2]*b[5]+a[4],a[1]*b[4]+a[3]*b[5]+a[5]];}
/** RectTransform local geometry uses its pivot as the origin. The returned
 * affine matrix [a,b,c,d,tx,ty] maps that geometry into reference UI pixels. */
export function hudRectTransform(rect,parent,{position=rect.m_AnchoredPosition,scale=rect.m_LocalScale}={}){
 const min=rect.m_AnchorMin,max=rect.m_AnchorMax,pivot=rect.m_Pivot,delta=rect.m_SizeDelta;
 const width=parent.width*(max.x-min.x)+delta.x,height=parent.height*(max.y-min.y)+delta.y;
 const x=parent.width*(min.x+(max.x-min.x)*pivot.x-parent.pivot[0])+position.x,y=parent.height*(min.y+(max.y-min.y)*pivot.y-parent.pivot[1])+position.y;
 const q=rect.m_LocalRotation,rotation=q?Math.atan2(2*(q.w*q.z+q.x*q.y),1-2*(q.y*q.y+q.z*q.z)):0,c=Math.cos(rotation),s=Math.sin(rotation);
 return {width,height,pivot:[pivot.x,pivot.y],transform:multiplyHUDTransforms(parent.transform,[c*scale.x,s*scale.x,-s*scale.y,c*scale.y,x,y]),rotation:(parent.rotation||0)+rotation,scale:[(parent.scale?.[0]??1)*scale.x,(parent.scale?.[1]??1)*scale.y]};
}
function hierarchyImages(root,width,value=(_path,_key,fallback)=>fallback,rootScale=1){
 const images=[],parent={width,height:125.60000610351562,pivot:[.5,.5],transform:[1,0,0,1,width/2,50],scale:[1,1],rotation:0};
 function walk(node,path,parent,isRoot=false){
  if(!node.active)return;
  const rect=node.components.find(c=>c.type==='RectTransform')?.data;if(!rect)return;
  const position={x:value(path,'m_AnchoredPosition.x',rect.m_AnchoredPosition.x),y:value(path,'m_AnchoredPosition.y',rect.m_AnchoredPosition.y)};
  const scale={...rect.m_LocalScale};if(isRoot){scale.x*=rootScale;scale.y*=rootScale;}
  const box=hudRectTransform(rect,parent,{position,scale}),image=node.components.find(c=>c.type==='Image')?.data;
  if(image?.m_Enabled!==0&&image){const materialId=image.m_Material?.m_PathID||0;images.push({...box,blend:materialId===43?'lighter':'source-over',materialId,name:node.name,sprite:String(image.m_Sprite.m_PathID),x:box.transform[4],y:box.transform[5],color:[image.m_Color.r,image.m_Color.g,image.m_Color.b,image.m_Color.a]});}
  for(const child of node.children)walk(child,path?path+'/'+child.name:child.name,box);
 }
 walk(root,'',parent,true);return images;
}
/** Configured Unity linepulse clip. Coordinates use Unity UI reference pixels,
 * positive Y points upward; parent UI chooses its CanvasScaler mapping.
 */
export function sampleBestAnimation(manifest,age,width=720){
 const clip=manifest.clips['765'],curves=clip.m_FloatCurves;
 const value=(path,attribute,fallback)=>{const c=curves.find(c=>c.path===path&&c.attribute===attribute);return c?curveValue(c.curve.m_Curve,age):fallback;};
 const end=Math.max(...curves.flatMap(c=>c.curve.m_Curve.map(k=>k.time)));
 const images=hierarchyImages(manifest.bestHierarchy,width,value);
 return {visible:age>=0&&age<end,alpha:value('','m_Alpha',1),duration:end,images};
}
/** FeedbackText owns both its TMP label and the soft black shading image. It
 * pulses/fades independently of the sibling Perfect+ line/flare animation. */
export function sampleFeedbackShading(manifest,sample,width=720){
 const alpha=(sample.alpha??1)*(sample.masterAlpha??1),visible=!!sample.text&&alpha>0;
 return {visible,alpha,images:visible?hierarchyImages(manifest.feedbackHierarchy,width,undefined,sample.scale??1):[]};
}
/** Original stage label FlowMotion sequence138393; custom Hermite curve is
 * intentionally very steep at the start and returns to the cached local scale.
 */
export function sampleStageAnimation(manifest,age){
 const sequence=manifest.newCheckpointSequence,step=sequence.Steps[0];
 const action=sequence.references.RefIds.find(r=>r.rid===step.actions[0].rid).data;
 const original=manifest.stageLabelHierarchy.components.find(c=>c.type==='RectTransform').data.m_LocalScale;
 const elapsed=age-(step.time+step.Delay),duration=step.Duration,t=Math.min(1,Math.max(0,elapsed/duration));
 const value=curveValue(action.Ease.Curve.m_Curve,t);
 const scale=['x','y','z'].map(axis=>original[axis]+(action.Scale[axis]-original[axis])*value);
 return {active:elapsed>=0&&elapsed<duration,duration,scale,value,target:step.Target.m_PathID};
}
