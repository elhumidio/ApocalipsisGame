import { useState } from 'react';
import { motion } from 'framer-motion';
import type { GameEvent, GameResources, Weather } from '../../types/game';
import type { Note } from '../../game/engine';
import { categoryMeta, RESOURCE_META, weatherFx } from '../../game/meta';
import { audio } from '../../audio/audioEngine';
import SceneArt from '../fx/SceneArt';
import ParticleLayer from '../fx/ParticleLayer';
import Typewriter from '../fx/Typewriter';

interface Props {
  event: GameEvent;
  weather: Weather;
  text: string;
  deltas: Partial<GameResources>;
  notes: Note[];
  onContinue: () => void;
}

/** Resultado de una decisión: la narración y, después, el «recibo» de lo que costó o dio. */
export default function OutcomeView({ event, weather, text, deltas, notes, onContinue }: Props) {
  const meta = categoryMeta(event.category);
  const [typed, setTyped] = useState(false);
  const [skip, setSkip] = useState(false);
  const entries = Object.entries(deltas) as [keyof GameResources, number][];

  return (
    <motion.div
      className="mx-auto w-full max-w-md"
      initial={{ opacity: 0, y: 24 }}
      animate={{ opacity: 1, y: 0 }}
      exit={{ opacity: 0, y: -16 }}
      transition={{ duration: 0.5 }}
    >
      <div className="relative overflow-hidden rounded-2xl border border-white/10 shadow-xl shadow-black/70">
        <div className="aspect-[400/150] w-full">
          <SceneArt scene={meta.scene} weather={weather.type} seed={event.id} />
        </div>
        <div className="absolute inset-0 bg-black/40" />
        <ParticleLayer mode={weatherFx(weather.type)} intensity={0.7} />
        <motion.div
          className="absolute inset-0 grid place-items-center text-5xl"
          initial={{ scale: 0.3, rotate: -20, opacity: 0 }}
          animate={{ scale: 1, rotate: 0, opacity: 1 }}
          transition={{ type: 'spring', stiffness: 180, damping: 12 }}
        >
          <span className="animate-float drop-shadow-[0_0_12px_rgba(0,0,0,0.9)]">{meta.icon}</span>
        </motion.div>
      </div>

      <div
        className="mt-4 min-h-[6rem] cursor-pointer rounded-2xl border border-gray-800 bg-gray-900/70 p-5 leading-relaxed text-gray-100"
        onClick={() => setSkip(true)}
      >
        <Typewriter text={text} skip={skip} speed={18} onDone={() => setTyped(true)} />
      </div>

      {typed && (
        <>
          {entries.length > 0 && (
            <div className="mt-3 flex flex-wrap justify-center gap-2">
              {entries.map(([k, d], i) => (
                <motion.span
                  key={k}
                  initial={{ opacity: 0, scale: 0.4, y: 10 }}
                  animate={{ opacity: 1, scale: 1, y: 0 }}
                  transition={{ delay: i * 0.07, type: 'spring', stiffness: 320, damping: 16 }}
                  className={`rounded-lg border px-2.5 py-1 text-sm font-bold ${
                    d > 0 ? 'border-green-700/50 bg-green-900/40 text-green-300' : 'border-red-700/50 bg-red-900/40 text-red-300'
                  }`}
                  title={RESOURCE_META[k].label}
                >
                  {RESOURCE_META[k].icon} {d > 0 ? '+' : ''}
                  {d}
                </motion.span>
              ))}
            </div>
          )}

          {notes.map((n, i) => (
            <motion.p
              key={i}
              initial={{ opacity: 0, x: -10 }}
              animate={{ opacity: 1, x: 0 }}
              transition={{ delay: 0.4 + i * 0.15 }}
              className="mt-2 text-center text-xs text-yellow-300"
            >
              {n.text}
            </motion.p>
          ))}

          <motion.button
            type="button"
            initial={{ opacity: 0, y: 10 }}
            animate={{ opacity: 1, y: 0 }}
            transition={{ delay: 0.5 }}
            whileTap={{ scale: 0.96 }}
            onClick={() => {
              audio.sfx('click');
              onContinue();
            }}
            className="mt-5 w-full rounded-xl border border-red-500/50 bg-gradient-to-r from-red-800 to-red-700 py-3 font-bold text-white shadow-lg shadow-red-900/40"
          >
            El día continúa →
          </motion.button>
        </>
      )}

      {!typed && <p className="mt-3 text-center text-[11px] text-gray-600">Toca el texto para saltar…</p>}
    </motion.div>
  );
}
