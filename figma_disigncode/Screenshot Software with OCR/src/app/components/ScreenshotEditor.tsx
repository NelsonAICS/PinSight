import { useRef, useState, useEffect } from 'react';
import { Pencil, Type, Square, Circle, ArrowRight, Undo, Redo, Save, X } from 'lucide-react';

interface DrawElement {
  type: 'rectangle' | 'circle' | 'arrow' | 'pencil' | 'text';
  x: number;
  y: number;
  x2?: number;
  y2?: number;
  points?: { x: number; y: number }[];
  text?: string;
  color: string;
  lineWidth: number;
}

interface ScreenshotEditorProps {
  imageUrl: string;
  onSave: (canvas: HTMLCanvasElement) => void;
  onClose: () => void;
}

export function ScreenshotEditor({ imageUrl, onSave, onClose }: ScreenshotEditorProps) {
  const canvasRef = useRef<HTMLCanvasElement>(null);
  const [tool, setTool] = useState<'rectangle' | 'circle' | 'arrow' | 'pencil' | 'text' | null>(null);
  const [color, setColor] = useState('#FF3B30');
  const [isDrawing, setIsDrawing] = useState(false);
  const [elements, setElements] = useState<DrawElement[]>([]);
  const [history, setHistory] = useState<DrawElement[][]>([[]]);
  const [historyIndex, setHistoryIndex] = useState(0);
  const [currentElement, setCurrentElement] = useState<DrawElement | null>(null);
  const [image, setImage] = useState<HTMLImageElement | null>(null);

  useEffect(() => {
    const img = new Image();
    img.crossOrigin = 'anonymous';
    img.onload = () => {
      setImage(img);
      if (canvasRef.current) {
        canvasRef.current.width = img.width;
        canvasRef.current.height = img.height;
        redraw(img, elements);
      }
    };
    img.src = imageUrl;
  }, [imageUrl]);

  const redraw = (img: HTMLImageElement, els: DrawElement[]) => {
    const canvas = canvasRef.current;
    if (!canvas) return;
    const ctx = canvas.getContext('2d');
    if (!ctx) return;

    ctx.clearRect(0, 0, canvas.width, canvas.height);
    ctx.drawImage(img, 0, 0);

    els.forEach(el => {
      ctx.strokeStyle = el.color;
      ctx.fillStyle = el.color;
      ctx.lineWidth = el.lineWidth;
      ctx.lineCap = 'round';
      ctx.lineJoin = 'round';

      if (el.type === 'rectangle' && el.x2 !== undefined && el.y2 !== undefined) {
        ctx.strokeRect(el.x, el.y, el.x2 - el.x, el.y2 - el.y);
      } else if (el.type === 'circle' && el.x2 !== undefined && el.y2 !== undefined) {
        const radius = Math.sqrt(Math.pow(el.x2 - el.x, 2) + Math.pow(el.y2 - el.y, 2));
        ctx.beginPath();
        ctx.arc(el.x, el.y, radius, 0, 2 * Math.PI);
        ctx.stroke();
      } else if (el.type === 'arrow' && el.x2 !== undefined && el.y2 !== undefined) {
        drawArrow(ctx, el.x, el.y, el.x2, el.y2, el.color, el.lineWidth);
      } else if (el.type === 'pencil' && el.points) {
        ctx.beginPath();
        el.points.forEach((point, i) => {
          if (i === 0) ctx.moveTo(point.x, point.y);
          else ctx.lineTo(point.x, point.y);
        });
        ctx.stroke();
      } else if (el.type === 'text' && el.text) {
        ctx.font = '16px -apple-system, BlinkMacSystemFont, "SF Pro Text", sans-serif';
        ctx.fillText(el.text, el.x, el.y);
      }
    });
  };

  const drawArrow = (ctx: CanvasRenderingContext2D, x1: number, y1: number, x2: number, y2: number, color: string, lineWidth: number) => {
    const headLength = 15;
    const angle = Math.atan2(y2 - y1, x2 - x1);

    ctx.beginPath();
    ctx.moveTo(x1, y1);
    ctx.lineTo(x2, y2);
    ctx.stroke();

    ctx.beginPath();
    ctx.moveTo(x2, y2);
    ctx.lineTo(x2 - headLength * Math.cos(angle - Math.PI / 6), y2 - headLength * Math.sin(angle - Math.PI / 6));
    ctx.moveTo(x2, y2);
    ctx.lineTo(x2 - headLength * Math.cos(angle + Math.PI / 6), y2 - headLength * Math.sin(angle + Math.PI / 6));
    ctx.stroke();
  };

  useEffect(() => {
    if (image) {
      redraw(image, elements);
    }
  }, [elements, image]);

  const handleMouseDown = (e: React.MouseEvent<HTMLCanvasElement>) => {
    if (!tool) return;
    const rect = canvasRef.current?.getBoundingClientRect();
    if (!rect) return;
    const x = e.clientX - rect.left;
    const y = e.clientY - rect.top;

    setIsDrawing(true);
    if (tool === 'pencil') {
      setCurrentElement({ type: tool, x, y, points: [{ x, y }], color, lineWidth: 3 });
    } else if (tool === 'text') {
      const text = prompt('请输入文字:');
      if (text) {
        const newEl = { type: tool, x, y, text, color, lineWidth: 3 };
        const newElements = [...elements, newEl];
        setElements(newElements);
        addToHistory(newElements);
      }
      setIsDrawing(false);
    } else {
      setCurrentElement({ type: tool, x, y, x2: x, y2: y, color, lineWidth: 3 });
    }
  };

  const handleMouseMove = (e: React.MouseEvent<HTMLCanvasElement>) => {
    if (!isDrawing || !currentElement || !tool) return;
    const rect = canvasRef.current?.getBoundingClientRect();
    if (!rect) return;
    const x = e.clientX - rect.left;
    const y = e.clientY - rect.top;

    if (tool === 'pencil' && currentElement.points) {
      setCurrentElement({ ...currentElement, points: [...currentElement.points, { x, y }] });
      if (image) {
        redraw(image, [...elements, { ...currentElement, points: [...currentElement.points, { x, y }] }]);
      }
    } else {
      setCurrentElement({ ...currentElement, x2: x, y2: y });
      if (image) {
        redraw(image, [...elements, { ...currentElement, x2: x, y2: y }]);
      }
    }
  };

  const handleMouseUp = () => {
    if (isDrawing && currentElement && tool !== 'text') {
      const newElements = [...elements, currentElement];
      setElements(newElements);
      addToHistory(newElements);
    }
    setIsDrawing(false);
    setCurrentElement(null);
  };

  const addToHistory = (newElements: DrawElement[]) => {
    const newHistory = history.slice(0, historyIndex + 1);
    newHistory.push(newElements);
    setHistory(newHistory);
    setHistoryIndex(newHistory.length - 1);
  };

  const undo = () => {
    if (historyIndex > 0) {
      setHistoryIndex(historyIndex - 1);
      setElements(history[historyIndex - 1]);
    }
  };

  const redo = () => {
    if (historyIndex < history.length - 1) {
      setHistoryIndex(historyIndex + 1);
      setElements(history[historyIndex + 1]);
    }
  };

  const handleSave = () => {
    if (canvasRef.current) {
      onSave(canvasRef.current);
    }
  };

  const colors = ['#FF3B30', '#FF9500', '#FFCC00', '#34C759', '#007AFF', '#5856D6', '#AF52DE', '#000000'];

  return (
    <div className="fixed inset-0 bg-black/50 backdrop-blur-sm flex items-center justify-center z-50">
      <div className="bg-white rounded-xl shadow-2xl overflow-hidden" style={{ maxWidth: '90vw', maxHeight: '90vh' }}>
        <div className="bg-gray-100 border-b border-gray-300 px-4 py-2 flex items-center justify-between">
          <div className="flex items-center gap-2">
            <button onClick={onClose} className="w-3 h-3 rounded-full bg-red-500 hover:bg-red-600" />
            <button className="w-3 h-3 rounded-full bg-yellow-500 hover:bg-yellow-600" />
            <button className="w-3 h-3 rounded-full bg-green-500 hover:bg-green-600" />
          </div>
          <span className="text-sm text-gray-700">截图编辑器</span>
          <div className="w-16" />
        </div>

        <div className="bg-white border-b border-gray-200 px-4 py-3 flex items-center justify-between">
          <div className="flex items-center gap-2">
            <button
              onClick={() => setTool(tool === 'rectangle' ? null : 'rectangle')}
              className={`p-2 rounded-lg ${tool === 'rectangle' ? 'bg-blue-100 text-blue-600' : 'hover:bg-gray-100'}`}
              title="矩形"
            >
              <Square className="w-5 h-5" />
            </button>
            <button
              onClick={() => setTool(tool === 'circle' ? null : 'circle')}
              className={`p-2 rounded-lg ${tool === 'circle' ? 'bg-blue-100 text-blue-600' : 'hover:bg-gray-100'}`}
              title="圆形"
            >
              <Circle className="w-5 h-5" />
            </button>
            <button
              onClick={() => setTool(tool === 'arrow' ? null : 'arrow')}
              className={`p-2 rounded-lg ${tool === 'arrow' ? 'bg-blue-100 text-blue-600' : 'hover:bg-gray-100'}`}
              title="箭头"
            >
              <ArrowRight className="w-5 h-5" />
            </button>
            <button
              onClick={() => setTool(tool === 'pencil' ? null : 'pencil')}
              className={`p-2 rounded-lg ${tool === 'pencil' ? 'bg-blue-100 text-blue-600' : 'hover:bg-gray-100'}`}
              title="画笔"
            >
              <Pencil className="w-5 h-5" />
            </button>
            <button
              onClick={() => setTool(tool === 'text' ? null : 'text')}
              className={`p-2 rounded-lg ${tool === 'text' ? 'bg-blue-100 text-blue-600' : 'hover:bg-gray-100'}`}
              title="文字"
            >
              <Type className="w-5 h-5" />
            </button>

            <div className="w-px h-6 bg-gray-300 mx-2" />

            {colors.map(c => (
              <button
                key={c}
                onClick={() => setColor(c)}
                className={`w-6 h-6 rounded-full ${color === c ? 'ring-2 ring-blue-500 ring-offset-2' : ''}`}
                style={{ backgroundColor: c }}
              />
            ))}
          </div>

          <div className="flex items-center gap-2">
            <button onClick={undo} disabled={historyIndex === 0} className="p-2 rounded-lg hover:bg-gray-100 disabled:opacity-30" title="撤销">
              <Undo className="w-5 h-5" />
            </button>
            <button onClick={redo} disabled={historyIndex === history.length - 1} className="p-2 rounded-lg hover:bg-gray-100 disabled:opacity-30" title="重做">
              <Redo className="w-5 h-5" />
            </button>
            <div className="w-px h-6 bg-gray-300 mx-2" />
            <button onClick={handleSave} className="px-4 py-1.5 bg-blue-500 text-white rounded-lg hover:bg-blue-600 flex items-center gap-2">
              <Save className="w-4 h-4" />
              完成
            </button>
          </div>
        </div>

        <div className="p-4 bg-gray-50">
          <canvas
            ref={canvasRef}
            onMouseDown={handleMouseDown}
            onMouseMove={handleMouseMove}
            onMouseUp={handleMouseUp}
            onMouseLeave={handleMouseUp}
            className="max-w-full max-h-[calc(90vh-180px)] shadow-lg rounded-lg cursor-crosshair"
            style={{ display: 'block' }}
          />
        </div>
      </div>
    </div>
  );
}
