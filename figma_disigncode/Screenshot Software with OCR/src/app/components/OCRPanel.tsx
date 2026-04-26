import { useState } from 'react';
import { Eye, Copy, Download, MessageSquare, Languages } from 'lucide-react';

interface OCRWord {
  id: string;
  text: string;
  bbox: { x: number; y: number; width: number; height: number };
  confidence: number;
}

interface OCRPanelProps {
  imageUrl: string;
  onClose: () => void;
  onOpenAI?: () => void;
  onOpenTranslate?: () => void;
}

export function OCRPanel({ imageUrl, onClose, onOpenAI, onOpenTranslate }: OCRPanelProps) {
  const [isProcessing, setIsProcessing] = useState(false);
  const [ocrWords, setOcrWords] = useState<OCRWord[]>([]);
  const [hoveredWord, setHoveredWord] = useState<string | null>(null);
  const [selectedWords, setSelectedWords] = useState<string[]>([]);

  const performOCR = async () => {
    setIsProcessing(true);
    await new Promise(resolve => setTimeout(resolve, 1500));

    const mockWords: OCRWord[] = [
      { id: '1', text: '春春', bbox: { x: 30, y: 20, width: 48, height: 24 }, confidence: 0.98 },
      { id: '2', text: '有', bbox: { x: 82, y: 20, width: 24, height: 24 }, confidence: 0.99 },
      { id: '3', text: '喜', bbox: { x: 110, y: 20, width: 24, height: 24 }, confidence: 0.97 },
      { id: '4', text: '+', bbox: { x: 138, y: 20, width: 16, height: 24 }, confidence: 0.95 },
      { id: '5', text: '6杯', bbox: { x: 158, y: 20, width: 40, height: 24 }, confidence: 0.96 },
      { id: '6', text: '马开给', bbox: { x: 202, y: 20, width: 56, height: 24 }, confidence: 0.98 },
      { id: '7', text: '福', bbox: { x: 30, y: 50, width: 24, height: 20 }, confidence: 0.99 },
      { id: '8', text: '好好嗨', bbox: { x: 64, y: 50, width: 64, height: 20 }, confidence: 0.97 },
      { id: '9', text: '情情生活', bbox: { x: 136, y: 50, width: 80, height: 20 }, confidence: 0.98 },
    ];

    setOcrWords(mockWords);
    setIsProcessing(false);
  };

  const copySelectedText = () => {
    const text = selectedWords.length > 0
      ? selectedWords.map(id => ocrWords.find(w => w.id === id)?.text).join('')
      : ocrWords.map(w => w.text).join('');
    navigator.clipboard.writeText(text);
  };

  const saveAsMarkdown = () => {
    const text = ocrWords.map(w => w.text).join('');
    const markdown = `# OCR 识别结果\n\n${text}`;
    const blob = new Blob([markdown], { type: 'text/markdown' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `ocr-result-${Date.now()}.md`;
    a.click();
    URL.revokeObjectURL(url);
  };

  const handleWordClick = (wordId: string, e: React.MouseEvent) => {
    if (e.shiftKey && selectedWords.length > 0) {
      const currentIndex = ocrWords.findIndex(w => w.id === wordId);
      const lastSelectedIndex = ocrWords.findIndex(w => w.id === selectedWords[selectedWords.length - 1]);
      const start = Math.min(currentIndex, lastSelectedIndex);
      const end = Math.max(currentIndex, lastSelectedIndex);
      const rangeIds = ocrWords.slice(start, end + 1).map(w => w.id);
      setSelectedWords(rangeIds);
    } else if (e.metaKey || e.ctrlKey) {
      setSelectedWords(prev =>
        prev.includes(wordId) ? prev.filter(id => id !== wordId) : [...prev, wordId]
      );
    } else {
      setSelectedWords([wordId]);
    }
  };

  return (
    <div className="fixed inset-0 bg-black/30 flex items-center justify-center z-50">
      <div className="bg-white rounded-xl shadow-2xl w-[85vw] h-[85vh] flex flex-col overflow-hidden">
        <div className="bg-gray-100 border-b border-gray-300 px-4 py-2 flex items-center justify-between">
          <div className="flex items-center gap-2">
            <button onClick={onClose} className="w-3 h-3 rounded-full bg-red-500 hover:bg-red-600" />
            <button className="w-3 h-3 rounded-full bg-yellow-500 hover:bg-yellow-600" />
            <button className="w-3 h-3 rounded-full bg-green-500 hover:bg-green-600" />
          </div>
          <span className="text-sm text-gray-700">文字识别</span>
          <div className="w-16" />
        </div>

        <div className="bg-white border-b border-gray-200 px-4 py-3 flex items-center justify-between">
          <div className="flex items-center gap-2">
            {!isProcessing && ocrWords.length === 0 && (
              <button
                onClick={performOCR}
                className="px-4 py-2 bg-[#007AFF] text-white rounded-lg hover:bg-[#0051D5] flex items-center gap-2 text-sm"
              >
                <Eye className="w-4 h-4" />
                识别文字
              </button>
            )}
            {isProcessing && (
              <div className="px-4 py-2 bg-gray-100 rounded-lg flex items-center gap-2 text-sm text-gray-600">
                <div className="w-4 h-4 border-2 border-gray-400 border-t-transparent rounded-full animate-spin" />
                识别中...
              </div>
            )}
          </div>

          {ocrWords.length > 0 && (
            <div className="flex items-center gap-2">
              <button
                onClick={copySelectedText}
                className="px-3 py-1.5 bg-white border border-gray-300 rounded-lg hover:bg-gray-50 flex items-center gap-2 text-sm"
              >
                <Copy className="w-4 h-4" />
                复制
              </button>
              <button
                onClick={saveAsMarkdown}
                className="px-3 py-1.5 bg-white border border-gray-300 rounded-lg hover:bg-gray-50 flex items-center gap-2 text-sm"
              >
                <Download className="w-4 h-4" />
                保存为 MD
              </button>
              {onOpenTranslate && (
                <button
                  onClick={onOpenTranslate}
                  className="px-3 py-1.5 bg-white border border-gray-300 rounded-lg hover:bg-gray-50 flex items-center gap-2 text-sm"
                >
                  <Languages className="w-4 h-4" />
                  翻译
                </button>
              )}
              {onOpenAI && (
                <button
                  onClick={onOpenAI}
                  className="px-3 py-1.5 bg-white border border-gray-300 rounded-lg hover:bg-gray-50 flex items-center gap-2 text-sm"
                >
                  <MessageSquare className="w-4 h-4" />
                  AI 问答
                </button>
              )}
            </div>
          )}
        </div>

        <div className="flex-1 bg-gray-50 p-8 overflow-auto flex items-center justify-center">
          <div className="relative">
            <img
              src={imageUrl}
              alt="Screenshot"
              className="shadow-lg rounded-lg select-none"
              style={{ maxWidth: '100%', maxHeight: '70vh' }}
            />
            {ocrWords.map(word => (
              <div
                key={word.id}
                className={`absolute cursor-text transition-colors ${
                  selectedWords.includes(word.id)
                    ? 'bg-[#007AFF]/30'
                    : hoveredWord === word.id
                    ? 'bg-[#007AFF]/10'
                    : ''
                }`}
                style={{
                  left: word.bbox.x,
                  top: word.bbox.y,
                  width: word.bbox.width,
                  height: word.bbox.height,
                }}
                onMouseEnter={() => setHoveredWord(word.id)}
                onMouseLeave={() => setHoveredWord(null)}
                onClick={(e) => handleWordClick(word.id, e)}
                title={word.text}
              />
            ))}
          </div>
        </div>

        {ocrWords.length === 0 && !isProcessing && (
          <div className="absolute inset-0 flex items-center justify-center pointer-events-none">
            <div className="text-center text-gray-400">
              <Eye className="w-16 h-16 mx-auto mb-4 opacity-20" />
              <p className="text-sm">点击"识别文字"按钮开始</p>
              <p className="text-xs mt-2">支持中英文混合识别,识别后可直接选择文字</p>
            </div>
          </div>
        )}

        {selectedWords.length > 0 && (
          <div className="absolute bottom-8 left-1/2 transform -translate-x-1/2 bg-[#2C2C2E] text-white px-4 py-2 rounded-lg shadow-xl text-sm">
            已选择 {selectedWords.length} 个词
          </div>
        )}
      </div>
    </div>
  );
}
