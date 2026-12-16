/**
 * 阶段徽标配色（文字色 / 浅底色）。
 */
export function stageColor(stage: string): string {
  if (stage === '投递') {
    return '#4B5D78';
  }
  if (stage === '测评/笔试') {
    return '#B45309';
  }
  if (stage === '一面') {
    return '#2E6BE6';
  }
  if (stage === '二面') {
    return '#7038D4';
  }
  if (stage === 'HR面') {
    return '#0F766E';
  }
  if (stage === 'Offer') {
    return '#1F9D55';
  }
  if (stage === '结束') {
    return '#6B7280';
  }
  return '#4B5D78';
}

export function stageBg(stage: string): string {
  if (stage === '测评/笔试') {
    return '#FEF3C7';
  }
  if (stage === '一面') {
    return '#E3ECFB';
  }
  if (stage === '二面') {
    return '#EFE7FC';
  }
  if (stage === 'HR面') {
    return '#D9F2EE';
  }
  if (stage === 'Offer') {
    return '#DDF3E6';
  }
  if (stage === '结束') {
    return '#EEF0F3';
  }
  return '#EDF1F7';
}
