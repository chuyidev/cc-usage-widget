# CC Usage Widget

Windows 桌面用量浮窗，仅用于 Codex。它读取 CC Switch 余额、统计 Codex 任务费用，并提供紧凑的主题化界面。

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

## 功能

- 余额查询与任务结束后自动刷新
- Codex 任务用量与费用统计
- 浅色、深色主题及 Claude Code 配色方案
- 组别切换、倍率显示与手动倍率设置
- 并发任务费用队列、排队提示和费用历史
- 可调窗口大小、透明度、小数位数、刷新间隔和队列停留时间
- 设置自动保存

## 适用范围与测试

- 费用监测和任务记录仅适用于 Codex。Claude Code 配色仅为界面主题，不代表支持 Claude Code 任务计费。
- 目前只在 To-Tokens 渠道完成过实际测试。其他 CC Switch 渠道尚未验证，余额查询脚本和倍率校准结果可能不同。
- 自动倍率需要任务前后的余额数据可用且稳定。缺少余额变化时会继续显示暂估倍率。

## 界面预览

![Codex 白天主题](docs/images/codex-light.png) ![Codex 黑夜主题](docs/images/codex-dark.png)

![Claude Code 白天主题](docs/images/claude-light.png) ![Claude Code 黑夜主题](docs/images/claude-dark.png)

![多任务费用队列](docs/images/task-queue.png)

![浮窗设置页面](docs/images/settings.png)

## 安装

从 [Releases](https://github.com/chuyidev/cc-usage-widget/releases) 下载 Windows 压缩包，完整解压到可写目录，然后双击 `启动.vbs`。

运行环境需要 Windows PowerShell 5.1、WPF、Node.js 22.13 或以上版本，以及已配置用量查询的 CC Switch。

## 源码运行

```powershell
powershell -NoProfile -STA -ExecutionPolicy Bypass -File src/widget/Window.ps1
```

开发命令和测试说明见 [开发说明](docs/DEVELOPMENT.md)。使用方式和费用边界见 [使用说明](docs/USAGE.md)。

## 数据和隐私

程序读取本机 CC Switch 数据库与 Codex 会话日志。查询脚本会访问渠道配置的地址。程序不把 API Key 写入项目目录。

请勿提交 `preferences.json`、`learned-rates.json`、任务历史、数据库或会话日志。发布包使用白名单构建，不包含这些文件。

## 许可

本项目使用 [MIT License](LICENSE)。第三方名称和主题名称仅用于兼容性说明，本项目与 OpenAI、Anthropic、CC Switch 官方没有隶属关系。
