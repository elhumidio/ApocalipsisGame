/**
 * Lógica pura del juego (sin React). Las funciones reciben el estado anterior y devuelven el
 * nuevo, de modo que la interfaz puede calcular las consecuencias ANTES de mostrarlas
 * (cambios de recursos, logros, notificaciones) sin efectos secundarios ocultos.
 */

import type { Achievement, Choice, GameEvent, GameResources, GameState, Weather } from '../types/game';
import {
  allAchievements,
  baseUpgrades as baseUpgradesData,
  gameEvents,
  locations,
  weatherTypes,
} from '../data/events';

export const SAVE_KEY = 'apocalypse_save';

export const RESOURCE_KEYS: (keyof GameResources)[] = [
  'food', 'water', 'health', 'morale', 'fuel', 'ammo', 'materials', 'meds',
];

const clamp100 = (v: number) => Math.max(0, Math.min(100, v));

export function createInitialState(): GameState {
  return {
    day: 1,
    resources: { food: 60, water: 60, health: 80, morale: 50, fuel: 40, ammo: 20, materials: 15, meds: 10 },
    survivors: [],
    currentLocation: 'base',
    discoveredLocations: ['base'],
    exploredLocations: ['base'],
    eventHistory: [],
    flags: {},
    isGameOver: false,
    gameOverReason: '',
    gameOverType: 'death',
    score: 0,
    // Copias: los datos del módulo no deben mutarse entre partidas.
    baseUpgrades: baseUpgradesData.map((u) => ({ ...u })),
    weather: weatherTypes[0],
    achievements: allAchievements.map((a) => ({ ...a })),
    radioMessages: [],
    zombieThreat: 0,
    moralAlignment: 0,
    ending: '',
    kills: 0,
    saved: 0,
    betrayed: 0,
  };
}

/** Partida guardada utilizable, o null (no hay, está corrupta o ya terminó). */
export function loadSavedState(): GameState | null {
  try {
    const raw = window.localStorage.getItem(SAVE_KEY);
    if (!raw) return null;
    const state = JSON.parse(raw) as GameState;
    return state.isGameOver ? null : state;
  } catch {
    return null;
  }
}

// ───────────────────────── logros ─────────────────────────

const ACHIEVEMENT_RULES: Record<string, (s: GameState) => boolean> = {
  first_day: (s) => s.day >= 1,
  week_survivor: (s) => s.day >= 7,
  two_weeks: (s) => s.day >= 14,
  month: (s) => s.day >= 30,
  savior: (s) => s.saved >= 5,
  ruthless: (s) => s.betrayed >= 3,
  zombie_slayer: (s) => s.kills >= 20,
  collector: (s) => s.discoveredLocations.length === locations.length,
  builder: (s) => s.baseUpgrades.filter((u) => u.built).length >= 5,
  saint: (s) => s.resources.morale >= 100,
  warlord: (s) => s.resources.ammo >= 50,
};

/**
 * Evalúa los logros sin mutar: devuelve la lista nueva y cuáles se acaban de desbloquear.
 * Ojo: `Choice.achievementId` NO desbloquea nada directamente (p. ej. «El Salvador» exige salvar
 * a 5 personas; no debe saltar con una sola decisión). Los logros se ganan por sus reglas.
 */
export function evaluateAchievements(state: GameState): { list: Achievement[]; unlocked: Achievement[] } {
  const unlocked: Achievement[] = [];
  const list = state.achievements.map((a) => {
    if (a.unlocked) return a;
    if (!ACHIEVEMENT_RULES[a.id]?.(state)) return a;
    const next = { ...a, unlocked: true };
    unlocked.push(next);
    return next;
  });
  return { list, unlocked };
}

// ───────────────────────── turno ─────────────────────────

export interface Note {
  kind: 'discover' | 'survivor';
  text: string;
}

export interface ChoiceResult {
  next: GameState;
  /** Cambio neto de cada recurso en este turno (incluye consumo diario, base y clima). */
  deltas: Partial<GameResources>;
  notes: Note[];
  unlocked: Achievement[];
  /** true si la opción gastó munición en un evento de combate/zombis. */
  fought: boolean;
}

