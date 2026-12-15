import { useEffect, useRef, useState } from 'react';
import { audio } from '../../audio/audioEngine';

interface Props {
  text: string;
  /** Milisegundos por carácter. */
  speed?: number;
  /** Si pasa a true, muestra el texto completo de golpe. */
  skip?: boolean;
  onDone?: () => void;
  className?: string;
  /** Pequeño «tic» de teclado mientras escribe. */
  sound?: boolean;
  caret?: boolean;
}

/** Texto que se escribe letra a letra (con pausas en la puntuación). */
export default function Typewriter({ text, speed = 22, skip = false, onDone, className = '', sound = true, caret = true }: Props) {
  const [n, setN] = useState(0);
  const doneRef = useRef(false);
  const onDoneRef = useRef(onDone);
  onDoneRef.current = onDone;

  // Nuevo texto → empieza de cero.
  useEffect(() => {
    setN(0);
    doneRef.current = false;
  }, [text]);

  useEffect(() => {
    if (skip) {
      setN(text.length);
      return;
    }
    if (n >= text.length) return;
    const prev = text[n - 1];
    const pause = prev === '.' || prev === '…' || prev === '!' || prev === '?' ? 160 : prev === ',' ? 70 : 0;
    const id = window.setTimeout(() => {
      if (sound && n % 3 === 0 && text[n] !== ' ') audio.sfx('type', { volume: 0.6 });
      setN((c) => c + 1);
    }, speed + pause);
    return () => window.clearTimeout(id);
  }, [n, text, skip, speed, sound]);

  useEffect(() => {
    if (text && n >= text.length && !doneRef.current) {
      doneRef.current = true;
      onDoneRef.current?.();
    }
  }, [n, text]);

  return (
    <span className={className}>
      {text.slice(0, n)}
      {caret && n < text.length && <span className="tw-caret" />}
    </span>
  );
}
