import { useEffect, useState } from 'react';
import type { ReactNode } from 'react';
import { motion } from 'framer-motion';
import { useDoomsday, refreshLive } from '../hooks/useLiveWorld';
import type { LiveSnapshot, SourceId } from '../data/liveWorld';
import { OFFICIAL_CLOCK, SIGNAL_META } from '../data/doomsday';
import type { LiveSignalKey } from '../data/doomsday';
import { magnitudeTone, timeAgo } from '../utils/format';
import { audio } from '../audio/audioEngine';
import DoomsdayClock from './DoomsdayClock';
import LiveTicker from './LiveTicker';
import SoundToggle from './SoundToggle';

interface TrackerProps {
  onBack: () => void;
}

// ───────────────────────── datos de referencia (no en vivo) ─────────────────────────
// Los eclipses son cálculos astronómicos: se conocen con años de antelación.

const eclipseData = [
  { date: '2024-04-08', type: 'Solar Total', location: 'México, EE.UU. y Canadá', description: 'Gran eclipse solar total cruzó Norteamérica.', severity: 'high' as const },
  { date: '2025-03-29', type: 'Solar Parcial', location: 'Europa, África, Norteamérica', description: 'Eclipse solar parcial visible desde varios continentes.', severity: 'medium' as const },
  { date: '2025-09-21', type: 'Solar Parcial', location: 'Pacífico Sur, Nueva Zelanda, Antártida', description: 'Eclipse solar parcial en el hemisferio sur.', severity: 'medium' as const },
  { date: '2026-08-12', type: 'Solar Total', location: 'Ártico, Islandia, España', description: 'Eclipse total que cruza Groenlandia, Islandia y el norte de España.', severity: 'high' as const },
  { date: '2027-02-06', type: 'Solar Anular', location: 'Sudamérica, Atlántico, África', description: 'Eclipse anular: el «anillo de fuego».', severity: 'medium' as const },
  { date: '2027-08-02', type: 'Solar Total', location: 'España, Norte de África, Oriente Medio', description: 'El eclipse del siglo: hasta 6 min 23 s de totalidad cerca de Luxor.', severity: 'high' as const },
];

const bloodMoonData = [
  { date: '2025-03-14', name: 'Luna de Sangre', description: 'Eclipse lunar total. La luna se tiñó de rojo cobrizo.', visible: 'Américas' },
  { date: '2025-09-07', name: 'Luna de Sangre', description: 'Eclipse lunar total, visible en el este del mundo.', visible: 'Asia, África, Europa, Australia' },
  { date: '2026-03-03', name: 'Luna de Sangre', description: 'Eclipse lunar total con luna roja intensa.', visible: 'Pacífico, Asia, Australia, Américas' },
  { date: '2026-08-28', name: 'Eclipse lunar parcial', description: 'Gran eclipse parcial: casi toda la luna entra en la sombra.', visible: 'Américas, Europa, África' },
];

// Cifras aproximadas, a modo de referencia: NO se actualizan en vivo.
const warData = [
  { name: 'Conflicto Rusia-Ucrania', startYear: 2022, status: 'Activo', region: 'Europa del Este', casualties: '500,000+', description: 'Mayor conflicto en Europa desde la Segunda Guerra Mundial.' },
  { name: 'Conflicto Israel-Gaza', startYear: 2023, status: 'Activo', region: 'Medio Oriente', casualties: '50,000+', description: 'Escalada masiva con riesgo de expansión regional.' },
  { name: 'Guerra Civil de Sudán', startYear: 2023, status: 'Activo', region: 'África', casualties: '150,000+', description: 'Crisis humanitaria con millones de desplazados.' },
  { name: 'Tensiones China-Taiwán', startYear: 2022, status: 'Escalando', region: 'Asia-Pacífico', casualties: 'N/A', description: 'Ejercicios militares chinos alrededor de Taiwán.' },
];

