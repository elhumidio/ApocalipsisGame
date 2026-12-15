/**
 * Motor de audio 100 % procedural (Web Audio API).
 *
 * No usa archivos de sonido: todo se sintetiza en el navegador con osciladores
 * y ruido filtrado. Así funciona offline, no añade peso a la PWA y encaja con
 * el WebView de Capacitor.
 *
 * Los navegadores bloquean el audio hasta que el usuario interactúa con la
 * página, por eso el contexto se crea (y se reanuda) en el primer gesto.
 * Si `setMood` / `setWeather` se llaman antes, se recuerdan y se aplican
 * en cuanto el audio queda desbloqueado.
 */

export type SfxName =
  | 'click' | 'hover' | 'select' | 'back' | 'type'
  | 'day' | 'gunshot' | 'explosion' | 'zombie' | 'thunder' | 'radio'
  | 'hurt' | 'heal' | 'build' | 'achievement' | 'discover' | 'warning'
  | 'heartbeat' | 'gameover' | 'victory';

export type Mood = 'off' | 'menu' | 'calm' | 'tense' | 'combat' | 'mystery' | 'dead';

export type AmbientWeather =
  | 'clear' | 'rain' | 'storm' | 'radiation' | 'fog' | 'blood_rain' | 'eclipse';

const MUTE_KEY = 'apocalypse_muted';

interface MoodSpec {
  /** Frecuencia base del drone (Hz). */
  drone: number;
  /** Corte del filtro paso-bajo del drone: más alto = más agresivo. */
  cutoff: number;
  /** Volumen del viento. */
  wind: number;
  /** Notas sueltas que suenan de vez en cuando (Hz). */
  notes: number[];
  /** Rango de segundos entre notas. */
  noteEvery: [number, number];
  /** Segundos entre latidos graves (0 = sin pulso). */
  pulse: number;
}

const MOODS: Record<Exclude<Mood, 'off'>, MoodSpec> = {
  menu:    { drone: 55,   cutoff: 380, wind: 0.05, notes: [220, 261.63, 293.66, 329.63, 392],      noteEvery: [4, 8],  pulse: 0 },
  calm:    { drone: 55,   cutoff: 300, wind: 0.04, notes: [220, 261.63, 293.66, 329.63, 392],      noteEvery: [7, 14], pulse: 0 },
  tense:   { drone: 49,   cutoff: 270, wind: 0.07, notes: [196, 207.65, 261.63, 293.66, 311.13],   noteEvery: [4, 9],  pulse: 0 },
  combat:  { drone: 46,   cutoff: 520, wind: 0.09, notes: [196, 207.65, 233.08, 261.63],           noteEvery: [3, 6],  pulse: 0.6 },
  mystery: { drone: 52,   cutoff: 220, wind: 0.06, notes: [196, 220, 246.94, 277.18, 311.13],      noteEvery: [5, 10], pulse: 0 },
  dead:    { drone: 36,   cutoff: 160, wind: 0.02, notes: [110, 130.81, 164.81],                   noteEvery: [9, 16], pulse: 0 },
};

interface ToneOpts {
  /** Frecuencia final (glissando exponencial). */
  to?: number;
  attack?: number;
  /** Cantidad enviada a la reverb (0–1). */
  reverb?: number;
  lowpass?: number;
  /** Enruta por el bus de música en vez del de efectos. */
  music?: boolean;
}

interface NoiseFilter {
  type: BiquadFilterType;
  freq: number;
  to?: number;
  q?: number;
}

interface NoiseOpts {
  attack?: number;
  reverb?: number;
}

interface Bed {
  out: GainNode;
  oscs: { osc: OscillatorNode; ratio: number }[];
  droneFilter: BiquadFilterNode;
  windGain: GainNode;
}

class AudioEngine {
  private ctx: AudioContext | null = null;
  private master!: GainNode;
  private musicBus!: GainNode;
  private sfxBus!: GainNode;
  private reverbIn!: GainNode;
  private noiseBuf!: AudioBuffer;
  private bed: Bed | null = null;
  private weatherStop: (() => void) | null = null;

  private muted = false;
  private mood: Mood = 'off';
  private weather: AmbientWeather = 'clear';
  private started = false;
  private sfxVol = 1;

  private noteTimer = 0;
  private pulseTimer = 0;
  private geigerTimer = 0;
  private heartTimer = 0;
  private heartOn = false;

