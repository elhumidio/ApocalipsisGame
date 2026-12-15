import { useMemo, useSyncExternalStore } from 'react';
import { getLiveSnapshot, subscribeLive, refreshLive } from '../data/liveWorld';
import type { LiveSnapshot } from '../data/liveWorld';
import { readDoomsday } from '../data/doomsday';
import type { DoomsdayReading } from '../data/doomsday';

export { refreshLive };

/** Foto compartida de los datos reales (se refresca sola mientras haya pantallas abiertas). */
export function useLiveWorld(): LiveSnapshot {
  return useSyncExternalStore(subscribeLive, getLiveSnapshot, getLiveSnapshot);
}

/** Datos reales + lectura del Reloj del Apocalipsis derivada de ellos. */
export function useDoomsday(): { reading: DoomsdayReading; snapshot: LiveSnapshot } {
  const snapshot = useLiveWorld();
  const reading = useMemo(() => readDoomsday(snapshot), [snapshot]);
  return { reading, snapshot };
}
