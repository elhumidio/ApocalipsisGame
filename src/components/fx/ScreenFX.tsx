import { useCallback, useEffect, useState } from 'react';
import { motion, useAnimationControls } from 'framer-motion';
import { audio } from '../../audio/audioEngine';

/** Viñeta oscura. Con peligro alto (0–1) se tiñe de rojo y late como un pulso. */
export function Vignette({ danger }: { danger: number }) {
  const d = Math.max(0, Math.min(1, danger));
  return (
    <div
      className={`pointer-events-none fixed inset-0 z-30 ${d > 0.55 ? 'animate-vignette-pulse' : ''}`}
      style={{
        background: `radial-gradient(ellipse at center, rgba(0,0,0,0) 42%, rgba(${Math.round(90 * d)},0,0,${0.4 + d * 0.3}) 85%, rgba(${Math.round(150 * d)},0,0,${0.65 + d * 0.3}) 100%)`,
      }}
    />
  );
}

/** Grano de película + líneas de barrido muy sutiles. */
export function Grain() {
  return (
    <>
      <div className="fx-grain pointer-events-none fixed -inset-[10%] z-30" />
      <div className="fx-scan pointer-events-none fixed inset-0 z-30" />
    </>
  );
}

export interface FlashState {
  id: number;
  color: string;
}

/** Destello de pantalla completa; cada `id` nuevo lo vuelve a disparar. */
export function FlashOverlay({ flash }: { flash: FlashState | null }) {
  if (!flash) return null;
  return (
    <motion.div
      key={flash.id}
      className="pointer-events-none fixed inset-0 z-40"
      style={{ background: flash.color }}
      initial={{ opacity: 0.6 }}
      animate={{ opacity: 0 }}
      transition={{ duration: 0.65, ease: 'easeOut' }}
    />
  );
}

/**
 * Relámpagos: primero el destello y, un poco después, el trueno (la luz viaja más rápido
 * que el sonido), así que el retraso del audio es aleatorio entre 0.35 y 1.25 s.
 */
export function LightningLayer({ active }: { active: boolean }) {
  const [flash, setFlash] = useState<FlashState | null>(null);

  useEffect(() => {
    if (!active) return;
    let n = 0;
    let t1 = 0;
    let t2 = 0;
    const strike = () => {
      setFlash({ id: ++n, color: 'rgba(205,220,255,0.85)' });
      t2 = window.setTimeout(() => setFlash({ id: ++n, color: 'rgba(205,220,255,0.55)' }), 130);
      audio.sfx('thunder', { delay: 0.35 + Math.random() * 0.9 });
      t1 = window.setTimeout(strike, 5000 + Math.random() * 9000);
    };
    t1 = window.setTimeout(strike, 1800 + Math.random() * 3000);
    return () => {
      window.clearTimeout(t1);
      window.clearTimeout(t2);
    };
  }, [active]);

  return <FlashOverlay flash={flash} />;
}

/** Sacudida de pantalla: aplica `controls` a un `motion.div` y llama a `shake(potencia)`. */
export function useShake() {
  const controls = useAnimationControls();
  const shake = useCallback(
    (power = 1) => {
      try {
        void controls.start({
          x: [0, -10 * power, 9 * power, -6 * power, 4 * power, 0],
          y: [0, 4 * power, -5 * power, 3 * power, -1 * power, 0],
          transition: { duration: 0.45, ease: 'easeOut' },
        });
      } catch {
        /* el componente aún no está montado */
      }
    },
    [controls],
  );
  return { controls, shake };
}
