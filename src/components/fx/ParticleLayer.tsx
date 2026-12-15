import { useEffect, useRef } from 'react';

export type FxMode = 'embers' | 'rain' | 'storm' | 'radiation' | 'fog' | 'blood' | 'ash';

interface P {
  x: number;
  y: number;
  vx: number;
  vy: number;
  r: number;
  a: number;
  seed: number;
}

interface ModeCfg {
  /** Partículas por cada 10 000 px². */
  density: number;
  blend?: GlobalCompositeOperation;
  spawn: (p: P, w: number, h: number, initial: boolean) => void;
  /** Devuelve true si la partícula salió de pantalla y debe reaparecer. */
  step: (p: P, dt: number, t: number, w: number, h: number) => boolean;
  draw: (c: CanvasRenderingContext2D, p: P, t: number) => void;
}

const rnd = (a: number, b: number) => a + Math.random() * (b - a);

function rainCfg(density: number, wind: number, rgb: string, alpha: [number, number], speed: [number, number]): ModeCfg {
  return {
    density,
    spawn: (p, w, h, initial) => {
      p.x = rnd(-60, w + 60);
      p.y = initial ? rnd(0, h) : rnd(-40, -5);
      p.vx = wind * rnd(0.8, 1.2);
      p.vy = rnd(speed[0], speed[1]);
      p.r = rnd(9, 22);
      p.a = rnd(alpha[0], alpha[1]);
    },
    step: (p, dt, _t, _w, h) => {
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      return p.y > h + 20;
    },
    draw: (c, p) => {
      const len = Math.hypot(p.vx, p.vy) || 1;
      c.strokeStyle = `rgba(${rgb},${p.a})`;
      c.lineWidth = 1;
      c.beginPath();
      c.moveTo(p.x, p.y);
      c.lineTo(p.x - (p.vx / len) * p.r, p.y - (p.vy / len) * p.r);
      c.stroke();
    },
  };
}

const MODES: Record<FxMode, ModeCfg> = {
  embers: {
    density: 0.9,
    blend: 'lighter',
    spawn: (p, w, h, initial) => {
      p.x = rnd(0, w);
      p.y = initial ? rnd(0, h) : h + rnd(4, 30);
      p.vx = rnd(-8, 8);
      p.vy = -rnd(12, 42);
      p.r = rnd(0.8, 2.4);
      p.a = rnd(0.35, 0.95);
      p.seed = rnd(0, 6.28);
    },
    step: (p, dt, t) => {
      p.x += (p.vx + Math.sin(t * 1.3 + p.seed) * 12) * dt;
      p.y += p.vy * dt;
      return p.y < -12;
    },
    draw: (c, p, t) => {
      const flick = 0.65 + 0.35 * Math.sin(t * 6 + p.seed * 3);
      c.fillStyle = `rgba(255,${110 + Math.floor(p.r * 30)},40,${p.a * 0.18 * flick})`;
      c.beginPath();
      c.arc(p.x, p.y, p.r * 3.2, 0, 6.283);
      c.fill();
      c.fillStyle = `rgba(255,190,90,${p.a * flick})`;
      c.beginPath();
      c.arc(p.x, p.y, p.r, 0, 6.283);
      c.fill();
    },
  },

  rain: rainCfg(1.5, -70, '175,205,255', [0.14, 0.4], [520, 800]),
  storm: rainCfg(2.8, -190, '190,210,255', [0.2, 0.55], [760, 1100]),
  blood: rainCfg(1.3, -35, '215,25,38', [0.25, 0.6], [440, 680]),

  radiation: {
    density: 0.55,
    blend: 'lighter',
    spawn: (p, w, h) => {
      p.x = rnd(0, w);
      p.y = rnd(0, h);
      p.vx = rnd(-10, 10);
      p.vy = rnd(-14, 5);
      p.r = rnd(1, 3);
      p.a = rnd(0.3, 0.8);
      p.seed = rnd(0, 6.28);
    },
    step: (p, dt, t, w, h) => {
      p.x += (p.vx + Math.sin(t + p.seed) * 9) * dt;
      p.y += (p.vy + Math.cos(t * 0.8 + p.seed) * 6) * dt;
      return p.x < -20 || p.x > w + 20 || p.y < -20 || p.y > h + 20;
    },
    draw: (c, p, t) => {
      const pulse = 0.4 + 0.6 * Math.abs(Math.sin(t * 1.7 + p.seed));
      c.fillStyle = `rgba(120,255,90,${p.a * 0.14 * pulse})`;
      c.beginPath();
      c.arc(p.x, p.y, p.r * 4, 0, 6.283);
      c.fill();
      c.fillStyle = `rgba(190,255,150,${p.a * pulse})`;
      c.beginPath();
      c.arc(p.x, p.y, p.r, 0, 6.283);
      c.fill();
    },
  },

  fog: {
    density: 0.03,
    spawn: (p, w, h, initial) => {
      p.r = rnd(130, 280);
      p.x = initial ? rnd(-p.r, w) : -p.r;
      p.y = rnd(h * 0.25, h * 1.02);
      p.vx = rnd(6, 20);
      p.vy = 0;
      p.a = rnd(0.05, 0.11);
    },
    step: (p, dt, _t, w) => {
      p.x += p.vx * dt;
      return p.x - p.r > w;
    },
    draw: (c, p) => {
      const g = c.createRadialGradient(p.x, p.y, 0, p.x, p.y, p.r);
      g.addColorStop(0, `rgba(205,208,215,${p.a})`);
      g.addColorStop(1, 'rgba(205,208,215,0)');
      c.fillStyle = g;
      c.beginPath();
      c.arc(p.x, p.y, p.r, 0, 6.283);
      c.fill();
    },
  },

  ash: {
    density: 0.55,
    spawn: (p, w, h, initial) => {
      p.x = rnd(0, w);
      p.y = initial ? rnd(0, h) : -rnd(4, 20);
      p.vx = rnd(-6, 6);
      p.vy = rnd(14, 36);
      p.r = rnd(0.7, 2);
      p.a = rnd(0.15, 0.5);
      p.seed = rnd(0, 6.28);
    },
    step: (p, dt, t, w, h) => {
      p.x += (p.vx + Math.sin(t * 0.9 + p.seed) * 14) * dt;
      p.y += p.vy * dt;
      return p.y > h + 10 || p.x < -20 || p.x > w + 20;
    },
    draw: (c, p) => {
      c.fillStyle = `rgba(200,198,196,${p.a})`;
      c.beginPath();
      c.arc(p.x, p.y, p.r, 0, 6.283);
      c.fill();
    },
  },
};

