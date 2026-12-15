import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import type { ReactNode } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import confetti from 'canvas-confetti';
import type { Achievement, Choice, GameEvent, GameResources, GameState, Screen } from '../types/game';
import { locations, radioMessages } from '../data/events';
import {
  applyChoice,
  createInitialState,
  evaluateGameOver,
  getRandomEvent,
  loadSavedState,
  rollWeather,
  SAVE_KEY,
  tryBuild,
} from '../game/engine';
import type { Note } from '../game/engine';
import { categoryMeta, weatherFx } from '../game/meta';
import { audio } from '../audio/audioEngine';
import type { Mood } from '../audio/audioEngine';
import { useDoomsday } from '../hooks/useLiveWorld';
import { headline, liveRadioMessage, liveStormNote } from '../data/realSignals';
import ParticleLayer from './fx/ParticleLayer';
import { FlashOverlay, Grain, LightningLayer, useShake, Vignette } from './fx/ScreenFX';
import type { FlashState } from './fx/ScreenFX';
import HUD, { NavBar } from './game/HUD';
import type { PanelId } from './game/HUD';
import Intro from './game/Intro';
import DayTransition from './game/DayTransition';
import EventView from './game/EventView';
import OutcomeView from './game/OutcomeView';
import GameOver from './game/GameOver';
import PanelHost from './game/Panels';
import LiveTicker from './LiveTicker';

interface GameProps {
  onBack: () => void;
  onGameOver: (score: number, day: number) => void;
  onNavigate: (screen: Screen) => void;
}

type Phase = 'intro' | 'day' | 'event' | 'outcome' | 'over';
type ToastTone = 'info' | 'good' | 'bad' | 'gold';

interface Toast {
  id: number;
  text: string;
  tone: ToastTone;
}

interface Outcome {
  text: string;
  deltas: Partial<GameResources>;
  notes: Note[];
}

/** Duración de la cinemática de cambio de día. */
const DAY_CARD_MS = 3200;

const TOAST_STYLE: Record<ToastTone, string> = {
  info: 'border-gray-600/60 text-white',
  good: 'border-green-500/60 text-green-200',
  bad: 'border-red-500/60 text-red-200',
  gold: 'border-yellow-500/60 text-yellow-200',
};

