/**
 * Som de aviso (dois toques curtos), gerado no navegador: sem arquivo de áudio.
 * Navegadores só liberam som depois que a pessoa interage com a página, então o
 * áudio é preparado no primeiro clique/toque/tecla.
 */
const PREF_KEY = 'zelupia:notice-sound';
const LAST_KEY = 'zelupia:last-chime';

let context: AudioContext | null = null;

function getContext() {
  if (context) return context;
  const Ctor =
    window.AudioContext ?? (window as unknown as { webkitAudioContext?: typeof AudioContext }).webkitAudioContext;
  if (!Ctor) return null;
  context = new Ctor();
  return context;
}

/** Prepara o áudio na primeira interação (exigência dos navegadores). */
export function unlockSoundOnInteraction() {
  const unlock = () => {
    const ctx = getContext();
    if (ctx && ctx.state === 'suspended') void ctx.resume();
    for (const name of ['pointerdown', 'keydown', 'touchstart'] as const) window.removeEventListener(name, unlock);
  };
  for (const name of ['pointerdown', 'keydown', 'touchstart'] as const)
    window.addEventListener(name, unlock, { passive: true });
}

export function soundEnabled() {
  try {
    return window.localStorage.getItem(PREF_KEY) !== 'off';
  } catch {
    return true;
  }
}

export function setSoundEnabled(on: boolean) {
  try {
    window.localStorage.setItem(PREF_KEY, on ? 'on' : 'off');
  } catch {
    // armazenamento indisponível
  }
}

/** Toca o som de mensagem. Com várias abas abertas, só uma toca. */
export function playChime() {
  if (!soundEnabled()) return;
  try {
    const now = Date.now();
    if (now - Number(window.localStorage.getItem(LAST_KEY) ?? 0) < 5_000) return;
    window.localStorage.setItem(LAST_KEY, String(now));
  } catch {
    // sem armazenamento: toca mesmo assim
  }
  const ctx = getContext();
  if (!ctx || ctx.state !== 'running') return;
  const start = ctx.currentTime + 0.02;
  [
    [880, 0],
    [1320, 0.16],
  ].forEach(([freq, delay]) => {
    const osc = ctx.createOscillator();
    const gain = ctx.createGain();
    osc.type = 'sine';
    osc.frequency.value = freq;
    gain.gain.setValueAtTime(0.0001, start + delay);
    gain.gain.exponentialRampToValueAtTime(0.25, start + delay + 0.02);
    gain.gain.exponentialRampToValueAtTime(0.0001, start + delay + 0.35);
    osc.connect(gain).connect(ctx.destination);
    osc.start(start + delay);
    osc.stop(start + delay + 0.4);
  });
}
