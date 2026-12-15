import { useEffect, useRef, useState } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import type { GameResources, GameState } from '../../types/game';
import { RESOURCE_KEYS } from '../../game/engine';
import { RESOURCE_META, resourceColor } from '../../game/meta';
import { audio } from '../../audio/audioEngine';
import SoundToggle from '../SoundToggle';

export type PanelId = 'radio' | 'achievements' | 'survivors' | 'base' | 'map';

let floatUid = 0;

function ResourceCell({ k, value }: { k: keyof GameResources; value: number }) {
  const prev = useRef(value);
  const [floats, setFloats] = useState<{ id: number; d: number }[]>([]);

  // Cuando el recurso cambia, aparece un «+5» / «−3» flotante.
  useEffect(() => {
    const d = value - prev.current;
    prev.current = value;
    if (d === 0) return;
    const id = ++floatUid;
    setFloats((f) => [...f, { id, d }]);
    window.setTimeout(() => setFloats((f) => f.filter((x) => x.id !== id)), 1500);
  }, [value]);

  const low = value <= 20;
  return (
    <div className="relative flex items-center gap-1" title={RESOURCE_META[k].label}>
      <span className={`text-xs ${low ? 'animate-pulse' : ''}`}>{RESOURCE_META[k].icon}</span>
      <div className="h-2 flex-1 overflow-hidden rounded-full bg-gray-800">
        <motion.div
          className={`h-full rounded-full transition-colors duration-500 ${resourceColor(value)}`}
          initial={false}
          animate={{ width: `${value}%` }}
          transition={{ type: 'spring', stiffness: 120, damping: 18 }}
        />
      </div>
      <span className={`w-6 text-right text-xs ${low ? 'font-bold text-red-400' : 'text-gray-500'}`}>{value}</span>
      <AnimatePresence>
        {floats.map((f) => (
          <motion.span
            key={f.id}
            initial={{ opacity: 0, y: 4 }}
            animate={{ opacity: 1, y: -22 }}
            exit={{ opacity: 0 }}
            transition={{ duration: 1.2 }}
            className={`pointer-events-none absolute -top-1 right-0 text-xs font-black ${f.d > 0 ? 'text-green-400' : 'text-red-400'}`}
          >
            {f.d > 0 ? '+' : ''}
            {f.d}
          </motion.span>
        ))}
      </AnimatePresence>
    </div>
  );
}

interface HudProps {
  state: GameState;
  /** Segundos a medianoche (Reloj del Apocalipsis en vivo). */
  doomSeconds: number;
  onBack: () => void;
  onClock: () => void;
}

/** Barra superior: día, puntos, reloj real y los 8 recursos. */
export default function HUD({ state, doomSeconds, onBack, onClock }: HudProps) {
  return (
    <div className="sticky top-0 z-20 border-b border-gray-800 bg-black/85 p-3 backdrop-blur-sm">
      <div className="mb-2 flex items-center justify-between gap-2">
        <div className="flex min-w-0 items-center gap-2">
          <span className="text-lg">{state.weather.icon}</span>
          <span className="whitespace-nowrap text-sm font-bold text-white">DÍA {state.day}</span>
          <span className="whitespace-nowrap text-xs text-orange-400">⭐ {state.score}</span>
          <button
            type="button"
            onClick={() => {
              audio.sfx('click');
              onClock();
            }}
            title="Reloj del Apocalipsis (datos reales)"
            className="whitespace-nowrap rounded border border-red-700/50 bg-red-950/50 px-1.5 py-0.5 font-mono text-[10px] text-red-300 active:scale-95"
          >
            ⏱ {doomSeconds}s
          </button>
        </div>
        <div className="flex items-center gap-1">
          <SoundToggle />
          <button
            type="button"
            aria-label="Salir"
            onClick={() => {
              audio.sfx('back');
              onBack();
            }}
            className="rounded bg-gray-800 px-2 py-1 text-xs text-gray-300 transition active:scale-90"
          >
            ←
          </button>
        </div>
      </div>
      <div className="grid grid-cols-4 gap-x-2 gap-y-1.5">
        {RESOURCE_KEYS.map((k) => (
          <ResourceCell key={k} k={k} value={state.resources[k]} />
        ))}
      </div>
    </div>
  );
}

const PANELS: [PanelId, string, string][] = [
  ['radio', '📻', 'Radio'],
  ['achievements', '🏆', 'Logros'],
  ['survivors', '👥', 'Grupo'],
  ['base', '🏗️', 'Base'],
  ['map', '🗺️', 'Mapa'],
];

/** Barra inferior con los paneles (al alcance del pulgar). */
export function NavBar({ onOpen }: { onOpen: (panel: PanelId) => void }) {
  return (
    <nav className="grid grid-cols-5 border-t border-gray-800 bg-black/70">
      {PANELS.map(([id, icon, label]) => (
        <button
          key={id}
          type="button"
          onClick={() => {
            audio.sfx(id === 'radio' ? 'radio' : 'click');
            onOpen(id);
          }}
          className="flex flex-col items-center gap-0.5 py-2 text-gray-300 transition active:scale-90 active:bg-gray-800/60"
        >
          <span className="text-lg leading-none">{icon}</span>
          <span className="text-[10px] text-gray-500">{label}</span>
        </button>
      ))}
    </nav>
  );
}
