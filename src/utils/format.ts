/** «hace 5 min», «hace 3 h», «hace 2 d». */
export function timeAgo(ts: number, now: number = Date.now()): string {
  const minutes = Math.max(0, Math.round((now - ts) / 60_000));
  if (minutes < 1) return 'ahora mismo';
  if (minutes < 60) return `hace ${minutes} min`;
  const hours = Math.round(minutes / 60);
  if (hours < 24) return `hace ${hours} h`;
  return `hace ${Math.round(hours / 24)} d`;
}

/** Color Tailwind según la magnitud de un sismo. */
export function magnitudeTone(mag: number): { ring: string; text: string; bg: string } {
  if (mag >= 7) return { ring: 'border-red-600/60', text: 'text-red-400', bg: 'bg-red-600/20' };
  if (mag >= 6) return { ring: 'border-orange-600/60', text: 'text-orange-400', bg: 'bg-orange-600/20' };
  return { ring: 'border-yellow-600/60', text: 'text-yellow-400', bg: 'bg-yellow-600/20' };
}
