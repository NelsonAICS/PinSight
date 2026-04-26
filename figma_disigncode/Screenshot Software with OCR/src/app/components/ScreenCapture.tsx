import { useState, useRef, useEffect } from 'react';
import { X } from 'lucide-react';

interface Selection {
  x: number;
  y: number;
  width: number;
  height: number;
}

interface ScreenCaptureProps {
  onCapture: (imageData: string) => void;
  onCancel: () => void;
}

export function ScreenCapture({ onCapture, onCancel }: ScreenCaptureProps) {
  const [isSelecting, setIsSelecting] = useState(false);
  const [selection, setSelection] = useState<Selection | null>(null);
  const [startPoint, setStartPoint] = useState({ x: 0, y: 0 });
  const canvasRef = useRef<HTMLCanvasElement>(null);

  useEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas) return;

    canvas.width = window.innerWidth;
    canvas.height = window.innerHeight;

    const ctx = canvas.getContext('2d');
    if (!ctx) return;

    ctx.fillStyle = 'rgba(0, 0, 0, 0.3)';
    ctx.fillRect(0, 0, canvas.width, canvas.height);
  }, []);

  const handleMouseDown = (e: React.MouseEvent) => {
    const x = e.clientX;
    const y = e.clientY;
    setStartPoint({ x, y });
    setIsSelecting(true);
    setSelection({ x, y, width: 0, height: 0 });
  };

  const handleMouseMove = (e: React.MouseEvent) => {
    if (!isSelecting) return;

    const width = e.clientX - startPoint.x;
    const height = e.clientY - startPoint.y;

    setSelection({
      x: width < 0 ? e.clientX : startPoint.x,
      y: height < 0 ? e.clientY : startPoint.y,
      width: Math.abs(width),
      height: Math.abs(height),
    });
  };

  const handleMouseUp = () => {
    setIsSelecting(false);
  };

  const handleConfirm = () => {
    if (selection) {
      onCapture('captured');
    }
  };

  const handleKeyDown = (e: KeyboardEvent) => {
    if (e.key === 'Escape') {
      onCancel();
    }
  };

  useEffect(() => {
    window.addEventListener('keydown', handleKeyDown);
    return () => window.removeEventListener('keydown', handleKeyDown);
  }, []);

  return (
    <div className="fixed inset-0 z-50" onMouseDown={handleMouseDown} onMouseMove={handleMouseMove} onMouseUp={handleMouseUp}>
      <canvas ref={canvasRef} className="absolute inset-0" />

      {selection && selection.width > 0 && selection.height > 0 && (
        <>
          <div
            className="absolute bg-white"
            style={{
              left: selection.x,
              top: selection.y,
              width: selection.width,
              height: selection.height,
              boxShadow: '0 0 0 2px #007AFF, 0 0 0 9999px rgba(0, 0, 0, 0.3)',
              pointerEvents: 'none',
            }}
          />

          {[
            { x: selection.x, y: selection.y },
            { x: selection.x + selection.width / 2, y: selection.y },
            { x: selection.x + selection.width, y: selection.y },
            { x: selection.x, y: selection.y + selection.height / 2 },
            { x: selection.x + selection.width, y: selection.y + selection.height / 2 },
            { x: selection.x, y: selection.y + selection.height },
            { x: selection.x + selection.width / 2, y: selection.y + selection.height },
            { x: selection.x + selection.width, y: selection.y + selection.height },
          ].map((point, i) => (
            <div
              key={i}
              className="absolute w-2 h-2 bg-white border-2 border-[#007AFF] rounded-full"
              style={{
                left: point.x - 4,
                top: point.y - 4,
                cursor: 'nwse-resize',
              }}
            />
          ))}

          <div
            className="absolute bg-[#2C2C2E] text-white px-2 py-1 rounded-md text-xs font-medium"
            style={{
              left: selection.x,
              top: selection.y - 30,
            }}
          >
            {Math.round(selection.width)} x {Math.round(selection.height)} pt
          </div>

          {!isSelecting && (
            <div
              className="absolute"
              style={{
                left: selection.x + selection.width / 2 - 250,
                top: selection.y + selection.height + 10,
              }}
            >
              <div className="bg-white rounded-lg shadow-2xl px-3 py-2 flex items-center gap-1">
                <button className="p-2 hover:bg-gray-100 rounded" title="矩形" onClick={handleConfirm}>
                  <svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.5">
                    <rect x="4" y="4" width="12" height="12" rx="1" />
                  </svg>
                </button>
                <button className="p-2 hover:bg-gray-100 rounded" title="圆形">
                  <svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.5">
                    <circle cx="10" cy="10" r="6" />
                  </svg>
                </button>
                <button className="p-2 hover:bg-gray-100 rounded" title="折线">
                  <svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.5" strokeLinecap="round" strokeLinejoin="round">
                    <polyline points="4,14 8,6 12,10 16,4" />
                  </svg>
                </button>
                <button className="p-2 hover:bg-gray-100 rounded" title="画笔">
                  <svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.5" strokeLinecap="round">
                    <path d="M14 4L16 6L8 14L6 16L4 14L6 12L14 4Z" />
                  </svg>
                </button>
                <button className="p-2 hover:bg-gray-100 rounded" title="荧光笔">
                  <svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.5">
                    <path d="M4 16L8 12L12 16L8 18L4 16Z" />
                    <rect x="8" y="4" width="8" height="8" transform="rotate(45 12 8)" />
                  </svg>
                </button>
                <button className="p-2 hover:bg-gray-100 rounded" title="颜色">
                  <svg width="20" height="20" viewBox="0 0 20 20" fill="none">
                    <rect x="6" y="6" width="8" height="8" fill="currentColor" stroke="currentColor" strokeWidth="1.5" />
                  </svg>
                </button>
                <button className="p-2 hover:bg-gray-100 rounded" title="文字">
                  <svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.5">
                    <path d="M6 5h8M10 5v10M8 15h4" strokeLinecap="round" />
                  </svg>
                </button>
                <button className="p-2 hover:bg-gray-100 rounded" title="橡皮擦">
                  <svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.5">
                    <path d="M14 6L8 12M6 10L10 14L14 10" strokeLinecap="round" />
                  </svg>
                </button>

                <div className="w-px h-5 bg-gray-300 mx-1" />

                <button className="p-2 hover:bg-gray-100 rounded" title="撤销">
                  <svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.5" strokeLinecap="round">
                    <path d="M6 8H14C15.1 8 16 8.9 16 10V12C16 13.1 15.1 14 14 14H8M6 8L8 6M6 8L8 10" />
                  </svg>
                </button>
                <button className="p-2 hover:bg-gray-100 rounded" title="重做">
                  <svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.5" strokeLinecap="round">
                    <path d="M14 8H6C4.9 8 4 8.9 4 10V12C4 13.1 4.9 14 6 14H12M14 8L12 6M14 8L12 10" />
                  </svg>
                </button>

                <div className="w-px h-5 bg-gray-300 mx-1" />

                <button className="p-2 hover:bg-gray-100 rounded" title="关闭" onClick={onCancel}>
                  <X className="w-5 h-5" />
                </button>
                <button className="p-2 hover:bg-gray-100 rounded" title="固定">
                  <svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.5">
                    <path d="M10 4V16M10 4L6 8M10 4L14 8" strokeLinecap="round" strokeLinejoin="round" />
                  </svg>
                </button>
                <button className="p-2 hover:bg-gray-100 rounded" title="保存">
                  <svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.5">
                    <rect x="4" y="4" width="12" height="12" rx="1" />
                    <path d="M7 4V8H13V4" />
                  </svg>
                </button>
                <button className="p-2 hover:bg-gray-100 rounded" title="复制">
                  <svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.5">
                    <rect x="6" y="6" width="10" height="10" rx="1" />
                    <rect x="4" y="4" width="10" height="10" rx="1" />
                  </svg>
                </button>
              </div>
            </div>
          )}
        </>
      )}
    </div>
  );
}
