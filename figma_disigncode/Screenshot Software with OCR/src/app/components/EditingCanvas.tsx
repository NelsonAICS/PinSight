import { useState, useRef, useEffect } from 'react';
import { X, ChevronDown } from 'lucide-react';

interface DrawElement {
  type: 'rectangle' | 'circle' | 'line' | 'pencil' | 'highlighter' | 'text';
  points: { x: number; y: number }[];
  color: string;
  lineWidth: number;
  text?: string;
  fontSize?: number;
  fontWeight?: string;
  fontStyle?: string;
}

interface EditingCanvasProps {
  imageUrl: string;
  onSave: (canvas: HTMLCanvasElement) => void;
  onClose: () => void;
}

export function EditingCanvas({ imageUrl, onSave, onClose }: EditingCanvasProps) {
  const canvasRef = useRef<HTMLCanvasElement>(null);
  const overlayRef = useRef<HTMLDivElement>(null);
  const [tool, setTool] = useState<'rectangle' | 'circle' | 'line' | 'pencil' | 'highlighter' | 'text' | 'eraser' | null>(null);
  const [color, setColor] = useState('#FF3B30');
  const [showColorPicker, setShowColorPicker] = useState(false);
  const [showTextTools, setShowTextTools] = useState(false);
  const [fontSize, setFontSize] = useState(18);
  const [fontWeight, setFontWeight] = useState('normal');
  const [fontStyle, setFontStyle] = useState('normal');
  const [elements, setElements] = useState<DrawElement[]>([]);
  const [currentElement, setCurrentElement] = useState<DrawElement | null>(null);
  const [isDrawing, setIsDrawing] = useState(false);
  const [selection] = useState({ x: 100, y: 100, width: 600, height: 400 });
  const [image, setImage] = useState<HTMLImageElement | null>(null);

  useEffect(() => {
    const img = new Image();
    img.src = imageUrl;
    img.onload = () => {
      setImage(img);
      if (canvasRef.current) {
        canvasRef.current.width = selection.width;
        canvasRef.current.height = selection.height;
        redraw(img, elements);
      }
    };
  }, [imageUrl]);

  const redraw = (img: HTMLImageElement, els: DrawElement[]) => {
    const canvas = canvasRef.current;
    if (!canvas) return;
    const ctx = canvas.getContext('2d');
    if (!ctx) return;

    ctx.clearRect(0, 0, canvas.width, canvas.height);
    ctx.fillStyle = 'white';
    ctx.fillRect(0, 0, canvas.width, canvas.height);

    els.forEach(el => {
      ctx.strokeStyle = el.color;
      ctx.fillStyle = el.color;
      ctx.lineWidth = el.lineWidth;
      ctx.lineCap = 'round';
      ctx.lineJoin = 'round';

      if (el.type === 'rectangle' && el.points.length === 2) {
        const [p1, p2] = el.points;
        ctx.strokeRect(p1.x, p1.y, p2.x - p1.x, p2.y - p1.y);
      } else if (el.type === 'circle' && el.points.length === 2) {
        const [p1, p2] = el.points;
        const radius = Math.sqrt(Math.pow(p2.x - p1.x, 2) + Math.pow(p2.y - p1.y, 2));
        ctx.beginPath();
        ctx.arc(p1.x, p1.y, radius, 0, 2 * Math.PI);
        ctx.stroke();
      } else if ((el.type === 'pencil' || el.type === 'highlighter') && el.points.length > 0) {
        if (el.type === 'highlighter') {
          ctx.globalAlpha = 0.4;
        }
        ctx.beginPath();
        el.points.forEach((point, i) => {
          if (i === 0) ctx.moveTo(point.x, point.y);
          else ctx.lineTo(point.x, point.y);
        });
        ctx.stroke();
        ctx.globalAlpha = 1;
      } else if (el.type === 'text' && el.points.length > 0 && el.text) {
        ctx.font = `${el.fontStyle} ${el.fontWeight} ${el.fontSize}px -apple-system, BlinkMacSystemFont, "SF Pro Text", sans-serif`;
        ctx.fillText(el.text, el.points[0].x, el.points[0].y);
      }
    });
  };

  useEffect(() => {
    if (image) {
      redraw(image, elements);
    }
  }, [elements, image]);

  const handleMouseDown = (e: React.MouseEvent) => {
    if (!tool) return;
    const rect = overlayRef.current?.getBoundingClientRect();
    if (!rect) return;
    const x = e.clientX - rect.left;
    const y = e.clientY - rect.top;

    if (tool === 'text') {
      const text = prompt('输入文字:');
      if (text) {
        const newEl: DrawElement = {
          type: 'text',
          points: [{ x, y }],
          color,
          lineWidth: 2,
          text,
          fontSize,
          fontWeight,
          fontStyle,
        };
        setElements([...elements, newEl]);
      }
      return;
    }

    setIsDrawing(true);
    const lineWidth = tool === 'highlighter' ? 20 : tool === 'pencil' ? 3 : 2;
    setCurrentElement({
      type: tool,
      points: [{ x, y }],
      color,
      lineWidth,
    });
  };

  const handleMouseMove = (e: React.MouseEvent) => {
    if (!isDrawing || !currentElement || !tool) return;
    const rect = overlayRef.current?.getBoundingClientRect();
    if (!rect) return;
    const x = e.clientX - rect.left;
    const y = e.clientY - rect.top;

    if (tool === 'pencil' || tool === 'highlighter') {
      const updated = { ...currentElement, points: [...currentElement.points, { x, y }] };
      setCurrentElement(updated);
      if (image) redraw(image, [...elements, updated]);
    } else if (tool === 'rectangle' || tool === 'circle') {
      const updated = { ...currentElement, points: [currentElement.points[0], { x, y }] };
      setCurrentElement(updated);
      if (image) redraw(image, [...elements, updated]);
    }
  };

  const handleMouseUp = () => {
    if (isDrawing && currentElement) {
      setElements([...elements, currentElement]);
    }
    setIsDrawing(false);
    setCurrentElement(null);
  };

  const undo = () => {
    setElements(elements.slice(0, -1));
  };

  const colors = [
    '#FF3B30', '#000000', '#4A4A4A', '#8E8E93',
    '#D1D1D6', '#FF9500', '#FFCC00', '#34C759',
    '#00C7BE', '#30B0C7', '#32ADE6', '#007AFF',
    '#5856D6', '#AF52DE', '#FF2D55',
  ];

  const toolButtons = [
    { icon: 'rectangle', title: '矩形', value: 'rectangle' as const },
    { icon: 'circle', title: '圆形', value: 'circle' as const },
    { icon: 'line', title: '折线', value: 'line' as const },
    { icon: 'pencil', title: '画笔', value: 'pencil' as const },
    { icon: 'highlighter', title: '荧光笔', value: 'highlighter' as const },
    { icon: 'color', title: '颜色', value: 'color' as const },
    { icon: 'text', title: '文字', value: 'text' as const },
    { icon: 'eraser', title: '橡皮擦', value: 'eraser' as const },
  ];

  return (
    <div className="fixed inset-0 bg-black/30 z-50">
      <div className="absolute" style={{ left: selection.x, top: selection.y, width: selection.width, height: selection.height }}>
        <div
          className="relative bg-white"
          style={{
            width: selection.width,
            height: selection.height,
            boxShadow: '0 0 0 2px #007AFF',
          }}
        >
          <canvas ref={canvasRef} className="absolute inset-0" />
          <div
            ref={overlayRef}
            className="absolute inset-0"
            onMouseDown={handleMouseDown}
            onMouseMove={handleMouseMove}
            onMouseUp={handleMouseUp}
            onMouseLeave={handleMouseUp}
            style={{ cursor: tool ? 'crosshair' : 'default' }}
          />
        </div>

        {[
          { x: 0, y: 0 },
          { x: selection.width / 2, y: 0 },
          { x: selection.width, y: 0 },
          { x: 0, y: selection.height / 2 },
          { x: selection.width, y: selection.height / 2 },
          { x: 0, y: selection.height },
          { x: selection.width / 2, y: selection.height },
          { x: selection.width, y: selection.height },
        ].map((point, i) => (
          <div
            key={i}
            className="absolute w-2 h-2 bg-white border-2 border-[#007AFF] rounded-full"
            style={{ left: point.x - 4, top: point.y - 4 }}
          />
        ))}

        <div className="absolute bg-[#2C2C2E] text-white px-2 py-1 rounded-md text-xs font-medium" style={{ left: 0, top: -30 }}>
          {selection.width} x {selection.height} pt
        </div>

        <div className="absolute" style={{ left: selection.width / 2 - 260, top: selection.height + 10 }}>
          <div className="bg-white rounded-lg shadow-2xl p-1.5 flex items-center gap-0.5">
            {toolButtons.map((btn, i) => (
              <div key={i}>
                {btn.value === 'color' ? (
                  <button
                    onClick={() => setShowColorPicker(!showColorPicker)}
                    className={`p-2 hover:bg-gray-100 rounded ${showColorPicker ? 'bg-[#007AFF] text-white' : ''}`}
                    title={btn.title}
                  >
                    <div className="w-5 h-5 border border-gray-300 rounded" style={{ backgroundColor: color }} />
                  </button>
                ) : (
                  <button
                    onClick={() => {
                      if (btn.value === 'text') {
                        setShowTextTools(!showTextTools);
                        setTool(btn.value);
                      } else {
                        setTool(tool === btn.value ? null : btn.value);
                        setShowTextTools(false);
                      }
                      setShowColorPicker(false);
                    }}
                    className={`p-2 hover:bg-gray-100 rounded ${tool === btn.value ? 'bg-[#007AFF] text-white' : ''}`}
                    title={btn.title}
                  >
                    {btn.icon === 'rectangle' && <svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.5"><rect x="4" y="4" width="12" height="12" rx="1" /></svg>}
                    {btn.icon === 'circle' && <svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.5"><circle cx="10" cy="10" r="6" /></svg>}
                    {btn.icon === 'line' && <svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.5" strokeLinecap="round" strokeLinejoin="round"><polyline points="4,14 8,6 12,10 16,4" /></svg>}
                    {btn.icon === 'pencil' && <svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.5" strokeLinecap="round"><path d="M14 4L16 6L8 14L6 16L4 14L6 12L14 4Z" /></svg>}
                    {btn.icon === 'highlighter' && <svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.5"><path d="M4 16L8 12L12 16L8 18L4 16Z" /><rect x="8" y="4" width="8" height="8" transform="rotate(45 12 8)" /></svg>}
                    {btn.icon === 'text' && <svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.5"><path d="M6 5h8M10 5v10M8 15h4" strokeLinecap="round" /></svg>}
                    {btn.icon === 'eraser' && <svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.5"><path d="M14 6L8 12M6 10L10 14L14 10" strokeLinecap="round" /></svg>}
                  </button>
                )}
                {(i === 4 || i === 6) && <div className="w-px h-5 bg-gray-300 mx-0.5" />}
              </div>
            ))}

            <div className="w-px h-5 bg-gray-300 mx-0.5" />

            <button onClick={undo} disabled={elements.length === 0} className="p-2 hover:bg-gray-100 rounded disabled:opacity-30" title="撤销">
              <svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.5" strokeLinecap="round">
                <path d="M6 8H14C15.1 8 16 8.9 16 10V12C16 13.1 15.1 14 14 14H8M6 8L8 6M6 8L8 10" />
              </svg>
            </button>
            <button className="p-2 hover:bg-gray-100 rounded" title="重做">
              <svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.5" strokeLinecap="round">
                <path d="M14 8H6C4.9 8 4 8.9 4 10V12C4 13.1 4.9 14 6 14H12M14 8L12 6M14 8L12 10" />
              </svg>
            </button>

            <div className="w-px h-5 bg-gray-300 mx-0.5" />

            <button onClick={onClose} className="p-2 hover:bg-gray-100 rounded" title="关闭">
              <X className="w-5 h-5" />
            </button>
            <button className="p-2 hover:bg-gray-100 rounded" title="固定">
              <svg width="20" height="20" viewBox="0 0 20 20" fill="none" stroke="currentColor" strokeWidth="1.5">
                <path d="M10 4V16M10 4L6 8M10 4L14 8" strokeLinecap="round" strokeLinejoin="round" />
              </svg>
            </button>
            <button onClick={() => canvasRef.current && onSave(canvasRef.current)} className="p-2 hover:bg-gray-100 rounded" title="保存">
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

          {showTextTools && (
            <div className="bg-white rounded-lg shadow-2xl p-1.5 flex items-center gap-2 mt-2">
              <button
                onClick={() => setFontWeight(fontWeight === 'bold' ? 'normal' : 'bold')}
                className={`px-2 py-1 hover:bg-gray-100 rounded font-bold ${fontWeight === 'bold' ? 'bg-gray-200' : ''}`}
              >
                B
              </button>
              <button
                onClick={() => setFontStyle(fontStyle === 'italic' ? 'normal' : 'italic')}
                className={`px-2 py-1 hover:bg-gray-100 rounded italic ${fontStyle === 'italic' ? 'bg-gray-200' : ''}`}
              >
                I
              </button>
              <button className="px-2 py-1 hover:bg-gray-100 rounded underline">A</button>
              <div className="w-px h-5 bg-gray-300" />
              <button className="px-3 py-1 hover:bg-gray-100 rounded text-sm flex items-center gap-1">
                .AppleSystemUIFont <ChevronDown className="w-3 h-3" />
              </button>
              <button className="px-3 py-1 hover:bg-gray-100 rounded text-sm flex items-center gap-1">
                {fontSize.toFixed(2)} <ChevronDown className="w-3 h-3" />
              </button>
              <div className="w-px h-5 bg-gray-300" />
              <div className="flex gap-0.5">
                {colors.slice(0, 8).map((c, i) => (
                  <button
                    key={i}
                    onClick={() => setColor(c)}
                    className={`w-5 h-5 rounded ${color === c ? 'ring-2 ring-[#007AFF] ring-offset-1' : ''}`}
                    style={{ backgroundColor: c }}
                  />
                ))}
              </div>
            </div>
          )}

          {showColorPicker && (
            <div className="bg-white rounded-lg shadow-2xl p-2 mt-2 grid grid-cols-8 gap-1">
              {colors.map((c, i) => (
                <button
                  key={i}
                  onClick={() => { setColor(c); setShowColorPicker(false); }}
                  className={`w-6 h-6 rounded ${color === c ? 'ring-2 ring-[#007AFF] ring-offset-1' : ''}`}
                  style={{ backgroundColor: c }}
                />
              ))}
            </div>
          )}
        </div>
      </div>
    </div>
  );
}
