import { useEffect, useRef, useState, type KeyboardEvent, type PointerEvent } from 'react';
import { Move, ZoomIn, ZoomOut } from 'lucide-react';
import { viewCrop, type CropRect } from '../lib/image-crop';

type Props = {
  file: File;
  round?: boolean;
  /** Avisa a posição escolhida a cada ajuste (recorte em pixels da imagem original). */
  onChange: (crop: CropRect) => void;
};

const FRAME = 260;

/**
 * Editor simples de posição: arraste a foto (mouse ou dedo) e use o zoom
 * para enquadrar o rosto. Funciona também pelo teclado (setas e +/-).
 */
export function ImageCropper({ file, round = true, onChange }: Props) {
  const [image, setImage] = useState<{ url: string; width: number; height: number } | null>(null);
  const natural = image;
  const [zoom, setZoom] = useState(1);
  const [offset, setOffset] = useState({ x: 0, y: 0 });
  const drag = useRef<{ x: number; y: number; start: { x: number; y: number } } | null>(null);
  const report = useRef(onChange);
  useEffect(() => {
    report.current = onChange;
  });

  // O componente é montado de novo a cada arquivo (key no pai), então zoom e posição recomeçam.
  useEffect(() => {
    const objectUrl = URL.createObjectURL(file);
    const loader = new Image();
    loader.onload = () => setImage({ url: objectUrl, width: loader.naturalWidth, height: loader.naturalHeight });
    loader.src = objectUrl;
    return () => {
      loader.onload = null;
      URL.revokeObjectURL(objectUrl);
    };
  }, [file]);

  const frame = { width: FRAME, height: FRAME };
  const view = natural ? viewCrop(natural, frame, zoom, offset) : null;

  useEffect(() => {
    if (view) report.current(view.crop);
    // Recalcula quando a posição muda; `view` é derivado destes valores.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [image, zoom, view?.offset.x, view?.offset.y]);

  function move(dx: number, dy: number) {
    if (!natural) return;
    setOffset((current) => viewCrop(natural, frame, zoom, { x: current.x + dx, y: current.y + dy }).offset);
  }
  function changeZoom(next: number) {
    const value = Math.min(3, Math.max(1, next));
    setZoom(value);
    if (natural) setOffset((current) => viewCrop(natural, frame, value, current).offset);
  }
  function onPointerDown(event: PointerEvent<HTMLDivElement>) {
    event.currentTarget.setPointerCapture(event.pointerId);
    drag.current = { x: event.clientX, y: event.clientY, start: view?.offset ?? offset };
  }
  function onPointerMove(event: PointerEvent<HTMLDivElement>) {
    if (!drag.current || !natural) return;
    const next = {
      x: drag.current.start.x + event.clientX - drag.current.x,
      y: drag.current.start.y + event.clientY - drag.current.y,
    };
    setOffset(viewCrop(natural, frame, zoom, next).offset);
  }
  function onKeyDown(event: KeyboardEvent<HTMLDivElement>) {
    const step = event.shiftKey ? 30 : 10;
    const actions: Record<string, () => void> = {
      ArrowLeft: () => move(step, 0),
      ArrowRight: () => move(-step, 0),
      ArrowUp: () => move(0, step),
      ArrowDown: () => move(0, -step),
      '+': () => changeZoom(zoom + 0.1),
      '=': () => changeZoom(zoom + 0.1),
      '-': () => changeZoom(zoom - 0.1),
    };
    const action = actions[event.key];
    if (!action) return;
    event.preventDefault();
    action();
  }

  const shown = view && natural ? { width: natural.width * view.scale, height: natural.height * view.scale } : null;
  return (
    <div className="image-cropper">
      <div
        className={`cropper-frame${round ? ' round' : ''}`}
        style={{ width: FRAME, height: FRAME }}
        tabIndex={0}
        role="application"
        aria-label="Posicionar foto: arraste ou use as setas; + e - para zoom"
        onPointerDown={onPointerDown}
        onPointerMove={onPointerMove}
        onPointerUp={() => (drag.current = null)}
        onPointerCancel={() => (drag.current = null)}
        onWheel={(event) => changeZoom(zoom - event.deltaY * 0.002)}
        onKeyDown={onKeyDown}
      >
        {image && (
          <img
            src={image.url}
            alt=""
            draggable={false}
            style={
              shown && view
                ? {
                    width: shown.width,
                    height: shown.height,
                    left: (FRAME - shown.width) / 2 + view.offset.x,
                    top: (FRAME - shown.height) / 2 + view.offset.y,
                  }
                : { opacity: 0 }
            }
          />
        )}
        <span className="cropper-hint" aria-hidden="true">
          <Move size={14} /> Arraste para posicionar
        </span>
      </div>
      <label className="cropper-zoom">
        <ZoomOut size={16} aria-hidden="true" />
        <span className="sr-only">Zoom</span>
        <input
          type="range"
          min={1}
          max={3}
          step={0.01}
          value={zoom}
          onChange={(event) => changeZoom(Number(event.target.value))}
        />
        <ZoomIn size={16} aria-hidden="true" />
      </label>
    </div>
  );
}
