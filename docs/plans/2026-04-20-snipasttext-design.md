# PinSight macOS Product and UX Design

## 1. Design Goal

做一个真正符合 macOS 使用习惯的截图工具，不只是“截得快”，而是让截图之后的识别、理解、保存和复用也同样顺滑。

视觉与交互原则：

- 主界面尽量接近苹果截图、预览和 Spotlight 的感觉。
- 结构清楚，动作集中，少做“工具栏里塞满按钮”的设计。
- 默认轻、快、安静，只有在用户进入贴图编辑或 AI 会话时才展开更多能力。

## 2. Three Technical Approaches

### 方案 A：全系统能力优先

- 截图、OCR、翻译都尽量走 Apple 原生能力。
- 优点：体验最原生、隐私最好、本地速度快。
- 缺点：公式转 LaTeX 能力不足，AI 会话能力有限。

### 方案 B：全 AI 中心

- 截图后统一交给多模态模型完成 OCR、公式识别、翻译和问答。
- 优点：实现路径直观，功能扩展快。
- 缺点：成本高、延迟高、隐私敏感、离线体验差，且稳定性高度依赖外部模型。

### 方案 C：混合架构，系统能力打底，AI 负责增强

- 本地 OCR、原生翻译和窗口能力优先。
- 公式识别、复杂理解和跨截图记忆由 AI 或专用识别服务补强。
- 这是推荐方案。

推荐原因：

- 它最符合你要的“苹果风格 + Snipaste 式效率 + AI 能力”三者平衡。
- 能让基础操作保持秒开秒用，同时把真正需要模型的地方留给模型。
- 当 AI Provider 没配置或网络波动时，核心截图和 OCR 仍然能工作。

## 3. Recommended Product Structure

建议把产品拆成 5 个主模块，而不是一上来做一个大而全窗口。

### 模块 1：Capture Overlay

- 全局快捷键唤起。
- 半透明全屏遮罩 + 区域框选 + 窗口/全屏模式切换。
- 交互参考系统截图，但补充更明确的结果去向动作。

### 模块 2：Result Panel

- 截图完成后弹出的主工作面板。
- 左侧显示截图预览，右侧显示识别文本、公式结果与动作区。
- 这是 P0 的主战场，大部分用户会停留在这里完成复制、导出、翻译、提问。

### 模块 3：Pinned Shot Window

- 可把截图固定在桌面最上层。
- 提供缩放、透明度、锁定、关闭、复制、原位文字选择与基础标注。
- 这个模块要尽量轻，不要把它做成完整编辑器。

### 模块 4：AI Chat Panel

- 支持“基于当前截图提问”和“加入已有会话继续问”两种模式。
- 会话中应明确显示：本轮回答引用了哪几张图、是否附带 OCR 文本、当前模型是什么。

### 模块 5：Settings

- 管理快捷键、导出目录、权限状态、AI Provider、默认翻译策略。
- 第一次打开时应做成引导式，而不是表单堆砌。

## 3.1 Version Baseline

- 首版最低目标版本调整为 `macOS 14+`。
- 开发与验证基线以 `macOS 14.5` 为第一优先，因为这与你当前环境一致。
- 所有 `macOS 15+` 才有的 UI 或系统翻译 API 都必须包在可用性判断后，不能进入主链路硬依赖。

## 4. macOS Native UI Direction

### 总体风格

- 主窗口使用 SwiftUI 原生 `NavigationSplitView` 或轻量双栏结构。
- 工具栏保持克制，只放最常用动作：重新识别、导出、贴图、提问。
- 色彩以系统语义色和材料为主，不做重品牌化皮肤。
- 结果面板尽量使用浅层级卡片，而不是大面积重阴影。

### 窗口策略

- 主窗口：标准可恢复窗口，负责结果查看和 AI 会话。
- 设置窗口：独立 `Settings` scene。
- 悬浮贴图：独立无干扰浮层窗口，更适合用 AppKit 做精细控制。
- 截图遮罩：全屏覆盖层，也更适合用 AppKit 桥接。

### 交互节奏

- `截图后先给结果，再给复杂能力`，不要截图后直接塞进聊天窗口。
- `编辑是次级模式`，用户不点“标注”时，贴图窗口只保留最少控制。
- `AI 是增强，不是阻塞`，OCR 和保存 Markdown 不应依赖 AI 返回。

