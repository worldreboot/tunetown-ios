// RhythmGameHUDUtils.GetCheckpointNameLoc, using original config
// references and LangConfig text from assets/visuals/stage-labels.json.
export function stageLabel(manifest,checkpointIndex,numStars){
  if(!Number.isInteger(checkpointIndex)||checkpointIndex<0||!Number.isInteger(numStars)||numStars<1)
    throw new RangeError('A nonnegative checkpoint index and positive chart star count are required.');
  const endingIndex=checkpointIndex-numStars+1;
  const endings=manifest.endingTitles;
  const row=endingIndex>=0&&endings.length
    ?endings[Math.min(endingIndex,endings.length-1)]
    :manifest.titles[Math.min(checkpointIndex,manifest.titles.length-1)];
  if(!row)throw new Error('Original checkpoint labels are unavailable.');
  // StageLabel's source TMP FontStyles value17 includes UpperCase16.
  return manifest.textStyle.fontStyle&manifest.textStyle.upperCaseFlag?row.text.toUpperCase():row.text;
}
