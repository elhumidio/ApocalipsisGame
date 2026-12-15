/**
 * Datos REALES del mundo, obtenidos en vivo desde APIs públicas y gratuitas
 * (todas permiten CORS, no requieren cuenta):
 *
 *  - USGS ........ terremotos de las últimas 24 h (M4.5+) y los «significativos» del mes
 *  - NASA EONET .. eventos naturales abiertos (tormentas, volcanes, incendios, inundaciones…)
 *  - NOAA SWPC ... clima espacial: índice Kp y escalas G/S/R de tormentas solares
 *  - NASA NeoWs .. asteroides con aproximación hoy (clave pública DEMO_KEY)
 *  - alternative.me Índice de Miedo y Codicia (sentimiento de mercado)
 *
 * El estado vive en un store de módulo compartido: el juego y el Rastreador
 * leen la misma foto, solo hay un ciclo de peticiones y se cachea en
 * localStorage para que la app siga mostrando algo sin conexión.
 */

export interface Quake {
  id: string;
  mag: number;
  place: string;
  time: number;
  lat: number;
  lon: number;
  depth: number;
  url: string;
  tsunami: boolean;
}

export interface NaturalEvent {
  id: string;
  title: string;
  categoryId: string;
  category: string;
  /** Fecha de la última actualización del evento (ms). */
  time: number;
  lat: number | null;
  lon: number | null;
  link: string;
  /** Magnitud ya formateada (p. ej. «65 kts»), si existe. */
  magnitude: string | null;
}

export interface SpaceWeather {
  kp: number | null;
  /** Escalas NOAA 0–5: tormenta geomagnética, de radiación solar y apagón de radio. */
  g: number;
  s: number;
  r: number;
}

export interface AsteroidInfo {
  total: number;
  hazardous: number;
  /** Distancia lunar (1 = lo que hay de la Tierra a la Luna). */
  closestLunar: number | null;
  closestName: string | null;
  closestMeters: number | null;
}

export interface FearGreed {
  value: number;
  label: string;
}

export type SourceId = 'quakes' | 'natural' | 'space' | 'asteroids' | 'market';

export interface LiveSnapshot {
  quakes: Quake[];
  notable: Quake[];
  wildfireCount: number;
  hazards: NaturalEvent[];
  space: SpaceWeather | null;
  asteroids: AsteroidInfo | null;
  market: FearGreed | null;
  fetchedAt: Partial<Record<SourceId, number>>;
  errors: Partial<Record<SourceId, string>>;
  loading: boolean;
}

// ───────────────────────── red ─────────────────────────

const REFRESH_MS = 10 * 60_000; // no volver a pedir una fuente antes de esto
const RETRY_MS = 2 * 60_000; // reintento tras un fallo
const AUTO_MS = 5 * 60_000; // revisión periódica mientras haya pantallas abiertas
const CACHE_KEY = 'apocalypse_live_v1';

// EONET marca como «abiertos» eventos que llevan meses sin actualizarse (p. ej. volcanes
// con informes semanales antiguos). `days=30` deja solo los que tuvieron actividad reciente.
const URLS = {
  quakesDay: 'https://earthquake.usgs.gov/earthquakes/feed/v1.0/summary/4.5_day.geojson',
  quakesSig: 'https://earthquake.usgs.gov/earthquakes/feed/v1.0/summary/significant_month.geojson',
  hazards:
    'https://eonet.gsfc.nasa.gov/api/v3/events?status=open&days=30&limit=60&category=' +
    'severeStorms,volcanoes,floods,landslides,tempExtremes,dustHaze,drought',
  wildfires: 'https://eonet.gsfc.nasa.gov/api/v3/events?status=open&days=30&limit=100&category=wildfires',
  noaaScales: 'https://services.swpc.noaa.gov/products/noaa-scales.json',
  noaaKp: 'https://services.swpc.noaa.gov/json/planetary_k_index_1m.json',
  fearGreed: 'https://api.alternative.me/fng/?limit=1',
};

async function getJson<T>(url: string, timeoutMs = 12_000): Promise<T> {
  const ctrl = new AbortController();
  const timer = window.setTimeout(() => ctrl.abort(), timeoutMs);
  try {
    const res = await fetch(url, { signal: ctrl.signal });
    if (!res.ok) throw new Error(`HTTP ${res.status}`);
    // EONET etiqueta mal el Content-Type; .json() lo ignora, así que funciona igual.
    return (await res.json()) as T;
  } finally {
    window.clearTimeout(timer);
  }
}

// ───────────────────────── tipos crudos (solo lo que usamos) ─────────────────────────

interface UsgsCollection {
  features: {
    id: string;
    properties: { mag: number | null; place: string | null; time: number; url: string; tsunami: number };
    geometry: { coordinates: [number, number, number] };
  }[];
}

