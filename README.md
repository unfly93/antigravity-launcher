# antigravity-launcher

Lightweight PowerShell launcher toolkit for running dual Windows + WSL Antigravity instances cleanly on Windows, with standalone debugging scripts and optional proxy support.

一套面向 Windows 环境的 **Antigravity 双开（Windows 主实例 + 独立 WSL 后台实例）与独立调试 PowerShell 启动脚本集**，将程序本体、用户数据与启动脚本彻底解耦，零目录联接（Junction）、兼容 Windows PowerShell 5.1 与 PowerShell 7+。

## 核心特性

- **程序本体与数据解耦**：默认直接读取官方安装路径 `%LOCALAPPDATA%\Programs\antigravity\Antigravity.exe`，无需移动安装目录或维护 Junction。
- **不破坏官方直接启动体验**：Windows 主实例沿用官方默认数据目录 `%APPDATA%\Antigravity`，无论直接双击官方入口还是通过本脚本启动，看到的都是同一份配置与会话；仅对 WSL 实例使用独立 `--user-data-dir`（默认当前目录下的 `Antigravity-wsl/`）实现双开隔离。
- **一键双开 + 静默隐藏 + 联动退出（`start-all.ps1`）**：
  - 使用命名互斥锁（`Local\AntigravityDualLauncherMutex`）防止误双击造成并发冲突。
  - 拉起 WSL 端实例（默认加 `--disable-gpu` 节省显存），等待主窗口出现后通过 Win32 `ShowWindow` 自动隐藏。
  - 拉起 Windows 端主实例并监听退出；主窗关闭后，先向 WSL 窗口发送 `WM_CLOSE` 优雅退出，超时（默认 5 秒）后再 `taskkill /T /F` 兜底清理进程树。
- **独立调试脚本**：提供 `start-win.ps1` 与 `start-wsl.ps1`，支持单独启动、前台排障与透传任意原生命令行参数。
- **配置与代码分离**：默认模板为 `config.example.json`，个人配置放进已被 `.gitignore` 忽略的 `config.local.json`，方便多机 Git 同步。
- **纯 ASCII 脚本源码**：所有 `.ps1` 文件采用纯 ASCII 编写，彻底规避 Windows PowerShell 5.1 读取无 BOM UTF-8 脚本时的乱码或注释吞行问题。

## 目录结构

```text
antigravity-launcher/
├── lib/
│   └── common.ps1            # 公共配置读取、路径解析与代理参数组装
├── start-all.ps1             # 一键双开（隐藏 WSL 实例 + 监听主实例联动退出）
├── start-win.ps1             # 单独启动/调试 Windows 主实例
├── start-wsl.ps1             # 单独启动/调试 WSL 独立实例（默认显示窗口）
├── install-shortcut.ps1      # 一键生成无黑框快捷方式 Antigravity-all.lnk
├── config.example.json       # 默认配置模板（纳入 Git 管理）
├── config.local.json         # 本机覆盖配置（已忽略，按需自行创建）
└── Antigravity-wsl/          # 运行时自动生成的 WSL 独立数据目录（已忽略）
```

## 快速开始

### 1. 克隆仓库

```powershell
git clone git@github.com:unfly93/antigravity-launcher.git
cd antigravity-launcher
```

### 2. （可选）配置本地代理或自定义路径

复制 `config.example.json` 为 `config.local.json` 并按需修改（`config.local.json` 已被 `.gitignore` 忽略，不会被提交）：

```powershell
Copy-Item config.example.json config.local.json
```

示例 `config.local.json`（仅写需要覆盖的字段即可）：

```json
{
  "proxy": {
    "enabled": true,
    "scheme": "http",
    "host": "127.0.0.1",
    "port": 10808,
    "noProxy": "localhost,127.0.0.1,::1"
  }
}
```

字段说明：

