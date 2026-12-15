import { memo, useId, useMemo } from 'react';

/**
 * Ilustraciones procedurales en SVG. No hay imágenes externas: cada escena se dibuja con
 * formas y se «siembra» con un texto (p. ej. el id del evento), así cada evento tiene su
 * propio horizonte, pero siempre el mismo. El clima cambia el cielo, la luna y la niebla.
 */

export type SceneKind = 'city' | 'horde' | 'combat' | 'camp' | 'door' | 'eye' | 'radio' | 'storm' | 'title';
export type WeatherKind = 'clear' | 'rain' | 'storm' | 'radiation' | 'fog' | 'blood_rain' | 'eclipse';

type Palette = [string, string, string];

const SKY: Record<WeatherKind, Palette> = {
  clear: ['#12060f', '#4a1620', '#d2612f'],
  rain: ['#080e18', '#1c2a3a', '#46586a'],
  storm: ['#05070d', '#1d2238', '#4d4570'],
  radiation: ['#07140a', '#1c3a14', '#8aa82e'],
  fog: ['#14161a', '#34373e', '#7a7d82'],
  blood_rain: ['#160205', '#4c0b12', '#9b1c1c'],
  eclipse: ['#010103', '#0a0a14', '#251a3a'],
};

const SCENE_SKY: Partial<Record<SceneKind, Palette>> = {
  eye: ['#07020f', '#24104a', '#6b2a7a'],
  door: ['#050810', '#0d1626', '#1d2c45'],
  camp: ['#040610', '#101a2e', '#2a3b5c'],
  radio: ['#050812', '#121c34', '#34476e'],
  storm: SKY.storm,
};

type Moon = 'blood' | 'sickly' | 'eclipse' | 'none';

function pickMoon(scene: SceneKind, weather: WeatherKind): Moon {
  if (scene === 'eye') return 'none';
  if (weather === 'eclipse') return 'eclipse';
  if (weather === 'radiation') return 'sickly';
  if (weather === 'rain' || weather === 'storm' || weather === 'fog' || scene === 'storm') return 'none';
  return 'blood';
}

// ───────────────────────── geometría determinista ─────────────────────────

function hashSeed(s: string): number {
  let h = 2166136261;
  for (let i = 0; i < s.length; i++) {
    h ^= s.charCodeAt(i);
    h = Math.imul(h, 16777619);
  }
  return h >>> 0;
}

