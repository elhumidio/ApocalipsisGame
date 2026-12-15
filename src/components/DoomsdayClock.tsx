import { useId } from 'react';
import { useTween } from '../hooks/useTween';

interface Props {
  /** Segundos que faltan para la medianoche (estimación en vivo). */
  seconds: number;
  size?: number;
  className?: string;
}

/** Punto sobre el círculo; `deg` se mide en sentido horario desde las 12. */
const polar = (r: number, deg: number): [number, number] => {
  const a = (deg * Math.PI) / 180;
  return [100 + r * Math.sin(a), 100 - r * Math.cos(a)];
};

/**
 * Reloj analógico del Apocalipsis. La geometría es fiel: `seconds` segundos antes de las 12
 * equivalen a `seconds / 3600 × 360°` hacia la izquierda de las 12 en la aguja de los minutos.
 */
export default function DoomsdayClock({ seconds, size = 200, className = '' }: Props) {
  const uid = useId().replace(/:/g, '');
  const shown = useTween(seconds, 1400);
  const theta = Math.min(180, (shown / 3600) * 360);

  const [sx, sy] = polar(84, -theta);
  const [ex, ey] = polar(84, 0);

  return (
    <svg
      viewBox="0 0 200 200"
      width={size}
      height={size}
      className={className}
      role="img"
      aria-label={`Reloj del Apocalipsis: ${Math.round(shown)} segundos para la medianoche`}
    >
      <defs>
        <radialGradient id={`${uid}-face`} cx="0.5" cy="0.5" r="0.5">
          <stop offset="0" stopColor="#1a0d10" />
          <stop offset="0.8" stopColor="#0c0608" />
          <stop offset="1" stopColor="#2a0b0e" />
        </radialGradient>
        <filter id={`${uid}-glow`} x="-30%" y="-30%" width="160%" height="160%">
          <feGaussianBlur stdDeviation="2.4" result="b" />
          <feMerge>
            <feMergeNode in="b" />
            <feMergeNode in="SourceGraphic" />
          </feMerge>
        </filter>
      </defs>

      <circle cx="100" cy="100" r="96" fill={`url(#${uid}-face)`} stroke="#5b1a1f" strokeWidth="3" />
      <circle cx="100" cy="100" r="91" fill="none" stroke="#7f1d1d" strokeOpacity="0.4" />

      {/* marcas */}
      {Array.from({ length: 60 }, (_, i) => {
        const major = i % 5 === 0;
        const [x1, y1] = polar(major ? 76 : 83, i * 6);
        const [x2, y2] = polar(88, i * 6);
        return (
          <line
            key={i}
            x1={x1}
            y1={y1}
            x2={x2}
            y2={y2}
            stroke={i === 0 ? '#ef4444' : major ? '#d4d4d8' : '#52525b'}
            strokeWidth={major ? 2.2 : 1}
            strokeLinecap="round"
          />
        );
      })}

      {/* números */}
      {[
        ['12', 100, 62, '#ef4444'],
        ['3', 138, 105, '#a1a1aa'],
        ['6', 100, 148, '#a1a1aa'],
        ['9', 62, 105, '#a1a1aa'],
      ].map(([t, x, y, c]) => (
        <text key={t as string} x={x as number} y={y as number} fill={c as string} fontSize="13" fontWeight="700" textAnchor="middle" fontFamily="ui-serif, Georgia, serif">
          {t}
        </text>
      ))}

      {/* zona de peligro: del minutero hasta la medianoche */}
      <path d={`M${sx} ${sy} A84 84 0 0 1 ${ex} ${ey}`} fill="none" stroke="#ef4444" strokeWidth="6" strokeLinecap="round" filter={`url(#${uid}-glow)`} className="animate-glow" />

      {/* hora (casi en las 12) */}
      <g style={{ transform: `rotate(${-theta / 12}deg)`, transformOrigin: '100px 100px' }}>
        <line x1="100" y1="100" x2="100" y2="56" stroke="#e5e5e5" strokeWidth="5" strokeLinecap="round" />
      </g>
      {/* minutos */}
      <g style={{ transform: `rotate(${-theta}deg)`, transformOrigin: '100px 100px' }}>
        <line x1="100" y1="108" x2="100" y2="22" stroke="#f5f5f5" strokeWidth="3.2" strokeLinecap="round" />
      </g>
      {/* segundero decorativo */}
      <g style={{ transformOrigin: '100px 100px', animation: 'clock-sweep 60s steps(60) infinite' }}>
        <line x1="100" y1="112" x2="100" y2="14" stroke="#ef4444" strokeWidth="1.2" />
      </g>
      <circle cx="100" cy="100" r="5" fill="#ef4444" />
      <circle cx="100" cy="100" r="2" fill="#1a0d10" />
    </svg>
  );
}
