import { useMemo, useState } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import { audio } from '../../audio/audioEngine';
import SceneArt from '../fx/SceneArt';
import type { SceneKind } from '../fx/SceneArt';
import ParticleLayer from '../fx/ParticleLayer';
import Typewriter from '../fx/Typewriter';

interface Props {
  /** Segundos a medianoche del Reloj del Apocalipsis (real) en el momento de empezar. */
  doomSeconds: number;
  onFinish: () => void;
}

/** Introducción en escenas: cada toque avanza; el primer toque de cada escena completa el texto. */
export default function Intro({ doomSeconds, onFinish }: Props) {
  const [secs] = useState(doomSeconds);
  const steps = useMemo<{ scene: SceneKind; text: string }[]>(
    () => [
      { scene: 'title', text: 'El mundo que conocías ya no existe.' },
      {
        scene: 'city',
        text: 'Los terremotos destruyeron las ciudades. Los eclipses oscurecieron el cielo. Las guerras devastaron naciones… y los muertos caminan.',
      },
      {
        scene: 'camp',
        text: 'Eres el líder de un pequeño grupo de supervivientes. Cada día traerá un desafío. Cada decisión tendrá consecuencias. No hay vuelta atrás.',
      },
      {
        scene: 'radio',
        text: `Mientras lees esto, el Reloj del Apocalipsis real marca ${secs} segundos para la medianoche. Tu misión: sobrevivir el mayor número de días posible.`,
      },
    ],
    [secs],
  );

  const [i, setI] = useState(0);
  const [done, setDone] = useState(false);
  const [skip, setSkip] = useState(false);
  const last = i === steps.length - 1;

  const advance = () => {
    if (!done) {
      setSkip(true);
      return;
    }
    if (last) return;
    audio.sfx('select');
    setI((n) => n + 1);
    setDone(false);
    setSkip(false);
  };

  return (
    <motion.div
      className="relative z-10 flex min-h-screen flex-col items-center justify-center p-4"
      initial={{ opacity: 0 }}
      animate={{ opacity: 1 }}
      exit={{ opacity: 0 }}
      transition={{ duration: 0.6 }}
      onClick={advance}
    >
      <div className="w-full max-w-md">
        <motion.h2
          initial={{ opacity: 0, y: -10 }}
          animate={{ opacity: 1, y: 0 }}
          className="mb-4 text-center text-sm font-black tracking-[0.3em] text-red-400"
        >
          DÍA 1 — EL COMIENZO DEL FIN
        </motion.h2>

        <div className="relative aspect-[400/220] w-full overflow-hidden rounded-2xl border border-white/10 shadow-2xl shadow-black">
          <AnimatePresence>
            <motion.div
              key={i}
              className="absolute inset-0"
              initial={{ opacity: 0, scale: 1.08 }}
              animate={{ opacity: 1, scale: 1 }}
              exit={{ opacity: 0 }}
              transition={{ duration: 1.1 }}
            >
              <SceneArt scene={steps[i].scene} seed="intro" fade={false} />
            </motion.div>
          </AnimatePresence>
          <ParticleLayer mode="embers" />
        </div>

        <div className="mt-5 min-h-[7rem] rounded-xl border border-gray-800 bg-gray-900/60 p-5 text-sm leading-relaxed text-gray-200">
          <Typewriter key={i} text={steps[i].text} skip={skip} speed={26} onDone={() => setDone(true)} />
        </div>

        <div className="mt-4 flex items-center justify-center gap-2">
          {steps.map((_, n) => (
            <span key={n} className={`h-1.5 rounded-full transition-all ${n === i ? 'w-6 bg-red-500' : 'w-1.5 bg-gray-700'}`} />
          ))}
        </div>

        <div className="mt-5 h-14">
          {done && last ? (
            <motion.button
              type="button"
              initial={{ opacity: 0, y: 12 }}
              animate={{ opacity: 1, y: 0 }}
              whileTap={{ scale: 0.96 }}
              onClick={(e) => {
                e.stopPropagation();
                audio.sfx('day');
                onFinish();
              }}
              className="w-full rounded-xl border border-red-500/50 bg-gradient-to-r from-red-800 to-red-600 py-4 font-bold text-white shadow-lg shadow-red-900/50"
            >
              COMENZAR SUPERVIVENCIA ⚔️
            </motion.button>
          ) : (
            <p className="pt-3 text-center text-[11px] text-gray-600">{done ? 'Toca para continuar…' : 'Toca para saltar el texto…'}</p>
          )}
        </div>
      </div>
    </motion.div>
  );
}
