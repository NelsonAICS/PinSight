import { useState } from 'react';
import { Send, Sparkles, Plus, MessageSquare, Settings, X } from 'lucide-react';

interface Message {
  id: string;
  role: 'user' | 'assistant';
  content: string;
  timestamp: Date;
}

interface Conversation {
  id: string;
  name: string;
  messages: Message[];
  screenshot: string;
}

interface AIChatProps {
  imageUrl: string;
  onClose: () => void;
}

export function AIChat({ imageUrl, onClose }: AIChatProps) {
  const [conversations, setConversations] = useState<Conversation[]>([
    { id: '1', name: '新对话', messages: [], screenshot: imageUrl }
  ]);
  const [activeConvId, setActiveConvId] = useState('1');
  const [input, setInput] = useState('');
  const [showSettings, setShowSettings] = useState(false);
  const [apiKey, setApiKey] = useState('');
  const [apiModel, setApiModel] = useState('gpt-4-vision-preview');

  const activeConv = conversations.find(c => c.id === activeConvId);

  const sendMessage = async () => {
    if (!input.trim() || !activeConv) return;

    const userMessage: Message = {
      id: Date.now().toString(),
      role: 'user',
      content: input,
      timestamp: new Date(),
    };

    setConversations(prev =>
      prev.map(c =>
        c.id === activeConvId
          ? { ...c, messages: [...c.messages, userMessage] }
          : c
      )
    );
    setInput('');

    await new Promise(resolve => setTimeout(resolve, 1000));

    const aiMessage: Message = {
      id: (Date.now() + 1).toString(),
      role: 'assistant',
      content: '这是一个模拟的 AI 回复。在实际使用中,这里会调用多模态 AI API (如 GPT-4V, Claude 3) 来分析图片并回答您的问题。您可以在设置中配置 API 密钥。',
      timestamp: new Date(),
    };

    setConversations(prev =>
      prev.map(c =>
        c.id === activeConvId
          ? { ...c, messages: [...c.messages, aiMessage] }
          : c
      )
    );
  };

  const createNewConversation = () => {
    const newConv: Conversation = {
      id: Date.now().toString(),
      name: `对话 ${conversations.length + 1}`,
      messages: [],
      screenshot: imageUrl,
    };
    setConversations([...conversations, newConv]);
    setActiveConvId(newConv.id);
  };

  return (
    <div className="fixed inset-0 bg-black/50 backdrop-blur-sm flex items-center justify-center z-50">
      <div className="bg-white rounded-xl shadow-2xl w-[90vw] h-[90vh] flex flex-col overflow-hidden">
        <div className="bg-gray-100 border-b border-gray-300 px-4 py-2 flex items-center justify-between">
          <div className="flex items-center gap-2">
            <button onClick={onClose} className="w-3 h-3 rounded-full bg-red-500 hover:bg-red-600" />
            <button className="w-3 h-3 rounded-full bg-yellow-500 hover:bg-yellow-600" />
            <button className="w-3 h-3 rounded-full bg-green-500 hover:bg-green-600" />
          </div>
          <span className="text-sm text-gray-700">AI 助手</span>
          <div className="w-16" />
        </div>

        <div className="bg-white border-b border-gray-200 px-4 py-3 flex items-center justify-between">
          <div className="flex items-center gap-2">
            <Sparkles className="w-5 h-5 text-purple-500" />
            <span className="font-medium">图片问答</span>
          </div>
          <button
            onClick={() => setShowSettings(!showSettings)}
            className="p-2 rounded-lg hover:bg-gray-100"
          >
            <Settings className="w-5 h-5" />
          </button>
        </div>

        {showSettings && (
          <div className="bg-blue-50 border-b border-blue-200 px-4 py-3">
            <h4 className="font-medium mb-2 text-sm">API 设置</h4>
            <div className="grid grid-cols-2 gap-3">
              <div>
                <label className="text-xs text-gray-600 mb-1 block">API 密钥</label>
                <input
                  type="password"
                  value={apiKey}
                  onChange={e => setApiKey(e.target.value)}
                  placeholder="sk-..."
                  className="w-full px-3 py-1.5 border border-gray-300 rounded-lg text-sm"
                />
              </div>
              <div>
                <label className="text-xs text-gray-600 mb-1 block">模型</label>
                <select
                  value={apiModel}
                  onChange={e => setApiModel(e.target.value)}
                  className="w-full px-3 py-1.5 border border-gray-300 rounded-lg text-sm"
                >
                  <option value="gpt-4-vision-preview">GPT-4 Vision</option>
                  <option value="claude-3-opus">Claude 3 Opus</option>
                  <option value="claude-3-sonnet">Claude 3 Sonnet</option>
                  <option value="gemini-pro-vision">Gemini Pro Vision</option>
                </select>
              </div>
            </div>
          </div>
        )}

        <div className="flex-1 flex overflow-hidden">
          <div className="w-64 bg-gray-50 border-r border-gray-200 flex flex-col">
            <div className="p-3 border-b border-gray-200">
              <button
                onClick={createNewConversation}
                className="w-full px-3 py-2 bg-blue-500 text-white rounded-lg hover:bg-blue-600 flex items-center justify-center gap-2 text-sm"
              >
                <Plus className="w-4 h-4" />
                新建对话
              </button>
            </div>
            <div className="flex-1 overflow-auto p-2">
              {conversations.map(conv => (
                <button
                  key={conv.id}
                  onClick={() => setActiveConvId(conv.id)}
                  className={`w-full p-3 rounded-lg mb-2 text-left ${
                    activeConvId === conv.id ? 'bg-white shadow-sm' : 'hover:bg-gray-100'
                  }`}
                >
                  <div className="flex items-center gap-2">
                    <MessageSquare className="w-4 h-4 text-gray-500" />
                    <span className="text-sm font-medium truncate">{conv.name}</span>
                  </div>
                  <span className="text-xs text-gray-500 mt-1 block">
                    {conv.messages.length} 条消息
                  </span>
                </button>
              ))}
            </div>
          </div>

          <div className="flex-1 flex flex-col">
            <div className="flex-1 overflow-auto p-4">
              {activeConv && (
                <>
                  <div className="mb-4">
                    <img src={activeConv.screenshot} alt="Screenshot" className="max-w-md rounded-lg shadow-md" />
                  </div>
                  <div className="space-y-4">
                    {activeConv.messages.map(msg => (
                      <div
                        key={msg.id}
                        className={`flex ${msg.role === 'user' ? 'justify-end' : 'justify-start'}`}
                      >
                        <div
                          className={`max-w-[70%] px-4 py-2 rounded-2xl ${
                            msg.role === 'user'
                              ? 'bg-blue-500 text-white'
                              : 'bg-gray-100 text-gray-900'
                          }`}
                        >
                          <p className="text-sm">{msg.content}</p>
                          <span className="text-xs opacity-60 mt-1 block">
                            {msg.timestamp.toLocaleTimeString()}
                          </span>
                        </div>
                      </div>
                    ))}
                  </div>
                </>
              )}
            </div>

            <div className="border-t border-gray-200 p-4">
              <div className="flex gap-2">
                <input
                  type="text"
                  value={input}
                  onChange={e => setInput(e.target.value)}
                  onKeyPress={e => e.key === 'Enter' && sendMessage()}
                  placeholder="询问关于这张图片的任何问题..."
                  className="flex-1 px-4 py-2 border border-gray-300 rounded-lg focus:outline-none focus:ring-2 focus:ring-blue-500"
                />
                <button
                  onClick={sendMessage}
                  className="px-4 py-2 bg-blue-500 text-white rounded-lg hover:bg-blue-600 flex items-center gap-2"
                >
                  <Send className="w-4 h-4" />
                  发送
                </button>
              </div>
              <p className="text-xs text-gray-500 mt-2">
                提示: AI 会基于图片内容回答您的问题,支持多轮对话和上下文记忆
              </p>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}
