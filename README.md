# PasteTool

**PasteTool** 是一款专为 macOS 打造的高效状态栏剪贴板管理工具。能够自动监听并记录文本、图片和文件剪贴板历史，提供优雅的浮动面板与键盘流操作，并支持一键无缝回填至前台应用。

![App截图](Images/20260729125850.jpg)

---

## ✨ 核心功能

- 📋 **多类型剪贴板监听**：自动监听记录文本、图片以及文件（提取文件名与路径）三类剪贴板数据。
- ⚡ **自动无缝回填**：点击条目或通过键盘激活后，自动复制内容并切回原应用执行粘贴（基于 macOS 辅助功能 API）。
- 🗂️ **历史与常用片段双模式**：
  - **剪贴板历史**：按时间顺序记录，支持最大容量设置与一键清空。
  - **常用片段（Snippets）**：内置固定片段管理，方便保存与反复调用高频文本。
- 🔍 **多维快速检索与筛选**：
  - 全局模糊搜索（支持在面板内直接键入字符触发搜索）。
  - 类型筛选：支持按【全部 / 文本 / 图片 / 文件】分类查看。
  - 标签筛选：支持为历史卡片和常用片段自定义标签并按标签精准过滤。
- 🔤 **智能文本分词选择**：文本类型条目可打开分词提取面板，对长文本进行分词切分，自由挑选目标词汇并组装回填。
- 🎨 **高度定制化浮动面板**：
  - **紧凑模式（Compact Mode）**：极简显示与多种密度（宽松 / 均衡 / 紧凑）自由选择。
  - **弹出位置**：支持定位至【状态栏图标处】、【跟随鼠标指针】或【屏幕中央】。
  - **面板尺寸与边缘**：可设定小 (45%) / 中 (60%) / 大 (75%) 尺寸，支持调整顶部、底部、左侧或右侧显示。
- ⌨️ **极致键盘流体验**：
  - 支持快捷键呼出/隐藏面板（默认 `Option + V`）、打开设置窗口及清空历史。
  - 面板内支持方向键无缝导航、`Enter` 激活回填、`Cmd + 1~0 / A~Z` 顺序快捷选中。
- 🛡️ **应用排除与隐私保护**：可配置排除名单，自动忽略特定敏感应用（如密码管理器）的剪贴板内容。
- 🚀 **系统级开机自启**：集成 Apple `SMAppService` API，支持一键设置登录时启动。

---

## 🖥️ 运行要求

- **操作系统**：macOS 13.0 (Ventura) 或更高版本
- **开发工具**：Xcode 14.0+ (Swift 5.7+) 或命令行 Swift 编译器

---

## 🚀 快速开始与构建

### 方式一：终端一键构建 (推荐)

项目内附带一键编译打包脚本 `build_app.sh`：

```bash
# 克隆仓库
git clone https://github.com/october8th2077/paste-tool.git
cd paste-tool

# 赋予执行权限并构建 Application (.app)
chmod +x build_app.sh
./build_app.sh

# 如果需要 Release 编译优化
./build_app.sh --release
```

编译完成后，应用程序包将生成在 `build/PasteTool.app`，你可以直接将其拖入 `/Applications` 文件夹运行。

### 方式二：Xcode 构建

1. 用 Xcode 打开 `PasteTool.xcodeproj`。
2. 选择 **PasteTool** Scheme 与 **My Mac** 目标。
3. 按下 `Cmd + R` 构建并运行项目。

---

## 📖 键盘快捷键指南

### 全局快捷键

| 功能 | 默认快捷键 | 说明 |
| :--- | :--- | :--- |
| **呼出/隐藏面板** | `Option + V` | 全局开关主面板 |
| **打开设置窗口** | 可自定义 | 在设置页面录制 |
| **一键清空历史** | 可自定义 | 在设置页面录制 |

### 面板内键盘流

- **`↑` / `↓` / `←` / `→`**：在剪贴板卡片间切换选中状态
- **`Enter` (回车)**：复制并自动切回前台应用粘贴当前选中项
- **`Cmd + 1~0 / A~Z`**：根据卡片右上角快捷标识直接触发对应项
- **直接键入字符**：自动聚焦并填入搜索框进行实时过滤
- **`Esc`**：隐藏浮动面板

---

## ⚙️ 权限与配置说明

### 辅助功能权限 (Accessibility)

- **作用**：用于在点击条目时自动切回上一活跃应用并模拟 `Cmd + V` 进行回填。
- **配置路径**：`系统设置` -> `隐私与安全性` -> `辅助功能` -> 允许 `PasteTool`。
- **提示**：即使未授予辅助功能权限，剪贴板的历史记录与手动复制功能仍可正常使用。在设置窗口中提供了“辅助功能权限诊断”入口。

### 数据存储与路径

应用的数据与缓存文件存储在用户的 Application Support 目录下：

`~/Library/Application Support/PasteTool/`

- `history.json`：剪贴板历史记录持久化数据
- `snippets.json`：常用片段定义文件
- `Images/`：剪贴板图片缓存文件夹

---

## 📂 项目结构

```text
PasteTool/
├── PasteToolApp.swift              # App 启动入口与 SwiftUI 生命周期
├── AppDelegate.swift              # 状态栏图标、NSWindow 浮窗控制与全局 Hotkey 监听
├── build_app.sh                    # 命令行自动构建与签名脚本
├── Models/
│   ├── ClipboardItem.swift        # 剪贴板条目数据模型（文本/图片/文件）
│   └── SnippetItem.swift          # 常用片段数据模型
├── Services/
│   ├── ClipboardMonitor.swift     # NSPasteboard 定时轮询与变化监听服务
│   ├── ClipboardStore.swift       # 内存数据管理与磁盘 JSON/图片持久化
│   ├── PasteToAppService.swift    # 辅助功能授权检测与自动回填服务
│   └── SettingsManager.swift      # 偏好设置、全局快捷键与登录启动项管理
└── Views/
    ├── ClipboardListView.swift    # 主面板 View 与键盘事件响应
    ├── ClipboardItemCards.swift   # 各类型卡片渲染（文本、图片、文件、常用片段）
    ├── ClipboardSheets.swift      # 标签编辑与分词选择弹出层
    ├── CompactPanelLayout.swift   # 紧凑模式下的网格与列表布局算法
    ├── FloatingPanel.swift        # 无边框透明浮动面板 NSPanel 封装
    ├── ItemDetailPreviewOverlay.swift # 卡片详情与高清图片预览浮层
    └── SettingsView.swift         # 多标签页设置界面
```

---

## 🛠️ 常见问题

### 1. 双击 `.app` 提示权限问题或无法打开？

由于采用 Ad-hoc 签名构建，在部分 macOS 系统上可能需要执行以下指令给予运行权限与重新签名：

```bash
chmod +x /Applications/PasteTool.app/Contents/MacOS/PasteTool
codesign --force --deep --sign - /Applications/PasteTool.app
```

### 2. 无法自动粘贴到应用中？

请前往【系统设置】->【隐私与安全性】->【辅助功能】，确认已勾选 `PasteTool`。也可以打开 PasteTool 的设置页面，在【快捷键与权限】选项卡中点击诊断按钮查看当前状态。

---

## 📄 开源协议

本项目基于 [MIT License](LICENSE) 开源。