  private listeners = new Set<() => void>();

  constructor() {
    if (typeof window === 'undefined') return;
    try {
      this.muted = window.localStorage.getItem(MUTE_KEY) === '1';
    } catch {
      /* localStorage puede no estar disponible */
    }
    const unlock = () => this.unlock();
    window.addEventListener('pointerdown', unlock, { passive: true });
    window.addEventListener('keydown', unlock, { passive: true });
    document.addEventListener('visibilitychange', () => {
      if (!this.ctx) return;
      if (document.hidden) void this.ctx.suspend();
      else void this.ctx.resume();
    });
  }

  // ───────────────────────── estado (useSyncExternalStore) ─────────────────────────

  subscribe = (fn: () => void): (() => void) => {
    this.listeners.add(fn);
    return () => {
      this.listeners.delete(fn);
    };
  };

  getMuted = (): boolean => this.muted;

  setMuted(value: boolean): void {
    this.muted = value;
    try {
      window.localStorage.setItem(MUTE_KEY, value ? '1' : '0');
    } catch {
      /* ignorar */
    }
    if (this.ctx) this.master.gain.setTargetAtTime(value ? 0 : 1, this.ctx.currentTime, 0.05);
    this.listeners.forEach((l) => l());
  }

  toggleMute(): void {
    this.setMuted(!this.muted);
    if (!this.muted) this.sfx('click');
  }

  // ───────────────────────── ciclo de vida ─────────────────────────