## 5. Design System Tokens

### Spacing Scale

- `space-4 = 4`
- `space-8 = 8`
- `space-12 = 12`
- `space-16 = 16`
- `space-24 = 24`
- `space-32 = 32`

### Radius

- `radius-sm = 8`
- `radius-md = 12`
- `radius-lg = 16`
- `radius-xl = 20`

### Typography

推荐字体组合：

1. 系统默认 `SF Pro` + `SF Mono`
2. `SF Pro` + `JetBrains Mono`
3. `New York` 仅用于欢迎页或营销型标题，不进入核心工具区

推荐字阶：

- `title-1 = 28 / semibold`
- `title-2 = 22 / semibold`
- `headline = 15 / semibold`
- `body = 13 / regular`
- `caption = 11 / regular`
- `mono = 12 / regular`

### Color Tokens

- `bg-window = system window background`
- `bg-panel = system grouped background`
- `bg-elevated = regular material`
- `text-primary = primary`
- `text-secondary = secondary`
- `accent = system blue`
- `success = system green`
- `warning = system orange`
- `danger = system red`
- `selection = selected content background`

### Component States

- Default：静态展示，信息密度最低。
- Hover：仅对可点击控件增加轻微强调，不大面积变色。
- Active：使用系统强调色和材料高亮。
- Loading：优先骨架屏，不用旋转菊花占满视线。
- Error：显示可操作原因和恢复动作。
- Success：局部反馈即可，如“已复制”“已保存”。

### Accessibility Notes

- 所有主要动作都必须有键盘路径。
- 结果面板中的 OCR 文本、LaTeX、会话消息必须支持 VoiceOver 读取。
- 颜色不能作为唯一状态提示，错误和成功都要有文字。
- 悬浮贴图的最小交互按钮尺寸不能过小，避免高 DPI 下难点选。

## 6. Critical UX Flows

### Flow A：截图并保存为 Markdown

1. 快捷键唤起截图。
2. 框选后生成结果面板。
3. 本地 OCR 自动开始。
4. 若检测到公式，异步补充 LaTeX 区块。
5. 用户点“保存 Markdown”。
6. 成功后显示文件名、目录和“在 Finder 中打开”。

关键要求：

- 默认导出格式稳定，不逼用户每次填写复杂选项。
- OCR 和公式识别状态要分开显示，避免用户误以为全部完成。

### Flow B：截图后继续提问

1. 用户完成截图。
2. 在结果面板点“问 AI”。
3. 选择“新建会话”或“加入当前会话”。
4. 系统把截图、OCR 文本和必要元数据拼成上下文。
5. 流式显示回答，并保留本轮引用来源。

关键要求：

- 必须让用户知道当前问题绑定了哪张图。
- 会话切换要快，不能每次都重新分析已存在截图。

### Flow C：贴图并标注

1. 用户在结果面板点“贴在屏幕上”。
2. 生成悬浮窗口，默认置顶，可拖动。
3. 默认保留“文字选择模式”，用户可像 Apple Live Text 一样在原图文字位置直接框选复制。
4. 用户进入标注模式后出现矩形、箭头、文本、模糊工具。
5. 退出标注模式后恢复极简控制条。

关键要求：

- 非编辑状态必须比 Snipaste 更克制。
- 标注工具只做高频四件套，P0 不做自由钢笔和复杂图层管理。
- 文字选择层与原图必须共用同一套归一化坐标，缩放后不能漂移。
- “放大缩小不失真”应以保留原始截图分辨率和矢量化文字覆盖层为目标；不能承诺超过原图像素上限的真实细节恢复。

## 7. Native Capability Mapping

### 截图与屏幕内容获取

- 推荐：`ScreenCaptureKit` 负责现代屏幕采集能力。
- 补充：自定义区域选择和悬浮窗口层级仍需要 AppKit 介入。
- 设计判断：截图遮罩层、窗口置顶、忽略鼠标穿透等行为，不要强行用纯 SwiftUI 硬做。

### OCR

