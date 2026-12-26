/** Exact 26-band copper sky themes matching SkyTheme.java / SkyThemes.swift. */

export const SKY_THEMES = Object.freeze([
  Object.freeze({
    id: 'CLASSIC_COBALT',
    label: 'CLASSIC COBALT',
    skyBands: [
      '#000000', '#000010', '#000020', '#000030', '#000041', '#000051',
      '#000062', '#000072', '#000082', '#000093', '#0000a3', '#0000b3',
      '#0000c4', '#0000d4', '#0000e4', '#0000f5', '#0311f5', '#0921f5',
      '#1232f5', '#1a43f5', '#2254f6', '#2a64f6', '#3375f6', '#3b86f7',
      '#4397f7', '#4ca7f8',
    ],
    starCount: 64,
    starAlpha: 230 / 255,
    hillColor: '#247029',
    groundColor: '#75fa4c',
    groundEdgeColor: '#47d129',
    cloudColor: '#ebf0f5',
    cloudSpeedMult: 1.0,
    supportsLightning: false,
    litHangars: false,
    brightTracers: false,
  }),
  Object.freeze({
    id: 'SUNSET_ACE',
    label: 'SUNSET ACE',
    skyBands: [
      '#12061e', '#1c0828', '#280b30', '#360f36', '#46133a', '#58173d',
      '#6c1b3d', '#801f3b', '#942437', '#a82b31', '#ba342b', '#ca3f25',
      '#d84b20', '#e2591d', '#ea681b', '#f0781b', '#f4881e', '#f79725',
      '#f9a62f', '#fab53c', '#fbc34c', '#fcd05d', '#fddc70', '#fee684',
      '#feef9a', '#fff5b2',
    ],
    starCount: 48,
    starAlpha: 166 / 255,
    hillColor: '#2e1a1f',
    groundColor: '#617a2e',
    groundEdgeColor: '#b88f38',
    cloudColor: '#ffdbb8',
    cloudSpeedMult: 1.0,
    supportsLightning: false,
    litHangars: false,
    brightTracers: false,
  }),
  Object.freeze({
    id: 'STORM_FRONT',
    label: 'STORM FRONT',
    skyBands: [
      '#0b0e14', '#0e121a', '#121720', '#161c27', '#1a212e', '#1e2635',
      '#222c3c', '#273243', '#2b384a', '#303e51', '#354458', '#3a4a5f',
      '#3f5166', '#45586d', '#4a5e74', '#50657b', '#566c82', '#5c7389',
      '#637a90', '#6a8197', '#71899e', '#7890a4', '#8098ab', '#88a0b2',
      '#90a8b9', '#98b0c0',
    ],
    starCount: 24,
    starAlpha: 90 / 255,
    hillColor: '#1f332b',
    groundColor: '#3d753d',
    groundEdgeColor: '#619961',
    cloudColor: '#808fa3',
    cloudSpeedMult: 1.7,
    supportsLightning: true,
    litHangars: false,
    brightTracers: false,
  }),
  Object.freeze({
    id: 'NIGHT_PATROL',
    label: 'NIGHT PATROL',
    skyBands: [
      '#020308', '#03050c', '#040710', '#050915', '#060b1a', '#070e20',
      '#081026', '#0a132c', '#0b1633', '#0d193a', '#0f1c41', '#112048',
      '#132450', '#152857', '#172c5e', '#1a3065', '#1c356c', '#1f3a73',
      '#223f7a', '#254480', '#284987', '#2b4e8d', '#2f5494', '#335a9a',
      '#3760a0', '#3b66a6',
    ],
    starCount: 96,
    starAlpha: 250 / 255,
    hillColor: '#0d241a',
    groundColor: '#1a4224',
    groundEdgeColor: '#388547',
    cloudColor: '#8fa3c7',
    cloudSpeedMult: 1.0,
    supportsLightning: false,
    litHangars: true,
    brightTracers: true,
  }),
]);

export function findSkyTheme(id) {
  return SKY_THEMES.find((t) => t.id === id) || SKY_THEMES[0];
}

export function nextSkyTheme(theme) {
  const idx = SKY_THEMES.indexOf(theme);
  return SKY_THEMES[(idx + 1) % SKY_THEMES.length];
}
