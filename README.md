# OPPO Serif Font

适用于小米 HyperOS 的 Systemless 字体模块，将系统默认字体替换为 **OPPO Serif**。

> **测试声明**  
> 本模块仅在 **REDMI K100 Pro MAX**（系统版本 **HyperOS 4.0.9.0**）上测试通过，其他机型或系统版本请自行测试并做好备份。

---

## 模块信息

- **模块名称**：OPPO Serif Font
- **模块 ID**：`oppo-serif-font`
- **当前版本**：`1.1`
- **作者**：GloamingCity
- **适用 Root 框架**：KernelSU（含 LKM / 元模块架构）、APatch、Magisk

---

## 功能特性

- **全局中英文与繁体替换**
  - 替换系统默认简体中文字库 `MiSansVF.ttf`（完整 GB18030-2022 汉字集）、西文/数字/符号字库 `MiSansLatinVF.ttf`（纯非汉字子集，不影响日韩汉字字形）以及繁体中文字库 `MiSansTCVF.ttf`（硬链接共享主字库，不额外占用存储空间）。
  - 保留系统原生 `MiSansL3.otf` 生僻字兜底与 `Roboto-Regular.ttf` 斜体/压缩体/音标回退，不影响锁屏时钟与相机水印字体。
- **完整可变字重与排版支持**
  - 可变字重轴（`wght`）覆盖 HyperOS 150–700 区间（常规默认 330），支持系统字体大小调节、字体粗细无级调节与文本排版优化开关。
- **纯同名覆盖，零 XML 修改**
  - 不修改系统 `font_fallback.xml` / `fonts.xml`，具备良好的跨机型通用性与抗小版本 OTA 能力。
  - 自动识别当前挂载环境，兼容 **NoMount**（独立分区根路径 VFS 重定向）、**Hybrid Mount**、**Mountify**、**meta-overlayfs** 等常见挂载元模块及 Magisk 标准挂载。
- **GMS Google Sans 精准屏蔽（Google 系应用统一）**
  - 自动屏蔽 GMS 动态下载的 `Google_Sans`、`Google_Sans_Text`、`Google_Sans_Flex` 等西文字体，使 Gemini、Gmail、Play 商店等应用的输入框与界面西文/数字自然回退为 OPPO Serif。
  - 保留 `Google_Sans_Code`（代码块等宽字体）、`Noto_COLR_Emoji_Compat`（新 Emoji）及系统原生 `Roboto-Regular.ttf`（斜体、窄体与音标兜底）。
  - 模块卸载、不兼容跳过或防砖熔断时自动无损还原原厂属主、权限与 SELinux 上下文，无 GMS 设备自动静默跳过。
- **安装自动切换默认字体**
  - 刷入时若检测到当前正在使用第三方主题字体或小米兰亭 Pro，自动切换回系统默认字体（MiSans），并同步系统设置页字体选中状态与主题运行时配置。
- **双重防砖保护与三态状态显示**
  - **开机挂载前实时预检**：每次开机在元模块挂载前校验字体完整性、HyperOS 环境、目标字体路径及生效 XML 引用；不满足条件时自动跳过挂载，防止系统更新后无法开机。
  - **开机异常单次熔断**：若上次启动在挂载状态下未能正常进入桌面，本次开机自动熔断并跳过挂载以安全进入系统；下次重启将自动重新尝试挂载。
  - **模块列表实时状态说明**：
    - `✅ 已适配当前版本系统。替换小米系统字体为 OPPO Serif。`
    - `❌ 不兼容当前版本系统。`
    - `⚠️ 检测到上次启动异常，本次已防砖熔断并跳过挂载。可点击「操作」查看诊断，下次重启将自动重新尝试。`
- **内置诊断查看器（操作按钮）**
  - 在 KernelSU / Magisk 模块页面点击「操作」按钮，可查看当前系统版本、元模块及挂载模式、NoMount 注入点数、逐项兼容性检查结果、防砖熔断记录与运行日志。
  - 在不兼容状态下点击仅展示失败原因，不会强行开启挂载。

---

## 目录结构

```text
.
├── META-INF/com/google/android/
│   ├── update-binary
│   └── updater-script
├── assets/                     # 字体文件目录（需放置 MiSansVF.ttf 与 MiSansLatinVF.ttf）
├── action.sh                   # 模块页「操作」诊断脚本
├── boot-completed.sh           # KernelSU 开机完成看门狗解除钩子
├── common.sh                   # 公共库（预检、动态路径映射、防砖与状态管理）
├── customize.sh                # 安装脚本（首次校验、挂载树构建与自动切默认字体）
├── module.prop                 # 模块元数据
├── post-fs-data.sh             # 挂载前实时预检与防砖熔断脚本
├── service.sh                  # 开机完成兜底看门狗解除脚本
└── uninstall.sh                # 卸载清理脚本
```

> 注：本仓库仅托管模块源码脚本，不包含原厂字体二进制文件。

---

## 安装与使用

1. 前往 [Releases](https://github.com/GloamingCity/OPPO-Serif-Font/releases) 页面下载完整模块安装包（`.zip`），在 KernelSU / APatch / Magisk 管理器中刷入。
2. 刷入后重启手机生效。
3. 如遇极端情况无法开机：
   - **本模块防砖保护**：长按电源键强制重启一次，下次开机将自动熔断跳过挂载并安全进入桌面。
   - **KernelSU 安全模式**：开机出现第一屏 Logo 后、进入开机动画前，快速连续点按 **音量下键 3 次以上** 禁用全部模块进入系统。

---

## 版权与免责声明

- OPPO Serif 字体版权归 OPPO 及汉仪字库所有；本仓库及 Release 发布包**仅限个人学习、研究与交流使用，严禁任何形式的商业用途或二次售卖**。
- 如涉及版权问题，请版权方通过 GitHub Issue 或联系仓库作者告知，收到通知后将第一时间撤下对应附件。
- 刷入系统级 Root 模块存在一定风险，使用前请做好数据备份。