| 字段 | 说明 | 默认值 |
| :--- | :--- | :--- |
| `exePath` | 自定义 `Antigravity.exe` 绝对路径；留空时自动使用 `%LOCALAPPDATA%\Programs\antigravity\Antigravity.exe` | `""` |
| `wslDataDir` | WSL 独立实例的 `--user-data-dir`（相对路径以仓库根目录为基准，也支持绝对路径） | `"Antigravity-wsl"` |
| `proxy.enabled` | 是否启用代理（同时注入 `HTTP_PROXY` / `HTTPS_PROXY` / `NO_PROXY` 与 `--proxy-server`） | `false` |
| `proxy.scheme` / `host` / `port` | 代理协议、主机与端口 | `http` / `127.0.0.1` / `10808` |
| `wsl.disableGpuInAll` | `start-all.ps1` 启动后台 WSL 实例时是否附加 `--disable-gpu` | `true` |
| `wsl.windowWaitTimeoutSec` | 等待 WSL 窗口句柄的最长秒数 | `20` |
| `wsl.hideDelaySec` | 检测到 WSL 窗口后延迟隐藏的秒数 | `3` |
| `wsl.gracefulCloseTimeoutMs` | 发送 `WM_CLOSE` 后等待优雅退出的毫秒数，超时则强杀 | `5000` |

### 3. 生成一键启动快捷方式

运行内置脚本即可在当前目录创建静默启动的 `Antigravity-all.lnk`（自动绑定官方图标、无 PowerShell 黑框）：

```powershell
powershell -ExecutionPolicy Bypass -File .\install-shortcut.ps1
```

若想顺便生成到桌面，附加 `-Desktop` 开关即可：

```powershell
powershell -ExecutionPolicy Bypass -File .\install-shortcut.ps1 -Desktop
```

## 命令行用法

### 一键双开

```powershell
# 正常双开（隐藏 WSL 实例，关闭 Windows 主窗时自动联动退出 WSL 实例）
.\start-all.ps1

# 双开但保留 WSL 窗口可见（排查启动问题）
.\start-all.ps1 -NoHide

# 临时禁用代理或指定代理端口
.\start-all.ps1 -NoProxy
.\start-all.ps1 -ProxyHost 127.0.0.1 -ProxyPort 7890
```

### 单独调试 Windows / WSL 实例

```powershell
# 单独启动 Windows 主实例（走官方 %APPDATA%\Antigravity），支持透传任意参数
.\start-win.ps1
.\start-win.ps1 --verbose

# 单独启动 WSL 实例（默认显示窗口），按需附加 -DisableGpu 或透传参数
.\start-wsl.ps1
.\start-wsl.ps1 -DisableGpu
.\start-wsl.ps1 -NoProxy --verbose
```

## 常见问题

- **为什么 Windows 主实例不传 `--user-data-dir`？**  
  如果给 Windows 主实例也指定自定义目录，以后直接从开始菜单或任务栏打开官方 `Antigravity.exe` 时，它会去读 `%APPDATA%\Antigravity` 导致出现“没有数据的空界面”。只隔离 WSL 端即可同时兼顾官方直启与双开隔离。
- **如果 Windows 主实例已经打开，再运行 `start-all.ps1` 会怎样？**  
  由于 Electron 单实例机制，新拉起的 Windows 进程会把焦点交接给已有窗口并立即返回，导致脚本误判主窗已关闭进而顺带关闭 WSL 实例。建议在主实例未打开时使用 `start-all.ps1`，已打开主实例时直接用 `start-wsl.ps1` 补开 WSL 端。
- **PowerShell 报“在此系统上禁止运行脚本”？**  
  通过 `install-shortcut.ps1` 生成的快捷方式已自带 `-ExecutionPolicy Bypass`；若在终端手动执行，可先运行 `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`，或使用 `powershell -ExecutionPolicy Bypass -File .\start-all.ps1`。

## License

[MIT](./LICENSE)
