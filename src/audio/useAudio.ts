import { useSyncExternalStore } from 'react';
import { audio } from './audioEngine';

/** Estado de silencio del motor de audio, reactivo para la UI. */
export function useMuted(): boolean {
  return useSyncExternalStore(audio.subscribe, audio.getMuted, () => false);
}
