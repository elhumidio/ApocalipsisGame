// Convierte un recorte de OpenStreetMap (Overpass, `out geom`) en el mapa local del juego.
// Uso: node tools/osm_to_map.mjs <raw.json> <salida.json> [lat0 lon0 [medio_lado_m]]
// Salida: metros locales con X al este y Z al sur, ROTADOS para que las calles queden alineadas a los ejes
// y el Riachuelo quede al norte (-Z). Datos © colaboradores de OpenStreetMap (ODbL).
import fs from 'fs';

const [, , inFile, outFile, a0, o0, aHalf] = process.argv;
const raw = JSON.parse(fs.readFileSync(inFile, 'utf8'));
const lat0 = parseFloat(a0 ?? '-34.6388'), lon0 = parseFloat(o0 ?? '-58.3625');
const HALF = parseFloat(aHalf ?? '200');
const kx = 111320 * Math.cos(lat0 * Math.PI / 180), kz = 110574;
const proj = (g) => [(g.lon - lon0) * kx, -(g.lat - lat0) * kz];

// ángulo dominante de las calles (módulo 90°), ponderado por largo
const hist = new Float64Array(90);
for (const e of raw.elements) {
  if (e.type !== 'way' || !e.tags?.highway || !e.geometry || ['footway', 'steps', 'service'].includes(e.tags.highway)) continue;
  const g = e.geometry.map(proj);
  for (let i = 0; i + 1 < g.length; i++) {
    const dx = g[i + 1][0] - g[i][0], dz = g[i + 1][1] - g[i][1], l = Math.hypot(dx, dz);
    let a = Math.atan2(dz, dx) * 180 / Math.PI; a = ((a % 90) + 90) % 90;
    hist[Math.floor(a) % 90] += l;
  }
}
let best = 0; for (let i = 0; i < 90; i++) if (hist[i] > hist[best]) best = i;
// refinar con la media circular de los vecinos
let sx = 0, sy = 0; for (let k = -6; k <= 6; k++) { const i = (best + k + 90) % 90, a = (i + 0.5) * 4 * Math.PI / 180; sx += hist[i] * Math.cos(a); sy += hist[i] * Math.sin(a); }
const dom = ((Math.atan2(sy, sx) * 180 / Math.PI / 4) + 90) % 90;   // grados: dirección de una familia de calles

let theta = -dom * Math.PI / 180;                                    // gira para alinear a los ejes
const rot = (p, t) => [p[0] * Math.cos(t) - p[1] * Math.sin(t), p[0] * Math.sin(t) + p[1] * Math.cos(t)];

// el agua debe quedar al norte (-Z): se mira hacia dónde queda el agua más cercana al centro de los edificios
const isWater = e => e.tags?.natural === 'water' || e.tags?.waterway === 'riverbank';
{
  let bx = 0, bz = 0, n = 0;
  for (const e of raw.elements) if (e.tags?.building && e.geometry) for (const q of e.geometry) { const p = rot(proj(q), theta); bx += p[0]; bz += p[1]; n++; }
  bx /= n; bz /= n;
  let near = null, nd = 1e18;
  for (const e of raw.elements) if (isWater(e)) {
    const geoms = e.type === 'relation' ? e.members.filter(m => m.role === 'outer' && m.geometry).map(m => m.geometry) : [e.geometry];
    for (const g of geoms) for (const q of g) { const p = rot(proj(q), theta); const d = Math.hypot(p[0] - bx, p[1] - bz); if (d < nd) { nd = d; near = p; } }
  }
  const ang = Math.atan2(near[1] - bz, near[0] - bx) * 180 / Math.PI;                 // hacia dónde queda el agua
  theta += Math.round((-90 - ang) / 90) * Math.PI / 2;                                  // girar de a 90° hasta que quede arriba
}
const R = (g) => rot(proj(g), theta);

// centro de la ventana: sobre la costa recta, hacia adentro
const waterPts = [];
for (const e of raw.elements) if (isWater(e)) {
  const geoms = e.type === 'relation' ? e.members.filter(m => m.role === 'outer' && m.geometry).map(m => m.geometry) : [e.geometry];
  for (const g of geoms) for (const q of g) waterPts.push(R(q));
}
console.log('ángulo calles', dom.toFixed(1), '° ; rotación', (theta * 180 / Math.PI).toFixed(1), '° ; agua pts', waterPts.length);