interface EonetResponse {
  events: {
    id: string;
    title: string;
    link: string;
    categories: { id: string; title: string }[];
    geometry: {
      date: string;
      magnitudeValue?: number | null;
      magnitudeUnit?: string | null;
      coordinates: unknown;
    }[];
  }[];
}

interface NoaaSlot {
  G?: { Scale?: string | null };
  S?: { Scale?: string | null };
  R?: { Scale?: string | null };
}

interface NeoResponse {
  near_earth_objects: Record<
    string,
    {
      name: string;
      is_potentially_hazardous_asteroid: boolean;
      estimated_diameter: { meters: { estimated_diameter_max: number } };
      close_approach_data: { miss_distance: { lunar: string } }[];
    }[]
  >;
}

interface FngResponse {
  data: { value: string; value_classification: string }[];
}

// ───────────────────────── fuentes ─────────────────────────

function parseQuakes(c: UsgsCollection): Quake[] {
  return c.features
    .filter((f) => typeof f.properties.mag === 'number')
    .map((f) => ({
      id: f.id,
      mag: f.properties.mag as number,
      place: f.properties.place ?? 'Ubicación desconocida',
      time: f.properties.time,
      lat: f.geometry.coordinates[1],
      lon: f.geometry.coordinates[0],
      depth: f.geometry.coordinates[2],
      url: f.properties.url,
      tsunami: f.properties.tsunami === 1,
    }))
    .sort((a, b) => b.time - a.time);
}

async function fetchQuakes(): Promise<Partial<LiveSnapshot>> {
  const [day, sig] = await Promise.all([
    getJson<UsgsCollection>(URLS.quakesDay),
    getJson<UsgsCollection>(URLS.quakesSig),
  ]);
  return { quakes: parseQuakes(day), notable: parseQuakes(sig) };
}

function parseEonet(r: EonetResponse): NaturalEvent[] {
  return r.events.map((e) => {
    const g = e.geometry[e.geometry.length - 1];
    const coords = g?.coordinates;
    const isPoint = Array.isArray(coords) && typeof coords[0] === 'number';
    return {
      id: e.id,
      title: e.title,
      categoryId: e.categories[0]?.id ?? 'other',
      category: e.categories[0]?.title ?? 'Otro',
      time: g ? Date.parse(g.date) : 0,
      lat: isPoint ? (coords as number[])[1] : null,
      lon: isPoint ? (coords as number[])[0] : null,
      link: e.link,
      magnitude:
        g && g.magnitudeValue != null ? `${g.magnitudeValue} ${g.magnitudeUnit ?? ''}`.trim() : null,
    };
  });
}

async function fetchNatural(): Promise<Partial<LiveSnapshot>> {
  const [haz, fire] = await Promise.all([
    getJson<EonetResponse>(URLS.hazards),
    getJson<EonetResponse>(URLS.wildfires),
  ]);
  return {
    hazards: parseEonet(haz).sort((a, b) => b.time - a.time),
    wildfireCount: fire.events.length,
  };
}

async function fetchSpace(): Promise<Partial<LiveSnapshot>> {
  const [scales, kpRows] = await Promise.all([
    getJson<Record<string, NoaaSlot>>(URLS.noaaScales),
    getJson<{ estimated_kp?: number; kp_index?: number }[]>(URLS.noaaKp),
  ]);
  const num = (v?: string | null) => {
    const n = Number(v);
    return Number.isFinite(n) ? n : 0;
  };
  // «-1» = máximo observado en las últimas 24 h · «0» = situación actual.
  const slots = [scales['-1'], scales['0']].filter((s): s is NoaaSlot => !!s);
  const max = (pick: (s: NoaaSlot) => string | null | undefined) =>
    Math.max(0, ...slots.map((s) => num(pick(s))));
  const last = kpRows[kpRows.length - 1];
  const kp = Number(last?.estimated_kp ?? last?.kp_index);
  return {
    space: {
      kp: Number.isFinite(kp) ? kp : null,
      g: max((s) => s.G?.Scale),
      s: max((s) => s.S?.Scale),
      r: max((s) => s.R?.Scale),
    },
  };
}