export default function Game({ onBack, onGameOver, onNavigate }: GameProps) {
  const [saved] = useState(() => loadSavedState());
  const [gameState, setGameState] = useState<GameState>(() => saved ?? createInitialState());
  const [phase, setPhase] = useState<Phase>(saved ? 'day' : 'intro');
  const [event, setEvent] = useState<GameEvent | null>(null);
  const [outcome, setOutcome] = useState<Outcome | null>(null);
  const [panel, setPanel] = useState<PanelId | null>(null);
  const [toasts, setToasts] = useState<Toast[]>([]);
  const [flash, setFlash] = useState<FlashState | null>(null);
  const { controls, shake } = useShake();
  const { reading, snapshot } = useDoomsday();

  // Refs con el último valor: los temporizadores leen estado fresco, no el de cuando se crearon.
  const stateRef = useRef(gameState);
  stateRef.current = gameState;
  const snapRef = useRef(snapshot);
  snapRef.current = snapshot;
  const toastId = useRef(0);
  const choiceLock = useRef(false);
  const wasCritical = useRef(false);

  // ───────────────────────── guardado ─────────────────────────
  useEffect(() => {
    try {
      // Una partida terminada no se puede «continuar».
      if (gameState.isGameOver) window.localStorage.removeItem(SAVE_KEY);
      else window.localStorage.setItem(SAVE_KEY, JSON.stringify(gameState));
    } catch {
      /* sin almacenamiento */
    }
  }, [gameState]);

  // ───────────────────────── ayudas de feedback ─────────────────────────
  const notify = useCallback((text: string, tone: ToastTone = 'info') => {
    const id = ++toastId.current;
    setToasts((t) => [...t.slice(-2), { id, text, tone }]);
    window.setTimeout(() => setToasts((t) => t.filter((x) => x.id !== id)), 3200);
  }, []);

  const doFlash = useCallback((color: string) => {
    setFlash((f) => ({ id: (f?.id ?? 0) + 1, color }));
  }, []);

  const celebrate = useCallback(
    (unlocked: Achievement[]) => {
      unlocked.forEach((a, i) =>
        window.setTimeout(() => {
          audio.sfx('achievement');
          notify(`🏆 Logro: ${a.name}`, 'gold');
        }, 700 + i * 1000),
      );
      if (unlocked.length > 0) {
        void confetti({
          particleCount: 80,
          spread: 75,
          origin: { y: 0.25 },
          colors: ['#facc15', '#ef4444', '#f97316'],
          disableForReducedMotion: true,
        });
      }
    },
    [notify],
  );

  // ───────────────────────── nuevo día ─────────────────────────
  useEffect(() => {
    if (phase !== 'day') return;
    const s = stateRef.current;
    const snap = snapRef.current;

    // El clima y la radio se deciden al empezar el día, para que la cinemática ya los muestre.
    const weather = rollWeather(s.day, liveStormNote(snap));
    const radio = [...s.radioMessages];
    const pending = radioMessages.filter((r) => r.day <= s.day && !radio.some((m) => m.id === r.id));
    if (pending.length > 0 && Math.random() > 0.5) radio.push(pending[0]);
    const live = Math.random() < 0.4 ? liveRadioMessage(snap, s.day, radio.map((m) => m.id)) : null;
    if (live) radio.push(live);
    setGameState((p) => ({ ...p, weather, radioMessages: radio }));

    const t = window.setTimeout(() => {
      const cur = stateRef.current;
      choiceLock.current = false;
      setEvent(getRandomEvent(cur.day, cur.eventHistory, cur.zombieThreat));
      setOutcome(null);
      setPhase('event');
      if (live) {
        audio.sfx('radio', { delay: 0.4 });
        notify('📡 Señal de radio REAL recibida', 'gold');
      }
    }, DAY_CARD_MS);
    return () => window.clearTimeout(t);
  }, [phase, notify]);

  // ───────────────────────── ambiente sonoro ─────────────────────────
  const res = gameState.resources;
  const critical = res.health <= 25 || res.food <= 15 || res.water <= 15 || res.morale <= 15;

  const mood: Mood = useMemo(() => {
    if (phase === 'over') return 'dead';
    if (phase === 'intro') return 'menu';
    if ((phase === 'event' || phase === 'outcome') && event && !panel) {
      const m = categoryMeta(event.category).mood;
      return m === 'calm' && critical ? 'tense' : m;
    }
    return critical ? 'tense' : 'calm';
  }, [phase, event, panel, critical]);

  useEffect(() => {
    audio.setMood(mood);
  }, [mood]);

  useEffect(() => {
    audio.setWeather(gameState.weather.type);
  }, [gameState.weather.type]);

  const heartbeat = res.health <= 25 && phase !== 'intro' && phase !== 'over';
  useEffect(() => {
    audio.setHeartbeat(heartbeat);
  }, [heartbeat]);

  useEffect(
    () => () => {
      audio.setHeartbeat(false);
      audio.setWeather('clear');
    },
    [],
  );

  useEffect(() => {
    if (critical && !wasCritical.current && phase !== 'intro' && phase !== 'over') {
      audio.sfx('warning');
      notify('⚠️ ¡Recursos críticos!', 'bad');
    }
    wasCritical.current = critical;
  }, [critical, phase, notify]);

  // ───────────────────────── acciones ─────────────────────────
  const handleChoice = (choice: Choice) => {
    if (choiceLock.current || !event) return;
    choiceLock.current = true;

    const r = applyChoice(stateRef.current, choice, event);
    setGameState(r.next);
    setOutcome({ text: choice.outcome, deltas: r.deltas, notes: r.notes });
    setPhase('outcome');

    // Sonido según lo que ocurre en la escena.
    const cat = event.category;
    if (cat === 'zombie') audio.sfx('zombie', { delay: 0.1 });
    if (r.fought || cat === 'combat') [0, 0.22, 0.42].forEach((d) => audio.sfx('gunshot', { delay: d }));
    if ((r.deltas.fuel ?? 0) <= -12 && (r.deltas.materials ?? 0) <= -8) audio.sfx('explosion', { delay: 0.5 });
    if (cat === 'weather') audio.sfx('thunder');
    if (cat === 'radio') audio.sfx('radio');

    // Daño y curación se sienten en pantalla.
    const hp = r.deltas.health ?? 0;
    const morale = r.deltas.morale ?? 0;
    if (hp < 0) {
      audio.sfx('hurt', { delay: 0.15 });
      doFlash('rgba(220,38,38,0.55)');
      shake(Math.min(1.7, 0.6 + Math.abs(hp) / 12));
    } else if (hp > 0 || morale >= 15) {
      audio.sfx('heal', { delay: 0.1 });
      doFlash('rgba(34,197,94,0.28)');
    } else if (morale <= -15) {
      doFlash('rgba(76,29,149,0.4)');
      shake(0.6);
    }

    r.notes.forEach((n, i) =>
      window.setTimeout(() => {
        audio.sfx(n.kind === 'discover' ? 'discover' : 'select');
        notify(n.text, 'info');
      }, 900 + i * 700),
    );
    celebrate(r.unlocked);
  };

  const handleContinue = () => {
    const reason = evaluateGameOver(stateRef.current.resources);
    if (reason) {
      setGameState((p) => ({ ...p, isGameOver: true, gameOverReason: reason, gameOverType: 'death' }));
      setPhase('over');
      return;
    }
    setEvent(null);
    setPhase('day');
  };

  const handleBuild = (id: string) => {
    const r = tryBuild(stateRef.current, id);
    if (!r.message) return;
    if (!r.ok) {
      audio.sfx('warning');
      notify(r.message, 'bad');
      return;
    }
    setGameState(r.next);
    audio.sfx('build');
    notify(r.message, 'good');
    celebrate(r.unlocked);
  };

  const restart = () => {
    choiceLock.current = false;
    setGameState(createInitialState());
    setEvent(null);
    setOutcome(null);
    setPanel(null);
    setPhase('intro');
  };

  // ───────────────────────── vista ─────────────────────────
  const minVital = Math.min(res.health, res.food, res.water, res.morale);
  const danger = phase === 'intro' || phase === 'over' || minVital >= 30 ? 0 : (30 - minVital) / 30;

  let body: ReactNode;
  if (phase === 'intro') {
    body = <Intro key="intro" doomSeconds={reading.secondsToMidnight} onFinish={() => setPhase('day')} />;
  } else if (phase === 'over') {
    body = (
      <GameOver
        key="over"
        state={gameState}
        onRetry={restart}
        onMenu={() => onGameOver(stateRef.current.score, stateRef.current.day)}
      />
    );
  } else if (panel) {
    body = <PanelHost key={panel} panel={panel} state={gameState} onClose={() => setPanel(null)} onBuild={handleBuild} />;
  } else if (phase === 'day') {
    body = (
      <DayTransition
        key={`day-${gameState.day}`}
        day={gameState.day}
        weather={gameState.weather}
        survivors={gameState.survivors.length}
        headline={headline(snapshot)}
      />
    );
  } else {
    const threatTone = gameState.zombieThreat >= 70 ? 'text-red-400' : gameState.zombieThreat >= 40 ? 'text-orange-400' : '';
    body = (
      <motion.div key="main" className="relative z-10 flex min-h-screen flex-col" initial={{ opacity: 0 }} animate={{ opacity: 1 }} exit={{ opacity: 0 }}>
        <HUD state={gameState} doomSeconds={reading.secondsToMidnight} onBack={onBack} onClock={() => onNavigate('tracker')} />

        <div className="flex flex-1 flex-col justify-center p-4">
          <AnimatePresence mode="wait">
            {phase === 'event' && event && <EventView key={`e-${event.id}`} event={event} weather={gameState.weather} onChoose={handleChoice} />}
            {phase === 'outcome' && event && outcome && (
              <OutcomeView
                key={`o-${event.id}`}
                event={event}
                weather={gameState.weather}
                text={outcome.text}
                deltas={outcome.deltas}
                notes={outcome.notes}
                onContinue={handleContinue}
              />
            )}
          </AnimatePresence>
        </div>

        <div className="sticky bottom-0 z-20 bg-black/85 backdrop-blur-sm">
          <NavBar onOpen={setPanel} />
          <LiveTicker snapshot={snapshot} className="border-y border-gray-800/60" />
          <div className="flex justify-between p-3 text-xs text-gray-500">
            <span>📍 {locations.find((l) => l.id === gameState.currentLocation)?.name || 'Refugio'}</span>
            <span className={threatTone}>🧟 Amenaza: {gameState.zombieThreat}%</span>
            <span>🎒 {gameState.discoveredLocations.length} zonas</span>
          </div>
        </div>
      </motion.div>
    );
  }

  return (
    <>
      <motion.div animate={controls} className="relative min-h-screen overflow-hidden bg-[#0a0a0a] text-gray-100">
        {/* Ambiente: partículas según el clima del día */}
        <div className="pointer-events-none fixed inset-0 z-0">
          <ParticleLayer mode={weatherFx(gameState.weather.type)} intensity={0.9} />
        </div>
        <AnimatePresence mode="wait">{body}</AnimatePresence>
      </motion.div>

      {/* Capas de pantalla: fuera del contenedor que se sacude para no desplazarlas */}
      <Vignette danger={danger} />
      <Grain />
      <FlashOverlay flash={flash} />
      <LightningLayer active={gameState.weather.type === 'storm' && phase !== 'intro' && phase !== 'over'} />

      <div className="pointer-events-none fixed inset-x-0 top-3 z-50 flex flex-col items-center gap-2 px-4">
        <AnimatePresence>
          {toasts.map((t) => (
            <motion.div
              key={t.id}
              initial={{ opacity: 0, y: -20, scale: 0.9 }}
              animate={{ opacity: 1, y: 0, scale: 1 }}
              exit={{ opacity: 0, y: -10 }}
              className={`rounded-xl border bg-gray-950/95 px-4 py-2 text-sm shadow-xl ${TOAST_STYLE[t.tone]}`}
            >
              {t.text}
            </motion.div>
          ))}
        </AnimatePresence>
      </div>
    </>
  );
}