- 推荐：使用 Apple Vision 文本识别作为默认本地 OCR。
- 设计判断：普通文本优先走本地 Vision，延迟更低，隐私更好。
- 重要边界：Vision 能做文本识别，但“数学公式转标准 LaTeX”不能指望系统 OCR 单独完成。
- 贴图增强：OCR 输出必须保留文本块几何信息，供悬浮贴图构建原位可选中文本覆盖层。

### 公式识别

- 推荐：单独做 `FormulaEngine` 抽象。
- 默认策略：先根据 OCR 布局或启发式检测公式区域，再走专门公式识别模型或多模态 AI。
- 设计判断：这里不要伪装成“系统能力”，它本质上是增强能力，必须暴露置信度和可重试机制。

### 翻译

- `macOS 15+`：可接 Apple `Translation` framework。
- `macOS 14.x`：不把 Apple Translation API 作为基础依赖，默认走 AI Provider 或外部翻译服务。
- 设计判断：翻译是增强链路，不应阻塞截图、OCR、Markdown 导出和 AI 会话主流程。

### Live Text 交互

- 可选增强：使用 VisionKit 的 Live Text 交互能力提升图片中文字选取体验。
- 设计判断：这很适合结果面板中的“原图预览区”和悬浮贴图默认模式，但不应取代结构化 OCR 结果面板。
- 降级方案：若系统原生 Live Text 交互无法完整满足悬浮贴图窗口需求，则使用自建透明文字选择层，底层仍基于 OCR 几何块。

### 原位复制与缩放策略

- 原图渲染层：始终使用原始截图位图，不使用反复截图后的二次位图。
- 文字交互层：基于 OCR 文本块几何信息构建透明可交互覆盖层。
- 缩放规则：图片层和文字层共用同一变换矩阵，统一按原图坐标缩放。
- 复制行为：用户选中后复制真实 OCR 文本，而不是重新对局部截图做一次临时 OCR。
- 清晰度边界：正常缩放范围内应保持观感清晰；若用户放大超过原图像素上限，只能做高质量插值，不能声称“无限不失真”。

### AI Provider

- 推荐：做统一 Provider 协议，支持 `baseURL + apiKey + model + capabilities`。
- Key 必须进 Keychain，不进明文配置文件。
- 会话记忆保存到本地数据库，截图引用保存为关联表，不要把整张图长期塞进每条消息副本。

## 8. Suggested App Architecture

### UI Layer

- `SwiftUI` 负责主窗口、结果面板、设置页、会话页。
- `AppKit bridge` 负责截图遮罩、悬浮贴图、窗口层级和部分快捷键响应。
- 兼容性要求：UI 不依赖 `macOS 15+` 的窗口定制和视觉 API；首版以 `macOS 14` 可稳定运行的 SwiftUI/AppKit 能力为准。

### Overlay Architecture

- `ImageRenderLayer`：负责原始截图显示与缩放。
- `SelectableTextOverlayLayer`：负责 OCR 文字块高亮、框选、复制。
- `AnnotationLayer`：负责矩形、箭头、文字、模糊标注。
- 三层必须共享同一原图坐标系，这是贴图模式最关键的架构约束。

### Domain Layer

- `CaptureService`
- `OCRService`
- `FormulaService`
- `MarkdownExportService`
- `ChatSessionService`
- `TranslationService`
- `PinnedWindowManager`

### Data Layer

- `SwiftData` 或 `SQLite` 保存会话、截图元数据、导出记录、标注。
- `Keychain` 保存 API Key。
- 文件系统保存截图原图和导出的 Markdown。

### 推荐文件结构

```text
App/
  PinSightApp.swift
  AppDelegate.swift
Views/
  Capture/
  Result/
  Chat/
  Settings/
  Shared/
Models/
  CaptureAsset.swift
  OCRResult.swift
  ChatSession.swift
  Annotation.swift
Services/
  CaptureService.swift
  OCRService.swift
  FormulaService.swift
  TranslationService.swift
  AIProviderService.swift
  MarkdownExportService.swift
Managers/
  PinnedWindowManager.swift
  PermissionManager.swift
Support/
  Constants.swift
  Extensions/
```

## 9. Error and Recovery Strategy