function mulberry32(seed: number): () => number {
  let a = seed;
  return () => {
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

type Rng = () => number;

interface Bld {
  pts: string;
  wins: { x: number; y: number; lit: boolean; d: number }[];
}

function makeSkyline(rng: Rng, base: number, minH: number, maxH: number, minW: number, maxW: number, windows: boolean): Bld[] {
  const out: Bld[] = [];
  let x = -12;
  while (x < 412) {
    const w = minW + rng() * (maxW - minW);
    const top = base - (minH + rng() * (maxH - minH));
    const broken = rng() < 0.4;
    const pts = broken
      ? `${x},${base} ${x},${top} ${x + w * 0.35},${top - 2 - rng() * 5} ${x + w * 0.55},${top + 3 + rng() * 9} ${x + w * 0.8},${top + rng() * 5} ${x + w},${top + 2 + rng() * 6} ${x + w},${base}`
      : `${x},${base} ${x},${top} ${x + w},${top} ${x + w},${base}`;
    const wins: Bld['wins'] = [];
    if (windows) {
      for (let wy = top + 9; wy < base - 8; wy += 9) {
        for (let wx = x + 4; wx < x + w - 4; wx += 7) {
          if (rng() < 0.15) wins.push({ x: wx, y: wy, lit: rng() < 0.35, d: rng() * 4 });
        }
      }
    }
    out.push({ pts, wins });
    x += w - 1 + rng() * 2; // casi pegados: sin rendijas de luz entre edificios
  }
  return out;
}

interface Zom {
  x: number;
  y: number;
  s: number;
  flip: boolean;
  d: number;
}

function makeZombies(rng: Rng, n: number, x0: number, x1: number, yMin: number, yMax: number, sMin: number, sMax: number): Zom[] {
  return Array.from({ length: n }, () => {
    const t = rng();
    return { x: x0 + rng() * (x1 - x0), y: yMin + t * (yMax - yMin), s: sMin + t * (sMax - sMin), flip: rng() < 0.5, d: rng() * 3 };
  }).sort((a, b) => a.y - b.y);
}

interface Geo {
  stars: { x: number; y: number; r: number; d: number }[];
  far: Bld[];
  mid: Bld[];
  zombies: Zom[];
  debris: string[];
  cracks: string[];
}

function buildGeo(scene: SceneKind, seed: string): Geo {
  const rng = mulberry32(hashSeed(`${scene}:${seed}`));
  const stars = Array.from({ length: 40 }, () => ({ x: rng() * 400, y: rng() * 110, r: 0.3 + rng() * 0.9, d: rng() * 4 }));
  const far = makeSkyline(rng, 174, 22, 66, 10, 22, false);
  const mid = makeSkyline(rng, 188, 30, scene === 'title' ? 112 : 90, 14, 30, true);

  let zombies: Zom[] = [];
  if (scene === 'horde') zombies = makeZombies(rng, 13, 10, 390, 180, 216, 0.8, 1.6);
  else if (scene === 'combat') zombies = makeZombies(rng, 7, 190, 392, 182, 214, 0.85, 1.5);
  else if (scene === 'title') zombies = makeZombies(rng, 10, 10, 390, 190, 197, 0.42, 0.55);

  const debris = Array.from({ length: 8 }, () => {
    const x = rng() * 400;
    const w = 8 + rng() * 22;
    const h = 3 + rng() * 9;
    return `${x},${192 + rng() * 4} ${x + w * 0.3},${192 - h} ${x + w * 0.7},${192 - h * 0.5} ${x + w},${194 + rng() * 3}`;
  });

  const cracks = Array.from({ length: 5 }, () => {
    const x = rng() * 400;
    return `M${x} 190 l${(rng() - 0.5) * 30} ${8 + rng() * 10} l${(rng() - 0.5) * 24} ${6 + rng() * 8}`;
  });

  return { stars, far, mid, zombies, debris, cracks };
}

// ───────────────────────── piezas ─────────────────────────

function Zombie({ z, rim }: { z: Zom; rim: string }) {
  return (
    <g
      transform={`translate(${z.x} ${z.y}) scale(${z.flip ? -z.s : z.s} ${z.s})`}
      fill="#020103"
      stroke={rim}
      strokeWidth="0.55"
      strokeOpacity="0.55"
      strokeLinejoin="round"
    >
      <g className="sa-sway" style={{ animationDelay: `${z.d}s` }}>
        <circle cx="0" cy="-27" r="3.4" />
        <path d="M-3.4 -23 L3.4 -23 L4.6 -8 L-4.6 -8 Z" />
        <path d="M-3 -21 L-15 -17.5 L-15.4 -15.3 L-3 -17.6 Z" />
        <path d="M3 -21 L15 -18.4 L15.2 -16.2 L3 -17.6 Z" />
        <path d="M-4 -8 L-5.6 2 L-2.6 2 L-0.6 -8 Z" />
        <path d="M0.6 -8 L3.2 2 L6 2 L4 -8 Z" />
        <circle cx="-1.3" cy="-27.4" r="0.75" fill="#ff2b2b" className="sa-eye" />
        <circle cx="1.3" cy="-27.4" r="0.75" fill="#ff2b2b" className="sa-eye" />
      </g>
    </g>
  );
}

function Person({ x, y, s = 1, flip = false }: { x: number; y: number; s?: number; flip?: boolean }) {
  return (
    <g transform={`translate(${x} ${y}) scale(${flip ? -s : s} ${s})`} fill="#020103">
      <circle cx="0" cy="-27" r="3.3" />
      <path d="M-3.6 -23 L3.6 -23 L4.4 -8 L-4.4 -8 Z" />
      <path d="M-3.6 -22 L-6 -9 L-4.2 -8.6 L-2.6 -19 Z" />
      <path d="M3.6 -22 L6 -9 L4.2 -8.6 L2.6 -19 Z" />
      <path d="M-4.2 -8 L-4.6 2 L-1.4 2 L-0.4 -8 Z" />
      <path d="M0.4 -8 L1.4 2 L4.6 2 L4.2 -8 Z" />
    </g>
  );
}

function SceneArtBase({
  scene,
  weather = 'clear',
  seed = 'apocalipsis',
  fade = true,
  className = '',
}: {
  scene: SceneKind;
  weather?: WeatherKind;
  seed?: string;
  fade?: boolean;
  className?: string;
}) {
  const uid = useId().replace(/:/g, '');
  const id = (n: string) => `${uid}-${n}`;
  const url = (n: string) => `url(#${id(n)})`;
  const geo = useMemo(() => buildGeo(scene, seed), [scene, seed]);

  const pal = weather !== 'clear' ? SKY[weather] : SCENE_SKY[scene] ?? SKY.clear;
  const moon = pickMoon(scene, weather);
  const big = scene === 'title';
  const mr = big ? 40 : 20;
  const mx = big ? 290 : 312;
  const my = big ? 72 : 54;
  const fogOpacity = weather === 'fog' ? 0.65 : weather === 'rain' || weather === 'storm' || scene === 'storm' ? 0.28 : 0.15;
  const showBolt = weather === 'storm' || scene === 'storm';
  const stars = weather !== 'fog' && weather !== 'rain' && weather !== 'storm' && scene !== 'storm';

  // Torre de radio: patas inclinadas y arriostramiento en zigzag.
  const tower = useMemo(() => {
    const top = 36;
    const base = 186;
    const half = (y: number) => (22 * (y - top)) / (base - top);
    const lines: [number, number, number, number][] = [];
    const step = (base - top) / 7;
    for (let i = 0; i < 7; i++) {
      const y1 = base - i * step;
      const y2 = y1 - step;
      lines.push([270 - half(y1), y1, 270 + half(y2), y2], [270 + half(y1), y1, 270 - half(y2), y2], [270 - half(y1), y1, 270 + half(y1), y1]);
    }
    return lines;
  }, []);

  return (
    <svg
      viewBox="0 0 400 220"
      preserveAspectRatio="xMidYMid slice"
      className={`block h-full w-full ${className}`}
      style={fade ? { WebkitMaskImage: 'linear-gradient(to bottom,#000 72%,transparent)', maskImage: 'linear-gradient(to bottom,#000 72%,transparent)' } : undefined}
      aria-hidden="true"
    >
      <defs>
        <linearGradient id={id('sky')} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor={pal[0]} />
          <stop offset="0.55" stopColor={pal[1]} />
          <stop offset="1" stopColor={pal[2]} />
        </linearGradient>
        <radialGradient id={id('glow')} cx="0.5" cy="1" r="0.75">
          <stop offset="0" stopColor={pal[2]} stopOpacity="0.55" />
          <stop offset="1" stopColor={pal[2]} stopOpacity="0" />
        </radialGradient>
        <radialGradient id={id('moon')} cx="0.38" cy="0.35" r="0.8">
          <stop offset="0" stopColor={moon === 'sickly' ? '#efffa8' : '#ff7a55'} />
          <stop offset="0.6" stopColor={moon === 'sickly' ? '#8dbd2a' : '#b3140f'} />
          <stop offset="1" stopColor={moon === 'sickly' ? '#3d5a10' : '#5a0606'} />
        </radialGradient>
        <radialGradient id={id('fire')} cx="0.5" cy="0.5" r="0.5">
          <stop offset="0" stopColor="#ff9a3c" stopOpacity="0.55" />
          <stop offset="1" stopColor="#ff5a1a" stopOpacity="0" />
        </radialGradient>
        <radialGradient id={id('iris')} cx="0.5" cy="0.5" r="0.5">
          <stop offset="0" stopColor="#ffe28a" />
          <stop offset="0.55" stopColor="#e2571e" />
          <stop offset="1" stopColor="#3a0612" />
        </radialGradient>
        <linearGradient id={id('door')} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#ffcf7a" />
          <stop offset="1" stopColor="#ff8a2a" />
        </linearGradient>
        <linearGradient id={id('cone')} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#ffb347" stopOpacity="0.5" />
          <stop offset="1" stopColor="#ffb347" stopOpacity="0" />
        </linearGradient>
        {/* El suelo recibe la luz del horizonte: así las siluetas oscuras se leen encima. */}
        <linearGradient id={id('ground')} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor={pal[2]} stopOpacity="0.5" />
          <stop offset="0.55" stopColor={pal[1]} stopOpacity="0.28" />
          <stop offset="1" stopColor="#000" stopOpacity="0" />
        </linearGradient>
        <radialGradient id={id('fog')} cx="0.5" cy="0.5" r="0.5">
          <stop offset="0" stopColor="#cfd2d9" stopOpacity="0.9" />
          <stop offset="1" stopColor="#cfd2d9" stopOpacity="0" />
        </radialGradient>
        <radialGradient id={id('vig')} cx="0.5" cy="0.5" r="0.75">
          <stop offset="0.55" stopColor="#000" stopOpacity="0" />
          <stop offset="1" stopColor="#000" stopOpacity="0.6" />
        </radialGradient>
        <pattern id={id('rain')} width="14" height="26" patternUnits="userSpaceOnUse">
          <line x1="6" y1="0" x2="3" y2="10" stroke="#b8c8ff" strokeWidth="0.7" strokeOpacity="0.5" />
          <line x1="13" y1="13" x2="10.5" y2="21" stroke="#b8c8ff" strokeWidth="0.6" strokeOpacity="0.32" />
        </pattern>
        <filter id={id('blur')} x="-20%" y="-20%" width="140%" height="140%">
          <feGaussianBlur stdDeviation="4" />
        </filter>
        <filter id={id('soft')} x="-50%" y="-50%" width="200%" height="200%">
          <feGaussianBlur stdDeviation="2.2" result="b" />
          <feMerge>
            <feMergeNode in="b" />
            <feMergeNode in="SourceGraphic" />
          </feMerge>
        </filter>
      </defs>

      {/* cielo */}
      <rect width="400" height="220" fill={url('sky')} />
      {stars &&
        geo.stars.map((s, i) => (
          <circle key={i} cx={s.x} cy={s.y} r={s.r} fill="#fff" className="sa-twinkle" style={{ animationDelay: `${s.d}s` }} />
        ))}

      {/* astro */}
      {moon !== 'none' && (
        <g>
          <circle cx={mx} cy={my} r={mr * 2.4} fill={moon === 'sickly' ? '#9ccc2a' : '#ff3b2a'} opacity="0.16" className="sa-pulse" />
          {moon === 'eclipse' ? (
            <>
              <circle cx={mx} cy={my} r={mr * 1.25} fill="none" stroke="#ffb36b" strokeWidth="1.4" opacity="0.7" filter={url('soft')} />
              <circle cx={mx} cy={my} r={mr} fill="#000" />
            </>
          ) : (
            <circle cx={mx} cy={my} r={mr} fill={url('moon')} />
          )}
        </g>
      )}

      {/* ojo sobrenatural */}
      {scene === 'eye' && (
        <g transform="translate(200 72)" filter={url('soft')}>
          {Array.from({ length: 28 }, (_, i) => {
            const a = (i / 28) * Math.PI * 2;
            return <line key={i} x1={Math.cos(a) * 62} y1={Math.sin(a) * 40} x2={Math.cos(a) * 150} y2={Math.sin(a) * 95} stroke="#c084fc" strokeWidth="0.6" opacity="0.28" />;
          })}
          <path d="M-125 0 Q0 -92 125 0 Q0 92 -125 0 Z" fill="#05010a" stroke="#c084fc" strokeWidth="1.8" />
          <circle r="38" fill={url('iris')} className="sa-pulse" />
          <ellipse rx="6" ry="30" fill="#000" className="sa-pupil" />
        </g>
      )}

      {/* edificios lejanos + resplandor del horizonte */}
      {geo.far.map((b, i) => (
        <polygon key={i} points={b.pts} fill="#0a0610" opacity="0.55" />
      ))}
      <rect y="110" width="400" height="80" fill={url('glow')} />

      {/* nubes de tormenta */}
      {showBolt && (
        <g filter={url('blur')}>
          <ellipse cx="90" cy="20" rx="120" ry="26" fill="#07090f" opacity="0.95" className="sa-cloud" />
          <ellipse cx="270" cy="12" rx="150" ry="30" fill="#0a0c15" opacity="0.95" className="sa-cloud" style={{ animationDelay: '-6s' }} />
          <ellipse cx="190" cy="40" rx="130" ry="18" fill="#161a2a" opacity="0.7" />
        </g>
      )}
      {showBolt && (
        <polyline points="252,18 232,58 248,60 220,112 240,116 204,170" fill="none" stroke="#d7deff" strokeWidth="2.2" strokeLinejoin="round" className="sa-bolt" filter={url('soft')} />
      )}

      {/* edificios medios con ventanas */}
      {geo.mid.map((b, i) => (
        <g key={i}>
          <polygon points={b.pts} fill="#06040a" />
          {b.wins.map((w, j) => (
            <rect
              key={j}
              x={w.x}
              y={w.y}
              width="2.6"
              height="3.6"
              fill={w.lit ? '#ffb347' : '#2a2030'}
              opacity={w.lit ? 0.9 : 0.45}
              className={w.lit ? 'sa-flicker' : undefined}
              style={w.lit ? { animationDelay: `${w.d}s` } : undefined}
            />
          ))}
        </g>
      ))}

      {/* torre de radio */}
      {(scene === 'radio' || scene === 'title') && (
        <g transform={scene === 'title' ? 'translate(-120 12) scale(1)' : undefined}>
          <g stroke="#040307" strokeWidth="1.8" fill="none">
            <line x1="248" y1="186" x2="270" y2="36" strokeWidth="2.6" />
            <line x1="292" y1="186" x2="270" y2="36" strokeWidth="2.6" />
            {tower.map((l, i) => (
              <line key={i} x1={l[0]} y1={l[1]} x2={l[2]} y2={l[3]} strokeWidth="1.2" />
            ))}
          </g>
          {[0, 1, 2].map((i) => (
            <circle key={i} cx="270" cy="34" r="8" fill="none" stroke="#ff4d4d" strokeWidth="1.2" className="sa-signal" style={{ animationDelay: `${i * 0.9}s` }} />
          ))}
          <circle cx="270" cy="34" r="6" fill="#ff3b3b" opacity="0.35" className="sa-blink" filter={url('soft')} />
          <circle cx="270" cy="34" r="2.2" fill="#ff5252" className="sa-blink" />
          {scene === 'radio' && (
            <>
              <rect x="205" y="168" width="40" height="22" fill="#06040a" />
              <rect x="212" y="174" width="9" height="8" fill="#ffb347" opacity="0.8" className="sa-flicker" />
              <polygon points="205,168 225,156 245,168" fill="#04030a" />
            </>
          )}
        </g>
      )}

      {/* suelo */}
      <rect y="186" width="400" height="34" fill="#050307" />
      <rect y="186" width="400" height="34" fill={url('ground')} />
      {geo.cracks.map((d, i) => (
        <path key={i} d={d} stroke="#000" strokeWidth="0.8" fill="none" opacity="0.7" />
      ))}

      {/* puerta iluminada (eventos morales) */}
      {scene === 'door' && (
        <g>
          <polygon points="176,190 224,190 330,220 70,220" fill={url('cone')} />
          <rect x="108" y="72" width="184" height="118" fill="#08060b" />
          <polygon points="98,74 200,34 302,74" fill="#06040a" />
          <rect x="128" y="96" width="30" height="24" fill="#ffb347" opacity="0.35" className="sa-flicker" />
          <rect x="242" y="96" width="30" height="24" fill="#1a1422" opacity="0.8" />
          <rect x="176" y="112" width="48" height="78" fill={url('door')} />
          <g filter={url('soft')}>
            <Person x={200} y={196} s={1.7} />
          </g>
        </g>
      )}

      {/* campamento */}
      {scene === 'camp' && (
        <g>
          <polygon points="52,192 82,158 112,192" fill="#07050a" />
          <polygon points="70,192 82,172 94,192" fill="#ffb347" opacity="0.22" />
          <polygon points="288,192 316,162 344,192" fill="#07050a" />
          <polygon points="304,192 316,176 328,192" fill="#ffb347" opacity="0.2" />
          <circle cx="200" cy="186" r="78" fill={url('fire')} className="sa-pulse" />
          <rect x="188" y="188" width="26" height="4" rx="2" fill="#050307" />
          <g className="sa-flame">
            <path d="M200 190 C190 180 195 170 200 156 C205 170 210 180 200 190Z" fill="#ff7a1a" />
            <path d="M200 190 C195 184 197 178 200 168 C203 178 205 184 200 190Z" fill="#ffd27a" />
          </g>
          {[
            [160, 196],
            [240, 196],
            [222, 200],
          ].map(([x, y], i) => (
            <g key={i} fill="#020103">
              <circle cx={x} cy={y - 18} r="3.3" />
              <path d={`M${x - 5} ${y} L${x - 3.8} ${y - 14} L${x + 3.8} ${y - 14} L${x + 5} ${y} Z`} />
            </g>
          ))}
        </g>
      )}

      {/* combate: soldado + fogonazo + trazadoras */}
      {scene === 'combat' && (
        <g>
          <line x1="112" y1="165" x2="300" y2="190" stroke="#ffd27a" strokeWidth="1" strokeDasharray="6 16" className="sa-tracer" />
          <line x1="112" y1="166" x2="260" y2="176" stroke="#ffd27a" strokeWidth="0.8" strokeDasharray="4 20" className="sa-tracer" style={{ animationDelay: '-0.3s' }} />
          <g transform="translate(70 198) scale(1.4)" fill="#020103">
            <circle cx="0" cy="-26" r="3.2" />
            <path d="M-3.6 -22.5 L3.6 -22.5 L4.6 -8 L-4.6 -8 Z" />
            <path d="M-4.4 -8 L-5.6 2 L-2 2 L-0.4 -8 Z" />
            <path d="M0.4 -8 L2 2 L5.6 2 L4.4 -8 Z" />
            <path d="M0 -20 L16 -22 L40 -24.6 L40 -22.4 L16 -19.4 L0 -16.6 Z" />
            <g className="sa-muzzle" transform="translate(41 -23.5)">
              <circle r="7" fill="#ff9a3c" opacity="0.4" />
              <polygon points="0,0 10,-4 5,0 11,2.5 4,2.6" fill="#ffd27a" />
            </g>
          </g>
        </g>
      )}

      {/* ciudad: coche abandonado y farola */}
      {(scene === 'city' || scene === 'storm') && (
        <g fill="#020103">
          <path d="M268 192 L270 182 L284 176 L306 176 L318 184 L330 186 L332 192 Z" />
          <circle cx="282" cy="193" r="5" />
          <circle cx="318" cy="193" r="5" />
          <rect x="92" y="150" width="2.2" height="42" />
          <path d="M93 150 Q101 146 106 152" stroke="#020103" strokeWidth="2" fill="none" />
          <circle cx="106" cy="153" r="2.6" fill="#ffd27a" className="sa-flicker" />
          <circle cx="106" cy="153" r="9" fill="#ffb347" opacity="0.18" className="sa-flicker" />
        </g>
      )}

      {/* escombros */}
      {geo.debris.map((p, i) => (
        <polygon key={i} points={p} fill="#020103" />
      ))}

      {/* zombis */}
      {geo.zombies.map((z, i) => (
        <Zombie key={i} z={z} rim={pal[2]} />
      ))}

      {/* lluvia dibujada (la escena «tormenta» la lleva siempre) y destello del relámpago */}
      {scene === 'storm' && <rect className="sa-rain" x="-40" y="-40" width="480" height="300" fill={url('rain')} />}
      {showBolt && <rect className="sa-flash" width="400" height="220" fill="#cfd8ff" />}

      {/* niebla */}
      <g opacity={fogOpacity}>
        <ellipse className="sa-fog-a" cx="90" cy="178" rx="210" ry="22" fill={url('fog')} />
        <ellipse className="sa-fog-b" cx="320" cy="192" rx="200" ry="18" fill={url('fog')} />
        <ellipse className="sa-fog-a" cx="200" cy="168" rx="170" ry="12" fill={url('fog')} style={{ animationDelay: '-9s' }} />
      </g>

      <rect width="400" height="220" fill={url('vig')} />
    </svg>
  );
}

const SceneArt = memo(SceneArtBase);
export default SceneArt;