const inWin = (pts, w) => pts.some(p => p[0] > w.x0 && p[0] < w.x1 && p[1] > w.z0 && p[1] < w.z1);
const cx = parseFloat(process.env.CX ?? '0'), cz = parseFloat(process.env.CZ ?? '0');
const win = { x0: cx - HALF, x1: cx + HALF, z0: cz - HALF, z1: cz + HALF };
const margin = { x0: win.x0 - 60, x1: win.x1 + 60, z0: win.z0 - 120, z1: win.z1 + 60 };
const r1 = (p) => [Math.round((p[0] - cx) * 10) / 10, Math.round((p[1] - cz) * 10) / 10];
const out = { source: 'OpenStreetMap contributors, ODbL', origin: { lat0, lon0, rotation_deg: +(theta * 180 / Math.PI).toFixed(2), center: [cx, cz] }, half: HALF, streets: [], buildings: [], water: [], parks: [], rail: [], places: [] };
const WID = { secondary: 9, secondary_link: 6, residential: 7, service: 4, pedestrian: 5, footway: 2, steps: 2 };
for (const e of raw.elements) {
  const t = e.tags ?? {};
  if (e.type === 'node' && t.amenity && t.name) {
    const p = R(e); if (p[0] > win.x0 && p[0] < win.x1 && p[1] > win.z0 && p[1] < win.z1) out.places.push({ kind: t.amenity, name: t.name, p: r1(p) });
  } else if (e.type === 'way' && e.geometry) {
    const g = e.geometry.map(R);
    if (!inWin(g, margin)) continue;
    if (t.highway && !['steps'].includes(t.highway)) out.streets.push({ kind: t.highway, w: +(t.width ?? WID[t.highway] ?? 5), bridge: !!t.bridge, name: t.name ?? '', pts: g.map(r1) });
    else if (t.building) {
      let h = t.height ? parseFloat(t.height) : (t['building:levels'] ? parseFloat(t['building:levels']) * 3.2 : 0);
      out.buildings.push({ h: +h.toFixed(1), name: t.name ?? '', pts: g.slice(0, -1).map(r1) });
    } else if (t.leisure || t.landuse === 'grass') out.parks.push({ pts: g.map(r1) });
    else if (t.railway) out.rail.push(g.map(r1));
  } else if (e.type === 'relation' && isWater(e)) {
    const segs = e.members.filter(m => m.role === 'outer' && m.geometry).map(m => m.geometry.map(R));
    const key = (p) => p[0].toFixed(2) + ',' + p[1].toFixed(2);
    while (segs.length) {                                  // une los tramos del contorno en anillos cerrados
      let ring = segs.shift(), grown = true;
      while (grown && key(ring[0]) !== key(ring[ring.length - 1])) {
        grown = false;
        for (let i = 0; i < segs.length; i++) {
          const s2 = segs[i], head = key(ring[0]), tail = key(ring[ring.length - 1]);
          if (key(s2[0]) === tail) { ring = ring.concat(s2.slice(1)); }
          else if (key(s2[s2.length - 1]) === tail) { ring = ring.concat(s2.slice(0, -1).reverse()); }
          else if (key(s2[s2.length - 1]) === head) { ring = s2.concat(ring.slice(1)); }
          else if (key(s2[0]) === head) { ring = s2.slice(1).reverse().concat(ring); }
          else continue;
          segs.splice(i, 1); grown = true; break;
        }
      }
      out.water.push({ closed: key(ring[0]) === key(ring[ring.length - 1]), pts: ring.map(r1) });
    }
  }
}
fs.writeFileSync(outFile, JSON.stringify(out));
const wz = waterPts.map(p => p[1] - cz).sort((a, b) => a - b);
console.log('calles', out.streets.length, 'edificios', out.buildings.length, 'parques', out.parks.length, 'lugares', out.places.length, 'bytes', fs.statSync(outFile).size);
console.log('agua z (percentiles 5/50/95 en coords centradas):', wz[Math.floor(wz.length * .05)]?.toFixed(0), wz[Math.floor(wz.length * .5)]?.toFixed(0), wz[Math.floor(wz.length * .95)]?.toFixed(0));
