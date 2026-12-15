import { useEffect, useState } from 'react';
import { motion } from 'framer-motion';
import type { Choice, GameEvent, GameResources, Weather } from '../../types/game';
import { audio } from '../../audio/audioEngine';
import type { SfxName } from '../../audio/audioEngine';
import { categoryMeta, RESOURCE_META, weatherFx } from '../../game/meta';
import SceneArt from '../fx/SceneArt';
import ParticleLayer from '../fx/ParticleLayer';
import Typewriter from '../fx/Typewriter';

/** Sonido de «aviso» al aparecer cada tipo de evento. */
const STING: Partial<Record<GameEvent['category'], SfxName>> = {
  zombie: 'zombie',
  combat: 'warning',
  weather: 'thunder',
  radio: 'radio',
  supernatural: 'discover',
  exploration: 'discover',
};

interface Props {
  event: GameEvent;
  weather: Weather;
  onChoose: (choice: Choice) => void;
}

export default function EventView({ event, weather, onChoose }: Props) {
  const meta = categoryMeta(event.category);
  const [typed, setTyped] = useState(false);
  const [skip, setSkip] = useState(false);

  useEffect(() => {
    setTyped(false);
    setSkip(false);
    const sting = STING[event.category];
    if (sting) audio.sfx(sting, { delay: 0.25, volume: 0.8 });
  }, [event.id, event.category]);

  return (
    <motion.div
      className="mx-auto w-full max-w-md"
      initial={{ opacity: 0, y: 28 }}
      animate={{ opacity: 1, y: 0 }}
      exit={{ opacity: 0, y: -16 }}
      transition={{ duration: 0.5, ease: 'easeOut' }}
    >
      <div className="relative mb-4 overflow-hidden rounded-2xl border border-white/10 shadow-2xl shadow-black/70">
        <div className="aspect-[400/220] w-full">
          <SceneArt scene={meta.scene} weather={weather.type} seed={event.id} />
        </div>
        <ParticleLayer mode={weatherFx(weather.type)} intensity={0.7} />
        <motion.span
          initial={{ opacity: 0, x: -10 }}
          animate={{ opacity: 1, x: 0 }}
          transition={{ delay: 0.3 }}
          className={`absolute left-3 top-3 rounded-full border px-2.5 py-0.5 text-[11px] font-bold backdrop-blur ${meta.chip}`}
        >
          {meta.icon} {meta.label}
        </motion.span>
      </div>

      <motion.h3
        initial={{ opacity: 0, filter: 'blur(8px)', y: 8 }}
        animate={{ opacity: 1, filter: 'blur(0px)', y: 0 }}
        transition={{ delay: 0.25, duration: 0.7 }}
        className="mb-2 text-xl font-bold leading-tight text-white"
      >
        {event.title}
      </motion.h3>

      <div
        className="min-h-[5.5rem] cursor-pointer text-sm leading-relaxed text-gray-300"
        onClick={() => setSkip(true)}
        role="button"
        tabIndex={0}
        onKeyDown={(e) => e.key === 'Enter' && setSkip(true)}
      >
        <Typewriter key={event.id} text={event.description} skip={skip} speed={20} onDone={() => setTyped(true)} />
      </div>

      <div className="mt-3 space-y-2.5">
        {typed &&
          event.choices.map((choice, i) => (
            <motion.button
              key={i}
              type="button"
              initial={{ opacity: 0, x: -20 }}
              animate={{ opacity: 1, x: 0 }}
              transition={{ delay: i * 0.12, type: 'spring', stiffness: 260, damping: 24 }}
              whileTap={{ scale: 0.97 }}
              onPointerEnter={(e) => e.pointerType === 'mouse' && audio.sfx('hover')}
              onClick={() => {
                audio.sfx('select');
                onChoose(choice);
              }}
              className="group w-full rounded-xl border border-gray-700/60 bg-gradient-to-r from-gray-900/80 to-gray-900/30 p-3.5 text-left transition-colors hover:border-red-600/60 hover:from-red-950/40"
            >
              <span className="text-sm text-gray-100">{choice.text}</span>
              <div className="mt-2 flex flex-wrap gap-1.5">
                {(Object.entries(choice.effects) as [keyof GameResources, number][]).map(([key, val]) => (
                  <span key={key} className={`rounded px-1.5 py-0.5 text-xs ${val > 0 ? 'bg-green-900/40 text-green-400' : 'bg-red-900/40 text-red-400'}`}>
                    {RESOURCE_META[key]?.icon} {val > 0 ? '+' : ''}
                    {val}
                  </span>
                ))}
              </div>
            </motion.button>
          ))}
        {!typed && <p className="pt-2 text-center text-[11px] text-gray-600">Toca el texto para saltar…</p>}
      </div>
    </motion.div>
  );
}
