import { useMemo } from 'react';
import type { LiveSnapshot } from '../data/liveWorld';
import { tickerItems } from '../data/realSignals';

interface Props {
  snapshot: LiveSnapshot;
  className?: string;
}

/** Cinta de noticias reales desplazándose: sismos, tormentas, clima espacial, asteroides… */
export default function LiveTicker({ snapshot, className = '' }: Props) {
  const items = useMemo(() => {
    const base = tickerItems(snapshot);
    if (base.length === 0) {
      return [snapshot.loading ? '📡 Buscando señales del mundo exterior…' : '📡 Sin señal del exterior · usando datos guardados'];
    }
    // Se repite hasta tener contenido suficiente para que el bucle no deje huecos.
    let list = base;
    while (list.length < 8) list = [...list, ...base];
    return list;
  }, [snapshot]);

  const hasLive = Object.keys(snapshot.fetchedAt).length > 0;

  return (
    <div className={`relative flex items-center overflow-hidden ${className}`} aria-label="Noticias del mundo real">
      <span className="z-10 flex shrink-0 items-center gap-1 bg-red-700 px-2 py-1 text-[10px] font-bold tracking-wider text-white">
        <span className={`inline-block h-1.5 w-1.5 rounded-full bg-white ${hasLive ? 'animate-pulse' : 'opacity-40'}`} />
        EN VIVO
      </span>
      <div className="min-w-0 flex-1 overflow-hidden py-1 text-[11px] text-gray-300">
        <div className="ticker-track">
          {[...items, ...items].map((text, i) => (
            <span key={i} className="mx-5">
              {text}
            </span>
          ))}
        </div>
      </div>
    </div>
  );
}
