import { audio } from '../audio/audioEngine';
import { useMuted } from '../audio/useAudio';

/** Botón de sonido on/off (la preferencia se recuerda entre sesiones). */
export default function SoundToggle({ className = '' }: { className?: string }) {
  const muted = useMuted();
  return (
    <button
      type="button"
      onClick={() => audio.toggleMute()}
      aria-label={muted ? 'Activar sonido' : 'Silenciar sonido'}
      title={muted ? 'Activar sonido' : 'Silenciar sonido'}
      className={`rounded bg-gray-800/80 px-2 py-1 text-xs text-gray-300 transition active:scale-90 ${className}`}
    >
      {muted ? '🔇' : '🔊'}
    </button>
  );
}
