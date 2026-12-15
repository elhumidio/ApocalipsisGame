import { useEffect, useState } from 'react';
import type { ReactNode } from 'react';
import { motion } from 'framer-motion';
import type { GameResources, GameState } from '../../types/game';
import { locations } from '../../data/events';
import { RESOURCE_META } from '../../game/meta';
import { audio } from '../../audio/audioEngine';
import type { PanelId } from './HUD';

// ───────────────────────── piezas comunes ─────────────────────────

function Shell({ title, onClose, children }: { title: string; onClose: () => void; children: ReactNode }) {
  return (
    <motion.div
      className="relative z-10 min-h-screen p-4"
      initial={{ opacity: 0, x: 36 }}
      animate={{ opacity: 1, x: 0 }}
      exit={{ opacity: 0, x: -36 }}
      transition={{ duration: 0.35, ease: 'easeOut' }}
    >
      <div className="mb-4 flex items-center justify-between">
        <h2 className="text-xl font-bold text-white">{title}</h2>
        <button
          type="button"
          onClick={() => {
            audio.sfx('back');
            onClose();
          }}
          className="rounded-lg bg-gray-800 px-4 py-2 text-sm text-gray-300 transition active:scale-95"
        >
          ← Volver
        </button>
      </div>
      {children}
    </motion.div>
  );
}

function Row({ i, className = '', children }: { i: number; className?: string; children: ReactNode }) {
  return (
    <motion.div
      initial={{ opacity: 0, y: 14 }}
      animate={{ opacity: 1, y: 0 }}
      transition={{ delay: Math.min(i, 10) * 0.05 }}
      className={`rounded-xl border bg-gray-900/60 p-4 backdrop-blur-sm ${className}`}
    >
      {children}
    </motion.div>
  );
}

function Empty({ icon, text }: { icon: string; text: string }) {
  return (
    <div className="py-12 text-center text-gray-500">
      <div className="mb-4 animate-float text-5xl">{icon}</div>
      <p>{text}</p>
    </div>
  );
}

/** Texto que «se descifra»: empieza como estática y se va revelando. Se recuerda lo ya descifrado. */
const decodedIds = new Set<string>();
const GLYPHS = '█▓▒░#%&@$01';

function Scramble({ id, text }: { id: string; text: string }) {
  const [out, setOut] = useState(decodedIds.has(id) ? text : '');
  useEffect(() => {
    if (decodedIds.has(id)) {
      setOut(text);
      return;
    }
    let frame = 0;
    const total = Math.max(24, Math.min(60, Math.ceil(text.length / 4)));
    const timer = window.setInterval(() => {
      frame++;
      const reveal = Math.floor((frame / total) * text.length);
      setOut(
        text
          .split('')
          .map((ch, n) => (n < reveal || ch === ' ' ? ch : GLYPHS[Math.floor(Math.random() * GLYPHS.length)]))
          .join(''),
      );
      if (frame >= total) {
        window.clearInterval(timer);
        decodedIds.add(id);
        setOut(text);
      }
    }, 40);
    return () => window.clearInterval(timer);
  }, [id, text]);
  return <>{out}</>;
}

// ───────────────────────── paneles ─────────────────────────

interface Props {
  panel: PanelId;
  state: GameState;
  onClose: () => void;
  onBuild: (id: string) => void;
}

