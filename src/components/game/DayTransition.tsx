import { useEffect } from 'react';
import { motion } from 'framer-motion';
import type { Weather } from '../../types/game';
import { audio } from '../../audio/audioEngine';
import { weatherFx } from '../../game/meta';
import SceneArt from '../fx/SceneArt';
import ParticleLayer from '../fx/ParticleLayer';

interface Props {
  day: number;
  weather: Weather;
  survivors: number;
  /** Titular del mundo real (si hay datos). */
  headline: string | null;
}

/** Cinemática de cambio de día: barras de cine, número gigante, clima y un titular real. */
export default function DayTransition({ day, weather, survivors, headline }: Props) {
  useEffect(() => {
    audio.sfx('day');
  }, []);

  return (
    <motion.div
      className="fixed inset-0 z-20 flex flex-col items-center justify-center overflow-hidden bg-black px-4"
      initial={{ opacity: 0 }}
      animate={{ opacity: 1 }}
      exit={{ opacity: 0 }}
      transition={{ duration: 0.5 }}
    >
      {/* barras de cine */}
      <motion.div className="absolute inset-x-0 top-0 z-10 bg-black" initial={{ height: 0 }} animate={{ height: '11vh' }} transition={{ duration: 0.9, ease: 'easeOut' }} />
      <motion.div className="absolute inset-x-0 bottom-0 z-10 bg-black" initial={{ height: 0 }} animate={{ height: '11vh' }} transition={{ duration: 0.9, ease: 'easeOut' }} />

      <div className="relative z-0 w-full max-w-md">
        <motion.div
          className="relative aspect-[400/220] w-full overflow-hidden rounded-2xl border border-white/10 shadow-2xl shadow-black"
          initial={{ scale: 1.12 }}
          animate={{ scale: 1 }}
          transition={{ duration: 3, ease: 'easeOut' }}
        >
          <SceneArt scene="city" weather={weather.type} seed={`day-${day}`} fade={false} />
          <ParticleLayer mode={weatherFx(weather.type)} />
          <div className="absolute inset-0 bg-black/35" />
          <div className="absolute inset-0 flex flex-col items-center justify-center">
            <motion.p
              initial={{ opacity: 0, letterSpacing: '0.9em' }}
              animate={{ opacity: 1, letterSpacing: '0.45em' }}
              transition={{ duration: 1.2 }}
              className="text-xs font-bold text-red-300"
            >
              DÍA
            </motion.p>
            <motion.h2
              initial={{ scale: 2.4, opacity: 0, filter: 'blur(14px)' }}
              animate={{ scale: 1, opacity: 1, filter: 'blur(0px)' }}
              transition={{ duration: 0.9, delay: 0.2, ease: [0.2, 0.8, 0.2, 1] }}
              className="text-glow-red text-8xl font-black tabular-nums text-white"
            >
              {day}
            </motion.h2>
          </div>
        </motion.div>

        <motion.div className="mt-5 text-center" initial={{ opacity: 0, y: 12 }} animate={{ opacity: 1, y: 0 }} transition={{ delay: 0.9, duration: 0.7 }}>
          <div className="text-lg font-bold text-white">
            {weather.icon} {weather.name}
          </div>
          <p className="mx-auto mt-1 max-w-xs text-xs text-gray-400">{weather.description}</p>
          <p className="mt-2 text-[11px] text-gray-500">
            {survivors > 0 ? `👥 ${survivors} superviviente${survivors > 1 ? 's' : ''} en el grupo` : '👤 Estás solo'}
          </p>
        </motion.div>

        {headline && (
          <motion.div
            className="mx-auto mt-4 max-w-xs rounded-lg border border-red-900/50 bg-red-950/30 px-3 py-2 text-center"
            initial={{ opacity: 0 }}
            animate={{ opacity: 1 }}
            transition={{ delay: 1.5, duration: 0.8 }}
          >
            <div className="text-[9px] font-bold tracking-widest text-red-400">📡 SEÑAL REAL</div>
            <div className="mt-0.5 text-[11px] leading-snug text-gray-300">{headline}</div>
          </motion.div>
        )}
      </div>
    </motion.div>
  );
}
