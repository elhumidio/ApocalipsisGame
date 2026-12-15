import { useEffect, useMemo, useState } from 'react';
import { motion } from 'framer-motion';
import InstallGuide from './InstallGuide';
import SceneArt from './fx/SceneArt';
import ParticleLayer from './fx/ParticleLayer';
import { Grain } from './fx/ScreenFX';
import SoundToggle from './SoundToggle';
import DoomsdayClock from './DoomsdayClock';
import { audio } from '../audio/audioEngine';
import { loadSavedState } from '../game/engine';
import { SAVE_KEY } from '../game/engine';
import { useDoomsday } from '../hooks/useLiveWorld';

interface StartScreenProps {
  onStartGame: () => void;
  onOpenTracker: () => void;
}

const FEATURES = [
  { icon: '🧟', label: 'Zombis' },
  { icon: '🏗️', label: 'Base' },
  { icon: '📻', label: 'Radio' },
  { icon: '🌦️', label: 'Clima' },
  { icon: '👥', label: 'NPCs' },
  { icon: '🏆', label: 'Logros' },
  { icon: '📡', label: 'Datos reales' },
  { icon: '🎭', label: 'Finales' },
];

/** Aparece desde abajo, escalonado. */
const rise = (delay: number) => ({
  initial: { opacity: 0, y: 24 },
  animate: { opacity: 1, y: 0 },
  transition: { delay, duration: 0.8, ease: 'easeOut' as const },
});

