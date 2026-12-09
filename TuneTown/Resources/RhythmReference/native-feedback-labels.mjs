const scoreTypes={'PERFECT+':6,PERFECT:2,GREAT:3,BAD:4,MISS:1};
/** CacheScoreTypeNames.GetScoreTypeName and AccuracyFeedbackView's label choice.
 * No missing-language fallback is invented: the caller owns locale selection. */
export function resolveFeedbackLabel(manifest,{result,scoreType=scoreTypes[result],timing=0,accurate=false,locale='en'}={}){
 const row=(accurate&&manifest.accuracy[String(scoreType)])||manifest.normal[String(scoreType)];
 if(!row)return null;
 const translationId=timing===1?row.lateTranslation:row.earlyTranslation,text=manifest.translations[translationId]?.[locale];
 if(text===undefined)return null;
 return {text,characterSpacing:row.characterSpacing,bonus:Number(scoreType)===6,translationId,scoreType:Number(scoreType)};
}
