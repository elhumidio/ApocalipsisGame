/**
 * Reloj del Apocalipsis conectado a datos reales.
 *
 * Dos capas:
 *  1. LECTURA OFICIAL: la del Bulletin of the Atomic Scientists (se actualiza una vez al año).
 *  2. AJUSTE EN VIVO: señales reales (sismos, clima espacial, mercados…) que mueven la
 *     manecilla alrededor de la lectura oficial. Es una estimación lúdica, NO la lectura oficial.
 */

import type { LiveSnapshot } from './liveWorld';

/**
 * Última lectura oficial conocida. ACTUALIZAR cada enero.
 * Fuente: https://thebulletin.org/doomsday-clock/ (anunciado el 27-ene-2026: 85 s, récord histórico).
 */
export const OFFICIAL_CLOCK = {
  seconds: 85,
  year: 2026,
  announced: '27 ene 2026',
  source: 'Bulletin of the Atomic Scientists',
  url: 'https://thebulletin.org/doomsday-clock/',
} as const;

/** Escala del reloj: índice 0 = 10 minutos a medianoche · índice 100 = medianoche. */
export const CLOCK_SPAN_SECONDS = 600;

/** Cada señal normalizada a 0–1, donde 1 = lo peor posible. */
export interface NormalizedSignals {
  /** Cercanía de la lectura oficial a medianoche (85 s → ≈0.86). */
  baseline: number;
  seismic: number;
  natural: number;
  space: number;
  asteroids: number;
  market: number;
}

export type LiveSignalKey = Exclude<keyof NormalizedSignals, 'baseline'>;

export const SIGNAL_META: Record<LiveSignalKey, { label: string; icon: string; source: string }> = {
  seismic: { label: 'Actividad sísmica', icon: '🌍', source: 'USGS' },
  natural: { label: 'Desastres naturales', icon: '🌪️', source: 'NASA EONET' },
  space: { label: 'Clima espacial', icon: '☀️', source: 'NOAA SWPC' },
  asteroids: { label: 'Asteroides cercanos', icon: '☄️', source: 'NASA NeoWs' },
  market: { label: 'Miedo del mercado', icon: '📉', source: 'alternative.me' },
};

/** Valor que se asume cuando una fuente no responde (el mundo «típico»). */
const TYPICAL = 0.35;
const DAY_MS = 24 * 3600 * 1000;

export const clamp = (v: number, min = 0, max = 1): number => Math.min(max, Math.max(min, v));

export interface DoomsdayReading {
  /** 0–99. */
  index: number;
  secondsToMidnight: number;
  signals: NormalizedSignals;
  /** Cuántas de las 5 fuentes en vivo tienen datos. */
  liveSources: number;
  officialSeconds: number;
}

/** Convierte las fotos crudas de las APIs en señales comparables (0–1). */
export function normalizeSignals(s: LiveSnapshot): { signals: NormalizedSignals; liveSources: number } {
  const has = (k: keyof LiveSnapshot['fetchedAt']) => !!s.fetchedAt[k];
  let live = 0;

  // Sismos: magnitud máxima y número de eventos M5+ en las últimas 24 h.
  let seismic = TYPICAL;
  if (has('quakes')) {
    live++;
    const recent = s.quakes.filter((q) => Date.now() - q.time < DAY_MS);
    const maxMag = Math.max(5, ...recent.map((q) => q.mag));
    const n5 = recent.filter((q) => q.mag >= 5).length;
    seismic = 0.6 * clamp((maxMag - 5) / 3) + 0.4 * clamp(n5 / 10);
  }

  // Naturaleza: peligros recientes ponderados por gravedad.
  let natural = TYPICAL;
  if (has('natural')) {
    live++;
    const count = (id: string) => s.hazards.filter((h) => h.categoryId === id).length;
    const raw =
      count('severeStorms') * 3 +
      count('floods') * 2 +
      count('landslides') * 1.5 +
      count('tempExtremes') * 1.5 +
      count('volcanoes') * 1 +
      count('drought') * 1 +
      count('dustHaze') * 0.5 +
      s.wildfireCount * 0.1;
    natural = clamp(raw / 30);
  }

  // Espacio: lo peor entre el índice Kp (0–9) y las escalas G/S/R (0–5).
  let space = TYPICAL;
  if (has('space') && s.space) {
    live++;
    space = clamp(Math.max((s.space.kp ?? 0) / 9, s.space.g / 5, s.space.s / 5, s.space.r / 5));
  }

  // Asteroides: cercanía logarítmica (en distancias lunares) + los «potencialmente peligrosos».
  let asteroids = TYPICAL;
  if (has('asteroids') && s.asteroids) {
    live++;
    const ld = s.asteroids.closestLunar;
    const proximity = ld == null ? 0.3 : 1 - clamp(Math.log10(ld + 1) / Math.log10(50));
    asteroids = clamp(0.6 * proximity + 0.4 * clamp(s.asteroids.hazardous / 3));
  }

  // Mercado: cuanto más miedo (índice bajo), más cerca de medianoche.
  let market = TYPICAL;
  if (has('market') && s.market) {
    live++;
    market = clamp((100 - s.market.value) / 100);
  }

  return {
    signals: {
      baseline: 1 - OFFICIAL_CLOCK.seconds / CLOCK_SPAN_SECONDS,
      seismic,
      natural,
      space,
      asteroids,
      market,
    },
    liveSources: live,
  };
}

/**
 * Combina las señales normalizadas en un único índice del Apocalipsis (0–100).
 *
 * El índice se traduce a «segundos para la medianoche» con:
 *     segundos = 600 × (1 − índice/100)
 * Con el mundo «típico» (señales en vivo ≈ 0.35) el resultado debe quedar cerca de la lectura
 * oficial (≈ 86 → 85 s). Las señales vivas lo mueven hacia arriba (más cerca de medianoche)
 * o hacia abajo (más lejos).
 *
 * TODO(human): decide CÓMO pesan las señales reales. Esta versión inicial promedia las cinco
 * por igual y suma esa desviación a la base oficial con un peso de 0.3. Ideas para mejorarla:
 * dar más peso a unas fuentes que a otras (¿pesa más un M7 que el miedo del mercado?), hacer que
 * un pico extremo en UNA señal domine (p. ej. con Math.max), o usar una curva no lineal para que
 * la manecilla solo se mueva mucho ante eventos realmente graves.
 */
export function combineSignals(n: NormalizedSignals): number {
  const live = (n.seismic + n.natural + n.space + n.asteroids + n.market) / 5;
  return clamp(100 * (n.baseline + (live - TYPICAL) * 0.3), 0, 99);
}

export function indexToSeconds(index: number): number {
  return Math.max(1, Math.round(CLOCK_SPAN_SECONDS * (1 - index / 100)));
}

export function readDoomsday(snapshot: LiveSnapshot): DoomsdayReading {
  const { signals, liveSources } = normalizeSignals(snapshot);
  const index = clamp(combineSignals(signals), 0, 99);
  return {
    index,
    secondsToMidnight: indexToSeconds(index),
    signals,
    liveSources,
    officialSeconds: OFFICIAL_CLOCK.seconds,
  };
}

/** 0–1 de «tensión del mundo» (útil para escalar efectos del juego). */
export const doomLevel = (r: DoomsdayReading): number => clamp(r.index / 100);