export default function StartScreen({ onStartGame, onOpenTracker }: StartScreenProps) {
  const [showInstallGuide, setShowInstallGuide] = useState(false);
  const hasSave = useMemo(() => !!loadSavedState(), []);
  const { reading } = useDoomsday();

  useEffect(() => {
    audio.setMood('menu');
  }, []);

  const press = (name: 'click' | 'select' | 'day' = 'click') => audio.sfx(name);

  return (
    <div className="relative min-h-screen overflow-hidden bg-[#0a0a0a]">
      {/* Escena de fondo */}
      <motion.div
        className="absolute inset-x-0 top-0 h-[64vh] min-h-[340px]"
        initial={{ opacity: 0, scale: 1.1 }}
        animate={{ opacity: 1, scale: 1 }}
        transition={{ duration: 2.4, ease: 'easeOut' }}
      >
        <SceneArt scene="title" weather="clear" seed="menu" />
        <ParticleLayer mode="embers" />
      </motion.div>
      <div className="absolute inset-0 bg-gradient-to-b from-black/10 via-black/45 to-[#0a0a0a]" />

      <div className="absolute right-3 top-3 z-20">
        <SoundToggle />
      </div>

      <div className="relative z-10 mx-auto flex min-h-screen w-full max-w-lg flex-col items-center justify-center p-4 text-center">
        <motion.div
          initial={{ opacity: 0, scale: 0.4, y: -30 }}
          animate={{ opacity: 1, scale: 1, y: 0 }}
          transition={{ type: 'spring', stiffness: 80, damping: 10, delay: 0.3 }}
          className="mb-3 text-6xl drop-shadow-[0_0_25px_rgba(220,38,38,0.7)]"
        >
          <span className="animate-float inline-block">☠️</span>
        </motion.div>

        <motion.h1 {...rise(0.6)} className="mb-1">
          <span
            className="glitch bg-gradient-to-r from-red-500 via-orange-500 to-red-600 bg-clip-text text-4xl font-black text-transparent md:text-5xl"
            data-text="EL GRAN JUEGO"
          >
            EL GRAN JUEGO
          </span>
        </motion.h1>
        <motion.h2 {...rise(0.8)} className="mb-4 text-2xl font-bold tracking-[0.2em] text-red-400 md:text-3xl">
          DEL APOCALIPSIS
        </motion.h2>

        <motion.p {...rise(1)} className="mb-5 text-xs text-gray-300 md:text-sm">
          Zombis. Clima letal. Misterios de radio. Bases que construir.
          <br />
          Y un reloj conectado al mundo real.
        </motion.p>

        <motion.div {...rise(1.1)} className="mb-5 grid w-full grid-cols-4 gap-2">
          {FEATURES.map((f) => (
            <div key={f.label} className="rounded-lg border border-gray-800 bg-gray-900/60 p-2 backdrop-blur-sm">
              <div className="mb-0.5 text-xl">{f.icon}</div>
              <div className="text-[10px] text-gray-400">{f.label}</div>
            </div>
          ))}
        </motion.div>

        <motion.div {...rise(1.4)} className="w-full space-y-2">
          {hasSave && (
            <button
              type="button"
              onClick={() => {
                press('day');
                onStartGame();
              }}
              className="w-full rounded-xl border border-green-500/50 bg-gradient-to-r from-green-700 to-green-600 px-6 py-3 font-bold text-white shadow-lg transition-all hover:from-green-600 hover:to-green-500 active:scale-95"
            >
              💾 CONTINUAR PARTIDA
            </button>
          )}
          <button
            type="button"
            onClick={() => {
              press('day');
              try {
                window.localStorage.removeItem(SAVE_KEY);
              } catch {
                /* sin almacenamiento */
              }
              onStartGame();
            }}
            className="animate-pulse-red w-full rounded-xl border border-red-500/50 bg-gradient-to-r from-red-700 to-red-600 px-6 py-3 font-bold text-white shadow-lg shadow-red-600/30 transition-all hover:from-red-600 hover:to-red-500 active:scale-95"
          >
            🎮 {hasSave ? 'NUEVA PARTIDA' : 'JUGAR'}
          </button>

          <button
            type="button"
            onClick={() => {
              press('select');
              onOpenTracker();
            }}
            className="w-full rounded-xl border border-gray-700/50 bg-gray-800/60 px-6 py-2.5 font-medium text-gray-300 backdrop-blur-sm transition-all hover:bg-gray-700/50 active:scale-95"
          >
            📡 Rastreador del Apocalipsis
          </button>

          <button
            type="button"
            onClick={() => {
              press();
              window.open('/game-standalone.html', '_blank');
            }}
            className="w-full rounded-xl border border-green-700/50 bg-green-900/30 px-6 py-2.5 font-medium text-green-300 transition-all hover:bg-green-800/30 active:scale-95"
          >
            📥 Descargar Juego (HTML)
          </button>
          <button
            type="button"
            onClick={() => {
              press();
              window.open('/download.html', '_blank');
            }}
            className="w-full rounded-xl border border-purple-700/50 bg-purple-900/30 px-6 py-2.5 font-medium text-purple-300 transition-all hover:bg-purple-800/30 active:scale-95"
          >
            📦 Descargar ZIP del Proyecto
          </button>

          <button
            type="button"
            onClick={() => {
              press();
              setShowInstallGuide(true);
            }}
            className="w-full rounded-xl border border-blue-700/50 bg-blue-900/30 px-6 py-2.5 font-medium text-blue-300 transition-all hover:bg-blue-800/30 active:scale-95"
          >
            📱 Instalar en mi Móvil
          </button>
        </motion.div>

        {/* Reloj del Apocalipsis en vivo */}
        <motion.button
          {...rise(1.7)}
          type="button"
          onClick={() => {
            press('select');
            onOpenTracker();
          }}
          className="mt-5 flex items-center gap-3 rounded-xl border border-red-900/50 bg-black/50 px-3 py-2 backdrop-blur active:scale-95"
        >
          <DoomsdayClock seconds={reading.secondsToMidnight} size={58} />
          <div className="text-left">
            <div className="text-[10px] font-bold tracking-widest text-red-400">RELOJ DEL APOCALIPSIS</div>
            <div className="font-mono text-lg font-black text-red-500">
              {reading.secondsToMidnight}s <span className="text-xs font-normal text-gray-400">a medianoche</span>
            </div>
            <div className="text-[10px] text-gray-500">{reading.liveSources}/5 fuentes reales en vivo</div>
          </div>
        </motion.button>

        <motion.div {...rise(1.9)} className="mt-4 rounded-xl border border-red-900/30 bg-red-950/30 p-3">
          <p className="text-xs italic text-red-300">"Y todo esto será principio de dolores." — Mateo 24:8</p>
        </motion.div>

        <div className="mt-4 text-xs text-gray-600">v3.0 — Sonido, efectos y datos en vivo · PWA instalable</div>
      </div>

      {showInstallGuide && <InstallGuide onClose={() => setShowInstallGuide(false)} />}
      <Grain />
    </div>
  );
}
