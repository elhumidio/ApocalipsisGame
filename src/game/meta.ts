/** Metadatos visuales y sonoros: cómo se «ve» y «suena» cada categoría, recurso y clima. */

import type { GameEvent, GameResources, Weather } from '../types/game';
import type { Mood } from '../audio/audioEngine';
import type { FxMode } from '../components/fx/ParticleLayer';
import type { SceneKind } from '../components/fx/SceneArt';

export interface CategoryMeta {
  icon: string;
  label: string;
  scene: SceneKind;
  /** Clases Tailwind de la etiqueta. */
  chip: string;
  mood: Mood;
}

export function categoryMeta(c: GameEvent['category']): CategoryMeta {
  switch (c) {
    case 'combat':
      return { icon: '⚔️', label: 'Combate', scene: 'combat', chip: 'bg-red-600/30 text-red-200 border-red-500/50', mood: 'combat' };
    case 'zombie':
      return { icon: '🧟', label: 'Zombis', scene: 'horde', chip: 'bg-red-600/30 text-red-200 border-red-500/50', mood: 'combat' };
    case 'exploration':
      return { icon: '🔍', label: 'Exploración', scene: 'city', chip: 'bg-blue-600/30 text-blue-200 border-blue-500/50', mood: 'tense' };
    case 'survival':
      return { icon: '🏕️', label: 'Supervivencia', scene: 'camp', chip: 'bg-green-600/30 text-green-200 border-green-500/50', mood: 'calm' };
    case 'moral':
      return { icon: '⚖️', label: 'Dilema', scene: 'door', chip: 'bg-purple-600/30 text-purple-200 border-purple-500/50', mood: 'tense' };
    case 'weather':
      return { icon: '🌦️', label: 'Clima', scene: 'storm', chip: 'bg-cyan-600/30 text-cyan-200 border-cyan-500/50', mood: 'tense' };
    case 'radio':
      return { icon: '📻', label: 'Radio', scene: 'radio', chip: 'bg-yellow-600/30 text-yellow-200 border-yellow-500/50', mood: 'mystery' };
    case 'npc':
      return { icon: '👥', label: 'Encuentro', scene: 'camp', chip: 'bg-pink-600/30 text-pink-200 border-pink-500/50', mood: 'calm' };
    default:
      return { icon: '👁️', label: 'Sobrenatural', scene: 'eye', chip: 'bg-orange-600/30 text-orange-200 border-orange-500/50', mood: 'mystery' };
  }
}

export function weatherFx(type: Weather['type']): FxMode {
  switch (type) {
    case 'rain':
      return 'rain';
    case 'storm':
      return 'storm';
    case 'radiation':
      return 'radiation';
    case 'fog':
      return 'fog';
    case 'blood_rain':
      return 'blood';
    case 'eclipse':
      return 'ash';
    default:
      return 'embers';
  }
}

export const RESOURCE_META: Record<keyof GameResources, { icon: string; label: string }> = {
  food: { icon: '🍖', label: 'Comida' },
  water: { icon: '💧', label: 'Agua' },
  health: { icon: '❤️', label: 'Salud' },
  morale: { icon: '😊', label: 'Moral' },
  fuel: { icon: '⛽', label: 'Combustible' },
  ammo: { icon: '🔫', label: 'Munición' },
  materials: { icon: '🧱', label: 'Materiales' },
  meds: { icon: '💊', label: 'Medicinas' },
};

export function resourceColor(value: number): string {
  if (value > 60) return 'bg-green-500';
  if (value > 30) return 'bg-yellow-500';
  if (value > 15) return 'bg-orange-500';
  return 'bg-red-500';
}
