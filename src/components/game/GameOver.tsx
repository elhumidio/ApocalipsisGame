import { useEffect, useState } from 'react';
import { motion } from 'framer-motion';
import type { GameState } from '../../types/game';
import { audio } from '../../audio/audioEngine';
import { useTween } from '../../hooks/useTween';
import SceneArt from '../fx/SceneArt';
import ParticleLayer from '../fx/ParticleLayer';
import Typewriter from '../fx/Typewriter';

interface Props {
  state: GameState;
  onRetry: () => void;
  onMenu: () => void;
}

function Stat({ label, value, tone }: { label: string; value: number; tone: string }) {
  const shown = useTween(value, 1600, 0);
  return (
    <div className="text-center">
      <div className={`text-3xl font-black tabular-nums ${tone}`}>{Math.round(shown)}</div>
      <div className="text-[10px] tracking-widest text-gray-500">{label}</div>
    </div>
  );
}

export default function GameOver({ state, onRetry, onMenu }: Props) {
  const [typed, setTyped] = useState(false);

  useEffect(() => {
    audio.sfx('gameover');
  }, []);

  const unlocked = state.achievements.filter((a) => a.unlocked).length;

  return (
    <motion.div className="fixed inset-0 z-20 overflow-y-auto bg-black" initial={{ opacity: 0 }} animate={{ opacity: 1 }} transition={{ duration: 1.2 }}>
      <div className="absolute inset-x-0 top-0 h-[55vh] opacity-60">
        <SceneArt scene="horde" weather="blood_rain" seed={`over-${state.day}`} />
        <ParticleLayer mode="blood" />
      </div>
      <div className="absolute inset-0 bg-gradient-to-b from-transparent via-black/70 to-black" />

      <div className="relative z-10 mx-auto flex min-h-full max-w-md flex-col items-center justify-center p-6 text-center">
        <motion.div
          initial={{ y: -220, opacity: 0, rotate: -25 }}
          animate={{ y: 0, opacity: 1, rotate: 0 }}
          transition={{ type: 'spring', stiffness: 90, damping: 11, delay: 0.5 }}
          className="mb-2 text-8xl drop-shadow-[0_0_30px_rgba(220,38,38,0.8)]"
        >
          💀
        </motion.div>

        <motion.h2
          initial={{ opacity: 0, scale: 1.6, filter: 'blur(10px)' }}
          animate={{ opacity: 1, scale: 1, filter: 'blur(0px)' }}
          transition={{ delay: 1.1, duration: 0.8 }}
          className="mb-3"
        >
          <span className="glitch text-glow-red text-4xl font-black text-red-500" data-text="HAS CAÍDO">
            HAS CAÍDO
          </span>
        </motion.h2>

        <motion.p initial={{ opacity: 0 }} animate={{ opacity: 1 }} transition={{ delay: 1.8 }} className="mb-6 min-h-[2.5rem] text-gray-300">
          <Typewriter text={state.gameOverReason} speed={32} onDone={() => setTyped(true)} caret={false} />
        </motion.p>

        <motion.div
          initial={{ opacity: 0, y: 20 }}
          animate={{ opacity: 1, y: 0 }}
          transition={{ delay: 2.4 }}
          className="mb-6 w-full rounded-2xl border border-red-900/40 bg-gray-950/80 p-5 backdrop-blur"
        >
          <div className="grid grid-cols-2 gap-5">
            <Stat label="DÍAS" value={state.day} tone="text-red-400" />
            <Stat label="PUNTOS" value={state.score} tone="text-orange-400" />
            <Stat label="ZOMBIS" value={state.kills} tone="text-green-400" />
            <Stat label="SALVADOS" value={state.saved} tone="text-blue-400" />
          </div>
          <div className="mt-4 border-t border-gray-800 pt-3 text-xs text-gray-500">
            🏆 {unlocked}/{state.achievements.length} logros
          </div>
        </motion.div>

        {typed && (
          <motion.div initial={{ opacity: 0, y: 12 }} animate={{ opacity: 1, y: 0 }} className="flex w-full flex-col gap-2">
            <button
              type="button"
              onClick={() => {
                audio.sfx('select');
                onRetry();
              }}
              className="w-full rounded-xl border border-red-500/50 bg-gradient-to-r from-red-800 to-red-600 py-3 font-bold text-white active:scale-95"
            >
              ☠️ REINTENTAR
            </button>
            <button
              type="button"
              onClick={() => {
                audio.sfx('back');
                onMenu();
              }}
              className="w-full rounded-xl border border-gray-700/60 bg-gray-900/70 py-2.5 text-sm text-gray-300 active:scale-95"
            >
              Volver al inicio
            </button>
          </motion.div>
        )}
      </div>
    </motion.div>
  );
}