interface Props {
  mode: FxMode;
  /** Multiplica la cantidad de partículas. */
  intensity?: number;
  className?: string;
}

/** Capa de partículas en canvas: brasas, lluvia, niebla, radiación… Ocupa a su padre y no captura clics. */
export default function ParticleLayer({ mode, intensity = 1, className = '' }: Props) {
  const ref = useRef<HTMLCanvasElement>(null);

  useEffect(() => {
    const canvas = ref.current;
    const ctx = canvas?.getContext('2d');
    const host = canvas?.parentElement;
    if (!canvas || !ctx || !host) return;

    const cfg = MODES[mode];
    const reduce = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches ?? false;
    let w = 0;
    let h = 0;
    let parts: P[] = [];
    let raf = 0;
    let last = performance.now();

    const rebuild = () => {
      const n = Math.max(2, Math.round(((cfg.density * w * h) / 10_000) * intensity * (reduce ? 0.3 : 1)));
      parts = Array.from({ length: Math.min(n, 320) }, () => {
        const p: P = { x: 0, y: 0, vx: 0, vy: 0, r: 1, a: 1, seed: 0 };
        cfg.spawn(p, w, h, true);
        return p;
      });
    };

    const resize = () => {
      const dpr = Math.min(window.devicePixelRatio || 1, 2);
      w = host.clientWidth;
      h = host.clientHeight;
      canvas.width = Math.max(1, Math.floor(w * dpr));
      canvas.height = Math.max(1, Math.floor(h * dpr));
      ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
      rebuild();
    };

    const frame = (now: number) => {
      const dt = Math.min(0.05, (now - last) / 1000);
      last = now;
      const t = now / 1000;
      ctx.clearRect(0, 0, w, h);
      ctx.globalCompositeOperation = cfg.blend ?? 'source-over';
      for (const p of parts) {
        if (cfg.step(p, dt, t, w, h)) cfg.spawn(p, w, h, false);
        cfg.draw(ctx, p, t);
      }
      raf = requestAnimationFrame(frame);
    };

    const ro = new ResizeObserver(resize);
    ro.observe(host);
    resize();
    raf = requestAnimationFrame(frame);

    return () => {
      cancelAnimationFrame(raf);
      ro.disconnect();
    };
  }, [mode, intensity]);

  return <canvas ref={ref} className={`pointer-events-none absolute inset-0 h-full w-full ${className}`} aria-hidden="true" />;
}