const otherSigns = [
  { title: 'Erupción Hunga Tonga', date: '2022', category: 'Volcanes', description: 'La erupción submarina más potente en décadas.', icon: '🌋' },
  { title: 'Olas de calor récord', date: '2024', category: 'Clima', description: 'Temperaturas globales rompieron récords 14 meses seguidos.', icon: '🔥' },
  { title: 'Terremoto Turquía', date: '2023', category: 'Terremotos', description: 'Magnitud 7.8. Más de 50,000 muertos.', icon: '💀' },
  { title: 'Incendios masivos', date: '2024', category: 'Clima', description: 'Incendios devastadores en Canadá, Chile, Grecia y Hawái.', icon: '🔥' },
  { title: 'Inestabilidad económica', date: '2024', category: 'Economía', description: 'Inflación global, deudas récord, riesgo de colapso.', icon: '💸' },
  { title: 'Ciberataques globales', date: '2024', category: 'Tecnología', description: 'Ataques a infraestructura crítica mundial.', icon: '💻' },
];

/** Próximos primero (del más cercano al más lejano) y después los pasados (del más reciente al más antiguo). */
function upcomingFirst<T extends { date: string }>(list: T[]): T[] {
  const today = new Date().toISOString().slice(0, 10);
  const next = list.filter((x) => x.date >= today).sort((a, b) => a.date.localeCompare(b.date));
  const past = list.filter((x) => x.date < today).sort((a, b) => b.date.localeCompare(a.date));
  return [...next, ...past];
}

/** «en 3 d», «hace 2 meses»… relativo a hoy. */
function relativeDate(iso: string): { label: string; past: boolean } {
  const days = Math.round((Date.parse(`${iso}T12:00:00Z`) - Date.now()) / 86_400_000);
  if (days === 0) return { label: 'hoy', past: false };
  const abs = Math.abs(days);
  const span = abs >= 365 ? `${(abs / 365).toFixed(1)} años` : abs >= 60 ? `${Math.round(abs / 30)} meses` : `${abs} d`;
  return days > 0 ? { label: `en ${span}`, past: false } : { label: `hace ${span}`, past: true };
}

// ───────────────────────── señales en vivo ─────────────────────────

const SIGNAL_SOURCE: Record<LiveSignalKey, SourceId> = {
  seismic: 'quakes',
  natural: 'natural',
  space: 'space',
  asteroids: 'asteroids',
  market: 'market',
};

function describeSignal(key: LiveSignalKey, s: LiveSnapshot): string {
  switch (key) {
    case 'seismic': {
      const now = Date.now();
      const recent = s.quakes.filter((q) => now - q.time < 86_400_000);
      if (recent.length === 0) return 'Sin datos';
      const max = Math.max(...recent.map((q) => q.mag));
      return `M${max.toFixed(1)} máx · ${recent.filter((q) => q.mag >= 5).length} de M5+ en 24 h`;
    }
    case 'natural':
      return `${s.hazards.filter((h) => h.categoryId === 'severeStorms').length} tormentas · ${s.wildfireCount} incendios (30 d)`;
    case 'space':
      return s.space ? `Kp ${s.space.kp?.toFixed(1) ?? '—'} · G${s.space.g} S${s.space.s} R${s.space.r}` : 'Sin datos';
    case 'asteroids':
      return s.asteroids
        ? `${s.asteroids.total} hoy · ${s.asteroids.hazardous} peligrosos · el más cercano a ${s.asteroids.closestLunar?.toFixed(1) ?? '—'} LD`
        : 'Sin datos';
    case 'market':
      return s.market ? `${s.market.value}/100 · ${s.market.label}` : 'Sin datos';
  }
}

function freshness(source: SourceId, s: LiveSnapshot): { text: string; tone: string } {
  const at = s.fetchedAt[source];
  if (s.errors[source]) {
    return { text: at ? `⚠️ falló · caché ${timeAgo(at)}` : '⚠️ sin conexión', tone: 'text-orange-400' };
  }
  if (at) return { text: `🟢 ${timeAgo(at)}`, tone: 'text-green-400' };
  return { text: s.loading ? '⏳ consultando…' : '⚪ sin datos', tone: 'text-gray-500' };
}

// ───────────────────────── pantalla ─────────────────────────

const TABS = [
  { id: 'terremotos', label: '🌍', name: 'Sismos', live: true },
  { id: 'naturaleza', label: '🌪️', name: 'Naturaleza', live: true },
  { id: 'espacio', label: '☀️', name: 'Espacio', live: true },
  { id: 'eclipses', label: '🌑', name: 'Eclipses', live: false },
  { id: 'lunas', label: '🔴', name: 'Lunas', live: false },
  { id: 'guerras', label: '⚔️', name: 'Guerras', live: false },
  { id: 'otras', label: '☠️', name: 'Otras', live: false },
] as const;

