// Explicit shipped profiles; no browser-to-Android hardware inference.
// Config IDs and profile details are recorded in assets/visuals/device-profiles.json.
export function resolveDeviceFeatures(manifest,options={}){
 const {profileId='Default',forceBasicSwitchHolds=false}=options;
 if(profileId!==null&&!manifest.profiles[profileId])throw new RangeError(`Unknown original device profile ${profileId}`);
 const defaultTemplate=Object.hasOwn(options,'defaultTemplate')?options.defaultTemplate:(profileId===null?manifest.generatedFallback:manifest.profiles[profileId].flamingo);
 // Apply clones the default template into active before applying saved overrides.
 const activeTemplate=Object.hasOwn(options,'activeTemplate')?options.activeTemplate:defaultTemplate;
 const t=activeTemplate??defaultTemplate;
 const value=(key,noTemplate)=>t?t[key]:noTemplate;
 const whizzbangLevel=value('whizzbangLevel',0),maxWhizz=value('maxWhizzBangsPerFrame',0),textureQuality=value('textureQuality',0);
 return {
  profileId,gameLowPolyWaves:value('gameLowPolyWaves',true),liquidGradient:value('liquidGradient',true),
  gameTrackVfx:value('gameTrackVfx',true),gameTileVfx:value('gameTileVfx',true),
  gameTrackEqualizers:value('gameTrackEqualizers',true),gameHudEqualizers:value('gameHudEqualizers',true),
  uiFeedbackAnimations:value('uiFeedbackAnimations',true),uiBlur:value('uiBlur',true),
  basicSwitchHolds:forceBasicSwitchHolds||!activeTemplate?.switchHoldScaling||!!activeTemplate.switchHoldScaling.basicSwitchHolds,
  fps:value('fps',60),menuFps:value('menuFps',60),vSync:value('vSync',0),menuVSync:value('menuVSync',0),
  antiAliasing:value('antiAliasing',0),anisotropicTextures:value('anisotropicTextures',0),textureQuality,
  textureQualityScale:[1,.5,.25,.125][textureQuality]??1,targetDpi:value('targetDpi',-1),
  setAndroidNativeRefreshRate:value('setAndroidNativeRefreshRate',false),fallbackFonts:!!activeTemplate?.fallbackFonts,
  minimumFrameTime:value('minimumFrameTime',0),equaliserSimplification:value('equaliserSimplification',1),
  whizzbangLevel,whizzbangsEnabled:whizzbangLevel!==2,maxWhizzBangsPerFrame:maxWhizz>0?maxWhizz:50,
  menuEffectiveFps:t&&t.menuFps>0?t.menuFps:value('fps',60),menuEffectiveVSync:t&&t.menuFps>0?t.menuVSync:value('vSync',0),
 };
}
/** GetDefaultDPI/ApplyDPI with explicitly supplied original device dimensions.
 * This changes render resolution while preserving the native camera geometry.
 */
export function resolveNativeResolution({nativeWidth,nativeHeight,nativeDpi,targetDpi=-1}){
 if(!(nativeDpi>0&&nativeWidth>0&&nativeHeight>0))throw new RangeError('Positive original device dimensions and DPI are required.');
 let dpi=targetDpi>0?Math.max(nativeDpi*.4000000059604645,Math.min(nativeDpi,targetDpi)):nativeDpi;
 if((nativeDpi-dpi)/nativeDpi<=.05000000074505806)dpi=nativeDpi;
 const scale=Math.max(0,Math.min(1,dpi/nativeDpi));return {dpi,scale,width:Math.trunc(nativeWidth*scale),height:Math.trunc(nativeHeight*scale)};
}
// Native device/chipset tables support one leading or trailing wildcard.
// Group evaluation requires original platform/memory inputs, so is not guessed.
export function matchExplicitDeviceProfile(manifest,{model='',platform,gpu=''}={}){
 const match=(pattern,value)=>pattern.endsWith('*')?value.startsWith(pattern.slice(0,-1)):pattern.startsWith('*')?value.endsWith(pattern.slice(1)):pattern===value;
 const device=manifest.devices.find(d=>d.platform===platform&&manifest.profiles[d.levelId]&&model&&match(d.model,model));
 if(device)return {profileId:device.levelId,source:'device',id:device.id};
 const chipset=manifest.graphicsChipsets.find(d=>manifest.profiles[d.levelId]&&gpu&&match(d.name,gpu));
 return chipset?{profileId:chipset.levelId,source:'graphicsChipset',id:chipset.id}:null;
}