  /** Crea/reanuda el contexto. Debe llamarse desde un gesto del usuario. */
  unlock(): void {
    if (typeof window === 'undefined') return;
    if (!this.ctx) {
      const Ctor =
        window.AudioContext ??
        (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
      if (!Ctor) return;
      try {
        this.ctx = new Ctor();
      } catch {
        return;
      }
      this.build();
    }
    if (this.ctx.state === 'suspended') void this.ctx.resume();
    if (!this.started) {
      this.started = true;
      this.applyMood();
      this.applyWeather();
    }
  }

  private build(): void {
    const ctx = this.ctx!;

    // Cadena de salida: master → compresor → altavoces (evita saturación).
    const comp = ctx.createDynamicsCompressor();
    comp.threshold.value = -16;
    comp.ratio.value = 6;
    this.master = ctx.createGain();
    this.master.gain.value = this.muted ? 0 : 1;
    this.master.connect(comp);
    comp.connect(ctx.destination);

    this.musicBus = ctx.createGain();
    this.musicBus.gain.value = 0.5;
    this.musicBus.connect(this.master);

    this.sfxBus = ctx.createGain();
    this.sfxBus.gain.value = 0.85;
    this.sfxBus.connect(this.master);

    // Reverb: respuesta al impulso generada (ruido que decae).
    const irLen = Math.floor(ctx.sampleRate * 2.4);
    const ir = ctx.createBuffer(2, irLen, ctx.sampleRate);
    for (let c = 0; c < 2; c++) {
      const d = ir.getChannelData(c);
      for (let i = 0; i < irLen; i++) d[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / irLen, 2.6);
    }
    const conv = ctx.createConvolver();
    conv.buffer = ir;
    const wet = ctx.createGain();
    wet.gain.value = 0.55;
    this.reverbIn = ctx.createGain();
    this.reverbIn.connect(conv);
    conv.connect(wet);
    wet.connect(this.master);

    // Ruido blanco reutilizable.
    this.noiseBuf = ctx.createBuffer(1, ctx.sampleRate * 2, ctx.sampleRate);
    const nd = this.noiseBuf.getChannelData(0);
    for (let i = 0; i < nd.length; i++) nd[i] = Math.random() * 2 - 1;

    this.buildBed();
  }

  /** Cama sonora continua: drone grave + viento. */
  private buildBed(): void {
    const ctx = this.ctx!;
    const out = ctx.createGain();
    out.gain.value = 0;
    out.connect(this.musicBus);
    const send = ctx.createGain();
    send.gain.value = 0.45;
    out.connect(send);
    send.connect(this.reverbIn);

    const droneFilter = ctx.createBiquadFilter();
    droneFilter.type = 'lowpass';
    droneFilter.frequency.value = 300;
    droneFilter.Q.value = 2;
    const droneGain = ctx.createGain();
    droneGain.gain.value = 0.55;
    droneFilter.connect(droneGain);
    droneGain.connect(out);

    const layers: { type: OscillatorType; ratio: number; detune: number }[] = [
      { type: 'sine', ratio: 1, detune: 0 },
      { type: 'triangle', ratio: 1, detune: 7 },
      { type: 'sine', ratio: 1.5, detune: -5 },
    ];
    const oscs = layers.map((l) => {
      const osc = ctx.createOscillator();
      osc.type = l.type;
      osc.frequency.value = 55 * l.ratio;
      osc.detune.value = l.detune;
      osc.connect(droneFilter);
      osc.start();
      return { osc, ratio: l.ratio };
    });

    // El filtro «respira» lentamente.
    const lfo = ctx.createOscillator();
    lfo.frequency.value = 0.07;
    const lfoDepth = ctx.createGain();
    lfoDepth.gain.value = 110;
    lfo.connect(lfoDepth);
    lfoDepth.connect(droneFilter.frequency);
    lfo.start();

    // Viento: ruido filtrado cuyo timbre oscila.
    const wind = ctx.createBufferSource();
    wind.buffer = this.noiseBuf;
    wind.loop = true;
    const windFilter = ctx.createBiquadFilter();
    windFilter.type = 'bandpass';
    windFilter.frequency.value = 520;
    windFilter.Q.value = 0.8;
    const windGain = ctx.createGain();
    windGain.gain.value = 0.04;
    wind.connect(windFilter);
    windFilter.connect(windGain);
    windGain.connect(out);
    const wLfo = ctx.createOscillator();
    wLfo.frequency.value = 0.05;
    const wDepth = ctx.createGain();
    wDepth.gain.value = 260;
    wLfo.connect(wDepth);
    wDepth.connect(windFilter.frequency);
    wLfo.start();
    wind.start();

    this.bed = { out, oscs, droneFilter, windGain };
  }

  // ───────────────────────── ambiente y clima ─────────────────────────

  setMood(mood: Mood): void {
    if (mood === this.mood) return;
    this.mood = mood;
    this.applyMood();
  }

  private applyMood(): void {
    if (!this.ctx || !this.bed) return;
    const now = this.ctx.currentTime;
    window.clearTimeout(this.noteTimer);
    window.clearTimeout(this.pulseTimer);
    if (this.mood === 'off') {
      this.bed.out.gain.setTargetAtTime(0, now, 0.6);
      return;
    }
    const m = MOODS[this.mood];
    this.bed.out.gain.setTargetAtTime(1, now, 1.2);
    this.bed.oscs.forEach((o) => o.osc.frequency.setTargetAtTime(m.drone * o.ratio, now, 1.5));
    this.bed.droneFilter.frequency.setTargetAtTime(m.cutoff, now, 1.5);
    this.bed.windGain.gain.setTargetAtTime(m.wind, now, 1.5);
    this.scheduleNote();
    this.schedulePulse();
  }

  private scheduleNote(): void {
    window.clearTimeout(this.noteTimer);
    if (this.mood === 'off') return;
    const m = MOODS[this.mood];
    const wait = (m.noteEvery[0] + Math.random() * (m.noteEvery[1] - m.noteEvery[0])) * 1000;
    this.noteTimer = window.setTimeout(() => {
      // Si el contexto está suspendido no se programa nada: evita ráfagas al volver.
      if (this.ctx && this.ctx.state === 'running' && !this.muted) {
        const f = m.notes[Math.floor(Math.random() * m.notes.length)] * (Math.random() < 0.35 ? 0.5 : 1);
        const t = this.ctx.currentTime;
        this.tone(f, 'sine', t, 4.2, 0.1, { attack: 0.05, reverb: 0.9, music: true });
        this.tone(f * 2.01, 'sine', t, 2.4, 0.035, { attack: 0.05, reverb: 0.9, music: true });
      }
      this.scheduleNote();
    }, wait);
  }

  private schedulePulse(): void {
    window.clearTimeout(this.pulseTimer);
    if (this.mood === 'off') return;
    const m = MOODS[this.mood];
    if (m.pulse <= 0) return;
    this.pulseTimer = window.setTimeout(() => {
      if (this.ctx && this.ctx.state === 'running' && !this.muted) {
        this.tone(52, 'sine', this.ctx.currentTime, 0.28, 0.4, { to: 34, music: true });
      }
      this.schedulePulse();
    }, m.pulse * 1000);
  }

  setWeather(weather: AmbientWeather): void {
    if (weather === this.weather) return;
    this.weather = weather;
    this.applyWeather();
  }

  /** Bucle de ruido filtrado que se desvanece al detenerse. */
  private noiseLoop(type: BiquadFilterType, freq: number, q: number, gain: number): () => void {
    const ctx = this.ctx!;
    const src = ctx.createBufferSource();
    src.buffer = this.noiseBuf;
    src.loop = true;
    const f = ctx.createBiquadFilter();
    f.type = type;
    f.frequency.value = freq;
    f.Q.value = q;
    const g = ctx.createGain();
    g.gain.setValueAtTime(0, ctx.currentTime);
    g.gain.setTargetAtTime(gain, ctx.currentTime, 0.8);
    src.connect(f);
    f.connect(g);
    g.connect(this.musicBus);
    src.start(0, Math.random());
    return () => {
      g.gain.setTargetAtTime(0, ctx.currentTime, 0.4);
      window.setTimeout(() => {
        try {
          src.stop();
        } catch {
          /* ya detenido */
        }
        src.disconnect();
        g.disconnect();
      }, 1800);
    };
  }

  private applyWeather(): void {
    if (!this.ctx) return;
    this.weatherStop?.();
    this.weatherStop = null;
    window.clearTimeout(this.geigerTimer);

    switch (this.weather) {
      case 'rain':
        this.weatherStop = this.noiseLoop('bandpass', 3600, 0.5, 0.09);
        break;
      case 'storm':
        this.weatherStop = this.noiseLoop('bandpass', 2800, 0.5, 0.15);
        break;
      case 'blood_rain':
        this.weatherStop = this.noiseLoop('bandpass', 2000, 0.6, 0.1);
        break;
      case 'fog':
        this.weatherStop = this.noiseLoop('bandpass', 700, 6, 0.04);
        break;
      case 'eclipse':
        this.weatherStop = this.noiseLoop('lowpass', 130, 0.7, 0.16);
        break;
      case 'radiation':
        this.scheduleGeiger();
        break;
      default:
        break;
    }
  }

  /** Clics aleatorios de contador Geiger. */
  private scheduleGeiger(): void {
    window.clearTimeout(this.geigerTimer);
    if (this.weather !== 'radiation') return;
    this.geigerTimer = window.setTimeout(() => {
      if (this.ctx && this.ctx.state === 'running' && !this.muted) {
        this.noise(this.ctx.currentTime, 0.012, 0.18, { type: 'bandpass', freq: 3200, q: 1.2 });
        if (Math.random() < 0.35) {
          this.noise(this.ctx.currentTime + 0.03, 0.01, 0.12, { type: 'bandpass', freq: 3800, q: 1.2 });
        }
      }
      this.scheduleGeiger();
    }, 60 + Math.random() * 520);
  }

  /** Latido continuo (salud baja). */
  setHeartbeat(on: boolean): void {
    if (on === this.heartOn) return;
    this.heartOn = on;
    window.clearTimeout(this.heartTimer);
    if (!on) return;
    const beat = () => {
      if (!this.heartOn) return;
      if (this.ctx && this.ctx.state === 'running' && !this.muted) this.sfx('heartbeat');
      this.heartTimer = window.setTimeout(beat, 1050);
    };
    beat();
  }

  /** Silencia ambiente, clima y latido (al salir del juego). */
  stopAll(): void {
    this.mood = 'off';
    this.weather = 'clear';
    this.heartOn = false;
    window.clearTimeout(this.heartTimer);
    window.clearTimeout(this.geigerTimer);
    this.weatherStop?.();
    this.weatherStop = null;
    this.applyMood();
  }

  // ───────────────────────── efectos de sonido ─────────────────────────

  sfx(name: SfxName, opts: { delay?: number; volume?: number } = {}): void {
    if (!this.ctx || this.muted || this.ctx.state !== 'running') return;
    this.sfxVol = opts.volume ?? 1;
    this.play(name, this.ctx.currentTime + (opts.delay ?? 0));
    this.sfxVol = 1;
  }

  private play(name: SfxName, t: number): void {
    const ctx = this.ctx!;
    switch (name) {
      case 'click':
        this.tone(520, 'square', t, 0.05, 0.1, { to: 260 });
        break;
      case 'hover':
        this.tone(900, 'sine', t, 0.03, 0.035);
        break;
      case 'select':
        this.tone(330, 'triangle', t, 0.14, 0.16, { reverb: 0.2 });
        this.tone(495, 'triangle', t + 0.07, 0.2, 0.14, { reverb: 0.3 });
        break;
      case 'back':
        this.tone(330, 'triangle', t, 0.12, 0.13, { to: 200 });
        break;
      case 'type':
        this.tone(1300 + Math.random() * 400, 'square', t, 0.012, 0.025);
        break;

      case 'day':
        this.tone(80, 'sine', t, 1.8, 0.55, { to: 30, reverb: 0.3 });
        this.noise(t, 1.9, 0.2, { type: 'lowpass', freq: 200, to: 2600 }, { attack: 1.3, reverb: 0.4 });
        this.tone(220, 'sine', t + 0.9, 2.4, 0.12, { reverb: 0.9 });
        this.tone(329.63, 'sine', t + 1.0, 2.4, 0.08, { reverb: 0.9 });
        break;

      case 'gunshot':
        this.noise(t, 0.16, 0.9, { type: 'bandpass', freq: 1800, q: 0.5 });
        this.tone(140, 'sine', t, 0.25, 0.7, { to: 40 });
        this.noise(t + 0.03, 0.5, 0.22, { type: 'lowpass', freq: 600, to: 120 }, { reverb: 0.6 });
        break;

      case 'explosion':
        this.noise(t, 1.5, 1, { type: 'lowpass', freq: 500, to: 60 }, { reverb: 0.5 });
        this.tone(62, 'sine', t, 1.3, 0.9, { to: 24 });
        break;

      case 'zombie': {
        const osc = ctx.createOscillator();
        osc.type = 'sawtooth';
        osc.frequency.setValueAtTime(95, t);
        osc.frequency.exponentialRampToValueAtTime(52, t + 1.4);
        const vib = ctx.createOscillator();
        vib.frequency.value = 8;
        const vibDepth = ctx.createGain();
        vibDepth.gain.value = 9;
        vib.connect(vibDepth);
        vibDepth.connect(osc.frequency);
        const formant = ctx.createBiquadFilter();
        formant.type = 'bandpass';
        formant.Q.value = 5;
        formant.frequency.setValueAtTime(520, t);
        formant.frequency.exponentialRampToValueAtTime(240, t + 1.3);
        const g = ctx.createGain();
        g.gain.setValueAtTime(0.0001, t);
        g.gain.exponentialRampToValueAtTime(0.5 * this.sfxVol, t + 0.25);
        g.gain.exponentialRampToValueAtTime(0.0001, t + 1.5);
        osc.connect(formant);
        formant.connect(g);
        g.connect(this.sfxBus);
        const send = ctx.createGain();
        send.gain.value = 0.3;
        g.connect(send);
        send.connect(this.reverbIn);
        osc.start(t);
        vib.start(t);
        osc.stop(t + 1.6);
        vib.stop(t + 1.6);
        this.noise(t, 1.2, 0.14, { type: 'bandpass', freq: 1100, q: 2 }, { attack: 0.2 });
        break;
      }

      case 'thunder':
        this.noise(t, 3.4, 0.85, { type: 'lowpass', freq: 900, to: 110 }, { attack: 0.05, reverb: 0.5 });
        this.noise(t + 0.45, 2.6, 0.5, { type: 'lowpass', freq: 500, to: 70 }, { attack: 0.2 });
        this.tone(42, 'sine', t, 2.6, 0.45, { to: 28 });
        break;

      case 'radio':
        this.noise(t, 0.5, 0.25, { type: 'bandpass', freq: 2200, q: 0.8 });
        this.tone(1000, 'square', t + 0.55, 0.08, 0.09);
        this.tone(1400, 'square', t + 0.7, 0.08, 0.09);
        break;

      case 'hurt':
        this.tone(170, 'sawtooth', t, 0.38, 0.32, { to: 50, lowpass: 900 });
        this.noise(t, 0.16, 0.4, { type: 'lowpass', freq: 320 });
        break;

      case 'heal':
        [523.25, 659.25, 783.99, 1046.5].forEach((f, i) =>
          this.tone(f, 'sine', t + i * 0.09, 0.4, 0.13, { reverb: 0.5 }),
        );
        break;

      case 'build':
        [0, 0.18, 0.36].forEach((d) => {
          this.noise(t + d, 0.07, 0.5, { type: 'bandpass', freq: 900, q: 1.2 });
          this.tone(180, 'triangle', t + d, 0.1, 0.3, { to: 90 });
        });
        break;

      case 'achievement':
        [523.25, 659.25, 783.99, 1046.5, 1318.5].forEach((f, i) =>
          this.tone(f, 'triangle', t + i * 0.08, 0.7, 0.15, { reverb: 0.6 }),
        );
        this.noise(t + 0.3, 0.7, 0.05, { type: 'highpass', freq: 6000 }, { attack: 0.2 });
        break;

      case 'discover':
        this.tone(1200, 'sine', t, 1.0, 0.13, { reverb: 0.8 });
        this.tone(1200, 'sine', t + 0.5, 0.8, 0.05, { reverb: 0.8 });
        break;

      case 'warning':
        [0, 0.3].forEach((d) => {
          this.tone(880, 'square', t + d, 0.12, 0.08);
          this.tone(660, 'square', t + d + 0.15, 0.12, 0.08);
        });
        break;

      case 'heartbeat':
        this.tone(56, 'sine', t, 0.2, 0.6, { to: 40 });
        this.tone(50, 'sine', t + 0.24, 0.22, 0.42, { to: 34 });
        break;

      case 'gameover':
        this.tone(110, 'sawtooth', t, 3.2, 0.3, { to: 28, lowpass: 500, reverb: 0.6 });
        this.tone(62, 'sine', t, 2.8, 0.6, { to: 20 });
        this.tone(130.81, 'sine', t + 0.3, 3, 0.1, { reverb: 0.9 });
        break;

      case 'victory':
        [261.63, 329.63, 392, 523.25, 659.25, 784].forEach((f, i) =>
          this.tone(f, 'triangle', t + i * 0.14, 1.4, 0.15, { reverb: 0.8 }),
        );
        break;
    }
  }

  // ───────────────────────── primitivas ─────────────────────────

  private tone(
    freq: number,
    type: OscillatorType,
    t: number,
    dur: number,
    peak: number,
    o: ToneOpts = {},
  ): void {
    const ctx = this.ctx!;
    const osc = ctx.createOscillator();
    osc.type = type;
    osc.frequency.setValueAtTime(freq, t);
    if (o.to) osc.frequency.exponentialRampToValueAtTime(Math.max(1, o.to), t + dur);

    const g = ctx.createGain();
    const a = o.attack ?? 0.005;
    g.gain.setValueAtTime(0.0001, t);
    g.gain.exponentialRampToValueAtTime(Math.max(0.0002, peak * (o.music ? 1 : this.sfxVol)), t + a);
    g.gain.exponentialRampToValueAtTime(0.0001, t + dur);

    let head: AudioNode = osc;
    if (o.lowpass) {
      const lp = ctx.createBiquadFilter();
      lp.type = 'lowpass';
      lp.frequency.value = o.lowpass;
      osc.connect(lp);
      head = lp;
    }
    head.connect(g);
    g.connect(o.music ? this.musicBus : this.sfxBus);
    if (o.reverb) {
      const s = ctx.createGain();
      s.gain.value = o.reverb;
      g.connect(s);
      s.connect(this.reverbIn);
    }
    osc.start(t);
    osc.stop(t + dur + 0.05);
  }

  private noise(t: number, dur: number, peak: number, f: NoiseFilter, o: NoiseOpts = {}): void {
    const ctx = this.ctx!;
    const src = ctx.createBufferSource();
    src.buffer = this.noiseBuf;
    src.loop = true;

    const filt = ctx.createBiquadFilter();
    filt.type = f.type;
    filt.frequency.setValueAtTime(f.freq, t);
    if (f.to) filt.frequency.exponentialRampToValueAtTime(Math.max(10, f.to), t + dur);
    filt.Q.value = f.q ?? 0.7;

    const g = ctx.createGain();
    const a = o.attack ?? 0.003;
    g.gain.setValueAtTime(0.0001, t);
    g.gain.exponentialRampToValueAtTime(Math.max(0.0002, peak * this.sfxVol), t + a);
    g.gain.exponentialRampToValueAtTime(0.0001, t + dur);

    src.connect(filt);
    filt.connect(g);
    g.connect(this.sfxBus);
    if (o.reverb) {
      const s = ctx.createGain();
      s.gain.value = o.reverb;
      g.connect(s);
      s.connect(this.reverbIn);
    }
    src.start(t, Math.random() * 1.5);
    src.stop(t + dur + 0.05);
  }
}

export const audio = new AudioEngine();
