/**
 * Puente entre los datos reales y el juego: convierte lo que pasa de verdad en el mundo
 * (sismos, tormentas solares, asteroides…) en titulares, mensajes de radio y clima para la partida.
 */

import type { LiveSnapshot, Quake } from './liveWorld';
import type { RadioMessage } from '../types/game';
import { timeAgo } from '../utils/format';

const DAY_MS = 24 * 3600 * 1000;

export function strongestRecentQuake(s: LiveSnapshot, windowMs: number = DAY_MS): Quake | null {
  const now = Date.now();
  return s.quakes
    .filter((q) => now - q.time < windowMs)
    .reduce<Quake | null>((best, q) => (!best || q.mag > best.mag ? q : best), null);
}

/** Un titular real y relevante, o null si no hay datos. Se muestra en las transiciones de día. */
export function headline(s: LiveSnapshot): string | null {
  const q = strongestRecentQuake(s);
  if (s.space && s.space.g >= 2) return `☀️ Tormenta geomagnética G${s.space.g} en curso (NOAA)`;
  if (q && q.mag >= 6) return `🌍 Sismo M${q.mag.toFixed(1)} — ${q.place} (${timeAgo(q.time)})`;
  if (s.asteroids && s.asteroids.hazardous > 0) {
    return `☄️ ${s.asteroids.hazardous} asteroide(s) potencialmente peligroso(s) hoy (NASA)`;
  }
  if (q) return `🌍 Sismo M${q.mag.toFixed(1)} — ${q.place} (${timeAgo(q.time)})`;
  if (s.hazards[0]) return `🌪️ ${s.hazards[0].title} (NASA EONET)`;
  return null;
}

/** Mensaje de radio basado en un suceso real reciente; null si no hay nada destacable o ya se emitió. */
export function liveRadioMessage(s: LiveSnapshot, day: number, haveIds: string[]): RadioMessage | null {
  const q = strongestRecentQuake(s);
  if (q && q.mag >= 5.5) {
    const id = `live-quake-${q.id}`;
    if (!haveIds.includes(id)) {
      return {
        id,
        sender: 'RED SÍSMICA · USGS (señal real)',
        message: `Magnitud ${q.mag.toFixed(1)} detectada en ${q.place}, ${timeAgo(q.time)}. Esto está ocurriendo de verdad, ahora mismo.`,
        type: 'warning',
        day,
        decoded: true,
      };
    }
  }
  if (s.space && s.space.g >= 1) {
    const id = `live-space-g${s.space.g}-${new Date().toISOString().slice(0, 10)}`;
    if (!haveIds.includes(id)) {
      return {
        id,
        sender: 'NOAA · Clima espacial (señal real)',
        message: `Tormenta geomagnética nivel G${s.space.g} en curso. Índice Kp ${s.space.kp?.toFixed(1) ?? '?'}. Las radios y los GPS pueden fallar.`,
        type: 'intel',
        day,
        decoded: true,
      };
    }
  }
  if (s.asteroids && s.asteroids.hazardous > 0 && s.asteroids.closestName) {
    const id = `live-neo-${s.asteroids.closestName}`;
    if (!haveIds.includes(id)) {
      return {
        id,
        sender: 'NASA · Objetos cercanos (señal real)',
        message: `${s.asteroids.closestName} (${s.asteroids.closestMeters} m) pasa hoy a ${s.asteroids.closestLunar?.toFixed(1)} distancias lunares.`,
        type: 'mystery',
        day,
        decoded: true,
      };
    }
  }
  return null;
}

/** Si hay una tormenta geomagnética real, el juego puede reflejarla con tormenta eléctrica. */
export function liveStormNote(s: LiveSnapshot): string | null {
  if (s.space && s.space.g >= 1) return `⚡ Señal real: tormenta geomagnética G${s.space.g} (NOAA).`;
  return null;
}

/** Frases para el ticker inferior. */
export function tickerItems(s: LiveSnapshot): string[] {
  const out: string[] = [];
  const now = Date.now();

  s.quakes
    .filter((q) => now - q.time < DAY_MS)
    .sort((a, b) => b.mag - a.mag)
    .slice(0, 5)
    .forEach((q) => out.push(`🌍 M${q.mag.toFixed(1)} · ${q.place} · ${timeAgo(q.time)}`));

  s.hazards.slice(0, 3).forEach((h) => out.push(`🌪️ ${h.title}`));
  if (s.wildfireCount > 0) out.push(`🔥 ${s.wildfireCount}${s.wildfireCount >= 100 ? '+' : ''} incendios activos (30 d)`);
  if (s.space) out.push(`☀️ Kp ${s.space.kp?.toFixed(1) ?? '—'} · G${s.space.g} S${s.space.s} R${s.space.r}`);
  if (s.asteroids?.closestName && s.asteroids.closestLunar != null) {
    out.push(`☄️ ${s.asteroids.closestName} a ${s.asteroids.closestLunar.toFixed(1)} distancias lunares`);
  }
  if (s.market) out.push(`📉 Miedo del mercado: ${s.market.value}/100 (${s.market.label})`);
  return out;
}