- 屏幕录制权限缺失：首次进入截图时就检测，并提供跳转系统设置说明。
- OCR 为空：明确显示“未识别到文本”，而不是沉默失败。
- 公式识别低置信度：允许用户重新框选公式区域再识别。
- API Key 错误：在设置页测试连接时尽早暴露，不要等用户正式提问才报错。
- Markdown 保存失败：保留未保存结果，并允许更换目录后重试。

## 10. Development Phases

说明：建议把 `Phase 1-4` 作为首版主链路，`Phase 5` 作为紧随其后的 P1 增强，不阻塞首版上线。

### Phase 1：最小闭环

- 全局截图
- 结果面板
- 本地 OCR
- Markdown 导出

### Phase 2：增强识别

- 公式区域检测
- LaTeX 输出
- 结果校对交互

### Phase 3：AI 会话

- Provider 设置
- 新建/继续会话
- 多截图上下文追问

### Phase 4：贴图与标注

- 悬浮贴图
- 原位文字选择与复制
- 基础编辑工具
- 导出编辑结果

### Phase 5：翻译与体验打磨

- 系统翻译接入
- Live Text 增强
- 动效、快捷键和细节 polish

## 11. Key Technical Decisions

### 决策 1：推荐最低目标版本为 macOS 14+

原因：

- 兼容你当前使用的 `macOS 14.5`，更符合实际落地需求。
- `ScreenCaptureKit`、Vision OCR、SwiftUI 主界面、AppKit 悬浮窗口这几条核心能力在 14 上就能成立。
- 可以先把真正关键的截图主链路做稳，再按可用性逐步接入 15 的增强体验。

代价：

- 需要放弃一部分 `macOS 15+` 才有的系统翻译和新窗口 API 作为首版默认方案。
- 代码里会多出少量版本分支与降级逻辑。

### 决策 2：截图和主界面分层实现

原因：

- 截图遮罩和悬浮贴图对窗口行为控制要求高。
- 结果面板和会话面板更适合 SwiftUI 原生开发。

代价：

- 工程结构会比纯 SwiftUI 稍复杂，但长期更稳。

### 决策 3：公式识别单列为增强链路

原因：

- 公式转 LaTeX 与普通 OCR 不是同一难度等级。
- 单独建模后更容易替换模型、显示置信度和做人工纠正。

代价：

- 初期实现会多一层状态管理。

## 12. Evidence and References

以下判断优先基于 Apple 官方文档；其中“公式转 LaTeX 不能只靠系统 OCR 完成”属于基于能力边界的工程推断，不是 Apple 的原文表述。

关于版本兼容的额外说明：

- Apple 在 `macOS 15 Release Notes` 中把 `TranslationSession` 和新的应用内 Translation API 作为新特性列出，因此不应把它当作 `macOS 14` 首版的硬依赖。
- `macOS 14.5 Release Notes` 说明 14.5 SDK 为 Sonoma 14.5 提供开发支持，因此把首版验证基线放在 `14.5` 是合理且具体的。

- Apple Vision 文本识别：<https://developer.apple.com/documentation/vision/recognizetextrequest>
- Apple Vision 文档识别：<https://developer.apple.com/documentation/vision/recognizedocumentsrequest>
- Apple ScreenCaptureKit：<https://developer.apple.com/documentation/screencapturekit>
- Apple `SCContentSharingPicker`：<https://developer.apple.com/documentation/screencapturekit/sccontentsharingpicker>
- Apple Translation framework：<https://developer.apple.com/documentation/translation>
- Apple macOS 15 Release Notes：<https://developer.apple.com/documentation/macos-release-notes/macos-15-release-notes>
- Apple macOS 14.5 Release Notes：<https://developer.apple.com/documentation/macos-release-notes/macos-14_5-release-notes>
- Apple Live Text in images：<https://developer.apple.com/documentation/visionkit/enabling-live-text-interactions-with-images>
- Apple macOS Human Interface Guidelines：<https://developer.apple.com/design/human-interface-guidelines/platforms/designing-for-macos>

## 13. Recommended Next Step

下一步最值得做的不是立刻把全部能力写出来，而是先把下面这个最小链路真正跑通：

1. 全局快捷键截图
2. 结果面板展示
3. Vision OCR
4. Markdown 导出
5. 设置页保存导出目录

只要这个链路稳定，后续再接公式识别、AI 会话和贴图，就不会把工程越做越散。
