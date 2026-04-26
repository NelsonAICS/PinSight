import { useState } from 'react';
import { Languages, Copy, Volume2, X } from 'lucide-react';

interface TranslatePanelProps {
  imageUrl: string;
  onClose: () => void;
}

export function TranslatePanel({ imageUrl, onClose }: TranslatePanelProps) {
  const [sourceText, setSourceText] = useState('');
  const [translatedText, setTranslatedText] = useState('');
  const [sourceLang, setSourceLang] = useState('auto');
  const [targetLang, setTargetLang] = useState('zh-Hans');
  const [isTranslating, setIsTranslating] = useState(false);

  const performOCRAndTranslate = async () => {
    setIsTranslating(true);
    await new Promise(resolve => setTimeout(resolve, 1500));

    const mockSourceText = 'This is a sample text extracted from the screenshot. It demonstrates the OCR and translation capabilities of the application.';
    const mockTranslation = '这是从截图中提取的示例文本。它展示了应用程序的 OCR 和翻译功能。';

    setSourceText(mockSourceText);
    setTranslatedText(mockTranslation);
    setIsTranslating(false);
  };

  const translate = async () => {
    if (!sourceText.trim()) return;
    setIsTranslating(true);
    await new Promise(resolve => setTimeout(resolve, 1000));

    const mockTranslation = '这是翻译后的文本示例。在实际应用中,这里会调用 macOS 原生翻译 API 或第三方翻译服务。';
    setTranslatedText(mockTranslation);
    setIsTranslating(false);
  };

  const copyText = (text: string) => {
    navigator.clipboard.writeText(text);
  };

  const speak = (text: string, lang: string) => {
    const utterance = new SpeechSynthesisUtterance(text);
    utterance.lang = lang === 'zh-Hans' ? 'zh-CN' : lang;
    window.speechSynthesis.speak(utterance);
  };

  const languages = [
    { code: 'auto', name: '自动检测' },
    { code: 'zh-Hans', name: '简体中文' },
    { code: 'zh-Hant', name: '繁体中文' },
    { code: 'en', name: 'English' },
    { code: 'ja', name: '日本語' },
    { code: 'ko', name: '한국어' },
    { code: 'fr', name: 'Français' },
    { code: 'de', name: 'Deutsch' },
    { code: 'es', name: 'Español' },
  ];

  return (
    <div className="fixed inset-0 bg-black/50 backdrop-blur-sm flex items-center justify-center z-50">
      <div className="bg-white rounded-xl shadow-2xl w-[90vw] h-[90vh] flex flex-col overflow-hidden">
        <div className="bg-gray-100 border-b border-gray-300 px-4 py-2 flex items-center justify-between">
          <div className="flex items-center gap-2">
            <button onClick={onClose} className="w-3 h-3 rounded-full bg-red-500 hover:bg-red-600" />
            <button className="w-3 h-3 rounded-full bg-yellow-500 hover:bg-yellow-600" />
            <button className="w-3 h-3 rounded-full bg-green-500 hover:bg-green-600" />
          </div>
          <span className="text-sm text-gray-700">翻译</span>
          <div className="w-16" />
        </div>

        <div className="bg-white border-b border-gray-200 px-4 py-3 flex items-center justify-between">
          <div className="flex items-center gap-2">
            <Languages className="w-5 h-5 text-blue-500" />
            <span className="font-medium">图片翻译</span>
          </div>
          <button
            onClick={performOCRAndTranslate}
            disabled={isTranslating}
            className="px-4 py-1.5 bg-blue-500 text-white rounded-lg hover:bg-blue-600 disabled:opacity-50"
          >
            {isTranslating ? '处理中...' : '识别并翻译'}
          </button>
        </div>

        <div className="flex-1 flex overflow-hidden">
          <div className="flex-1 bg-gray-50 p-4 overflow-auto flex items-center justify-center">
            <img src={imageUrl} alt="Screenshot" className="max-w-full max-h-full shadow-lg rounded-lg" />
          </div>

          <div className="w-96 bg-white border-l border-gray-200 flex flex-col">
            <div className="p-4 border-b border-gray-200">
              <div className="flex items-center gap-2 mb-3">
                <select
                  value={sourceLang}
                  onChange={e => setSourceLang(e.target.value)}
                  className="flex-1 px-3 py-2 border border-gray-300 rounded-lg text-sm"
                >
                  {languages.map(lang => (
                    <option key={lang.code} value={lang.code}>{lang.name}</option>
                  ))}
                </select>
                <div className="text-gray-400">→</div>
                <select
                  value={targetLang}
                  onChange={e => setTargetLang(e.target.value)}
                  className="flex-1 px-3 py-2 border border-gray-300 rounded-lg text-sm"
                >
                  {languages.filter(l => l.code !== 'auto').map(lang => (
                    <option key={lang.code} value={lang.code}>{lang.name}</option>
                  ))}
                </select>
              </div>
            </div>

            <div className="flex-1 overflow-auto">
              <div className="p-4 border-b border-gray-200">
                <div className="flex items-center justify-between mb-2">
                  <h4 className="text-sm font-medium text-gray-700">原文</h4>
                  {sourceText && (
                    <div className="flex gap-1">
                      <button onClick={() => speak(sourceText, sourceLang)} className="p-1.5 hover:bg-gray-100 rounded">
                        <Volume2 className="w-4 h-4 text-gray-600" />
                      </button>
                      <button onClick={() => copyText(sourceText)} className="p-1.5 hover:bg-gray-100 rounded">
                        <Copy className="w-4 h-4 text-gray-600" />
                      </button>
                    </div>
                  )}
                </div>
                <textarea
                  value={sourceText}
                  onChange={e => setSourceText(e.target.value)}
                  placeholder="识别的文本将显示在这里,您也可以手动输入..."
                  className="w-full h-32 px-3 py-2 border border-gray-300 rounded-lg text-sm resize-none focus:outline-none focus:ring-2 focus:ring-blue-500"
                />
                {sourceText && (
                  <button
                    onClick={translate}
                    disabled={isTranslating}
                    className="mt-2 px-3 py-1.5 bg-blue-500 text-white rounded-lg hover:bg-blue-600 text-sm disabled:opacity-50 w-full"
                  >
                    {isTranslating ? '翻译中...' : '翻译'}
                  </button>
                )}
              </div>

              <div className="p-4">
                <div className="flex items-center justify-between mb-2">
                  <h4 className="text-sm font-medium text-gray-700">译文</h4>
                  {translatedText && (
                    <div className="flex gap-1">
                      <button onClick={() => speak(translatedText, targetLang)} className="p-1.5 hover:bg-gray-100 rounded">
                        <Volume2 className="w-4 h-4 text-gray-600" />
                      </button>
                      <button onClick={() => copyText(translatedText)} className="p-1.5 hover:bg-gray-100 rounded">
                        <Copy className="w-4 h-4 text-gray-600" />
                      </button>
                    </div>
                  )}
                </div>
                <div className="w-full min-h-32 px-3 py-2 bg-gray-50 border border-gray-300 rounded-lg text-sm">
                  {translatedText || <span className="text-gray-400">翻译结果将显示在这里...</span>}
                </div>
              </div>
            </div>

            <div className="p-4 border-t border-gray-200 bg-blue-50">
              <p className="text-xs text-gray-600">
                💡 提示: 此功能可集成 macOS 原生翻译服务或第三方翻译 API (如 Google Translate, DeepL 等)
              </p>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}