async function fetchAsteroids(): Promise<Partial<LiveSnapshot>> {
  const today = new Date().toISOString().slice(0, 10);
  const neo = await getJson<NeoResponse>(
    `https://api.nasa.gov/neo/rest/v1/feed?start_date=${today}&end_date=${today}&api_key=DEMO_KEY`,
  );
  const list = Object.values(neo.near_earth_objects).flat();
  const withDist = list
    .map((a) => ({
      name: a.name,
      lunar: Number(a.close_approach_data[0]?.miss_distance.lunar),
      meters: a.estimated_diameter.meters.estimated_diameter_max,
    }))
    .filter((a) => Number.isFinite(a.lunar))
    .sort((a, b) => a.lunar - b.lunar);
  const closest = withDist[0];
  return {
    asteroids: {
      total: list.length,
      hazardous: list.filter((a) => a.is_potentially_hazardous_asteroid).length,
      closestLunar: closest ? closest.lunar : null,
      closestName: closest ? closest.name : null,
      closestMeters: closest ? Math.round(closest.meters) : null,
    },
  };
}

async function fetchMarket(): Promise<Partial<LiveSnapshot>> {
  const r = await getJson<FngResponse>(URLS.fearGreed);
  const row = r.data[0];
  const value = Number(row?.value);
  if (!Number.isFinite(value)) throw new Error('Respuesta sin valor');
  return { market: { value, label: row.value_classification } };
}

const SOURCES: { id: SourceId; run: () => Promise<Partial<LiveSnapshot>> }[] = [
  { id: 'quakes', run: fetchQuakes },
  { id: 'natural', run: fetchNatural },
  { id: 'space', run: fetchSpace },
  { id: 'asteroids', run: fetchAsteroids },
  { id: 'market', run: fetchMarket },
];

// ───────────────────────── store compartido ─────────────────────────

const EMPTY: LiveSnapshot = {
  quakes: [],
  notable: [],
  wildfireCount: 0,
  hazards: [],
  space: null,
  asteroids: null,
  market: null,
  fetchedAt: {},
  errors: {},
  loading: false,
};

function hydrate(): LiveSnapshot {
  try {
    const raw = window.localStorage.getItem(CACHE_KEY);
    if (!raw) return EMPTY;
    return { ...EMPTY, ...(JSON.parse(raw) as Partial<LiveSnapshot>), loading: false, errors: {} };
  } catch {
    return EMPTY;
  }
}

let state: LiveSnapshot = typeof window === 'undefined' ? EMPTY : hydrate();
const listeners = new Set<() => void>();
const attemptAt: Partial<Record<SourceId, number>> = {};
let inflight: Promise<void> | null = null;
let autoTimer = 0;

function emit(next: LiveSnapshot): void {
  state = next;
  try {
    window.localStorage.setItem(CACHE_KEY, JSON.stringify({ ...next, loading: false, errors: {} }));
  } catch {
    /* cuota llena o sin almacenamiento */
  }
  listeners.forEach((l) => l());
}

export const getLiveSnapshot = (): LiveSnapshot => state;

export function subscribeLive(fn: () => void): () => void {
  listeners.add(fn);
  if (listeners.size === 1) {
    autoTimer = window.setInterval(() => void refreshLive(), AUTO_MS);
    window.addEventListener('online', onOnline);
  }
  void refreshLive();
  return () => {
    listeners.delete(fn);
    if (listeners.size === 0) {
      window.clearInterval(autoTimer);
      window.removeEventListener('online', onOnline);
    }
  };
}

function onOnline(): void {
  void refreshLive(true);
}

function isDue(id: SourceId, force: boolean): boolean {
  if (force) return true;
  const last = attemptAt[id] ?? 0;
  const failed = !!state.errors[id];
  const hasData = !!state.fetchedAt[id];
  const wait = failed || !hasData ? RETRY_MS : REFRESH_MS;
  // Datos cacheados de una visita anterior cuentan como «hechos hace X».
  const reference = Math.max(last, state.fetchedAt[id] ?? 0);
  return Date.now() - reference >= wait;
}

/** Pide las fuentes que toquen. Seguro de llamar muchas veces: agrupa y respeta los tiempos. */
export function refreshLive(force = false): Promise<void> {
  if (inflight) return inflight;
  const due = SOURCES.filter((s) => isDue(s.id, force));
  if (due.length === 0) return Promise.resolve();

  inflight = (async () => {
    due.forEach((s) => (attemptAt[s.id] = Date.now()));
    emit({ ...state, loading: true });
    const results = await Promise.allSettled(due.map((s) => s.run()));

    let next: LiveSnapshot = { ...state, loading: false, fetchedAt: { ...state.fetchedAt }, errors: { ...state.errors } };
    results.forEach((r, i) => {
      const id = due[i].id;
      if (r.status === 'fulfilled') {
        next = { ...next, ...r.value };
        next.fetchedAt[id] = Date.now();
        delete next.errors[id];
      } else {
        // Se conservan los datos anteriores (cacheados) y se anota el fallo.
        next.errors[id] = r.reason instanceof Error ? r.reason.message : 'Error desconocido';
      }
    });
    emit(next);
  })().finally(() => {
    inflight = null;
  });
  return inflight;
}
