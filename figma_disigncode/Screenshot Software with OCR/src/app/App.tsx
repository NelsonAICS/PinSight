import { useState } from 'react';
import { Camera, Edit, Eye, MessageSquare, Languages, Settings } from 'lucide-react';
import { ScreenCapture } from './components/ScreenCapture';
import { EditingCanvas } from './components/EditingCanvas';
import { OCRPanel } from './components/OCRPanel';
import { AIChat } from './components/AIChat';
import { TranslatePanel } from './components/TranslatePanel';

type Panel = 'capture' | 'editor' | 'ocr' | 'ai' | 'translate' | null;

export default function App() {
  const [currentPanel, setCurrentPanel] = useState<Panel>(null);
  const [screenshot, setScreenshot] = useState<string | null>(null);
  const [savedScreenshots, setSavedScreenshots] = useState<string[]>([]);

  const demoImage = 'data:image/svg+xml,%3Csvg width="800" height="600" xmlns="http://www.w3.org/2000/svg"%3E%3Crect width="800" height="600" fill="%23f3f4f6"/%3E%3Ctext x="400" y="280" font-family="Arial" font-size="24" fill="%236b7280" text-anchor="middle"%3E示例截图内容%3C/text%3E%3Ctext x="400" y="320" font-family="Arial" font-size="16" fill="%239ca3af" text-anchor="middle"%3ESample Screenshot Content%3C/text%3E%3Ctext x="400" y="350" font-family="Arial" font-size="14" fill="%23d1d5db" text-anchor="middle"%3E点击下方按钮开始使用各项功能%3C/text%3E%3C/svg%3E';

  const takeScreenshot = () => {
    setCurrentPanel('capture');
  };

  const handleCapture = (imageData: string) => {
    setScreenshot(demoImage);
    setCurrentPanel('editor');
  };

  const handleSave = (canvas: HTMLCanvasElement) => {
    const dataUrl = canvas.toDataURL('image/png');
    setSavedScreenshots([dataUrl, ...savedScreenshots]);
    setCurrentPanel(null);
  };

  const openPanel = (panel: Panel, imgUrl: string) => {
    setScreenshot(imgUrl);
    setCurrentPanel(panel);
  };

  return (
    <div className="size-full flex flex-col bg-gray-100">
      <div className="bg-white border-b border-gray-300 px-6 py-3 flex items-center justify-between shadow-sm">
        <div className="flex items-center gap-3">
          <Camera className="w-6 h-6 text-blue-500" />
          <h1 className="text-xl font-medium">截屏工具</h1>
        </div>
        <button className="p-2 hover:bg-gray-100 rounded-lg">
          <Settings className="w-5 h-5 text-gray-600" />
        </button>
      </div>

      <div className="flex-1 p-6 overflow-auto">
        <div className="max-w-6xl mx-auto">
          <div className="bg-white rounded-xl shadow-sm border border-gray-200 p-8 mb-6">
            <div className="text-center mb-6">
              <h2 className="text-2xl font-medium mb-2">macOS 风格截屏工具</h2>
              <p className="text-gray-600">支持编辑、OCR识别、AI问答和翻译功能</p>
            </div>

            <div className="flex justify-center">
              <button
                onClick={takeScreenshot}
                className="px-6 py-3 bg-blue-500 text-white rounded-lg hover:bg-blue-600 flex items-center gap-2 shadow-sm"
              >
                <Camera className="w-5 h-5" />
                开始截屏
              </button>
            </div>
          </div>

          <div className="grid grid-cols-1 md:grid-cols-2 gap-4 mb-6">
            <div className="bg-white rounded-xl shadow-sm border border-gray-200 p-6">
              <div className="flex items-center gap-3 mb-3">
                <Edit className="w-5 h-5 text-purple-500" />
                <h3 className="font-medium">编辑工具</h3>
              </div>
              <p className="text-sm text-gray-600 mb-3">
                矩形、圆形、箭头、画笔、文字等多种编辑工具,支持撤销重做
              </p>
              <div className="flex flex-wrap gap-2">
                <span className="px-2 py-1 bg-purple-50 text-purple-700 rounded text-xs">矩形</span>
                <span className="px-2 py-1 bg-purple-50 text-purple-700 rounded text-xs">圆形</span>
                <span className="px-2 py-1 bg-purple-50 text-purple-700 rounded text-xs">箭头</span>
                <span className="px-2 py-1 bg-purple-50 text-purple-700 rounded text-xs">画笔</span>
                <span className="px-2 py-1 bg-purple-50 text-purple-700 rounded text-xs">文字</span>
              </div>
            </div>

            <div className="bg-white rounded-xl shadow-sm border border-gray-200 p-6">
              <div className="flex items-center gap-3 mb-3">
                <Eye className="w-5 h-5 text-green-500" />
                <h3 className="font-medium">OCR 文字识别</h3>
              </div>
              <p className="text-sm text-gray-600 mb-3">
                智能识别图片中的文字,支持鼠标选择复制,可保存为 Markdown 格式
              </p>
              <div className="flex flex-wrap gap-2">
                <span className="px-2 py-1 bg-green-50 text-green-700 rounded text-xs">中英文识别</span>
                <span className="px-2 py-1 bg-green-50 text-green-700 rounded text-xs">选择复制</span>
                <span className="px-2 py-1 bg-green-50 text-green-700 rounded text-xs">导出 MD</span>
              </div>
            </div>

            <div className="bg-white rounded-xl shadow-sm border border-gray-200 p-6">
              <div className="flex items-center gap-3 mb-3">
                <MessageSquare className="w-5 h-5 text-blue-500" />
                <h3 className="font-medium">AI 智能问答</h3>
              </div>
              <p className="text-sm text-gray-600 mb-3">
                基于多模态 AI 模型对截图内容提问,支持多轮对话和上下文记忆
              </p>
              <div className="flex flex-wrap gap-2">
                <span className="px-2 py-1 bg-blue-50 text-blue-700 rounded text-xs">图片理解</span>
                <span className="px-2 py-1 bg-blue-50 text-blue-700 rounded text-xs">多轮对话</span>
                <span className="px-2 py-1 bg-blue-50 text-blue-700 rounded text-xs">上下文记忆</span>
              </div>
            </div>

            <div className="bg-white rounded-xl shadow-sm border border-gray-200 p-6">
              <div className="flex items-center gap-3 mb-3">
                <Languages className="w-5 h-5 text-orange-500" />
                <h3 className="font-medium">翻译功能</h3>
              </div>
              <p className="text-sm text-gray-600 mb-3">
                集成翻译服务,支持多语言互译,可语音朗读翻译结果
              </p>
              <div className="flex flex-wrap gap-2">
                <span className="px-2 py-1 bg-orange-50 text-orange-700 rounded text-xs">多语言</span>
                <span className="px-2 py-1 bg-orange-50 text-orange-700 rounded text-xs">语音朗读</span>
                <span className="px-2 py-1 bg-orange-50 text-orange-700 rounded text-xs">一键复制</span>
              </div>
            </div>
          </div>

          {savedScreenshots.length > 0 && (
            <div className="bg-white rounded-xl shadow-sm border border-gray-200 p-6">
              <h3 className="font-medium mb-4">最近截图</h3>
              <div className="grid grid-cols-2 md:grid-cols-4 gap-4">
                {savedScreenshots.slice(0, 8).map((img, index) => (
                  <div key={index} className="group relative">
                    <img src={img} alt={`Screenshot ${index}`} className="w-full rounded-lg border border-gray-200 shadow-sm" />
                    <div className="absolute inset-0 bg-black/50 opacity-0 group-hover:opacity-100 transition-opacity rounded-lg flex items-center justify-center gap-2">
                      <button
                        onClick={() => openPanel('editor', img)}
                        className="p-2 bg-white rounded-lg hover:bg-gray-100"
                        title="编辑"
                      >
                        <Edit className="w-4 h-4" />
                      </button>
                      <button
                        onClick={() => openPanel('ocr', img)}
                        className="p-2 bg-white rounded-lg hover:bg-gray-100"
                        title="OCR识别"
                      >
                        <Eye className="w-4 h-4" />
                      </button>
                      <button
                        onClick={() => openPanel('ai', img)}
                        className="p-2 bg-white rounded-lg hover:bg-gray-100"
                        title="AI问答"
                      >
                        <MessageSquare className="w-4 h-4" />
                      </button>
                      <button
                        onClick={() => openPanel('translate', img)}
                        className="p-2 bg-white rounded-lg hover:bg-gray-100"
                        title="翻译"
                      >
                        <Languages className="w-4 h-4" />
                      </button>
                    </div>
                  </div>
                ))}
              </div>
            </div>
          )}
        </div>
      </div>

      {currentPanel === 'capture' && (
        <ScreenCapture
          onCapture={handleCapture}
          onCancel={() => setCurrentPanel(null)}
        />
      )}

      {currentPanel === 'editor' && screenshot && (
        <EditingCanvas
          imageUrl={screenshot}
          onSave={handleSave}
          onClose={() => setCurrentPanel(null)}
        />
      )}

      {currentPanel === 'ocr' && screenshot && (
        <OCRPanel
          imageUrl={screenshot}
          onClose={() => setCurrentPanel(null)}
          onOpenAI={() => setCurrentPanel('ai')}
          onOpenTranslate={() => setCurrentPanel('translate')}
        />
      )}

      {currentPanel === 'ai' && screenshot && (
        <AIChat
          imageUrl={screenshot}
          onClose={() => setCurrentPanel(null)}
        />
      )}

      {currentPanel === 'translate' && screenshot && (
        <TranslatePanel
          imageUrl={screenshot}
          onClose={() => setCurrentPanel(null)}
        />
      )}
    </div>
  );
}