import { useEffect, useRef, useState } from 'react';

/**
 * Anima un número hasta `target` (ease-out). Útil para contadores y para la manecilla del reloj.
 * `initial` permite arrancar desde otro valor (p. ej. 0 para un «count-up»).
 */
export function useTween(target: number, duration = 900, initial: number = target): number {
  const [value, setValue] = useState(initial);
  const current = useRef(initial);

  useEffect(() => {
    const from = current.current;
    if (from === target) return;
    let raf = 0;
    const t0 = performance.now();
    const tick = (now: number) => {
      const p = Math.min(1, (now - t0) / duration);
      const eased = 1 - Math.pow(1 - p, 3);
      current.current = from + (target - from) * eased;
      setValue(current.current);
      if (p < 1) raf = requestAnimationFrame(tick);
    };
    raf = requestAnimationFrame(tick);
    return () => cancelAnimationFrame(raf);
  }, [target, duration]);

  return value;
}