export function applyChoice(prev: GameState, choice: Choice, event: GameEvent | null): ChoiceResult {
  const res: GameResources = { ...prev.resources };
  const add = (k: keyof GameResources, v: number) => {
    res[k] = clamp100(res[k] + v);
  };

  // 1. Efectos de la opción elegida.
  (Object.entries(choice.effects) as [keyof GameResources, number][]).forEach(([k, v]) => {
    if (k in res) add(k, v);
  });

  // 2. Consumo diario.
  res.food = Math.max(0, res.food - 3);
  res.water = Math.max(0, res.water - 4);

  // 3. Mejoras de la base.
  prev.baseUpgrades
    .filter((u) => u.built)
    .forEach((u) => {
      if (u.effect === 'food_gen') res.food = Math.min(100, res.food + 5);
      if (u.effect === 'water_gen') res.water = Math.min(100, res.water + 5);
      if (u.effect === 'health_gen') res.health = Math.min(100, res.health + 5);
      if (u.effect === 'morale_gen') res.morale = Math.min(100, res.morale + 10);
      if (u.effect === 'ammo_gen') res.ammo = Math.min(100, res.ammo + 2);
    });

  // 4. Clima.
  (Object.entries(prev.weather.effects ?? {}) as [keyof GameResources, number][]).forEach(([k, v]) => {
    if (k in res) add(k, v);
  });

  const notes: Note[] = [];

  // 5. Descubrir ubicación.
  const discovered = [...prev.discoveredLocations];
  if (Math.random() > 0.6) {
    const pending = locations.filter((l) => !discovered.includes(l.id));
    if (pending.length > 0) {
      const found = pending[Math.floor(Math.random() * pending.length)];
      discovered.push(found.id);
      notes.push({ kind: 'discover', text: `🗺️ Nueva ubicación descubierta: ${found.name}` });
    }
  }

  // 6. Supervivientes y banderas.
  const survivors = [...prev.survivors];
  let joined = false;
  if (choice.addSurvivor && !survivors.find((s) => s.id === choice.addSurvivor!.id)) {
    survivors.push(choice.addSurvivor);
    joined = true;
    notes.push({ kind: 'survivor', text: `👥 ${choice.addSurvivor.name} se unió al grupo` });
  }
  const flags = { ...prev.flags };
  if (choice.addFlag) flags[choice.addFlag] = true;
  if (choice.removeFlag) delete flags[choice.removeFlag];

  // 7. Moral, amenaza zombi, puntuación y estadísticas.
  let moralAlignment = prev.moralAlignment;
  if (choice.effects.morale && choice.effects.morale > 0) moralAlignment += 5;
  if (choice.effects.morale && choice.effects.morale < 0) moralAlignment -= 5;

  let zombieThreat = prev.zombieThreat + Math.floor(Math.random() * 5);
  if (prev.baseUpgrades.find((u) => u.id === 'walls' && u.built)) zombieThreat = Math.max(0, zombieThreat - 10);
  zombieThreat = Math.min(100, zombieThreat);

  const ammoSpent = -(choice.effects.ammo ?? 0);
  const fought = (event?.category === 'zombie' || event?.category === 'combat') && ammoSpent > 0;
  const kills = prev.kills + (fought ? Math.max(1, Math.round(ammoSpent / 2)) : 0);
  const rescued = joined || choice.addFlag === 'helped_stranger' || !!choice.addFlag?.startsWith('saved');
  const saved = prev.saved + (rescued ? 1 : 0);

  const next: GameState = {
    ...prev,
    day: prev.day + 1,
    resources: res,
    survivors,
    eventHistory: [...prev.eventHistory, event?.id ?? ''],
    discoveredLocations: discovered,
    flags,
    score: prev.score + 10 + Math.floor(Math.random() * 20),
    moralAlignment,
    zombieThreat,
    kills,
    saved,
  };

  const { list, unlocked } = evaluateAchievements(next);
  next.achievements = list;

  const deltas: Partial<GameResources> = {};
  RESOURCE_KEYS.forEach((k) => {
    const d = res[k] - prev.resources[k];
    if (d !== 0) deltas[k] = d;
  });

  return { next, deltas, notes, unlocked, fought };
}

export function tryBuild(
  prev: GameState,
  upgradeId: string,
): { next: GameState; ok: boolean; message: string; unlocked: Achievement[] } {
  const upgrade = prev.baseUpgrades.find((u) => u.id === upgradeId);
  if (!upgrade || upgrade.built || upgrade.level >= upgrade.maxLevel) {
    return { next: prev, ok: false, message: '', unlocked: [] };
  }
  const res: GameResources = { ...prev.resources };
  for (const [k, v] of Object.entries(upgrade.cost) as [keyof GameResources, number][]) {
    if (res[k] < v) return { next: prev, ok: false, message: '❌ Recursos insuficientes', unlocked: [] };
    res[k] -= v;
  }
  const next: GameState = {
    ...prev,
    resources: res,
    baseUpgrades: prev.baseUpgrades.map((u) => (u.id === upgradeId ? { ...u, level: u.level + 1, built: true } : u)),
  };
  const { list, unlocked } = evaluateAchievements(next);
  next.achievements = list;
  return { next, ok: true, message: `🏗️ ${upgrade.name} construido`, unlocked };
}

// ───────────────────────── eventos y clima ─────────────────────────

export function getRandomEvent(day: number, history: string[], zombieThreat: number): GameEvent {
  let available = gameEvents.filter((e) => !history.includes(e.id) && (!e.minDay || day >= e.minDay));

  // Con amenaza alta, los zombis tienen más probabilidad de aparecer.
  if (zombieThreat > 50) {
    const zombies = available.filter((e) => e.category === 'zombie');
    if (zombies.length > 0 && Math.random() < zombieThreat / 100) {
      return zombies[Math.floor(Math.random() * zombies.length)];
    }
  }
  if (available.length === 0) available = gameEvents.filter((e) => !e.minDay || day >= e.minDay);
  return available[Math.floor(Math.random() * available.length)];
}

/** `liveNote`: si es una tormenta solar real, aumenta la probabilidad de tormenta eléctrica. */
export function rollWeather(day: number, liveNote: string | null): Weather {
  if (day < 5) return weatherTypes[0];
  if (liveNote && Math.random() < 0.5) {
    const storm = weatherTypes.find((w) => w.type === 'storm') ?? weatherTypes[0];
    return { ...storm, description: `${storm.description} ${liveNote}` };
  }
  if (Math.random() > 0.7) {
    const bad = weatherTypes.filter((w) => w.type !== 'clear');
    return bad[Math.floor(Math.random() * bad.length)];
  }
  return weatherTypes[0];
}

export function evaluateGameOver(r: GameResources): string | null {
  if (r.food <= 0) return 'Tu grupo murió de hambre.';
  if (r.water <= 0) return 'La deshidratación acabó con todos.';
  if (r.health <= 0) return 'Las heridas y enfermedades fueron demasiado.';
  if (r.morale <= 0) return 'La desesperación ganó. El grupo se disolvió.';
  return null;
}