type TabId = (typeof TABS)[number]['id'];

function Card({ i = 0, className = '', children }: { i?: number; className?: string; children: ReactNode }) {
  return (
    <motion.div
      initial={{ opacity: 0, y: 12 }}
      animate={{ opacity: 1, y: 0 }}
      transition={{ delay: Math.min(i, 8) * 0.04 }}
      className={`rounded-xl border bg-gray-900/50 p-3 ${className}`}
    >
      {children}
    </motion.div>
  );
}

function Verse({ children, tone }: { children: ReactNode; tone: string }) {
  return (
    <div className={`rounded-xl border p-3 ${tone}`}>
      <p className="text-xs italic">{children}</p>
    </div>
  );
}

export default function Tracker({ onBack }: TrackerProps) {
  const { reading, snapshot } = useDoomsday();
  const [tab, setTab] = useState<TabId>('terremotos');

  useEffect(() => {
    audio.setMood('mystery');
  }, []);

  const now = Date.now();
  const recentQuakes = snapshot.quakes.filter((q) => now - q.time < 86_400_000);
  const diff = reading.secondsToMidnight - reading.officialSeconds;

  const formatDate = (ts: number) =>
    new Date(ts).toLocaleDateString('es-ES', { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' });

  return (
    <div className="flex min-h-screen flex-col bg-[#0a0a0a] text-gray-100">
      <header className="sticky top-0 z-20 border-b border-red-900/30 bg-black/90 backdrop-blur-sm">
        <div className="flex items-center justify-between px-4 py-3">
          <button
            type="button"
            onClick={() => {
              audio.sfx('back');
              onBack();
            }}
            className="rounded-lg bg-gray-800 px-3 py-1.5 text-sm text-gray-300 active:scale-95"
          >
            ← Volver
          </button>
          <h1 className="text-lg font-bold text-red-400">📡 Rastreador</h1>
          <div className="flex items-center gap-1">
            <SoundToggle />
            <button
              type="button"
              aria-label="Actualizar datos"
              title="Actualizar datos"
              onClick={() => {
                audio.sfx('radio');
                void refreshLive(true);
              }}
              className="rounded bg-gray-800/80 px-2 py-1 text-xs text-gray-300 active:scale-90"
            >
              <span className={`inline-block ${snapshot.loading ? 'animate-spin' : ''}`}>🔄</span>
            </button>
          </div>
        </div>
        <LiveTicker snapshot={snapshot} className="border-t border-gray-800/60 bg-black/60" />
      </header>

      {/* ───── Reloj del Apocalipsis ───── */}
      <div className="px-4 pt-4">
        <motion.div
          initial={{ opacity: 0, scale: 0.97 }}
          animate={{ opacity: 1, scale: 1 }}
          className="relative overflow-hidden rounded-2xl border border-red-900/40 bg-gradient-to-b from-red-950/40 via-black to-black p-4"
        >
          <div className="absolute -top-16 left-1/2 h-40 w-40 -translate-x-1/2 rounded-full bg-red-600/20 blur-3xl" />
          <div className="relative flex flex-col items-center gap-3 sm:flex-row sm:justify-center sm:gap-6">
            <DoomsdayClock seconds={reading.secondsToMidnight} size={190} />
            <div className="text-center sm:text-left">
              <div className="text-[10px] font-bold tracking-[0.25em] text-red-400">RELOJ DEL APOCALIPSIS · EN VIVO</div>
              <div className="text-glow-red font-mono text-4xl font-black tabular-nums text-red-500">
                {reading.secondsToMidnight}
                <span className="ml-1 text-lg">s</span>
              </div>
              <div className="text-xs text-gray-400">para la medianoche</div>
              <div className={`mt-1 text-xs font-semibold ${diff < 0 ? 'text-red-400' : diff > 0 ? 'text-green-400' : 'text-gray-400'}`}>
                {diff === 0 ? 'Igual que la lectura oficial' : `${diff > 0 ? '+' : '−'}${Math.abs(diff)} s vs. lectura oficial (${diff > 0 ? 'más lejos' : 'más cerca'})`}
              </div>
              <div className="mt-2 h-2 w-full min-w-[11rem] overflow-hidden rounded-full bg-gray-800">
                <motion.div
                  className="h-full rounded-full bg-gradient-to-r from-orange-500 to-red-600"
                  initial={false}
                  animate={{ width: `${reading.index}%` }}
                  transition={{ type: 'spring', stiffness: 80, damping: 18 }}
                />
              </div>
              <div className="mt-1 text-[11px] text-gray-500">Índice Apocalipsis {reading.index.toFixed(0)}% · {reading.liveSources}/5 fuentes en vivo</div>
            </div>
          </div>
          <p className="relative mt-3 text-center text-[10px] leading-snug text-gray-500">
            Lectura oficial: <b className="text-gray-300">{OFFICIAL_CLOCK.seconds} s</b> ({OFFICIAL_CLOCK.announced}) ·{' '}
            <a href={OFFICIAL_CLOCK.url} target="_blank" rel="noopener noreferrer" className="text-red-400 underline">
              {OFFICIAL_CLOCK.source}
            </a>
            . La aguja en vivo es una <b>estimación lúdica</b> que ajusta esa lectura con datos reales; no es la medición oficial.
          </p>
        </motion.div>
      </div>

      {/* ───── Señales que mueven la aguja ───── */}
      <div className="grid grid-cols-1 gap-2 px-4 pt-3 sm:grid-cols-2">
        {(Object.keys(SIGNAL_META) as LiveSignalKey[]).map((key, i) => {
          const meta = SIGNAL_META[key];
          const fresh = freshness(SIGNAL_SOURCE[key], snapshot);
          const value = reading.signals[key];
          return (
            <Card key={key} i={i} className="border-gray-800">
              <div className="flex items-center justify-between">
                <div className="text-sm font-semibold text-white">
                  {meta.icon} {meta.label}
                </div>
                <div className={`text-[10px] ${fresh.tone}`}>{fresh.text}</div>
              </div>
              <div className="mt-1.5 h-1.5 overflow-hidden rounded-full bg-gray-800">
                <motion.div
                  className={`h-full rounded-full ${value > 0.66 ? 'bg-red-500' : value > 0.4 ? 'bg-orange-500' : 'bg-green-500'}`}
                  initial={false}
                  animate={{ width: `${Math.round(value * 100)}%` }}
                  transition={{ type: 'spring', stiffness: 100, damping: 18 }}
                />
              </div>
              <div className="mt-1 flex items-center justify-between gap-2 text-[11px] text-gray-400">
                <span className="truncate">{describeSignal(key, snapshot)}</span>
                <span className="shrink-0 text-gray-600">{meta.source}</span>
              </div>
            </Card>
          );
        })}
      </div>

      {/* ───── Pestañas ───── */}
      <div className="no-scrollbar mt-3 flex gap-2 overflow-x-auto px-4 pb-2">
        {TABS.map((t) => (
          <button
            key={t.id}
            type="button"
            onClick={() => {
              audio.sfx('click');
              setTab(t.id);
            }}
            className={`flex-shrink-0 rounded-lg px-3 py-2 text-sm font-medium transition-all active:scale-95 ${
              tab === t.id ? 'bg-red-600 text-white' : 'border border-gray-700/50 bg-gray-800/50 text-gray-400'
            }`}
          >
            {t.label} <span className="text-xs opacity-80">{t.name}</span>
            {t.live && <span className="ml-1 inline-block h-1.5 w-1.5 rounded-full bg-green-400 align-middle" />}
          </button>
        ))}
      </div>

      <div className="flex-1 space-y-3 px-4 py-3">
        {tab === 'terremotos' && (
          <>
            <h3 className="text-sm font-bold text-white">
              Últimas 24 h (M4.5+) <span className="ml-1 text-xs font-normal text-gray-500">· USGS en vivo</span>
            </h3>
            {recentQuakes.length === 0 ? (
              <Card className="border-gray-800 text-center text-sm text-gray-500">{snapshot.loading ? '🌍 Consultando sismógrafos…' : 'Sin datos de sismos por ahora.'}</Card>
            ) : (
              recentQuakes.map((q, i) => {
                const tone = magnitudeTone(q.mag);
                return (
                  <motion.a
                    key={q.id}
                    href={q.url}
                    target="_blank"
                    rel="noopener noreferrer"
                    initial={{ opacity: 0, y: 12 }}
                    animate={{ opacity: 1, y: 0 }}
                    transition={{ delay: Math.min(i, 8) * 0.04 }}
                    className="block rounded-xl border border-gray-800 bg-gray-900/50 p-3 active:scale-[0.98]"
                  >
                    <div className="flex items-center gap-3">
                      <div className={`flex h-12 w-12 items-center justify-center rounded-full border text-sm font-bold ${tone.bg} ${tone.text} ${tone.ring}`}>{q.mag.toFixed(1)}</div>
                      <div className="min-w-0 flex-1">
                        <div className="truncate text-sm font-medium text-white">{q.place}</div>
                        <div className="text-xs text-gray-500">
                          {timeAgo(q.time)} · {formatDate(q.time)} · prof. {Math.round(q.depth)} km {q.tsunami && <span className="text-cyan-400">🌊 alerta tsunami</span>}
                        </div>
                      </div>
                    </div>
                  </motion.a>
                );
              })
            )}
            {snapshot.notable.length > 0 && (
              <>
                <h3 className="pt-2 text-sm font-bold text-white">Significativos del último mes</h3>
                {snapshot.notable.map((q, i) => {
                  const tone = magnitudeTone(q.mag);
                  return (
                    <Card key={q.id} i={i} className="border-gray-800">
                      <div className="flex items-center gap-3">
                        <div className={`flex h-10 w-10 items-center justify-center rounded-full border text-xs font-bold ${tone.bg} ${tone.text} ${tone.ring}`}>{q.mag.toFixed(1)}</div>
                        <div className="min-w-0 flex-1">
                          <div className="truncate text-sm text-white">{q.place}</div>
                          <div className="text-xs text-gray-500">{formatDate(q.time)}</div>
                        </div>
                      </div>
                    </Card>
                  );
                })}
              </>
            )}
          </>
        )}

        {tab === 'naturaleza' && (
          <>
            <h3 className="text-sm font-bold text-white">
              Eventos naturales activos <span className="ml-1 text-xs font-normal text-gray-500">· NASA EONET en vivo</span>
            </h3>
            <Card className="border-orange-900/40 bg-orange-950/20">
              <div className="flex items-center gap-3">
                <span className="text-3xl">🔥</span>
                <div>
                  <div className="text-sm font-bold text-orange-300">
                    {snapshot.wildfireCount}
                    {snapshot.wildfireCount >= 100 ? '+' : ''} incendios con actividad en 30 días
                  </div>
                  <div className="text-xs text-gray-500">Detectados por satélite · se muestra el total, no cada foco</div>
                </div>
              </div>
            </Card>
            {snapshot.hazards.length === 0 ? (
              <Card className="border-gray-800 text-center text-sm text-gray-500">{snapshot.loading ? '🌪️ Escaneando el planeta…' : 'Sin otros eventos activos o sin datos.'}</Card>
            ) : (
              snapshot.hazards.map((h, i) => (
                <motion.a
                  key={h.id}
                  href={h.link}
                  target="_blank"
                  rel="noopener noreferrer"
                  initial={{ opacity: 0, y: 12 }}
                  animate={{ opacity: 1, y: 0 }}
                  transition={{ delay: Math.min(i, 8) * 0.04 }}
                  className="block rounded-xl border border-gray-800 bg-gray-900/50 p-3 active:scale-[0.98]"
                >
                  <div className="flex items-center justify-between gap-2">
                    <div className="min-w-0 flex-1 truncate text-sm font-medium text-white">{h.title}</div>
                    <span className="shrink-0 rounded bg-gray-800 px-1.5 py-0.5 text-[10px] text-gray-400">{h.category}</span>
                  </div>
                  <div className="mt-0.5 text-xs text-gray-500">
                    {h.time ? `Actualizado ${timeAgo(h.time)}` : ''}
                    {h.magnitude ? ` · ${h.magnitude}` : ''}
                    {h.lat != null && h.lon != null ? ` · ${h.lat.toFixed(1)}°, ${h.lon.toFixed(1)}°` : ''}
                  </div>
                </motion.a>
              ))
            )}
          </>
        )}

        {tab === 'espacio' && (
          <>
            <h3 className="text-sm font-bold text-white">
              Clima espacial <span className="ml-1 text-xs font-normal text-gray-500">· NOAA SWPC en vivo</span>
            </h3>
            {snapshot.space ? (
              <div className="grid grid-cols-2 gap-2">
                {[
                  ['Índice Kp', snapshot.space.kp?.toFixed(1) ?? '—', 'Actividad geomagnética (0–9)'],
                  ['Tormenta geomagnética', `G${snapshot.space.g}`, 'Auroras, fallos de GPS y redes'],
                  ['Radiación solar', `S${snapshot.space.s}`, 'Riesgo para satélites y astronautas'],
                  ['Apagón de radio', `R${snapshot.space.r}`, 'Llamaradas solares'],
                ].map(([label, value, hint], i) => (
                  <Card key={label} i={i} className="border-gray-800 text-center">
                    <div className="text-2xl font-black text-yellow-400">{value}</div>
                    <div className="text-xs font-semibold text-white">{label}</div>
                    <div className="text-[10px] text-gray-500">{hint}</div>
                  </Card>
                ))}
              </div>
            ) : (
              <Card className="border-gray-800 text-center text-sm text-gray-500">{snapshot.loading ? '☀️ Escuchando al Sol…' : 'Sin datos de clima espacial.'}</Card>
            )}

            <h3 className="pt-2 text-sm font-bold text-white">
              Asteroides de hoy <span className="ml-1 text-xs font-normal text-gray-500">· NASA NeoWs en vivo</span>
            </h3>
            {snapshot.asteroids ? (
              <Card className="border-gray-800">
                <div className="flex items-center gap-3">
                  <span className="text-3xl">☄️</span>
                  <div className="text-sm text-gray-300">
                    <b className="text-white">{snapshot.asteroids.total}</b> objetos cercanos hoy, <b className="text-white">{snapshot.asteroids.hazardous}</b> potencialmente peligrosos.
                    {snapshot.asteroids.closestName && (
                      <div className="mt-1 text-xs text-gray-500">
                        El más cercano: {snapshot.asteroids.closestName} · ~{snapshot.asteroids.closestMeters} m · {snapshot.asteroids.closestLunar?.toFixed(1)} distancias lunares
                      </div>
                    )}
                  </div>
                </div>
              </Card>
            ) : (
              <Card className="border-gray-800 text-center text-sm text-gray-500">Sin datos de asteroides.</Card>
            )}

            {snapshot.market && (
              <>
                <h3 className="pt-2 text-sm font-bold text-white">
                  Miedo del mercado <span className="ml-1 text-xs font-normal text-gray-500">· alternative.me en vivo</span>
                </h3>
                <Card className="border-gray-800">
                  <div className="flex items-center justify-between text-sm">
                    <span className="text-gray-300">Índice de Miedo y Codicia</span>
                    <span className="font-bold text-white">
                      {snapshot.market.value}/100 · {snapshot.market.label}
                    </span>
                  </div>
                  <div className="mt-2 h-2 overflow-hidden rounded-full bg-gradient-to-r from-red-600 via-yellow-500 to-green-500">
                    <div className="h-full bg-black/70" style={{ marginLeft: `${snapshot.market.value}%` }} />
                  </div>
                </Card>
              </>
            )}
          </>
        )}

        {tab === 'eclipses' && (
          <>
            <p className="text-[11px] text-gray-500">📅 Calendario astronómico (calculado, no en vivo).</p>
            {upcomingFirst(eclipseData).map((e, i) => {
              const rel = relativeDate(e.date);
              return (
                <Card key={e.date} i={i} className={rel.past ? 'border-gray-800 opacity-60' : 'border-purple-800/50 bg-purple-950/20'}>
                  <div className="mb-1 flex items-center gap-2">
                    <span>{e.type.includes('Solar') ? '☀️' : '🌕'}</span>
                    <span className="text-sm font-bold text-white">{e.type}</span>
                    <span className={`rounded px-1.5 py-0.5 text-xs ${e.severity === 'high' ? 'bg-red-600/20 text-red-400' : 'bg-yellow-600/20 text-yellow-400'}`}>{e.severity === 'high' ? '⚠️' : '🔶'}</span>
                    <span className={`ml-auto text-xs font-semibold ${rel.past ? 'text-gray-500' : 'text-purple-300'}`}>{rel.label}</span>
                  </div>
                  <p className="text-xs text-gray-400">{e.description}</p>
                  <div className="mt-2 flex justify-between text-xs text-gray-500">
                    <span>📅 {e.date}</span>
                    <span className="truncate pl-2">📍 {e.location}</span>
                  </div>
                </Card>
              );
            })}
            <Verse tone="border-purple-800/30 bg-purple-950/30 text-purple-300">"El sol se convertirá en tinieblas y la luna en sangre." — Joel 2:31</Verse>
          </>
        )}

        {tab === 'lunas' && (
          <>
            <p className="text-[11px] text-gray-500">📅 Calendario astronómico (calculado, no en vivo).</p>
            {upcomingFirst(bloodMoonData).map((moon, i) => {
              const rel = relativeDate(moon.date);
              return (
                <Card key={moon.date} i={i} className={`bg-gradient-to-r from-red-950/30 to-gray-900/50 ${rel.past ? 'border-gray-800 opacity-60' : 'border-red-900/40'}`}>
                  <div className="flex items-center gap-3">
                    <span className="animate-float text-3xl">🌕</span>
                    <div className="min-w-0 flex-1">
                      <div className="flex items-center justify-between">
                        <h4 className="text-sm font-bold text-red-400">{moon.name}</h4>
                        <span className="text-xs font-semibold text-red-300">{rel.label}</span>
                      </div>
                      <p className="mt-1 text-xs text-gray-300">{moon.description}</p>
                      <div className="mt-1 text-xs text-gray-500">📅 {moon.date} • 👁️ {moon.visible}</div>
                    </div>
                  </div>
                </Card>
              );
            })}
            <Verse tone="border-red-800/30 bg-red-950/30 text-red-300">"Habrá señales en el sol, en la luna y en las estrellas." — Lucas 21:25</Verse>
          </>
        )}

        {tab === 'guerras' && (
          <>
            <p className="text-[11px] text-gray-500">⚠️ Cifras aproximadas de referencia: no se actualizan en vivo.</p>
            {warData.map((war, i) => (
              <Card key={war.name} i={i} className="border-gray-800">
                <div className="mb-1 flex items-center justify-between">
                  <h4 className="text-sm font-bold text-white">{war.name}</h4>
                  <span className={`rounded px-1.5 py-0.5 text-xs ${war.status === 'Activo' ? 'bg-red-600/20 text-red-400' : 'bg-orange-600/20 text-orange-400'}`}>{war.status}</span>
                </div>
                <p className="text-xs text-gray-400">{war.description}</p>
                <div className="mt-2 grid grid-cols-3 gap-2 text-xs">
                  <span className="text-gray-500">Desde: {war.startYear}</span>
                  <span className="text-gray-500">{war.region}</span>
                  <span className="font-bold text-red-400">💀 {war.casualties}</span>
                </div>
              </Card>
            ))}
            <Verse tone="border-red-800/30 bg-red-950/30 text-red-300">"Se levantará nación contra nación, y reino contra reino." — Mateo 24:7</Verse>
          </>
        )}

        {tab === 'otras' && (
          <>
            {otherSigns.map((sign, i) => (
              <Card key={sign.title} i={i} className="border-gray-800">
                <div className="flex items-center gap-3">
                  <span className="text-2xl">{sign.icon}</span>
                  <div>
                    <div className="flex items-center gap-2">
                      <h4 className="text-sm font-bold text-white">{sign.title}</h4>
                      <span className="rounded bg-gray-800 px-1.5 py-0.5 text-xs text-gray-400">{sign.category}</span>
                    </div>
                    <p className="mt-1 text-xs text-gray-400">{sign.description}</p>
                    <span className="text-xs text-gray-600">{sign.date}</span>
                  </div>
                </div>
              </Card>
            ))}
          </>
        )}
      </div>
    </div>
  );
}