export default function PanelHost({ panel, state, onClose, onBuild }: Props) {
  switch (panel) {
    case 'map':
      return (
        <Shell title="🗺️ Mapa" onClose={onClose}>
          <div className="grid gap-3">
            {locations
              .filter((l) => state.discoveredLocations.includes(l.id))
              .map((loc, i) => {
                const here = loc.id === state.currentLocation;
                return (
                  <Row key={loc.id} i={i} className={here ? 'border-red-600/60 bg-red-950/30' : 'border-gray-800'}>
                    <div className="flex items-center gap-3">
                      <span className="text-3xl">{loc.icon}</span>
                      <div className="flex-1">
                        <div className="flex items-center gap-2">
                          <h3 className="font-bold text-white">{loc.name}</h3>
                          {here && <span className="rounded bg-red-600/20 px-2 py-0.5 text-xs text-red-400">📍 AQUÍ</span>}
                        </div>
                        <p className="text-sm text-gray-400">{loc.description}</p>
                        <div className="mt-2 flex gap-2">
                          <span className="rounded bg-gray-800 px-2 py-0.5 text-xs text-gray-400">⚠️ {'🔴'.repeat(loc.danger)}</span>
                          <span className="rounded bg-gray-800 px-2 py-0.5 text-xs text-gray-400">🧟 Nivel: {loc.zombieLevel}</span>
                        </div>
                      </div>
                    </div>
                  </Row>
                );
              })}
          </div>
        </Shell>
      );

    case 'base':
      return (
        <Shell title="🏗️ Base" onClose={onClose}>
          <div className="grid gap-3">
            {state.baseUpgrades.map((up, i) => {
              const costs = Object.entries(up.cost) as [keyof GameResources, number][];
              const affordable = costs.every(([k, v]) => state.resources[k] >= v);
              return (
                <Row key={up.id} i={i} className={up.built ? 'border-green-800/50' : 'border-gray-800'}>
                  <div className="mb-2 flex items-center justify-between">
                    <div className="flex items-center gap-3">
                      <span className="text-3xl">{up.icon}</span>
                      <div>
                        <h3 className="font-bold text-white">{up.name}</h3>
                        <p className="text-xs text-gray-400">{up.description}</p>
                      </div>
                    </div>
                    <span className="text-xs text-gray-500">
                      Nv. {up.level}/{up.maxLevel}
                    </span>
                  </div>
                  {!up.built && up.level < up.maxLevel && (
                    <button
                      type="button"
                      disabled={!affordable}
                      onClick={() => onBuild(up.id)}
                      className={`mt-2 flex w-full flex-wrap items-center justify-center gap-x-2 rounded-lg py-2 text-sm font-bold text-white transition active:scale-95 ${
                        affordable ? 'bg-red-700 hover:bg-red-600' : 'cursor-not-allowed bg-gray-800 opacity-70'
                      }`}
                    >
                      Construir
                      {costs.map(([k, v]) => (
                        <span key={k} className={state.resources[k] >= v ? 'text-gray-200' : 'text-red-400'}>
                          {RESOURCE_META[k].icon}
                          {v}
                        </span>
                      ))}
                    </button>
                  )}
                  {up.built && <div className="mt-2 text-xs text-green-400">✅ Construido</div>}
                </Row>
              );
            })}
          </div>
        </Shell>
      );

    case 'survivors':
      return (
        <Shell title="👥 Supervivientes" onClose={onClose}>
          {state.survivors.length === 0 ? (
            <Empty icon="👥" text="No has reclutado a nadie aún." />
          ) : (
            <div className="grid gap-3">
              {state.survivors.map((s, i) => (
                <Row key={s.id} i={i} className="border-gray-800">
                  <div className="flex items-center gap-3">
                    <span className="text-4xl">{s.avatar}</span>
                    <div className="flex-1">
                      <h3 className="font-bold text-white">{s.name}</h3>
                      <p className="text-xs text-gray-400">{s.description}</p>
                      <div className="mt-2 flex gap-2">
                        <span className="rounded bg-blue-600/20 px-2 py-0.5 text-xs text-blue-400">{s.skill}</span>
                        <span className="rounded bg-green-600/20 px-2 py-0.5 text-xs text-green-400">❤️ {s.health}%</span>
                        <span className="rounded bg-purple-600/20 px-2 py-0.5 text-xs text-purple-400">🤝 {s.loyalty}%</span>
                      </div>
                    </div>
                  </div>
                </Row>
              ))}
            </div>
          )}
        </Shell>
      );

    case 'achievements': {
      const n = state.achievements.filter((a) => a.unlocked).length;
      return (
        <Shell title={`🏆 Logros ${n}/${state.achievements.length}`} onClose={onClose}>
          <div className="grid gap-3">
            {state.achievements.map((a, i) => (
              <Row key={a.id} i={i} className={a.unlocked ? 'border-yellow-600/50 bg-yellow-950/20' : 'border-gray-800 opacity-50'}>
                <div className="flex items-center gap-3">
                  <span className={`text-3xl ${a.unlocked ? '' : 'grayscale'}`}>{a.icon}</span>
                  <div>
                    <h3 className="font-bold text-white">{a.name}</h3>
                    <p className="text-xs text-gray-400">{a.description}</p>
                    {a.unlocked && <span className="text-xs text-yellow-400">✅ Desbloqueado</span>}
                  </div>
                </div>
              </Row>
            ))}
          </div>
        </Shell>
      );
    }

    case 'radio':
      return (
        <Shell title="📻 Radio" onClose={onClose}>
          {state.radioMessages.length === 0 ? (
            <Empty icon="📻" text="Solo estática por ahora..." />
          ) : (
            <div className="grid gap-3">
              {[...state.radioMessages].reverse().map((m, i) => {
                const live = m.id.startsWith('live-');
                return (
                  <Row key={m.id} i={i} className={live ? 'border-red-800/60 bg-red-950/20' : 'border-gray-800'}>
                    <div className="mb-2 flex flex-wrap items-center gap-2">
                      <span
                        className={`rounded px-2 py-0.5 text-xs ${
                          m.type === 'warning'
                            ? 'bg-red-600/20 text-red-400'
                            : m.type === 'help'
                              ? 'bg-green-600/20 text-green-400'
                              : m.type === 'intel'
                                ? 'bg-blue-600/20 text-blue-400'
                                : 'bg-purple-600/20 text-purple-400'
                        }`}
                      >
                        {m.type === 'warning' ? '⚠️' : m.type === 'help' ? '🆘' : m.type === 'intel' ? '🔍' : '👁️'} {m.type}
                      </span>
                      {live && <span className="rounded bg-red-700 px-2 py-0.5 text-[10px] font-bold text-white">📡 SEÑAL REAL</span>}
                      <span className="text-xs text-gray-500">Día {m.day}</span>
                    </div>
                    <p className="font-mono text-sm italic text-gray-300">
                      "<Scramble id={m.id} text={m.message} />"
                    </p>
                    <p className="mt-2 text-xs text-gray-500">— {m.sender}</p>
                  </Row>
                );
              })}
            </div>
          )}
        </Shell>
      );
  }
}
